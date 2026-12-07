#import "CGXVisualAnswerView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXHUD.h"
#import "CGXButton.h"
#import <objc/runtime.h>
#import "CGXSegmentedControl.h"
#import "CGXSVGView.h"
#import "CGXChartView.h"
#import "CGXChartViewController.h"
#import "CGXMarkdownView.h"
#import "dil/CGXDILScript.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

// Link runs carry an array of {url, title}: one for a link, every source for a Cite.
static NSString *const CGXVLinkAttribute = @"CGXVLink";
static const NSUInteger CGXVMaxItems = 3000;

typedef enum { CGXVStack = 0, CGXVRow, CGXVGrid, CGXVText, CGXVRule, CGXVSpace, CGXVIcon, CGXVLeaf, CGXVCheck, CGXVPress, CGXVCarousel } CGXVKind;

typedef struct { CGFloat size; BOOL bold, italic, mono; __unsafe_unretained UIColor *color; NSTextAlignment align; } CGXVStyle;

#pragma mark - Values

static NSDictionary *CGXVDict(id v) { return [v isKindOfClass:[NSDictionary class]] ? v : nil; }
static NSArray *CGXVArray(id v) { return [v isKindOfClass:[NSArray class]] ? v : nil; }
static NSString *CGXVStr(id v) { return [v isKindOfClass:[NSString class]] ? v : nil; }
static BOOL CGXVFalse(id v) { return [v isKindOfClass:[NSNumber class]] ? ![v boolValue] : [v isKindOfClass:[NSString class]] && [v isEqual:@"false"]; }
static BOOL CGXVTrue(id v) { return [v isKindOfClass:[NSNumber class]] ? [v boolValue] : [v isKindOfClass:[NSString class]] ? [v isEqual:@"true"] : NO; }
static NSString *CGXVType(id node) { return CGXVStr(CGXVDict(node)[@"type"]); }
static NSDictionary *CGXVProps(id node) { return CGXVDict(CGXVDict(node)[@"props"]) ?: @{}; }
static NSArray *CGXVKids(id node) { return CGXVArray(CGXVDict(node)[@"children"]) ?: @[]; }

// "12px", 12, "12" → 12 pt; "40%" → .4 of the parent. Returns NO for anything else.
static BOOL CGXVLength(id v, CGFloat *pts, CGFloat *pct) {
    if ([v isKindOfClass:[NSNumber class]]) { double d = [v doubleValue]; if (isnan(d) || d < 0 || d > 4000) return NO; *pts = (CGFloat)d; return YES; }
    NSString *s = [CGXVStr(v) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!s.length) return NO;
    double d = [s doubleValue];
    if (isnan(d) || d < 0) return NO;
    if ([s hasSuffix:@"%"]) { *pct = (CGFloat)MIN(d, 100) / 100; return YES; }
    if ([s hasSuffix:@"px"] || [s hasSuffix:@"pt"] || [[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[s characterAtIndex:s.length - 1]]) { if (d > 4000) return NO; *pts = (CGFloat)d; return YES; }
    return NO;
}
// Spacing tokens: 1 unit = 4 pt (gap 3 = 12 pt); "12px" is literal.
static CGFloat CGXVSpacing(id v, CGFloat fallback) {
    if ([v isKindOfClass:[NSNumber class]]) return MAX(0, MIN(64, [v floatValue])) * 4;
    CGFloat pts = -1, pct = -1;
    if (CGXVStr(v) && CGXVLength(v, &pts, &pct) && pts >= 0) return [v hasSuffix:@"px"] ? MIN(pts, 200) : MIN(pts, 64) * 4;
    NSString *s = CGXVStr(v);
    if ([s isEqual:@"xs"]) return 4; if ([s isEqual:@"sm"]) return 8; if ([s isEqual:@"md"]) return 12; if ([s isEqual:@"lg"]) return 16; if ([s isEqual:@"xl"]) return 24;
    return fallback;
}
static UIColor *CGXVHex(NSString *s) {
    if (![s hasPrefix:@"#"]) return nil;
    NSString *h = [s substringFromIndex:1];
    if (h.length == 3) h = [NSString stringWithFormat:@"%C%C%C%C%C%C", [h characterAtIndex:0], [h characterAtIndex:0], [h characterAtIndex:1], [h characterAtIndex:1], [h characterAtIndex:2], [h characterAtIndex:2]];
    if (h.length != 6 && h.length != 8) return nil;
    if ([h rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet]].location != NSNotFound) return nil;
    unsigned v = 0; [[NSScanner scannerWithString:[h substringToIndex:6]] scanHexInt:&v];
    unsigned a = 255; if (h.length == 8) [[NSScanner scannerWithString:[h substringFromIndex:6]] scanHexInt:&a];
    return CGXHexA(v, a / 255.0f);
}
// Text and icon colour tokens.
static UIColor *CGXVInk(id token, UIColor *fallback) {
    NSString *t = CGXVStr(token);
    if (!t.length) return fallback;
    UIColor *hex = CGXVHex(t); if (hex) return hex;
    if ([t isEqual:@"primary"] || [t isEqual:@"default"]) return [CGXTheme answerTextColor];
    if ([t isEqual:@"secondary"] || [t isEqual:@"muted"] || [t isEqual:@"tertiary"]) return [CGXTheme answerSecondaryColor];
    if ([t isEqual:@"success"] || [t isEqual:@"positive"] || [t isEqual:@"green"]) return [CGXTheme successInkColor];
    if ([t isEqual:@"danger"] || [t isEqual:@"error"] || [t isEqual:@"negative"] || [t isEqual:@"red"]) return [CGXTheme errorInkColor];
    if ([t isEqual:@"warning"] || [t isEqual:@"caution"] || [t isEqual:@"orange"] || [t isEqual:@"yellow"]) return [CGXTheme cautionInkColor];
    if ([t isEqual:@"info"] || [t isEqual:@"accent"] || [t isEqual:@"blue"] || [t isEqual:@"link"]) return [CGXTheme attentionInkColor];
    return fallback;
}
// Background tokens.
static UIColor *CGXVSurface(id token) {
    NSString *t = CGXVStr(token);
    if (!t.length) return nil;
    UIColor *hex = CGXVHex(t); if (hex) return hex;
    if ([t isEqual:@"surface"] || [t isEqual:@"surface-primary"]) return [CGXTheme cardColor];
    if ([t hasPrefix:@"surface"] || [t isEqual:@"subtle"] || [t isEqual:@"muted"]) return [CGXTheme insetSurfaceColor];
    if ([t isEqual:@"success"]) return [[CGXTheme successInkColor] colorWithAlphaComponent:.14f];
    if ([t isEqual:@"danger"] || [t isEqual:@"error"]) return [[CGXTheme errorInkColor] colorWithAlphaComponent:.12f];
    if ([t isEqual:@"warning"]) return [[CGXTheme cautionInkColor] colorWithAlphaComponent:.14f];
    if ([t isEqual:@"info"] || [t isEqual:@"accent"]) return [[CGXTheme attentionInkColor] colorWithAlphaComponent:.12f];
    return nil;
}
static CGFloat CGXVRadius(id v, CGFloat w, CGFloat h) {
    NSString *t = CGXVStr(v);
    if ([t isEqual:@"full"] || [t isEqual:@"pill"] || [t isEqual:@"circle"]) return floor(MIN(w, h) / 2);
    if ([t isEqual:@"none"]) return 0;
    if ([t isEqual:@"xs"]) return 2; if ([t isEqual:@"sm"]) return 4; if ([t isEqual:@"md"]) return 8; if ([t isEqual:@"lg"]) return 12; if ([t isEqual:@"xl"]) return 16; if ([t isEqual:@"2xl"]) return 20;
    CGFloat pts = -1, pct = -1; if (v && CGXVLength(v, &pts, &pct) && pts >= 0) return MIN(pts, MIN(w, h) / 2);
    return 0;
}
static CGFloat CGXVTextSize(NSString *token, CGFloat body) {
    if ([token isEqual:@"xs"]) return body - 4; if ([token isEqual:@"sm"]) return body - 2; if ([token isEqual:@"lg"]) return body + 2;
    if ([token isEqual:@"xl"]) return body + 4; if ([token isEqual:@"2xl"]) return body + 8; if ([token isEqual:@"3xl"]) return body + 13;
    return body;
}
static CGFloat CGXVTitleSize(NSString *token, CGFloat body) {
    if ([token isEqual:@"xs"]) return body - 2; if ([token isEqual:@"sm"]) return body; if ([token isEqual:@"lg"]) return body + 4;
    if ([token isEqual:@"xl"]) return body + 7; if ([token isEqual:@"2xl"]) return body + 11; if ([token isEqual:@"3xl"]) return body + 16;
    return body + 2; // md
}
static CGFloat CGXVIconSize(id v) {
    NSString *t = CGXVStr(v);
    if ([t isEqual:@"xs"]) return 12; if ([t isEqual:@"sm"]) return 16; if ([t isEqual:@"lg"]) return 24; if ([t isEqual:@"xl"]) return 28;
    if ([t isEqual:@"2xl"]) return 32; if ([t isEqual:@"3xl"]) return 40;
    CGFloat pts = -1, pct = -1; if (v && CGXVLength(v, &pts, &pct) && pts > 0) return MIN(pts, 96);
    return 20;
}


// Glyphs for the icon names answers use (lucide-style names); marks the kit has no
// glyph for are drawn.
static NSString *CGXVGlyphName(NSString *name) {
    static NSDictionary *map;
    if (!map) map = [@{@"user": @"person", @"user-round": @"person", @"users": @"person", @"person": @"person", @"camera": @"camera",
                       @"copy": @"copy", @"clipboard": @"copy", @"clock": @"clock", @"timer": @"clock", @"calendar": @"clock", @"history": @"clock",
                       @"map-pin": @"pin", @"pin": @"pin", @"map": @"location", @"navigation": @"location", @"globe": @"globe", @"link": @"link",
                       @"external-link": @"link", @"star": @"star", @"heart": @"star", @"mail": @"mail", @"search": @"search", @"file": @"file",
                       @"file-text": @"file", @"image": @"photo", @"images": @"images", @"photo": @"photo", @"bar-chart": @"chart", @"chart": @"chart",
                       @"bar-chart-2": @"chart", @"line-chart": @"chart", @"trending-up": @"chart", @"lock": @"lock", @"shield": @"shield",
                       @"settings": @"gear", @"gear": @"gear", @"bell": @"bell", @"book": @"book", @"book-open": @"book", @"brain": @"brain",
                       @"sun": @"sun", @"cloud": @"cloud", @"code": @"terminal", @"terminal": @"terminal", @"app-window": @"apps", @"apps": @"apps",
                       @"layout-grid": @"apps", @"folder": @"folder", @"flag": @"flag", @"key": @"key", @"mic": @"mic", @"play": @"play",
                       @"pause": @"pause", @"qr-code": @"scan", @"scan": @"scan", @"shopping-bag": @"bag", @"shopping-cart": @"bag", @"bag": @"bag",
                       @"tag": @"bag", @"edit": @"edit", @"pencil": @"edit", @"trash": @"trash", @"share": @"share", @"plus": @"plus",
                       @"check": @"check", @"thumbs-up": @"thumb", @"translate": @"translate", @"languages": @"translate", @"text": @"text",
                       @"sliders": @"sliders", @"filter": @"sliders", @"zap": @"star", @"sparkles": @"star", @"gamepad-2": @"apps",
                       @"smartphone": @"devices", @"laptop": @"devices", @"monitor": @"devices", @"wifi": @"globe", @"home": @"apps",
                       @"volume-2": @"speaker", @"music": @"speaker", @"video": @"play", @"phone": @"devices", @"archive": @"archive",
                       @"lightbulb": @"sun", @"rocket": @"star", @"target": @"pin", @"award": @"star", @"trophy": @"star", @"gift": @"bag",
                       @"credit-card": @"bag", @"wallet": @"bag", @"building": @"apps", @"car": @"location", @"plane": @"location"} retain];
    return map[name];
}
// Drawn marks: circled check / cross / info / alert, a cross, a triangle with "!".
static UIImage *CGXVDrawnIcon(NSString *name, CGFloat size, UIColor *color) {
    BOOL circle = [name hasSuffix:@"-circle"] || [name hasPrefix:@"circle-"];
    NSString *base = [[name stringByReplacingOccurrencesOfString:@"-circle" withString:@""] stringByReplacingOccurrencesOfString:@"circle-" withString:@""];
    BOOL triangle = [name rangeOfString:@"triangle"].location != NSNotFound || [name isEqual:@"warning"];
    if (!(circle || triangle || [base isEqual:@"x"] || [base isEqual:@"close"] || [base isEqual:@"info"] || [base isEqual:@"alert"] || [base isEqual:@"minus"] || [base isEqual:@"dot"])) return nil;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGFloat lw = MAX(1.5f, size / 12), inset = lw / 2 + size * .06f;
    CGRect r = CGRectInset(CGRectMake(0, 0, size, size), inset, inset);
    [color setStroke]; [color setFill];
    CGContextSetLineWidth(c, lw); CGContextSetLineCap(c, kCGLineCapRound); CGContextSetLineJoin(c, kCGLineJoinRound);
    if (triangle) {
        CGContextMoveToPoint(c, CGRectGetMidX(r), r.origin.y + lw); CGContextAddLineToPoint(c, CGRectGetMaxX(r), CGRectGetMaxY(r) - lw * .5f);
        CGContextAddLineToPoint(c, r.origin.x, CGRectGetMaxY(r) - lw * .5f); CGContextClosePath(c); CGContextStrokePath(c);
        CGContextMoveToPoint(c, CGRectGetMidX(r), r.origin.y + r.size.height * .38f); CGContextAddLineToPoint(c, CGRectGetMidX(r), r.origin.y + r.size.height * .62f); CGContextStrokePath(c);
        CGContextFillEllipseInRect(c, CGRectMake(CGRectGetMidX(r) - lw * .6f, r.origin.y + r.size.height * .76f, lw * 1.2f, lw * 1.2f));
    } else {
        if (circle) CGContextStrokeEllipseInRect(c, r);
        CGRect in = circle ? CGRectInset(r, r.size.width * .28f, r.size.height * .28f) : CGRectInset(r, r.size.width * .12f, r.size.height * .12f);
        if ([base isEqual:@"check"]) {
            CGContextMoveToPoint(c, in.origin.x, CGRectGetMidY(in) + in.size.height * .02f); CGContextAddLineToPoint(c, in.origin.x + in.size.width * .38f, CGRectGetMaxY(in) - in.size.height * .12f);
            CGContextAddLineToPoint(c, CGRectGetMaxX(in), in.origin.y + in.size.height * .12f); CGContextStrokePath(c);
        } else if ([base isEqual:@"x"] || [base isEqual:@"close"]) {
            CGContextMoveToPoint(c, in.origin.x, in.origin.y); CGContextAddLineToPoint(c, CGRectGetMaxX(in), CGRectGetMaxY(in));
            CGContextMoveToPoint(c, CGRectGetMaxX(in), in.origin.y); CGContextAddLineToPoint(c, in.origin.x, CGRectGetMaxY(in)); CGContextStrokePath(c);
        } else if ([base isEqual:@"minus"]) {
            CGContextMoveToPoint(c, in.origin.x, CGRectGetMidY(in)); CGContextAddLineToPoint(c, CGRectGetMaxX(in), CGRectGetMidY(in)); CGContextStrokePath(c);
        } else if ([base isEqual:@"info"] || [base isEqual:@"alert"]) {
            BOOL info = [base isEqual:@"info"];
            CGFloat top = info ? in.origin.y + in.size.height * .38f : in.origin.y, bottom = info ? CGRectGetMaxY(in) : in.origin.y + in.size.height * .62f;
            CGContextMoveToPoint(c, CGRectGetMidX(in), top); CGContextAddLineToPoint(c, CGRectGetMidX(in), bottom); CGContextStrokePath(c);
            CGFloat dotY = info ? in.origin.y - lw * .2f : CGRectGetMaxY(in) - lw * .6f;
            CGContextFillEllipseInRect(c, CGRectMake(CGRectGetMidX(in) - lw * .6f, dotY, lw * 1.2f, lw * 1.2f));
        } else if ([base isEqual:@"dot"] || circle) {
            if (!circle) CGContextFillEllipseInRect(c, CGRectInset(r, r.size.width * .3f, r.size.height * .3f));
        }
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}
static UIImage *CGXVIconImage(NSString *name, CGFloat size, UIColor *color) {
    if (!name.length) return nil;
    UIImage *drawn = CGXVDrawnIcon(name, size, color);
    if (drawn) return drawn;
    NSString *g = CGXVGlyphName(name) ?: ([CGXGlyph hasGlyph:name] ? name : nil);
    if (g) return [CGXGlyph imageNamed:g size:size color:color];
    return CGXVDrawnIcon(@"dot", size, color); // an unknown name keeps its place
}

#pragma mark - Items

// A carousel: a horizontal scroll view whose page dots stay put and follow the card in view.
@interface CGXVCarouselView : UIScrollView
@end
@implementation CGXVCarouselView
- (void)layoutSubviews {
    [super layoutSubviews];
    UIPageControl *dots = (UIPageControl *)[self viewWithTag:7301];
    if (!dots || dots.numberOfPages < 2) return;
    CGRect f = dots.frame; f.origin.x = self.contentOffset.x; dots.frame = f;
    CGFloat step = (self.contentSize.width - self.bounds.size.width) / (dots.numberOfPages - 1);
    dots.currentPage = step > 0 ? (NSInteger)MIN(dots.numberOfPages - 1, MAX(0, floor(self.contentOffset.x / step + .5))) : 0;
}
@end

// An input in a visual answer: an optional label and its control. A switch sits at the
// end of its label's line; the others go under the label at the full width.
// A chart with "Show larger" under it: the expanded presentation opens on its own page.
@interface CGXVChartBox : UIView {
@public
    CGXChartView *chart; UIButton *expand; NSString *token; // token: names this chart to its page
}
@end
@implementation CGXVChartBox
- (void)dealloc { [chart release]; [expand release]; [token release]; [super dealloc]; }
- (CGFloat)heightForWidth:(CGFloat)w { return [chart heightForWidth:w] + (expand ? 6 + 30 : 0); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = [chart heightForWidth:w];
    chart.frame = CGRectMake(0, 0, w, h);
    if (expand) { CGSize s = [expand sizeThatFits:CGSizeMake(w, 30)]; expand.frame = CGRectMake(0, h + 6, MIN(w, MAX(s.width, 60)), 30); }
}
@end
@interface CGXVInputView : UIView {
@public
    UILabel *label; UIView *control; BOOL inline_; NSArray *options; // options: {label, value}
}
@end
@implementation CGXVInputView
- (void)dealloc { [label release]; [control release]; [options release]; [super dealloc]; }
- (CGFloat)controlHeight {
    if ([control isKindOfClass:[UISwitch class]]) return 27;
    if ([control isKindOfClass:[UISlider class]]) return 30;
    if ([control isKindOfClass:[UITextField class]]) return 34;
    return 30;
}
- (CGFloat)labelHeightForWidth:(CGFloat)w { return label.text.length ? ceil([label.text sizeWithFont:label.font constrainedToSize:CGSizeMake(MAX(1, w), 1000)].height) : 0; }
- (CGFloat)heightForWidth:(CGFloat)w {
    CGFloat ch = [self controlHeight];
    if (inline_) return MAX(ch + 4, [self labelHeightForWidth:w - 62] + 8);
    CGFloat lh = [self labelHeightForWidth:w];
    return (lh ? lh + 6 : 0) + ch + 2;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, ch = [self controlHeight];
    if (inline_) {
        CGSize ss = [control sizeThatFits:CGSizeZero]; CGFloat h = self.bounds.size.height;
        control.frame = CGRectMake(w - ss.width, floor((h - ss.height) / 2), ss.width, ss.height);
        label.frame = CGRectMake(0, 0, MAX(0, w - ss.width - 12), h);
        return;
    }
    CGFloat lh = [self labelHeightForWidth:w];
    label.frame = CGRectMake(0, 0, w, lh);
    control.frame = CGRectMake(0, lh ? lh + 6 : 0, w, ch);
}
@end

@interface CGXVItem : NSObject {
@public
    CGXVKind kind;
    NSDictionary *props;
    NSMutableArray *kids;
    UIView *view, *bar;          // bar: a quote's rule
    NSAttributedString *text;    // text, and a checkbox's or button's label
    UIEdgeInsets pad;
    CGFloat gap, flex, fixedW, fixedH, pctW, pctH, iconSize;
    NSUInteger columns;
    BOOL stretch, card;
    NSString *align, *justify;
    id handler;
    BOOL checked;
    // Measurements, memoised for the item's life: an item is rebuilt (new object) on every
    // render, reload, script invoke and theme or text-size change, so nothing here goes stale.
    // Layout asked each nested item again at every level above it (stack heights inside row
    // heights inside the card's), each time re-measuring its text.
    CGFloat textW;               // natural width of `text` (CGXVTextWidth), -1 until measured
    CGFloat natMax, nat;         // CGXVNatural(max) for the last max, natMax -1 until measured
    CGFloat minW;                // CGXVMinContent: the narrowest it gets without breaking a word, -1 until measured
    CGFloat hW[2], hH[2];        // CGXVHeight for the last two widths, hW -1 until measured
    NSUInteger hNext;
}
@end
@implementation CGXVItem
- (id)init { if ((self = [super init])) { kids = [[NSMutableArray alloc] init]; fixedW = fixedH = pctW = pctH = -1; stretch = YES; textW = natMax = minW = -1; hW[0] = hW[1] = -1; } return self; }
- (void)dealloc { [props release]; [kids release]; [view release]; [bar release]; [text release]; [align release]; [justify release]; [handler release]; [super dealloc]; }
@end

// A box's radius and clipping are applied by CGXVPlace, which knows its frame and children.
@interface CGXVBoxView : UIView { @public NSString *radiusToken; BOOL wantsClip; } @end
@implementation CGXVBoxView
- (void)dealloc { [radiusToken release]; [super dealloc]; }
@end

static BOOL CGXVHasTokens(NSAttributedString *s) {
    __block BOOL found = NO;
    if (s.length) [s enumerateAttribute:CGXSourceTokenAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) *stop = found = YES; }];
    return found;
}
static CGFloat CGXVTextHeight(NSAttributedString *s, CGFloat w) {
    if (CGXVHasTokens(s)) return CGXCoreTextHeight(s, MAX(1, w)); // drawn by Core Text (CGXVTextLabel)
    return s.length ? ceil([s boundingRectWithSize:CGSizeMake(MAX(1, w), 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height) : 0;
}
// UILabel on iOS 6 breaks a line a little earlier than this measures: keep some slack.
static CGFloat CGXVTextWidth(NSAttributedString *s) { return s.length ? ceil([s boundingRectWithSize:CGSizeMake(100000, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width) + 4 : 0; }

static CGFloat CGXVTextWidthOf(CGXVItem *it) { if (it->textW < 0) it->textW = CGXVTextWidth(it->text); return it->textW; }

static CGFloat CGXVNatural(CGXVItem *it, CGFloat max);
static CGFloat CGXVHeight(CGXVItem *it, CGFloat w);

static CGFloat CGXVWidthIn(CGXVItem *it, CGFloat inner, BOOL stretch) {
    if (it->fixedW >= 0) return MIN(it->fixedW, inner);
    if (it->pctW >= 0) return floor(inner * it->pctW);
    if (stretch && it->kind != CGXVIcon && it->kind != CGXVSpace) return inner;
    return CGXVNatural(it, inner);
}
static BOOL CGXVStretches(CGXVItem *parent) { return !parent->align || [parent->align isEqual:@"stretch"]; }

// The narrowest an item gets without breaking a word (CSS min-content): the longest word
// of a text, the widest child of a box, the children of a row side by side.
static CGFloat CGXVMinContentMeasure(CGXVItem *it);
static CGFloat CGXVMinContent(CGXVItem *it) { if (it->minW < 0) it->minW = CGXVMinContentMeasure(it); return it->minW; }
static CGFloat CGXVLongestWord(NSAttributedString *s) {
    NSString *t = s.string; NSCharacterSet *ws = [NSCharacterSet whitespaceAndNewlineCharacterSet]; CGFloat w = 0; NSUInteger at = 0, words = 0;
    while (at < t.length && words < 200) {
        while (at < t.length && [ws characterIsMember:[t characterAtIndex:at]]) at++;
        NSUInteger end = at; while (end < t.length && ![ws characterIsMember:[t characterAtIndex:end]]) end++;
        if (end > at) { w = MAX(w, CGXVTextWidth([s attributedSubstringFromRange:NSMakeRange(at, end - at)])); words++; }
        at = end;
    }
    return w;
}
static CGFloat CGXVMinContentMeasure(CGXVItem *it) {
    if (it->fixedW >= 0) return it->fixedW;
    CGFloat padH = it->pad.left + it->pad.right, w = 0;
    switch (it->kind) {
        case CGXVText: return CGXVLongestWord(it->text);
        case CGXVIcon: return it->iconSize;
        case CGXVCheck: return 34 + CGXVLongestWord(it->text);
        case CGXVPress: return CGXVNatural(it, 100000);
        case CGXVStack: for (CGXVItem *k in it->kids) if (k->pctW < 0) w = MAX(w, CGXVMinContent(k)); return w + padH;
        case CGXVRow:
            if (CGXVTrue(it->props[@"wrap"])) { for (CGXVItem *k in it->kids) if (k->pctW < 0) w = MAX(w, CGXVMinContent(k)); return w + padH; } // a flow: one child a line at worst
            for (CGXVItem *k in it->kids) if (k->pctW < 0) w += CGXVMinContent(k); if (it->kids.count) w += it->gap * (it->kids.count - 1); return w + padH;
        default: return 0;
    }
}

// A carousel's card width: its itemWidth (points or a percentage), else most of the width so
// the next card shows; on a pad about half. Never wider than the carousel.
enum { CGXVCarouselDotsTag = 7301 };
static CGFloat CGXVCarouselItemWidth(CGXVItem *it, CGFloat inner) {
    id v = it->props[@"itemWidth"] ?: it->props[@"item_width"];
    if ([v isKindOfClass:[NSNumber class]] && [v floatValue] > 40) return MIN(inner, [v floatValue]);
    if ([v isKindOfClass:[NSString class]] && [v hasSuffix:@"%"] && [v floatValue] > 10) return floor(inner * MIN(100, [v floatValue]) / 100);
    if (it->kids.count < 2) return inner;
    return floor(MAX(120, inner * (CGXIsPad() ? .46f : .82f)));
}
static BOOL CGXVCarouselDots(CGXVItem *it) { return it->kids.count > 1 && it->kids.count <= 12 && !CGXVFalse(it->props[@"dots"]) && !CGXVFalse(it->props[@"indicators"]); }

// A row whose children cannot all fit side by side even at their narrowest wraps onto more
// lines instead of breaking words (a legend of three entries on a phone): only rows without
// flexible or percentage children, as their sizes depend on the line.
static BOOL CGXVRowWraps(CGXVItem *row, CGFloat inner) {
    NSUInteger n = row->kids.count; if (n < 2) return NO;
    CGFloat need = row->gap * (n - 1);
    for (CGXVItem *k in row->kids) { if (k->flex > 0 || k->kind == CGXVSpace || k->pctW >= 0) return NO; need += CGXVMinContent(k); }
    if (CGXVTrue(row->props[@"wrap"])) return YES; // a flow (or wrap: true) breaks lines by natural widths
    return need > inner + .5f;
}
// Wrapped row: each child at its natural width (at most the line), packed into lines.
// starts gets the first child of each line and a last entry n; returns the line count.
static NSUInteger CGXVRowLines(CGXVItem *row, CGFloat inner, CGFloat *ws, NSUInteger *starts) {
    NSUInteger n = row->kids.count, lines = 0; CGFloat x = 0;
    for (NSUInteger i = 0; i < n; i++) {
        ws[i] = MIN(inner, CGXVNatural(row->kids[i], inner));
        if (i == 0 || x + row->gap + ws[i] > inner + .5f) { starts[lines++] = i; x = ws[i]; }
        else x += row->gap + ws[i];
    }
    starts[lines] = n; return lines;
}

// Row: widths of the children; flexible ones (flex, spacer) share what is left,
// text and boxes shrink when the fixed ones do not fit, down to their longest word first.
static void CGXVRowWidths(CGXVItem *row, CGFloat inner, CGFloat *out) {
    NSUInteger n = row->kids.count; if (!n) return;
    CGFloat avail = MAX(0, inner - row->gap * (n - 1)), fixed = 0, weights = 0, shrinkable = 0;
    for (NSUInteger i = 0; i < n; i++) {
        CGXVItem *k = row->kids[i];
        BOOL flexible = (k->flex > 0 || k->kind == CGXVSpace) && k->fixedW < 0 && k->pctW < 0;
        if (flexible) { out[i] = -1; weights += k->flex > 0 ? k->flex : 1; continue; }
        out[i] = k->pctW >= 0 ? floor(avail * k->pctW) : CGXVWidthIn(k, avail, NO);
        fixed += out[i];
        if (k->fixedW < 0 && k->pctW < 0 && (k->kind == CGXVText || k->kind == CGXVStack || k->kind == CGXVRow || k->kind == CGXVCheck)) shrinkable += out[i];
    }
    if (fixed > avail && shrinkable > 0) {
        CGFloat over = fixed - avail, room = 0;
        #define CGXVShrinks(k) (out[i] >= 0 && (k)->fixedW < 0 && (k)->pctW < 0 && ((k)->kind == CGXVText || (k)->kind == CGXVStack || (k)->kind == CGXVRow || (k)->kind == CGXVCheck))
        for (NSUInteger i = 0; i < n; i++) { CGXVItem *k = row->kids[i]; if (CGXVShrinks(k)) room += MAX(0, out[i] - MAX(24, CGXVMinContent(k))); }
        for (NSUInteger i = 0; i < n; i++) {
            CGXVItem *k = row->kids[i]; if (!CGXVShrinks(k)) continue;
            CGFloat floorW = MIN(out[i], MAX(24, CGXVMinContent(k))), r = MAX(0, out[i] - floorW);
            // Down to the longest word first; past that only when the words alone do not fit.
            if (room >= over) out[i] = floor(out[i] - over * r / room);
            else out[i] = MAX(24, floor(floorW - (over - room) * floorW / MAX(1, shrinkable - room)));
        }
        #undef CGXVShrinks
        fixed = 0; for (NSUInteger i = 0; i < n; i++) if (out[i] >= 0) fixed += out[i];
    }
    CGFloat left = MAX(0, avail - fixed);
    for (NSUInteger i = 0; i < n; i++) if (out[i] < 0) { CGXVItem *k = row->kids[i]; out[i] = weights > 0 ? floor(left * (k->flex > 0 ? k->flex : 1) / weights) : 0; }
}

static CGFloat CGXVNaturalMeasure(CGXVItem *it, CGFloat max);
static CGFloat CGXVNatural(CGXVItem *it, CGFloat max) {
    if (max <= 0) return 0;
    if (it->fixedW >= 0) return MIN(it->fixedW, max);
    if (it->natMax == max) return it->nat;
    CGFloat w = CGXVNaturalMeasure(it, max);
    it->natMax = max; it->nat = w;
    return w;
}
static CGFloat CGXVNaturalMeasure(CGXVItem *it, CGFloat max) {
    CGFloat padH = it->pad.left + it->pad.right, w = 0;
    switch (it->kind) {
        case CGXVText: return MIN(max, CGXVTextWidthOf(it));
        case CGXVIcon: return MIN(max, it->iconSize);
        case CGXVSpace: return 0;
        case CGXVLeaf:
            if ([it->view isKindOfClass:[CGXSVGView class]]) return MIN(max, [(CGXSVGView *)it->view preferredWidthForWidth:max]);
            return max;
        case CGXVPress: return CGXVTrue(it->props[@"block"]) ? max : MIN(max, CGXVTextWidthOf(it) + 34 + ([(UIButton *)it->view imageForState:UIControlStateNormal] ? 22 : 0));
        case CGXVStack:
            for (CGXVItem *k in it->kids) w = MAX(w, k->pctW >= 0 ? 0 : CGXVNatural(k, max - padH));
            return MIN(max, w + padH);
        case CGXVRow:
            for (CGXVItem *k in it->kids) w += CGXVNatural(k, max - padH);
            if (it->kids.count) w += it->gap * (it->kids.count - 1);
            return MIN(max, w + padH);
        default: return max;
    }
}

// Forgets the measured heights of an item and everything inside it (a child changed size).
static void CGXVForgetHeights(CGXVItem *it) {
    it->hW[0] = it->hW[1] = -1;
    for (CGXVItem *k in it->kids) CGXVForgetHeights(k);
}
static CGFloat CGXVHeightMeasure(CGXVItem *it, CGFloat w);
static CGFloat CGXVHeight(CGXVItem *it, CGFloat w) {
    if (it->fixedH >= 0) return it->fixedH;
    if (it->hW[0] == w) return it->hH[0];
    if (it->hW[1] == w) return it->hH[1];
    CGFloat h = CGXVHeightMeasure(it, w);
    NSUInteger i = it->hNext; it->hNext = 1 - i;
    it->hW[i] = w; it->hH[i] = h;
    return h;
}
static CGFloat CGXVHeightMeasure(CGXVItem *it, CGFloat w) {
    CGFloat inner = MAX(0, w - it->pad.left - it->pad.right), h = 0;
    switch (it->kind) {
        case CGXVText: h = CGXVTextHeight(it->text, inner); break;
        case CGXVRule: return 9;
        case CGXVSpace: return 8;
        case CGXVIcon: return it->iconSize;
        case CGXVLeaf: return ceil([it->view respondsToSelector:@selector(heightForWidth:)] ? [(id)it->view heightForWidth:w] : [it->view sizeThatFits:CGSizeMake(w, 10000)].height);
        case CGXVCheck: return MAX(28, CGXVTextHeight(it->text, w - 34) + 4);
        case CGXVPress: return CGXVTrue(it->props[@"block"]) ? 44 : 30;
        case CGXVStack: {
            NSUInteger n = 0;
            for (CGXVItem *k in it->kids) { if (k->pctH >= 0 && it->fixedH < 0) continue; h += CGXVHeight(k, CGXVWidthIn(k, inner, CGXVStretches(it))); n++; }
            if (n > 1) h += it->gap * (n - 1);
            break;
        }
        case CGXVRow: {
            NSUInteger n = it->kids.count; CGFloat *ws = malloc(sizeof(CGFloat) * MAX(n, 1));
            if (CGXVRowWraps(it, inner)) {
                NSUInteger *starts = malloc(sizeof(NSUInteger) * (n + 1)), lines = CGXVRowLines(it, inner, ws, starts);
                for (NSUInteger l = 0; l < lines; l++) { CGFloat lh = 0; for (NSUInteger i = starts[l]; i < starts[l + 1]; i++) lh = MAX(lh, CGXVHeight(it->kids[i], ws[i])); h += lh + (l ? it->gap : 0); }
                free(starts); free(ws); break;
            }
            CGXVRowWidths(it, inner, ws);
            for (NSUInteger i = 0; i < n; i++) { CGXVItem *k = it->kids[i]; if (k->pctH < 0) h = MAX(h, CGXVHeight(k, ws[i])); }
            free(ws); break;
        }
        case CGXVCarousel: { CGFloat cw = CGXVCarouselItemWidth(it, inner); for (CGXVItem *k in it->kids) h = MAX(h, CGXVHeight(k, cw)); h += CGXVCarouselDots(it) ? 14 : 0; break; }
        case CGXVGrid: {
            NSUInteger cols = MAX((NSUInteger)1, it->columns), n = it->kids.count;
            CGFloat cw = floor((inner - it->gap * (cols - 1)) / cols);
            for (NSUInteger r = 0; r * cols < n; r++) {
                CGFloat rh = 0; for (NSUInteger c = 0; c < cols && r * cols + c < n; c++) rh = MAX(rh, CGXVHeight(it->kids[r * cols + c], cw));
                h += rh + (r ? it->gap : 0);
            }
            break;
        }
    }
    h += it->pad.top + it->pad.bottom;
    if (it->iconSize > 0 && it->kind == CGXVStack && !it->kids.count) h = MAX(h, it->iconSize); // box with size
    return ceil(h);
}

static void CGXVPlace(CGXVItem *it, CGRect frame);

static void CGXVLayoutInside(CGXVItem *it, CGFloat w, CGFloat h) {
    CGFloat inner = MAX(0, w - it->pad.left - it->pad.right), innerH = MAX(0, h - it->pad.top - it->pad.bottom);
    if (it->bar) it->bar.frame = CGRectMake(0, 0, 3, h);
    switch (it->kind) {
        case CGXVText: break; // the label is the item's own view: its parent placed it
        case CGXVStack: {
            CGFloat y = it->pad.top;
            for (CGXVItem *k in it->kids) {
                CGFloat cw = CGXVWidthIn(k, inner, CGXVStretches(it));
                CGFloat ch = k->pctH >= 0 ? floor((it->fixedH >= 0 ? innerH : CGXVHeight(k, cw)) * (it->fixedH >= 0 ? k->pctH : 1)) : CGXVHeight(k, cw);
                CGFloat x = it->pad.left;
                if ([it->align isEqual:@"center"]) x += floor((inner - cw) / 2); else if ([it->align isEqual:@"end"]) x += inner - cw;
                CGXVPlace(k, CGRectMake(x, y, cw, ch));
                y += ch + it->gap;
            }
            break;
        }
        case CGXVRow: {
            NSUInteger n = it->kids.count; if (!n) break;
            CGFloat *ws = malloc(sizeof(CGFloat) * n);
            if (CGXVRowWraps(it, inner)) { // line by line, each line placed as the row's justify says
                NSUInteger *starts = malloc(sizeof(NSUInteger) * (n + 1)), lines = CGXVRowLines(it, inner, ws, starts); CGFloat y = it->pad.top;
                for (NSUInteger l = 0; l < lines; l++) {
                    CGFloat lh = 0, used = it->gap * (starts[l + 1] - starts[l] - 1);
                    for (NSUInteger i = starts[l]; i < starts[l + 1]; i++) { lh = MAX(lh, CGXVHeight(it->kids[i], ws[i])); used += ws[i]; }
                    CGFloat x = it->pad.left, extra = MAX(0, inner - used);
                    if ([it->justify isEqual:@"center"]) x += floor(extra / 2); else if ([it->justify isEqual:@"end"]) x += extra;
                    for (NSUInteger i = starts[l]; i < starts[l + 1]; i++) {
                        CGFloat ch = CGXVHeight(it->kids[i], ws[i]), cy = y;
                        if ([it->align isEqual:@"center"]) cy += floor((lh - ch) / 2); else if ([it->align isEqual:@"end"] || [it->align isEqual:@"bottom"]) cy += lh - ch;
                        CGXVPlace(it->kids[i], CGRectMake(floor(x), cy, ws[i], ch)); x += ws[i] + it->gap;
                    }
                    y += lh + it->gap;
                }
                free(starts); free(ws); break;
            }
            CGXVRowWidths(it, inner, ws);
            CGFloat used = 0; for (NSUInteger i = 0; i < n; i++) used += ws[i];
            used += it->gap * (n - 1);
            CGFloat extra = MAX(0, inner - used), x = it->pad.left, between = it->gap;
            NSString *j = it->justify;
            if ([j isEqual:@"center"]) x += floor(extra / 2); else if ([j isEqual:@"end"]) x += extra;
            else if (([j isEqual:@"between"] || [j isEqual:@"space-between"]) && n > 1) between += extra / (n - 1);
            else if (([j isEqual:@"around"] || [j isEqual:@"space-around"] || [j isEqual:@"evenly"])) { between += extra / n; x += extra / n / 2; }
            for (NSUInteger i = 0; i < n; i++) {
                CGXVItem *k = it->kids[i];
                BOOL fill = k->pctH >= 0 || [it->align isEqual:@"stretch"];
                CGFloat ch = fill ? floor(innerH * (k->pctH >= 0 ? k->pctH : 1)) : MIN(innerH, CGXVHeight(k, ws[i]));
                CGFloat y = it->pad.top;
                if ([it->align isEqual:@"center"]) y += floor((innerH - ch) / 2); else if ([it->align isEqual:@"end"] || [it->align isEqual:@"bottom"]) y += innerH - ch;
                CGXVPlace(k, CGRectMake(floor(x), y, ws[i], ch));
                x += ws[i] + between;
            }
            free(ws); break;
        }
        case CGXVGrid: {
            NSUInteger cols = MAX((NSUInteger)1, it->columns), n = it->kids.count;
            CGFloat cw = floor((inner - it->gap * (cols - 1)) / cols), y = it->pad.top;
            for (NSUInteger r = 0; r * cols < n; r++) {
                CGFloat rh = 0; for (NSUInteger c = 0; c < cols && r * cols + c < n; c++) rh = MAX(rh, CGXVHeight(it->kids[r * cols + c], cw));
                for (NSUInteger c = 0; c < cols && r * cols + c < n; c++) CGXVPlace(it->kids[r * cols + c], CGRectMake(it->pad.left + c * (cw + it->gap), y, cw, rh));
                y += rh + it->gap;
            }
            break;
        }
        case CGXVCarousel: {
            // Cards side by side in a horizontal scroll view; the next one peeks in from the edge.
            UIScrollView *sv = (UIScrollView *)it->view; CGFloat cw = CGXVCarouselItemWidth(it, inner), ch = 0, x = it->pad.left;
            for (CGXVItem *k in it->kids) ch = MAX(ch, CGXVHeight(k, cw));
            for (CGXVItem *k in it->kids) { CGXVPlace(k, CGRectMake(x, it->pad.top, cw, ch)); x += cw + it->gap; }
            sv.contentSize = CGSizeMake(MAX(w, x - it->gap + it->pad.right), h);
            UIPageControl *dots = (UIPageControl *)[sv viewWithTag:CGXVCarouselDotsTag];
            if (dots) { dots.numberOfPages = (NSInteger)it->kids.count; dots.frame = CGRectMake(sv.contentOffset.x, it->pad.top + ch, w, 14); }
            break;
        }
        case CGXVCheck: {
            UIView *v = it->view; NSArray *sv = v.subviews;
            if (sv.count >= 2) { [sv[0] setFrame:CGRectMake(0, floor((MIN(h, 28) - 24) / 2) + 2, 24, 24)]; [sv[1] setFrame:CGRectMake(34, 2, w - 34, h - 4)]; }
            break;
        }
        default: break;
    }
}

// Does anything under `it` (frames relative to the box at `origin`) reach outside the box's
// rounded rect of radius r? Plain containers (clear, unbordered, unclipped boxes) are looked
// through to their children; anything else counts by its frame.
static BOOL CGXVRectInRounded(CGRect f, CGFloat w, CGFloat h, CGFloat r) {
    if (f.origin.x < 0 || f.origin.y < 0 || CGRectGetMaxX(f) > w || CGRectGetMaxY(f) > h) return NO;
    CGFloat xs[2] = {f.origin.x, CGRectGetMaxX(f)}, ys[2] = {f.origin.y, CGRectGetMaxY(f)};
    for (int a = 0; a < 2; a++) for (int b = 0; b < 2; b++) {
        CGFloat cx = a ? w - r : r, cy = b ? h - r : r; // the corner arc's centre
        CGFloat dx = a ? xs[1] - cx : cx - xs[0], dy = b ? ys[1] - cy : cy - ys[0];
        if (dx > 0 && dy > 0 && dx * dx + dy * dy > r * r + .01f) return NO;
    }
    return YES;
}
static BOOL CGXVPlainContainer(CGXVItem *it) {
    if (!(it->kind == CGXVStack || it->kind == CGXVRow || it->kind == CGXVGrid) || ![it->view isKindOfClass:[CGXVBoxView class]]) return NO;
    UIView *v = it->view;
    if (v.clipsToBounds || v.layer.borderWidth > 0) return NO;
    UIColor *bg = v.backgroundColor;
    return !bg || CGColorGetAlpha(bg.CGColor) == 0;
}
static BOOL CGXVChildrenInRounded(CGXVItem *it, CGPoint origin, CGFloat w, CGFloat h, CGFloat r) {
    if (it->bar && !it->bar.hidden && !CGXVRectInRounded(CGRectOffset(it->bar.frame, origin.x, origin.y), w, h, r)) return NO;
    for (CGXVItem *k in it->kids) {
        UIView *v = k->view;
        if (!v || v.hidden || v.bounds.size.width <= 0 || v.bounds.size.height <= 0) continue;
        CGRect f = CGRectOffset(v.frame, origin.x, origin.y);
        if (CGXVPlainContainer(k)) { if (!CGXVChildrenInRounded(k, f.origin, w, h, r)) return NO; }
        else if (!CGXVRectInRounded(f, w, h, r)) return NO;
    }
    return YES;
}

static void CGXVPlace(CGXVItem *it, CGRect frame) {
    UIView *v = it->view;
    if (!CGRectEqualToRect(v.frame, frame)) { v.frame = frame; [v setNeedsLayout]; }
    CGXVLayoutInside(it, frame.size.width, frame.size.height);
    if ([v isKindOfClass:[CGXVBoxView class]]) {
        // Rounded corners with masksToBounds render the box offscreen on every scroll frame.
        // The rounded background and border need no clipping; clip only when a child really
        // reaches into a corner (or past the edge), as "clip" asks.
        CGXVBoxView *box = (CGXVBoxView *)v;
        CGFloat r = box->radiusToken ? CGXVRadius(box->radiusToken, frame.size.width, frame.size.height) : 0;
        CALayer *layer = box.layer;
        if (layer.cornerRadius != r) layer.cornerRadius = r;
        BOOL clip = box->wantsClip && (r <= 0 || !CGXVChildrenInRounded(it, CGPointZero, frame.size.width, frame.size.height, r));
        if (box.clipsToBounds != clip) box.clipsToBounds = clip;
    }
}

#pragma mark - Pictures

static CGXVisualImageLoader CGXVLoader;

// An https URL as the official renderer accepts an asset URL: no spaces, control
// characters, backslash or credentials, a host name (not a numeric address). The
// original string is what the allow-list holds and what is loaded.
static NSString *CGXVAssetURL(id v) {
    NSString *s = CGXVStr(v);
    if (s.length < 9 || s.length > 8192 || [[s substringToIndex:8] caseInsensitiveCompare:@"https://"] != NSOrderedSame) return nil;
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c <= 0x20 || c == 0x7f || c == '\\') return nil; }
    NSString *rest = [s substringFromIndex:8];
    NSRange end = [rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
    NSString *authority = end.location == NSNotFound ? rest : [rest substringToIndex:end.location];
    if (!authority.length || [authority rangeOfString:@"@"].location != NSNotFound) return nil;
    NSArray *hp = [authority componentsSeparatedByString:@":"];
    if (hp.count > 2) return nil;
    if (hp.count == 2) { NSString *port = hp[1]; NSInteger n = [port integerValue]; if (!port.length || [port rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound || n < 1 || n > 65535) return nil; }
    NSString *host = hp[0];
    if (!host.length || host.length > 253) return nil;
    if ([host rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-"] invertedSet]].location != NSNotFound) return nil;
    static NSRegularExpression *numeric;
    if (!numeric) numeric = [[NSRegularExpression alloc] initWithPattern:@"^(?:0x[0-9a-f]+|\\d+)(?:\\.(?:0x[0-9a-f]+|\\d+))*$" options:NSRegularExpressionCaseInsensitive error:NULL];
    if ([numeric numberOfMatchesInString:host options:0 range:NSMakeRange(0, host.length)]) return nil; // 10.0.0.1, 0x7f.1
    for (NSString *label in [host componentsSeparatedByString:@"."]) if (!label.length || label.length > 63 || [label hasPrefix:@"-"] || [label hasSuffix:@"-"]) return nil;
    return s;
}
static void CGXVAddAsset(NSMutableSet *set, id v) { NSString *u = CGXVAssetURL(v); if (u) [set addObject:u]; }
// A search-image record: {content_url, thumbnail_url, url, title, …}.
static void CGXVAddRecord(NSMutableSet *set, id record) { NSDictionary *d = CGXVDict(record); CGXVAddAsset(set, d[@"content_url"]); CGXVAddAsset(set, d[@"thumbnail_url"]); }
static void CGXVAddRecords(NSMutableSet *set, id records) { for (id r in CGXVArray(records)) CGXVAddRecord(set, r); }
static void CGXVAddFields(NSMutableSet *set, id items, NSString *field) { for (id i in CGXVArray(items)) CGXVAddRecord(set, CGXVDict(i)[field]); }
static void CGXVAddTiles(NSMutableSet *set, id items) {
    for (id i in CGXVArray(items)) { NSDictionary *d = CGXVDict(i); CGXVAddRecord(set, d); CGXVAddAsset(set, d[@"image_url"]); }
}
// The component name a componentResults key names: '["AsyncImage",{…}]'.
static NSString *CGXVKeyName(NSString *key) {
    if (![key hasPrefix:@"[\""]) return nil;
    NSRange q = [key rangeOfString:@"\"" options:0 range:NSMakeRange(2, key.length - 2)];
    return q.location == NSNotFound ? nil : [key substringWithRange:NSMakeRange(2, q.location - 2)];
}

// The asset URLs an answer may load, built as the official DILTrustedNetworkPolicy
// builds them from appData.opGenui: nothing without componentResults; the URLs
// modelDataBindingSafeUrls lists for a binding that exists; and, for every resolved
// result, its safe_urls and the picture fields of its component's state.
static NSSet *CGXVTrustedAssets(NSDictionary *genui) {
    NSMutableSet *set = [NSMutableSet set];
    NSDictionary *results = CGXVDict(genui[@"componentResults"]);
    if (!results) return set;
    NSDictionary *bindings = CGXVDict(genui[@"modelDataBindings"]), *safe = CGXVDict(genui[@"modelDataBindingSafeUrls"]);
    for (id key in safe) if (bindings[key]) for (id u in CGXVArray(safe[key])) CGXVAddAsset(set, u);
    for (id key in results) {
        NSDictionary *entry = CGXVDict(results[key]), *state = CGXVDict(entry[@"state"]);
        NSString *name = CGXVStr(entry[@"componentName"]) ?: CGXVKeyName(CGXVStr(key));
        if (!name || !state || ![entry[@"status"] isEqual:@"resolved"]) continue;
        for (id u in CGXVArray(entry[@"safe_urls"])) CGXVAddAsset(set, u);
        if ([name isEqual:@"AsyncImage"] || [name isEqual:@"AsyncImageGroup"]) CGXVAddRecords(set, state[@"images"]);
        else if ([name isEqual:@"Image"] || [name isEqual:@"EntityCard"]) CGXVAddRecord(set, state[@"image"]);
        else if ([name isEqual:@"MedicalJournalFigure"]) { CGXVAddAsset(set, state[@"image_url"]); CGXVAddAsset(set, state[@"thumbnail_url"]); }
        else if ([name isEqual:@"EntityThumbnailList"] || [name isEqual:@"EntityExplorer"]) CGXVAddFields(set, state[@"entities"], @"image");
        else if ([name isEqual:@"MovieShowtimesSidebarWidget"]) CGXVAddRecords(set, CGXVDict(state[@"poster"])[@"images"]);
        else if ([name isEqual:@"EntityOverviewWidget"] || [name isEqual:@"LocalBusinessWidget"]) CGXVAddRecords(set, state[@"images"]);
        else if ([name isEqual:@"EntityOverviewCarouselWidget"]) { for (id i in CGXVArray(state[@"items"])) CGXVAddRecords(set, CGXVDict(i)[@"images"]); }
        else if ([name isEqual:@"VisualCardCarouselWidget"]) CGXVAddFields(set, state[@"items"], @"image");
        else if ([name isEqual:@"PersonWidget"] || [name isEqual:@"PersonWidgetAlwaysTrigger"]) CGXVAddRecords(set, CGXVDict(state[@"image_card"])[@"images"]);
        else if ([name isEqual:@"ImageGrid"]) {
            CGXVAddRecords(set, state[@"images"]);
            for (id row in CGXVArray(state[@"rows"])) { CGXVAddRecords(set, CGXVDict(row)[@"images"]); CGXVAddTiles(set, CGXVDict(row)[@"tiles"]); CGXVAddFields(set, CGXVDict(row)[@"tiles"], @"image"); }
            CGXVAddFields(set, state[@"tiles"], @"image"); CGXVAddFields(set, state[@"recommendations"], @"thumbnail_image");
        }
        else if ([name isEqual:@"Citation"] || [name isEqual:@"Cite"]) { for (id i in CGXVArray(state[@"items"])) CGXVAddAsset(set, CGXVDict(i)[@"thumbnail_url"]); }
        else if ([name isEqual:@"Link"] || [name isEqual:@"LinkCard"]) { CGXVAddAsset(set, state[@"thumbnail_url"]); CGXVAddAsset(set, state[@"image_url"]); }
        else if ([name isEqual:@"NewsCarousel"]) CGXVAddTiles(set, state[@"items"]);
        else if ([name isEqual:@"ProductCard"]) CGXVAddAsset(set, state[@"image_url"]);
    }
    return set;
}
// How picture frames were resolved, by outcome (dev receipt): a URL, a record whose
// URLs the answer's data does not approve, still loading, a search the service
// reports failed (or no result for it), or no record at all.
static NSMutableDictionary *CGXVImageOutcomes;
static void CGXVNoteImage(NSString *outcome) { if (!CGXVImageOutcomes) CGXVImageOutcomes = [NSMutableDictionary new]; CGXVImageOutcomes[outcome] = @([CGXVImageOutcomes[outcome] unsignedIntegerValue] + 1); }
// "16/9", "16:9", "1.5", 1.5 → width / height.
static CGFloat CGXVAspect(id v) {
    double a = 0;
    if ([v isKindOfClass:[NSNumber class]]) a = [v doubleValue];
    else if (CGXVStr(v).length) {
        NSArray *parts = [v componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:"]];
        double w = [parts[0] doubleValue], h = parts.count > 1 ? [parts[1] doubleValue] : 1;
        a = h > 0 ? w / h : 0;
    }
    return isnan(a) || a < .1 || a > 10 ? 0 : (CGFloat)a;
}
static CGFloat CGXVPixels(id v) { CGFloat pts = -1, pct = -1; return v && CGXVLength(v, &pts, &pct) && pts > 0 ? pts : 0; }

// A picture in its frame: the rounded surface-tertiary box AsyncImage draws, the
// picture fitted (cover or contain) and clipped to it, or the "image unavailable"
// mark. Drawn into the view's own layer, so a rounded picture costs no offscreen
// pass while scrolling. Loads its URL once it is on screen with a size.
@interface CGXVImageFrame : UIControl {
@public
    NSURL *url, *fullURL;
    NSString *title, *radiusToken;
    UIImage *image;
    CGFloat aspect, maxHeight, minHeight;
    BOOL contain, loading, failed, requested, interactive, settled, print;
}
@end
@implementation CGXVImageFrame
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw;
        self.isAccessibilityElement = YES;
    }
    return self;
}
- (void)dealloc { [url release]; [fullURL release]; [title release]; [radiusToken release]; [image release]; [super dealloc]; }
- (CGFloat)heightForWidth:(CGFloat)w {
    CGFloat h = aspect > 0 ? w / aspect : w * .75f;
    if (maxHeight > 0) h = MIN(h, maxHeight);
    if (minHeight > 0) h = MAX(h, minHeight);
    return ceil(h);
}
- (NSString *)accessibilityLabel {
    if (loading || (url && !image && !failed)) return CGXKitL(@"Loading image");
    if (!image) return CGXKitL(@"Image unavailable");
    if (!interactive) return title.length ? title : CGXKitL(@"Image");
    return title.length ? [NSString stringWithFormat:CGXKitL(@"Open %@"), title] : CGXKitL(@"Open image");
}
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitImage | ((image && interactive) || [self canRetry] ? UIAccessibilityTraitButton : 0); }
- (BOOL)canRetry { return failed && url && !image && CGXVLoader; }
- (NSString *)accessibilityHint { return [self canRetry] ? CGXKitL(@"Double-tap to try loading it again") : nil; }
- (void)retryLoading { failed = NO; requested = NO; settled = NO; [self setNeedsDisplay]; [self startLoading]; }
- (void)setHighlighted:(BOOL)h { BOOL was = self.highlighted; [super setHighlighted:h]; if (was != h && image && interactive) [self setNeedsDisplay]; }
- (void)didMoveToWindow { [super didMoveToWindow]; [self startLoading]; }
- (void)layoutSubviews { [super layoutSubviews]; [self startLoading]; }
- (void)startLoading {
    CGSize size = self.bounds.size;
    if (requested || !url || !self.window || size.width < 1 || size.height < 1) return;
    requested = YES;
    CGXVisualImageLoader loader = CGXVLoader;
    if (!loader) { failed = YES; settled = YES; [self setNeedsDisplay]; return; }
    // Cover crops: the picture's longer side may need to exceed the frame's.
    CGFloat scale = [UIScreen mainScreen].scale, px = MIN(2048, ceil(MAX(size.width, size.height) * scale * (contain ? 1 : 1.6f)));
    NSURL *asked = [[url retain] autorelease];
    [self retain];
    loader(asked, px, ^(UIImage *img) {
        if (asked == url && !image && !failed) {
            if (img) image = [img retain]; else failed = YES;
            if (!settled || !self.window) [self setNeedsDisplay]; // from the cache, within the loader call: no fade
            else [UIView transitionWithView:self duration:.2 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent animations:^{ [self setNeedsDisplay]; [self.layer displayIfNeeded]; } completion:nil];
            if (img) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
        }
        [self release];
    });
    settled = YES;
}
- (void)drawRect:(CGRect)rect {
    CGRect b = self.bounds;
    CGFloat r = radiusToken ? CGXVRadius(radiusToken, b.size.width, b.size.height) : 0;
    UIBezierPath *path;
    if (print && MIN(b.size.width, b.size.height) >= 32) {
        CGRect paper = b;
        if (contain && image && image.size.width > 0 && image.size.height > 0) { // a fitted picture: the print hugs it, no bars
            CGFloat border = MIN(b.size.width, b.size.height) >= 60 ? 3 : 2;
            CGRect room = CGRectMake(b.origin.x + border + 1, b.origin.y + border, b.size.width - 2 * border - 2, b.size.height - 2 * border - 2);
            CGFloat k = MIN(room.size.width / image.size.width, room.size.height / image.size.height);
            CGSize d = CGSizeMake(ceil(image.size.width * k), ceil(image.size.height * k));
            paper = CGRectMake(floor(CGRectGetMidX(room) - d.width / 2) - border - 1, floor(CGRectGetMidY(room) - d.height / 2) - border, d.width + 2 * border + 2, d.height + 2 * border + 2);
        }
        b = CGXDrawPhotoPrint(paper); path = [UIBezierPath bezierPathWithRect:b];
    }
    else { path = r > 0 ? [UIBezierPath bezierPathWithRoundedRect:b cornerRadius:r] : [UIBezierPath bezierPathWithRect:b]; [CGXVSurface(@"surface-tertiary") setFill]; [path fill]; }
    if (image) {
        CGSize s = image.size; if (s.width <= 0 || s.height <= 0) return;
        CGFloat k = contain ? MIN(b.size.width / s.width, b.size.height / s.height) : MAX(b.size.width / s.width, b.size.height / s.height);
        CGSize d = CGSizeMake(s.width * k, s.height * k);
        CGContextRef c = UIGraphicsGetCurrentContext();
        CGContextSaveGState(c); [path addClip];
        CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
        [image drawInRect:CGRectMake(floor(CGRectGetMidX(b) - d.width / 2), floor(CGRectGetMidY(b) - d.height / 2), ceil(d.width), ceil(d.height))];
        if (self.highlighted && interactive) { [[UIColor colorWithWhite:0 alpha:.2f] setFill]; [path fill]; }
        CGContextRestoreGState(c);
    } else if (failed || (!url && !loading)) {
        UIImage *mark = [self canRetry] ? [CGXGlyph imageNamed:@"regen" size:22 color:[CGXTheme answerSecondaryColor]] : CGXVIconImage(@"image", 24, [CGXTheme answerSecondaryColor]);
        CGSize m = mark.size;
        // The picture's description under the mark, when the frame has room for it.
        UIFont *f = [UIFont systemFontOfSize:13]; CGRect box = CGRectInset(b, 10, 8);
        CGSize ts = title.length && box.size.height >= m.height + 6 + f.lineHeight ? [title sizeWithFont:f constrainedToSize:CGSizeMake(box.size.width, MIN(f.lineHeight * 2 + 1, box.size.height - m.height - 6)) lineBreakMode:NSLineBreakByTruncatingTail] : CGSizeZero;
        CGFloat top = floor(CGRectGetMidY(b) - (m.height + (ts.height ? 6 + ts.height : 0)) / 2);
        [mark drawAtPoint:CGPointMake(floor(CGRectGetMidX(b) - m.width / 2), top)];
        if (ts.height) { [[CGXTheme answerSecondaryColor] set]; [title drawInRect:CGRectMake(box.origin.x, top + m.height + 6, box.size.width, ts.height) withFont:f lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentCenter]; }
    }
}
@end

// A widget this view cannot draw, as readable Markdown: its title, its summary, and for
// rows of data (a chart of another kind, a table widget) a table of the x key and each
// series, or of the first rows' fields. At most 40 rows and 8 columns; nil when there is
// nothing readable.
static NSString *CGXVCell(id v) {
    NSString *t = [v isKindOfClass:[NSString class]] ? v : [v isKindOfClass:[NSNumber class]] && CFGetTypeID((CFTypeRef)v) != CFBooleanGetTypeID() ? [v stringValue] : nil;
    if (!t) return @"";
    t = [[t componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] componentsJoinedByString:@" "];
    t = [t stringByReplacingOccurrencesOfString:@"|" withString:@"\\|"];
    return t.length > 80 ? [[t substringToIndex:79] stringByAppendingString:@"\u2026"] : t;
}
static NSString *CGXVWidgetMarkdown(NSDictionary *c) {
    if (![c isKindOfClass:[NSDictionary class]]) return nil;
    NSMutableString *out = [NSMutableString string];
    NSString *title = CGXVStr(c[@"title"]) ?: CGXVStr(c[@"name"]);
    if (title.length) [out appendFormat:@"**%@**\n\n", CGXVCell(title)];
    NSString *summary = CGXVStr(c[@"summary"]) ?: CGXVStr(c[@"description"]) ?: CGXVStr(c[@"caption"]);
    if (summary.length) [out appendFormat:@"%@\n\n", [summary length] > 600 ? [[summary substringToIndex:599] stringByAppendingString:@"\u2026"] : summary];
    NSArray *data = [c[@"data"] isKindOfClass:[NSArray class]] ? c[@"data"] : [c[@"rows"] isKindOfClass:[NSArray class]] ? c[@"rows"] : nil;
    NSMutableArray *cols = [NSMutableArray array], *heads = [NSMutableArray array];
    NSString *x = CGXVStr(c[@"xKey"]) ?: CGXVStr(c[@"nameKey"]) ?: CGXVStr(c[@"labelKey"]);
    if (x) { [cols addObject:x]; [heads addObject:CGXVStr(c[@"xLabel"]) ?: x]; }
    for (NSDictionary *sr in ([c[@"series"] isKindOfClass:[NSArray class]] ? c[@"series"] : nil)) {
        if (![sr isKindOfClass:[NSDictionary class]] || !CGXVStr(sr[@"dataKey"]) || cols.count >= 8) continue;
        [cols addObject:sr[@"dataKey"]]; [heads addObject:CGXVStr(sr[@"label"]) ?: sr[@"dataKey"]];
    }
    NSString *v = CGXVStr(c[@"dataKey"]) ?: CGXVStr(c[@"valueKey"]);
    if (v && ![cols containsObject:v] && cols.count < 8) { [cols addObject:v]; [heads addObject:v]; }
    if (cols.count < 2 && (data.count && [data[0] isKindOfClass:[NSDictionary class]])) { // no declared keys: the first row's fields
        [cols removeAllObjects]; [heads removeAllObjects];
        for (NSString *k in [[data[0] allKeys] sortedArrayUsingSelector:@selector(compare:)]) if ([k isKindOfClass:[NSString class]] && cols.count < 8) { [cols addObject:k]; [heads addObject:k]; }
    }
    if (data.count && cols.count) {
        NSMutableArray *hc = [NSMutableArray array]; for (NSString *h in heads) [hc addObject:CGXVCell(h)];
        [out appendFormat:@"| %@ |\n|", [hc componentsJoinedByString:@" | "]];
        for (NSUInteger i = 0; i < cols.count; i++) [out appendString:@" --- |"];
        [out appendString:@"\n"];
        NSUInteger n = 0;
        for (NSDictionary *r in data) {
            if (![r isKindOfClass:[NSDictionary class]]) continue;
            if (++n > 40) break;
            NSMutableArray *cells = [NSMutableArray array]; for (NSString *k in cols) [cells addObject:CGXVCell(r[k])];
            [out appendFormat:@"| %@ |\n", [cells componentsJoinedByString:@" | "]];
        }
        if (data.count > 40) [out appendFormat:@"\n%@\n", [NSString stringWithFormat:CGXKitL(@"%lu more rows not shown."), (unsigned long)(data.count - 40)]];
    }
    NSString *t = [out stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return t.length ? t : nil;
}

#pragma mark - View

@interface CGXVisualAnswerView () <CGXMarkdownViewDelegate, UIActionSheetDelegate, UIGestureRecognizerDelegate> {
    BOOL _provisional;
    UITapGestureRecognizer *_tap;
    CGXVItem *_root;
    NSArray *_rendered;
    NSUInteger _count;
    BOOL _inBareItem; // building the content of an item of a list without markers (a task list)
    CGFloat _measuredWidth, _measuredHeight;
    CGFloat _placedWidth; // width the items were last placed at; 0 after a rebuild
    NSMutableArray *_labels, *_markdowns, *_readable;
    NSArray *_choice;
    NSDictionary *_genui;
    NSSet *_trusted;                  // asset URLs the answer may load, nil until asked
    NSMutableDictionary *_parsedKeys; // componentResults / componentData key → [name, props]
    BOOL _failed, _dying;
    CGXVInputView *_picking; // the select whose choices are open
}
@end

static UIImage *(^CGXVSiteIcon)(NSURL *url);
static NSString *const CGXVPillIconAttribute = @"CGXVPillIcon";
static const CGFloat CGXVPillIconSide = 12, CGXVPillIconInset = 3;
// A text label that also draws each Cite pill's site icon over the room kept for it.
@interface CGXVTextLabel : UILabel
@end
@implementation CGXVTextLabel
- (void)drawTextInRect:(CGRect)rect {
    UIImage *(^provider)(NSURL *) = CGXVSiteIcon;
    UIImage *(^icon)(id) = provider ? ^UIImage *(id v) { return [v isKindOfClass:[NSURL class]] ? provider(v) : nil; } : nil;
    // Text with a source pill: one layout (Core Text) for its words, pill and icon, measured the
    // same way (CGXVTextHeight), so UIKit cannot wrap the words where the pill is not.
    if (CGXVHasTokens(self.attributedText)) { CGXDrawCoreText(self.attributedText, self.bounds, CGXVPillIconAttribute, CGXVPillIconSide, CGXVPillIconInset, icon); return; }
    [super drawTextInRect:rect];
}
@end

// Chart states the reader left on a chart's own page, by token, kept with the answer's script
// (which the cards showing that answer share).
static NSMutableDictionary *CGXVChartStates(id script, BOOL create) {
    static char key;
    if (!script) return nil;
    NSMutableDictionary *d = objc_getAssociatedObject(script, &key);
    if (!d && create) { d = [NSMutableDictionary dictionary]; objc_setAssociatedObject(script, &key, d, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return d;
}
@implementation CGXVisualAnswerView
@synthesize script = _script, nodes = _nodes, components = _components, widgets = _widgets, delegate = _delegate, provisional = _provisional;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _labels = [[NSMutableArray alloc] init]; _markdowns = [[NSMutableArray alloc] init]; _readable = [[NSMutableArray alloc] init];
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        _tap.delegate = self;
        [self addGestureRecognizer:_tap];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(chartPageClosed:) name:CGXChartViewStateDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    _dying = YES;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    for (CGXMarkdownView *m in _markdowns) m.linkDelegate = nil;
    _script.copyHandler = nil;
    _tap.delegate = nil; [_tap removeTarget:self action:NULL]; [self removeGestureRecognizer:_tap]; [_tap release];
    [_picking release];
    [_script release]; [_nodes release]; [_components release]; [_widgets release]; [_root release]; [_rendered release];
    [_labels release]; [_markdowns release]; [_readable release]; [_choice release];
    [_genui release]; [_trusted release]; [_parsedKeys release];
    [super dealloc];
}

- (BOOL)rendered { return !_failed && _rendered.count > 0 && _root != nil; }

- (void)setScript:(CGXDILScript *)script {
    if (script == _script) return;
    _script.copyHandler = nil;
    [_script release]; _script = [script retain];
    [self run]; // the copy handler is set only while this view runs a handler: a script may be shared
}
- (void)setNodes:(NSArray *)nodes {
    if (nodes == _nodes || [nodes isEqual:_nodes]) return;
    [_nodes release]; _nodes = [nodes copy];
    if (!_script) { [_rendered release]; _rendered = [_nodes copy]; _failed = !_rendered.count; [self rebuild]; }
}
- (void)setComponents:(NSDictionary *)c {
    if ([c isEqual:_components]) return;
    [_components release]; _components = [c copy];
    [_trusted release]; _trusted = nil; [_parsedKeys removeAllObjects];
    [self rebuild];
}
- (NSDictionary *)genui { return _genui; }
- (void)setGenui:(NSDictionary *)g {
    g = CGXVDict(g);
    if (g == _genui || [g isEqual:_genui]) return;
    [_genui release]; _genui = [g copy];
    [_trusted release]; _trusted = nil; [_parsedKeys removeAllObjects];
    NSDictionary *results = CGXVDict(_genui[@"componentResults"]);
    if (![results isEqual:_components]) { [_components release]; _components = [results copy]; }
    [self rebuild];
}
+ (void)setSiteIconProvider:(UIImage *(^)(NSURL *url))provider { if (provider == CGXVSiteIcon) return; Block_release(CGXVSiteIcon); CGXVSiteIcon = provider ? Block_copy(provider) : nil; }
- (void)redrawSiteIcons { for (UILabel *l in _labels) [l setNeedsDisplay]; }
+ (void)setImageLoader:(CGXVisualImageLoader)loader { if (loader == CGXVLoader) return; Block_release(CGXVLoader); CGXVLoader = loader ? Block_copy(loader) : nil; }
+ (CGXVisualImageLoader)imageLoader { return CGXVLoader; }
+ (NSDictionary *)imageDiagnostics { return [[CGXVImageOutcomes copy] autorelease] ?: @{}; }
- (void)setWidgets:(NSDictionary *)w { if ([w isEqual:_widgets]) return; [_widgets release]; _widgets = [w copy]; [self rebuild]; }

- (void)run {
    NSArray *tree = [_script render];
    [_rendered release]; _rendered = [tree copy];
    _failed = tree == nil;
    [self rebuild];
}
- (void)reload { if (!_dying) [self rebuild]; }

#pragma mark Build

- (CGXVStyle)bodyStyle {
    CGXVStyle s; memset(&s, 0, sizeof s);
    s.size = [CGXTheme bodyFont].pointSize; s.color = [CGXTheme answerTextColor]; s.align = NSTextAlignmentLeft;
    return s;
}
- (NSDictionary *)attributes:(CGXVStyle)st {
    UIFont *f = st.mono ? ([UIFont fontWithName:@"Menlo-Regular" size:st.size - 2] ?: [UIFont fontWithName:@"Courier" size:st.size - 1])
              : st.bold && st.italic ? ([UIFont fontWithName:@"Helvetica-BoldOblique" size:st.size] ?: [UIFont boldSystemFontOfSize:st.size])
              : st.bold ? [UIFont boldSystemFontOfSize:st.size] : st.italic ? [UIFont italicSystemFontOfSize:st.size] : [UIFont systemFontOfSize:st.size];
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    CGFloat body = [CGXTheme bodyFont].pointSize, lh = round([CGXTheme bodyLineHeight:YES] * st.size / body);
    ps.minimumLineHeight = lh; ps.maximumLineHeight = lh; ps.alignment = st.align; ps.lineBreakMode = NSLineBreakByWordWrapping;
    return @{NSFontAttributeName: f, NSForegroundColorAttributeName: st.color ?: [CGXTheme answerTextColor], NSParagraphStyleAttributeName: ps};
}
- (CGXVStyle)style:(CGXVStyle)st withTextProps:(NSDictionary *)p body:(CGFloat)body {
    if (CGXVStr(p[@"size"])) st.size = CGXVTextSize(p[@"size"], body);
    NSString *w = CGXVStr(p[@"weight"]);
    if ([w isEqual:@"medium"] || [w isEqual:@"semibold"] || [w isEqual:@"bold"] || [w isEqual:@"heavy"]) st.bold = YES; else if ([w isEqual:@"regular"] || [w isEqual:@"normal"]) st.bold = NO;
    if (CGXVTrue(p[@"italic"])) st.italic = YES;
    st.color = CGXVInk(p[@"color"], st.color);
    NSString *a = CGXVStr(p[@"textAlign"]) ?: CGXVStr(p[@"align"]);
    if ([a isEqual:@"center"]) st.align = NSTextAlignmentCenter; else if ([a isEqual:@"end"] || [a isEqual:@"right"]) st.align = NSTextAlignmentRight; else if ([a isEqual:@"start"] || [a isEqual:@"left"]) st.align = NSTextAlignmentLeft;
    return st;
}

// Struck text, under the names the answer scripts use for it.
static BOOL CGXVStrike(NSString *t) { return [t isEqual:@"del"] || [t isEqual:@"s"] || [t isEqual:@"strike"] || [t isEqual:@"strikethrough"] || [t isEqual:@"delete"]; }
// Inline math or struck text: a body paragraph with either is drawn by the Markdown view,
// which typesets formulas in the line (iosMath) and strikes text as in other answers.
static BOOL CGXVNeedsMarkdown(id node, NSUInteger depth) {
    if (depth > 40 || ![node isKindOfClass:[NSDictionary class]]) return NO;
    NSString *t = CGXVType(node);
    if ([t isEqual:@"math"] || CGXVStrike(t)) return YES;
    for (id k in CGXVKids(node)) if (CGXVNeedsMarkdown(k, depth + 1)) return YES;
    return NO;
}
static BOOL CGXVInline(id node) {
    if ([node isKindOfClass:[NSString class]]) return YES;
    NSString *t = CGXVType(node);
    if (!t) return NO;
    static NSSet *inl; if (!inl) inl = [[NSSet alloc] initWithObjects:@"bold", @"strong", @"b", @"italic", @"em", @"i", @"code", @"Link", @"Cite", @"Entity", @"span", @"br", @"a", nil];
    return [inl containsObject:t] || ([t isEqual:@"text"] && CGXVTrue(CGXVProps(node)[@"inline"]));
}

- (NSString *)citeLabel:(NSArray *)items {
    NSDictionary *first = CGXVDict((items.count ? items[0] : nil));
    NSString *name = CGXVStr(first[@"source_name"]);
    NSURL *u = [NSURL URLWithString:CGXVStr(first[@"url"]) ?: @""];
    NSString *host = [u.host hasPrefix:@"www."] ? [u.host substringFromIndex:4] : u.host;
    if (!name.length || name.length > 22) name = host.length ? host : (name.length ? [[name substringToIndex:MIN(name.length, (NSUInteger)20)] stringByAppendingString:@"…"] : CGXKitL(@"Source"));
    return items.count > 1 ? [NSString stringWithFormat:@"%@ +%lu", name, (unsigned long)(items.count - 1)] : name;
}
static NSURL *CGXVWebURL(NSString *s) {
    NSURL *u = s.length && s.length < 4096 ? [NSURL URLWithString:s] : nil;
    NSString *scheme = u.scheme.lowercaseString;
    return ([scheme isEqual:@"http"] || [scheme isEqual:@"https"]) && u.host.length ? u : nil;
}
- (NSString *)plainOf:(id)node {
    if ([node isKindOfClass:[NSString class]]) return node;
    NSMutableString *s = [NSMutableString string];
    for (id k in CGXVKids(node)) [s appendString:[self plainOf:k]];
    return s;
}

- (void)appendInline:(id)node to:(NSMutableAttributedString *)out style:(CGXVStyle)st depth:(NSUInteger)depth {
    if (depth > 40 || out.length > 200000) return;
    if ([node isKindOfClass:[NSString class]]) { [out appendAttributedString:[[[NSAttributedString alloc] initWithString:CGXDisplayText(node) attributes:[self attributes:st]] autorelease]]; return; }
    NSString *t = CGXVType(node); NSDictionary *p = CGXVProps(node);
    if (!t) return;
    CGFloat body = [CGXTheme bodyFont].pointSize;
    if ([t isEqual:@"bold"] || [t isEqual:@"strong"] || [t isEqual:@"b"]) st.bold = YES;
    else if ([t isEqual:@"italic"] || [t isEqual:@"em"] || [t isEqual:@"i"]) st.italic = YES;
    else if ([t isEqual:@"code"]) st.mono = YES;
    else if ([t isEqual:@"br"]) { [out appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\n" attributes:[self attributes:st]] autorelease]]; return; }
    else if ([t isEqual:@"text"] || [t isEqual:@"span"]) st = [self style:st withTextProps:p body:body];
    else if ([t isEqual:@"math"]) { st.italic = YES; [self appendInline:CGXMathReadableText(CGXVStr(p[@"value"]) ?: [self plainOf:node]) to:out style:st depth:depth + 1]; return; }
    else if ([t isEqual:@"Link"] || [t isEqual:@"a"]) {
        NSDictionary *state = CGXVDict(CGXVDict(_components[CGXVStr(p[@"__resolutionId"]) ?: @""])[@"state"]);
        NSURL *url = CGXVWebURL(CGXVStr(state[@"url"])) ?: CGXVWebURL(CGXVStr(p[@"url"]) ?: CGXVStr(p[@"href"]));
        NSString *title = [self plainOf:node];
        if (!title.length) title = CGXVStr(state[@"title"]) ?: url.host ?: @"";
        CGXVStyle ls = st; ls.bold = YES; ls.color = [CGXTheme linkColor];
        NSMutableDictionary *a = [[[self attributes:ls] mutableCopy] autorelease];
        if (url) { a[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle); a[CGXVLinkAttribute] = @[@{@"url": url, @"title": title}]; }
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:CGXDisplayText(title) attributes:a] autorelease]];
        return;
    }
    else if ([t isEqual:@"Cite"]) {
        NSDictionary *state = CGXVDict(CGXVDict(_components[CGXVStr(p[@"__resolutionId"]) ?: @""])[@"state"]);
        NSMutableArray *links = [NSMutableArray array], *items = [NSMutableArray array];
        for (NSDictionary *item in CGXVArray(state[@"items"])) {
            NSURL *u = CGXVWebURL(CGXVStr(CGXVDict(item)[@"url"])); if (!u || links.count >= 20) continue;
            [items addObject:item];
            NSMutableDictionary *link = [NSMutableDictionary dictionaryWithDictionary:@{@"url": u, @"title": CGXVStr(item[@"title"]) ?: CGXVStr(item[@"source_name"]) ?: u.host, @"cite": @YES}];
            NSString *site = CGXVStr(item[@"source_name"]) ?: CGXVStr(item[@"attribution"]); if (site.length) link[@"site"] = site;
            NSString *snippet = CGXVStr(item[@"snippet"]); if (snippet.length) link[@"snippet"] = snippet.length > 400 ? [snippet substringToIndex:400] : snippet;
            [links addObject:link];
        }
        if (!links.count) return; // unresolved: nothing to point at
        // The same source pill as in Markdown answers: the first site and "+N" in an address token.
        CGXVStyle cs = st; cs.bold = NO; cs.italic = NO;
        NSMutableDictionary *a = [[[self attributes:cs] mutableCopy] autorelease];
        [a addEntriesFromDictionary:CGXSourceTokenStyle(a[NSFontAttributeName], [UIFont systemFontOfSize:MAX(10, st.size - 4)])];
        [a removeObjectForKey:NSUnderlineStyleAttributeName]; [a removeObjectForKey:NSStrikethroughStyleAttributeName];
        a[CGXVLinkAttribute] = links;
        NSMutableDictionary *gapA = [[[self attributes:st] mutableCopy] autorelease];
        gapA[NSKernAttributeName] = @3; // the token keeps clear of the word before it
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:@" " attributes:gapA] autorelease]];
        if (CGXVSiteIcon) { // room for the first source's site icon, drawn by CGXVTextLabel
            NSMutableDictionary *ia = [[a mutableCopy] autorelease];
            CGFloat space = [@"\u00a0" sizeWithFont:a[NSFontAttributeName]].width;
            ia[NSKernAttributeName] = @(CGXVPillIconInset + CGXVPillIconSide - space); ia[CGXVPillIconAttribute] = links[0][@"url"];
            [out appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\u00a0" attributes:ia] autorelease]];
        }
        // Room inside the round ends. The room at the end is the last letter's kern, not a space:
        // a space that ends a line is left out of the label's measured width.
        NSMutableAttributedString *label = [[[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"\u00a0%@", CGXDisplayText([self citeLabel:items])] attributes:a] autorelease];
        if (!CGXVSiteIcon) [label addAttribute:NSKernAttributeName value:@3 range:NSMakeRange(0, 1)];
        [label addAttribute:NSKernAttributeName value:@(3 + [@"\u00a0" sizeWithFont:a[NSFontAttributeName]].width) range:NSMakeRange(label.length - 1, 1)];
        [out appendAttributedString:label];
        return;
    }
    else if ([t isEqual:@"Entity"]) {
        NSString *v = [self plainOf:node];
        if (!v.length) v = CGXVStr(p[@"value"]) ?: CGXVStr(p[@"name"]) ?: @"";
        [self appendInline:v to:out style:st depth:depth + 1];
        return;
    }
    else if ([t isEqual:@"icon"] || [t isEqual:@"svg"] || [t isEqual:@"__chatgptClientDefinedWidget"]) return; // block-only
    for (id k in CGXVKids(node)) [self appendInline:k to:out style:st depth:depth + 1];
}

- (UILabel *)labelFor:(NSAttributedString *)s {
    UILabel *l = [[[CGXVTextLabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping;
    l.attributedText = s;
    l.isAccessibilityElement = YES;
    l.accessibilityLabel = s.string;
    if ([self linksIn:s].count) { l.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitLink; l.accessibilityHint = CGXKitL(@"Opens the link"); }
    [_labels addObject:l];
    if (s.length) [_readable addObject:s.string];
    return l;
}

- (CGXVItem *)textItem:(NSArray *)inlineNodes style:(CGXVStyle)st {
    if (!st.bold && !st.mono && !st.italic && st.align != NSTextAlignmentCenter && st.align != NSTextAlignmentRight && fabs(st.size - [CGXTheme bodyFont].pointSize) < .5f) {
        BOOL needs = NO; for (id n in inlineNodes) if (CGXVNeedsMarkdown(n, 0)) { needs = YES; break; }
        if (needs) {
            NSMutableString *md = [NSMutableString string];
            for (id n in inlineNodes) [md appendString:[self markdownOf:n]];
            NSString *trimmed = [md stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (trimmed.length) return [self markdownItem:trimmed];
        }
    }
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
    for (id n in inlineNodes) [self appendInline:n to:s style:st depth:0];
    // Collapse what the source left around block breaks.
    while (s.length && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[s.string characterAtIndex:s.length - 1]]) [s deleteCharactersInRange:NSMakeRange(s.length - 1, 1)];
    if (!s.length) return nil;
    CGXVItem *it = [[[CGXVItem alloc] init] autorelease];
    it->kind = CGXVText; it->text = [s copy];
    it->view = [[self labelFor:s] retain];
    return it;
}

- (void)applyBoxProps:(NSDictionary *)p to:(CGXVItem *)it {
    CGFloat pts = -1, pct = -1;
    if (p[@"width"] && CGXVLength(p[@"width"], &pts, &pct)) { if (pts >= 0) it->fixedW = pts; else it->pctW = pct; }
    pts = pct = -1;
    if (p[@"height"] && CGXVLength(p[@"height"], &pts, &pct)) { if (pts >= 0) it->fixedH = pts; else it->pctH = pct; }
    pts = pct = -1;
    if (p[@"size"] && CGXVLength(p[@"size"], &pts, &pct) && pts >= 0) { it->fixedW = it->fixedH = pts; }
    if (p[@"minHeight"] && CGXVLength(p[@"minHeight"], &pts, &pct) && pts >= 0 && it->fixedH < 0) it->iconSize = pts;
    if (p[@"flex"]) { id f = p[@"flex"]; it->flex = [f isKindOfClass:[NSNumber class]] ? MAX(0, MIN(12, [f floatValue])) : (CGXVTrue(f) || [f isEqual:@"1"] ? 1 : 0); }
    id padding = p[@"padding"];
    CGFloat px = CGXVSpacing(p[@"paddingX"] ?: padding, 0), py = CGXVSpacing(p[@"paddingY"] ?: padding, 0);
    it->pad = UIEdgeInsetsMake(py, px, py, px);
    if (p[@"gap"]) it->gap = CGXVSpacing(p[@"gap"], it->gap);
    NSString *a = CGXVStr(p[@"align"]);
    if (a) { [it->align release]; it->align = [([a isEqual:@"left"] || [a isEqual:@"top"] ? @"start" : [a isEqual:@"right"] || [a isEqual:@"bottom"] ? @"end" : a) copy]; }
    NSString *j = CGXVStr(p[@"justify"]);
    if (j) { [it->justify release]; it->justify = [j copy]; }
}

- (CGXVBoxView *)boxViewFor:(NSDictionary *)p card:(BOOL)card {
    CGXVBoxView *v = [[[CGXVBoxView alloc] initWithFrame:CGRectZero] autorelease];
    UIColor *bg = CGXVSurface(p[@"background"]);
    v.backgroundColor = bg ?: (card ? [CGXTheme cardColor] : [UIColor clearColor]);
    id border = p[@"border"];
    if (card || CGXVTrue(border) || CGXVStr(border).length) { v.layer.borderWidth = card ? 1 : 1 / [UIScreen mainScreen].scale; v.layer.borderColor = (CGXVInk(border, nil) ?: [CGXTheme cardStrokeColor]).CGColor; }
    id radius = p[@"radius"] ?: (card ? @"lg" : nil);
    if (radius) { v->radiusToken = [([radius isKindOfClass:[NSString class]] ? radius : [radius description]) copy]; }
    v->wantsClip = CGXVTrue(p[@"clip"]);
    v.clipsToBounds = v->wantsClip; // until CGXVPlace knows whether the children need it
    return v;
}

// Children of a block container: runs of inline nodes become one paragraph.
- (void)addChildren:(NSArray *)nodes to:(CGXVItem *)parent style:(CGXVStyle)st depth:(NSUInteger)depth {
    NSMutableArray *run = [NSMutableArray array];
    void (^flush)(void) = ^{
        if (!run.count) return;
        CGXVItem *t = [self textItem:run style:st];
        if (t) { [parent->kids addObject:t]; [parent->view addSubview:t->view]; }
        [run removeAllObjects];
    };
    for (id n in nodes) {
        if (_count > CGXVMaxItems) break;
        if (CGXVInline(n)) { if (![n isKindOfClass:[NSString class]] || [n length]) [run addObject:n]; continue; }
        flush();
        CGXVItem *k = [self item:n style:st depth:depth + 1];
        if (k) { [parent->kids addObject:k]; [parent->view addSubview:k->view]; }
    }
    flush();
}

- (CGXVItem *)stackFor:(NSDictionary *)p kids:(NSArray *)kids style:(CGXVStyle)st depth:(NSUInteger)depth card:(BOOL)card gap:(CGFloat)gap {
    CGXVItem *it = [[[CGXVItem alloc] init] autorelease];
    it->kind = CGXVStack; it->gap = gap; it->card = card;
    if (card) it->pad = UIEdgeInsetsMake(14, 16, 14, 16);
    [self applyBoxProps:p to:it];
    if (card && !p[@"padding"]) it->pad = UIEdgeInsetsMake(14, 16, 14, 16);
    it->view = [[self boxViewFor:p card:card] retain];
    [self addChildren:kids to:it style:st depth:depth];
    return it;
}

- (CGXVItem *)item:(id)node style:(CGXVStyle)st depth:(NSUInteger)depth {
    if (depth > 60 || ++_count > CGXVMaxItems) return nil;
    NSString *t = CGXVType(node); NSDictionary *p = CGXVProps(node); NSArray *kids = CGXVKids(node);
    if (!t) return nil;
    CGFloat body = [CGXTheme bodyFont].pointSize;
    CGXVItem *it = nil;
    if ([t isEqual:@"text"] || [t isEqual:@"paragraph"] || [t isEqual:@"p"]) {
        it = [self textItem:kids style:[self style:st withTextProps:p body:body]];
    } else if ([t isEqual:@"markdown"]) { // a Markdown leaf: its source in a prop or as its one text child
        NSString *md = CGXVStr(p[@"content"]) ?: CGXVStr(p[@"markdown"]) ?: CGXVStr(p[@"text"]) ?: CGXVStr(p[@"value"]);
        if (!md) { NSMutableString *joined = [NSMutableString string]; for (id k in kids) if ([k isKindOfClass:[NSString class]]) [joined appendString:k]; md = joined; }
        it = [[md stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length] && md.length <= 65536 ? [self markdownItem:md] : nil;
    } else if ([t isEqual:@"title"] || [t isEqual:@"heading"] || [t isEqual:@"h1"] || [t isEqual:@"h2"] || [t isEqual:@"h3"]) {
        CGXVStyle s = [self style:st withTextProps:@{} body:body];
        s.size = CGXVTitleSize(CGXVStr(p[@"size"]) ?: ([t isEqual:@"h1"] ? @"xl" : [t isEqual:@"h2"] ? @"lg" : @"md"), body); s.bold = YES;
        NSMutableDictionary *q = [[p mutableCopy] autorelease]; [q removeObjectForKey:@"size"];
        s = [self style:s withTextProps:q body:body];
        it = [self textItem:kids style:s];
        if (it) ((UILabel *)it->view).accessibilityTraits |= UIAccessibilityTraitHeader;
    } else if ([t isEqual:@"caption"] || [t isEqual:@"label"]) {
        CGXVStyle s = st; s.size = MAX(11, body - 3); s.color = [CGXTheme answerSecondaryColor]; s.bold = NO;
        it = [self textItem:kids style:[self style:s withTextProps:p body:body]];
    } else if ([t isEqual:@"math"]) {
        // Display math is typeset as in answer text (iosMath through the Markdown view);
        // TeX that would end the $$ block early reads as text.
        NSString *tex = [CGXVStr(p[@"value"]) ?: [self plainOf:node] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (tex.length && [tex rangeOfString:@"$$"].location == NSNotFound) it = [self markdownItem:[NSString stringWithFormat:@"$$\n%@\n$$", tex]];
        else {
            CGXVStyle s = st; s.italic = YES; s.align = NSTextAlignmentCenter; s.size = body + 1;
            NSString *v = CGXMathReadableText(tex);
            it = v.length ? [self textItem:@[v] style:s] : nil;
        }
    } else if ([t isEqual:@"row"] || [t isEqual:@"hstack"] || [t isEqual:@"inline"]) {
        it = [[[CGXVItem alloc] init] autorelease];
        it->kind = CGXVRow; it->gap = 8;
        [self applyBoxProps:p to:it];
        it->view = [[self boxViewFor:p card:NO] retain];
        [self addChildren:kids to:it style:st depth:depth];
    } else if ([t isEqual:@"flow"] || [t isEqual:@"wrap"]) { // a row that breaks onto more lines
        it = [[[CGXVItem alloc] init] autorelease];
        it->kind = CGXVRow; it->gap = 8;
        NSMutableDictionary *q = [NSMutableDictionary dictionaryWithDictionary:p]; q[@"wrap"] = @YES; it->props = [q retain];
        [self applyBoxProps:p to:it];
        it->view = [[self boxViewFor:p card:NO] retain];
        [self addChildren:kids to:it style:st depth:depth];
    } else if ([t isEqual:@"carousel"] || [t isEqual:@"hscroll"] || ([t isEqual:@"scroll"] && ![[CGXVStr(p[@"direction"]) ?: @"horizontal" lowercaseString] isEqual:@"vertical"])) {
        it = [[[CGXVItem alloc] init] autorelease];
        it->kind = CGXVCarousel; it->gap = 10; it->props = [p retain];
        [self applyBoxProps:p to:it];
        CGXVCarouselView *sv = [[CGXVCarouselView alloc] initWithFrame:CGRectZero];
        sv.showsHorizontalScrollIndicator = NO; sv.showsVerticalScrollIndicator = NO; sv.alwaysBounceHorizontal = YES; sv.scrollsToTop = NO;
        sv.decelerationRate = UIScrollViewDecelerationRateFast; sv.clipsToBounds = YES; sv.backgroundColor = [UIColor clearColor];
        it->view = sv;
        [self addChildren:kids to:it style:st depth:depth];
        if (CGXVCarouselDots(it)) {
            UIPageControl *dots = [[[UIPageControl alloc] initWithFrame:CGRectZero] autorelease];
            dots.tag = CGXVCarouselDotsTag; dots.userInteractionEnabled = NO; dots.hidesForSinglePage = YES; dots.isAccessibilityElement = NO;
            dots.pageIndicatorTintColor = [[CGXTheme answerSecondaryColor] colorWithAlphaComponent:.35f];
            dots.currentPageIndicatorTintColor = [CGXTheme answerSecondaryColor];
            [sv addSubview:dots];
        }
    } else if ([t isEqual:@"grid"]) {
        it = [[[CGXVItem alloc] init] autorelease];
        it->kind = CGXVGrid; it->gap = 12;
        id c = p[@"columns"]; it->columns = [c isKindOfClass:[NSNumber class]] ? MAX(1, MIN(6, [c intValue])) : CGXVStr(c) ? MAX(1, MIN(6, [c intValue])) : 2;
        if (!CGXIsPad() && it->columns > 3) it->columns = 3; // a narrow card: at most three across
        [self applyBoxProps:p to:it];
        it->view = [[self boxViewFor:p card:NO] retain];
        [self addChildren:kids to:it style:st depth:depth];
    } else if ([t isEqual:@"card"]) {
        it = [self stackFor:p kids:kids style:st depth:depth card:YES gap:8];
    } else if ([t isEqual:@"blockquote"] || [t isEqual:@"quote"]) {
        CGXVStyle s = st; s.color = [CGXTheme answerSecondaryColor];
        it = [self stackFor:p kids:kids style:s depth:depth card:NO gap:8];
        it->pad.left = MAX(it->pad.left, 14);
        it->bar = [[UIView alloc] initWithFrame:CGRectZero];
        it->bar.backgroundColor = [CGXTheme cardStrokeColor];
        [it->view addSubview:it->bar];
    } else if ([t isEqual:@"divider"] || [t isEqual:@"hr"] || [t isEqual:@"separator"]) {
        it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVRule;
        UIView *v = [[UIView alloc] initWithFrame:CGRectZero];
        UIView *line = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        line.backgroundColor = CGXVInk(p[@"color"], nil) && ![p[@"color"] isEqual:@"subtle"] ? CGXVInk(p[@"color"], nil) : [CGXTheme hairlineColor];
        line.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        line.frame = CGRectMake(0, 4, 100, 1); v.frame = CGRectMake(0, 0, 100, 9);
        [v addSubview:line]; it->view = v;
    } else if ([t isEqual:@"spacer"]) {
        it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVSpace;
        [self applyBoxProps:p to:it];
        it->view = [[UIView alloc] initWithFrame:CGRectZero];
    } else if ([t isEqual:@"icon"]) {
        it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVIcon;
        it->iconSize = CGXVIconSize(p[@"size"]);
        UIImageView *iv = [[UIImageView alloc] initWithImage:CGXVIconImage(CGXVStr(p[@"name"]), it->iconSize, CGXVInk(p[@"color"], st.color ?: [CGXTheme answerTextColor]))];
        iv.contentMode = UIViewContentModeCenter; iv.isAccessibilityElement = NO;
        it->view = iv;
    } else if ([t isEqual:@"list"] || [t isEqual:@"ul"] || [t isEqual:@"ol"]) {
        it = [[[CGXVItem alloc] init] autorelease];
        it->kind = CGXVStack; it->gap = 6;
        [self applyBoxProps:p to:it];
        it->view = [[self boxViewFor:@{} card:NO] retain];
        NSString *marker = CGXVStr(p[@"marker"]) ?: ([t isEqual:@"ol"] ? @"number" : @"bullet");
        // A list nested in an item without a marker (a task under a task) has no marker column
        // to sit after, so it is indented by the width of a check box and its gap.
        if (_inBareItem) it->pad.left += 28;
        BOOL bare = [marker isEqual:@"none"];
        NSUInteger number = 0;
        for (id k in kids) {
            if (_count > CGXVMaxItems) break;
            NSString *kt = CGXVType(k);
            if (!kt) continue;
            if (![kt isEqual:@"list-item"] && ![kt isEqual:@"li"]) { CGXVItem *other = [self item:k style:st depth:depth + 1]; if (other) { [it->kids addObject:other]; [it->view addSubview:other->view]; } continue; }
            number++;
            CGXVItem *row = [[[CGXVItem alloc] init] autorelease];
            row->kind = CGXVRow; row->gap = 6; row->align = [@"start" copy];
            row->view = [[self boxViewFor:@{} card:NO] retain];
            if (![marker isEqual:@"none"]) {
                NSString *m = [marker isEqual:@"number"] || [marker isEqual:@"decimal"] || [marker isEqual:@"ordered"] ? [NSString stringWithFormat:@"%lu.", (unsigned long)number] : [marker isEqual:@"check"] ? @"✓" : [marker isEqual:@"dash"] ? @"–" : @"•";
                CGXVStyle ms = st; ms.bold = NO; ms.color = [CGXTheme answerSecondaryColor];
                CGXVItem *mi = [self textItem:@[m] style:ms];
                if (mi) { mi->fixedW = [m length] > 1 ? MAX(18, CGXVTextWidth(mi->text)) : 14; mi->view.isAccessibilityElement = NO; [_readable removeLastObject]; [row->kids addObject:mi]; [row->view addSubview:mi->view]; }
            }
            BOOL wasBare = _inBareItem; _inBareItem = bare;
            CGXVItem *content = [self stackFor:CGXVProps(k) kids:CGXVKids(k) style:st depth:depth + 2 card:NO gap:4];
            _inBareItem = wasBare;
            content->flex = 1;
            [row->kids addObject:content]; [row->view addSubview:content->view];
            [it->kids addObject:row]; [it->view addSubview:row->view];
        }
    } else if ([t isEqual:@"table"]) {
        it = [self tableItem:node];
    } else if ([t isEqual:@"svg"]) {
        CGXSVGView *svg = [CGXSVGView viewWithElement:node];
        if (svg) { it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVLeaf; it->view = [svg retain]; }
    } else if ([t isEqual:@"__chatgptClientDefinedWidget"]) {
        NSDictionary *w = CGXVDict(_widgets[CGXVStr(p[@"invocationId"]) ?: @""]);
        NSDictionary *content = CGXVDict(w[@"content"]);
        if (CGXVStr(w[@"content"]) && (w[@"language"] || [CGXVStr(w[@"widget_type"]) rangeOfString:@"code"].location != NSNotFound)) {
            it = [self codeWidgetItem:w];
        } else if ([CGXChartView canShowChart:content]) {
            CGXChartView *chart = [[[CGXChartView alloc] initWithFrame:CGRectZero] autorelease];
            chart.chart = content;
            CGXVChartBox *box = [[CGXVChartBox alloc] initWithFrame:CGRectZero];
            box->chart = [chart retain]; [box addSubview:chart];
            box->token = [[NSString alloc] initWithFormat:@"%p|%@", _script, CGXVStr(p[@"invocationId"]) ?: @""];
            NSDictionary *left = [CGXVChartStates(_script, NO) objectForKey:box->token]; // what the reader left on its page
            if (left) chart.viewState = left;
            if ([_delegate respondsToSelector:@selector(visualAnswerView:didExpandChart:title:)]) {
                CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Show larger")];
                b.accessibilityHint = CGXKitL(@"Opens the chart on its own page");
                objc_setAssociatedObject(b, @selector(expandChart:), content, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [b addTarget:self action:@selector(expandChart:) forControlEvents:UIControlEventTouchUpInside];
                b.enabled = !_provisional; // the page waits for the final answer
                box->expand = [b retain]; [box addSubview:b];
            }
            it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVLeaf; it->view = box;
            [_readable addObject:chart.accessibilityLabel ?: @""];
        } else {
            CGXVNoteImage([NSString stringWithFormat:@"widget %@", CGXVStr(w[@"widget_type"]) ?: @"?"]);
            // Not drawable here: the node's own fallback, else what the widget's data says as a
            // table (a pie or scatter chart's rows) under its title, else one quiet line.
            id fb = p[@"fallback"] ?: CGXVDict(node)[@"fallback"];
            NSString *md = CGXVWidgetMarkdown(content ?: w);
            if ([fb isKindOfClass:[NSString class]] && [fb length]) it = [self textItem:@[fb] style:st];
            else if (CGXVType(fb)) it = [self item:fb style:st depth:depth + 1];
            else if (md.length) it = [self markdownItem:md];
            if (!it) {
                CGXVStyle s = st; s.color = [CGXTheme answerSecondaryColor]; s.size = MAX(11, body - 3);
                it = [self textItem:@[w ? CGXKitL(@"This part of the answer cannot be shown here.") : CGXKitL(@"This part of the answer did not arrive. Reload the conversation to try again.")] style:s];
            }
        }
    } else if ([t isEqual:@"switch"] || [t isEqual:@"toggle"] || [t isEqual:@"Switch"]) {
        it = [self inputItem:@"switch" props:p kids:kids style:st];
    } else if ([t isEqual:@"select"] || [t isEqual:@"segmented"] || [t isEqual:@"radio-group"] || [t isEqual:@"radiogroup"] || [t isEqual:@"Select"]) {
        it = [self inputItem:@"select" props:p kids:kids style:st];
    } else if ([t isEqual:@"slider"] || [t isEqual:@"range"] || [t isEqual:@"Slider"]) {
        it = [self inputItem:@"slider" props:p kids:kids style:st];
    } else if ([t isEqual:@"input"] || [t isEqual:@"textfield"] || [t isEqual:@"text-input"] || [t isEqual:@"TextField"] || [t isEqual:@"textarea"]) {
        it = [self inputItem:@"text" props:p kids:kids style:st];
    } else if ([t isEqual:@"checkbox"]) {
        it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVCheck;
        it->checked = CGXVTrue(p[@"checked"]); it->handler = [p[@"onChange"] retain];
        NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
        for (id k in kids) [self appendInline:k to:s style:st depth:0];
        if (!s.length && CGXVStr(p[@"label"])) [self appendInline:p[@"label"] to:s style:st depth:0];
        it->text = [s copy];
        UIControl *c = [[UIControl alloc] initWithFrame:CGRectZero];
        UIImageView *box = [[[UIImageView alloc] initWithImage:[self checkImage:it->checked]] autorelease];
        UILabel *l = [self labelFor:s]; l.isAccessibilityElement = NO; l.userInteractionEnabled = NO;
        [c addSubview:box]; [c addSubview:l];
        c.isAccessibilityElement = YES; c.accessibilityLabel = s.string;
        c.accessibilityTraits = UIAccessibilityTraitButton | (it->checked ? UIAccessibilityTraitSelected : 0);
        c.accessibilityValue = it->checked ? CGXKitL(@"Checked") : CGXKitL(@"Not checked");
        c.enabled = it->handler != nil && _script != nil;
        [c addTarget:self action:@selector(checkTapped:) forControlEvents:UIControlEventTouchUpInside];
        it->view = c;
    } else if ([t isEqual:@"button"]) {
        it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVPress; it->props = [p retain];
        it->handler = [p[@"onClick"] ?: p[@"onPress"] retain];
        NSString *title = [[self plainOf:node] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!title.length) title = CGXVStr(p[@"label"]) ?: @"";
        BOOL block = CGXVTrue(p[@"block"]);
        NSString *variant = CGXVStr(p[@"variant"]);
        CGXButton *b = [CGXButton buttonWithStyle:(block ? ([variant isEqual:@"primary"] || [variant isEqual:@"solid"] ? CGXButtonStyleLargeGreen : CGXButtonStyleLarge) : ([variant isEqual:@"primary"] || [variant isEqual:@"solid"] ? CGXButtonStylePillGo : CGXButtonStylePill)) title:CGXDisplayText(title)];
        NSString *iconName = nil; for (id k in kids) if ([CGXVType(k) isEqual:@"icon"]) { iconName = CGXVStr(CGXVProps(k)[@"name"]); break; }
        if (iconName) { [b setImage:CGXVIconImage(iconName, block ? 18 : 14, [b titleColorForState:UIControlStateNormal] ?: [CGXTheme answerTextColor]) forState:UIControlStateNormal]; b.imageEdgeInsets = UIEdgeInsetsMake(0, -6, 0, 0); b.titleEdgeInsets = UIEdgeInsetsMake(0, 6, 0, 0); }
        it->text = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: b.titleLabel.font ?: [UIFont boldSystemFontOfSize:14]}];
        b.enabled = it->handler != nil && _script != nil;
        b.accessibilityLabel = title;
        [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
        it->view = [b retain];
        [_readable addObject:title];
    } else if ([t isEqual:@"AsyncImage"] || [t isEqual:@"Image"] || [t isEqual:@"image"] || [t isEqual:@"img"] || [t isEqual:@"search-image"]) {
        it = [self imageItem:t props:p];
    } else {
        // A kind this renderer does not know shows the fallback its node carries (text, a node or a
        // list of nodes) in its place. Without one, and for box, grid-item, list-item outside a list,
        // stack, column and section, its children as a column.
        static NSSet *boxes; if (!boxes) boxes = [[NSSet alloc] initWithObjects:@"box", @"Box", @"grid-item", @"list-item", @"stack", @"Stack", @"vstack", @"column", @"Column", @"col", @"section", @"div", @"view", @"View", @"Fragment", @"fragment", nil];
        id fb = [boxes containsObject:t] ? nil : (p[@"fallback"] ?: CGXVDict(node)[@"fallback"]);
        if ([fb isKindOfClass:[NSString class]] && [fb length]) it = [self textItem:@[fb] style:st];
        else if (CGXVType(fb)) it = [self item:fb style:st depth:depth + 1];
        else if (CGXVArray(fb).count) it = [self stackFor:@{} kids:fb style:st depth:depth card:NO gap:0];
        if (!it) it = [self stackFor:p kids:kids style:st depth:depth card:NO gap:0];
    }
    if (it && !it->props) it->props = [p retain];
    return it;
}

#pragma mark Pictures

typedef enum { CGXVPending = 0, CGXVResolved, CGXVFailed } CGXVResolution;

- (NSSet *)trustedAssets {
    if (!_trusted) _trusted = [CGXVTrustedAssets(_genui ?: (_components ? @{@"componentResults": _components} : nil)) retain];
    return _trusted;
}
// The entry of a componentResults / componentData table whose key is this component's
// componentDataKey: JSON.stringify([name, props]) with sorted keys and without
// __resolutionId, __state, children and fallback. Keys are compared as parsed values,
// so number formatting and escaping cannot make a match fail.
- (id)entryIn:(NSDictionary *)table name:(NSString *)name props:(NSDictionary *)p {
    if (!table.count) return nil;
    NSMutableDictionary *mine = [[p mutableCopy] autorelease];
    [mine removeObjectsForKeys:@[@"__resolutionId", @"__state", @"children", @"fallback", @"key"]];
    NSString *prefix = [NSString stringWithFormat:@"[\"%@\",", name];
    if (!_parsedKeys) _parsedKeys = [[NSMutableDictionary alloc] init];
    for (id key in table) {
        if (![key isKindOfClass:[NSString class]] || ![key hasPrefix:prefix] || [key length] > 65536) continue;
        id parsed = _parsedKeys[key];
        if (!parsed) {
            parsed = [NSJSONSerialization JSONObjectWithData:[key dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
            if (!(CGXVArray(parsed).count == 2 && CGXVDict(parsed[1]))) parsed = [NSNull null];
            _parsedKeys[key] = parsed;
        }
        if (parsed != [NSNull null] && [parsed[0] isEqual:name] && [parsed[1] isEqual:mine]) return table[key];
    }
    return nil;
}
// useResolvedComponentResult: the state a component resolved to, by its __resolutionId,
// then by its props; a legacy componentData entry; otherwise pending or failed.
- (NSDictionary *)stateFor:(NSString *)name props:(NSDictionary *)p resolution:(CGXVResolution *)res {
    if (CGXVDict(p[@"__state"])) { *res = CGXVResolved; return p[@"__state"]; }
    NSDictionary *results = CGXVDict(_genui[@"componentResults"]) ?: _components, *data = CGXVDict(_genui[@"componentData"]);
    NSString *rid = CGXVStr(p[@"__resolutionId"]);
    NSDictionary *envelope = CGXVDict((rid ? results[rid] : nil) ?: [self entryIn:results name:name props:p]);
    NSString *status = CGXVStr(envelope[@"status"]);
    if ([status isEqual:@"pending"]) { *res = CGXVPending; return nil; }
    if ([status isEqual:@"resolved"] && CGXVDict(envelope[@"state"])) { *res = CGXVResolved; return envelope[@"state"]; }
    if ([status isEqual:@"failed"]) { *res = CGXVFailed; return nil; }
    id legacy = [self entryIn:data name:name props:p];
    if (legacy) { *res = CGXVResolved; return CGXVDict(legacy); }
    *res = results ? CGXVFailed : data ? CGXVResolved : CGXVPending;
    return nil;
}
// AsyncImage, Image, image/img and search-image, as the official components lay them
// out: a frame (radius xl, surface-tertiary, clipped) sized by its state or props and
// the first image record's thumbnail in it. Only URLs the answer's data approves load.
- (CGXVItem *)imageItem:(NSString *)t props:(NSDictionary *)p {
    NSDictionary *state = nil, *record = nil;
    BOOL loading = NO, direct = NO, component = [t isEqual:@"AsyncImage"] || [t isEqual:@"Image"];
    CGXVResolution res = CGXVPending;
    if ([t isEqual:@"AsyncImage"]) {
        direct = p[@"src"] != nil;
        if (direct) {
            NSString *src = CGXVStr(p[@"src"]);
            if (src.length && !p[@"query"] && !p[@"ref"])
                record = @{@"url": src, @"content_url": src, @"thumbnail_url": src, @"title": CGXVStr(p[@"alt"]) ?: @""};
        } else {
            state = [self stateFor:t props:p resolution:&res];
            loading = state[@"is_loading"] ? CGXVTrue(state[@"is_loading"]) : res == CGXVPending;
            NSArray *images = CGXVArray(state[@"images"]);
            record = CGXVDict(images.count ? images[0] : nil);
        }
    } else if ([t isEqual:@"Image"]) {
        id input = p[@"image"]; NSString *s = CGXVStr(input);
        BOOL reference = s && [s rangeOfString:@"^turn\\d+image\\d+$" options:NSRegularExpressionSearch].location != NSNotFound;
        if (s && !reference) { record = @{@"url": s, @"content_url": s, @"thumbnail_url": s}; direct = YES; }
        else if (CGXVDict(input)) record = input;
        else { state = [self stateFor:t props:p resolution:&res]; loading = res == CGXVPending; record = CGXVDict(state[@"image"]); }
    } else if ([t isEqual:@"search-image"]) {
        record = CGXVDict(p[@"searchImage"]);
    } else {
        NSString *src = CGXVStr(p[@"src"]);
        if (src) record = @{@"url": src, @"content_url": src, @"thumbnail_url": src};
        direct = YES;
    }
    NSSet *trusted = [self trustedAssets];
    NSString *thumb = CGXVStr(record[@"thumbnail_url"]), *content = CGXVStr(record[@"content_url"]);
    if (![trusted containsObject:thumb ?: @""]) thumb = nil;
    if (![trusted containsObject:content ?: @""]) content = nil;
    NSDictionary *presentation = CGXVDict(state[@"presentation"]);
    CGXVNoteImage((thumb || content) ? @"url" : (record[@"thumbnail_url"] || record[@"content_url"]) ? @"untrusted" : loading ? @"loading" : (res == CGXVPending && state) ? @"pending" : (state || direct) ? @"no_record" : res == CGXVFailed ? @"failed" : @"no_state");
    // A picture the answer names only by address (a model-written https URL, not approved by its
    // data) loads too, as a Markdown image does in a plain answer.
    if (!thumb && !content) {
        thumb = [CGXVWebURL(CGXVStr(record[@"thumbnail_url"])) absoluteString];
        content = [CGXVWebURL(CGXVStr(record[@"content_url"])) absoluteString];
    }
    CGXVImageFrame *f = [[CGXVImageFrame alloc] initWithFrame:CGRectZero];
    NSString *shown = thumb ?: content;
    f->url = shown ? [[NSURL URLWithString:shown] retain] : nil;
    f->fullURL = (content ?: shown) ? [[NSURL URLWithString:content ?: shown] retain] : nil;
    f->title = [(CGXVStr(p[@"alt"]) ?: CGXVStr(record[@"title"]) ?: @"") copy];
    f->loading = loading && !f->url;
    f->interactive = ![p[@"interactive"] isEqual:@NO];
    id aspect = state[@"frame_aspect_ratio"] ?: p[@"aspectRatio"];
    f->aspect = CGXVAspect(aspect);
    id radius = presentation[@"radius"] ?: p[@"radius"];
    // Every picture is a photo print, like pictures in text; only a round one (an avatar, a
    // logo) keeps its shape.
    BOOL round = [radius isEqual:@"full"] || [radius isEqual:@"circle"] || [radius isEqual:@"pill"];
    f->print = !round;
    if (!radius && component) radius = @"xl";
    if (radius && !f->print) f->radiusToken = [([radius isKindOfClass:[NSString class]] ? radius : [radius description]) copy];
    f->maxHeight = CGXVPixels(state[@"max_height"] ?: p[@"maxHeight"]);
    f->minHeight = CGXVPixels(presentation[@"min_height"] ?: p[@"minHeight"]);
    NSString *fit = CGXVStr(p[@"fit"]) ?: CGXVStr(state[@"image_fit"]) ?: (direct && !f->aspect ? @"contain" : @"cover");
    f->contain = [fit isEqual:@"contain"] || [fit isEqual:@"scale-down"];
    [f addTarget:self action:@selector(imageTapped:) forControlEvents:UIControlEventTouchUpInside];
    CGXVItem *it = [[[CGXVItem alloc] init] autorelease];
    it->kind = CGXVLeaf; it->view = f;
    CGFloat pts = -1, pct = -1;
    id w = state[@"frame_width"] ?: p[@"width"], h = state[@"frame_height"] ?: p[@"height"];
    if (w && CGXVLength(w, &pts, &pct)) { if (pts >= 0) it->fixedW = pts; else it->pctW = pct; }
    pts = pct = -1;
    if (h && CGXVLength(h, &pts, &pct)) { if (pts >= 0) it->fixedH = pts; else it->pctH = pct; }
    pts = pct = -1;
    if (p[@"size"] && CGXVLength(p[@"size"], &pts, &pct) && pts >= 0) it->fixedW = it->fixedH = pts;
    // maxWidth caps the width: "42%" of the slot (a picture beside text) or points.
    CGFloat maxW = 0, maxPct = -1; pts = pct = -1;
    id mw = state[@"frame_max_width"] ?: p[@"maxWidth"];
    if (mw && CGXVLength(mw, &pts, &pct)) { if (pts > 0) maxW = pts; else if (pct > 0) maxPct = pct; }
    // Without a resolved state, a frame with only maxHeight is as wide as that height
    // allows (its aspect) or square.
    if (!state && it->fixedW < 0 && it->pctW < 0 && it->fixedH < 0 && !w && !h && f->maxHeight > 0) maxW = f->aspect > 0 ? floor(f->maxHeight * f->aspect) : f->maxHeight;
    if (maxPct > 0 && it->fixedW < 0) it->pctW = it->pctW >= 0 ? MIN(it->pctW, maxPct) : maxPct;
    if (maxW > 0 && (it->fixedW < 0 ? it->pctW < 0 || it->pctW >= .99f : it->fixedW > maxW)) { it->fixedW = maxW; it->pctW = -1; }
    if (p[@"flex"]) { id fl = p[@"flex"]; it->flex = [fl isKindOfClass:[NSNumber class]] ? MAX(0, MIN(12, [fl floatValue])) : (CGXVTrue(fl) || [fl isEqual:@"1"] ? 1 : 0); }
    else if (it->fixedW < 0 && it->pctW < 0) it->flex = 1; // width 100%: pictures side by side share a row
    if (f->title.length) [_readable addObject:f->title];
    return it;
}
- (NSDictionary *)pictureForView:(UIView *)v {
    while (v && v != self && ![v isKindOfClass:[CGXVImageFrame class]]) v = v.superview;
    if (![v isKindOfClass:[CGXVImageFrame class]]) return nil;
    CGXVImageFrame *f = (CGXVImageFrame *)v;
    if (!f->image || !f->interactive) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:f->image, @"image", f, @"view", nil];
    if (f->fullURL) [d setObject:f->fullURL forKey:@"full"];
    if (f->title.length) [d setObject:f->title forKey:@"title"];
    return d;
}
// The picture frames under `view` (a frame's own subviews are not searched).
static void CGXVCollectFrames(UIView *view, NSMutableArray *out) {
    for (UIView *v in view.subviews) {
        if (v.hidden || v.alpha < 0.01) continue;
        if ([v isKindOfClass:[CGXVImageFrame class]]) [out addObject:v]; else CGXVCollectFrames(v, out);
    }
}
// A gallery: a box of at least two visible children, each a picture or holding exactly
// one (a grid of photos, of cards with a photo and a caption); its pictures, else nil.
static NSArray *CGXVGalleryFrames(UIView *box) {
    NSMutableArray *frames = [NSMutableArray array]; NSUInteger children = 0;
    for (UIView *c in box.subviews) {
        if (c.hidden || c.alpha < 0.01) continue;
        if ([c isKindOfClass:[CGXVImageFrame class]]) { [frames addObject:c]; children++; continue; }
        NSMutableArray *inner = [NSMutableArray array]; CGXVCollectFrames(c, inner);
        if (inner.count != 1) return nil;
        [frames addObject:inner[0]]; children++;
    }
    return children >= 2 ? frames : nil;
}
// A picture of a gallery (the nearest one, up to four boxes up) opens the gallery at this
// picture, in reading order; any other picture opens alone.
- (void)imageTapped:(CGXVImageFrame *)f {
    if (f->failed && f->url && CGXVLoader) { [f retryLoading]; return; } // a picture that did not load: try once more
    if (!f->image || !f->interactive) return;
    if ([_delegate respondsToSelector:@selector(visualAnswerView:didSelectPictures:index:)]) {
        UIView *box = f.superview; NSArray *found = nil;
        for (int level = 0; box && box != self && level < 4 && !found; level++, box = box.superview) found = CGXVGalleryFrames(box);
        NSArray *frames = [found sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGPoint p = [a convertPoint:CGPointZero toView:self], q = [b convertPoint:CGPointZero toView:self];
            if (fabs(p.y - q.y) > 4) return p.y < q.y ? NSOrderedAscending : NSOrderedDescending;
            return p.x < q.x ? NSOrderedAscending : p.x > q.x ? NSOrderedDescending : NSOrderedSame;
        }];
        NSMutableArray *items = [NSMutableArray array]; NSUInteger at = 0;
        for (CGXVImageFrame *g in frames) {
            if (!g->interactive || (!g->image && !g->fullURL)) continue;
            if (g == f) at = items.count;
            NSMutableDictionary *it = [NSMutableDictionary dictionaryWithObject:g forKey:@"view"]; // VoiceOver returns to it
            if (g->image) it[@"image"] = g->image;
            if (g->fullURL) it[@"full"] = g->fullURL;
            if (g->title.length) it[@"title"] = g->title;
            [items addObject:it];
        }
        if (items.count >= 2) { [_delegate visualAnswerView:self didSelectPictures:items index:at]; return; }
    }
    if ([_delegate respondsToSelector:@selector(visualAnswerView:didSelectImage:fullURL:title:)]) [_delegate visualAnswerView:self didSelectImage:f->image fullURL:f->fullURL title:f->title];
}

- (UIImage *)checkImage:(BOOL)on {
    CGFloat s = 22;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(24, 24), NO, 0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGRect r = CGRectMake(1, 1, s, s);
    CGPathRef path = CGXCreateRoundedRectPath(CGRectInset(r, .5f, .5f), 5);
    if (on) {
        CGContextSaveGState(c); CGContextAddPath(c, path); CGContextClip(c);
        CGXDrawVerticalGradient(c, r, @[CGXHex(0x3cb878), CGXHex(0x1f8a57)], nil);
        CGContextRestoreGState(c);
        [CGXHex(0x17734a) setStroke]; CGContextAddPath(c, path); CGContextSetLineWidth(c, 1); CGContextStrokePath(c);
        [[UIColor whiteColor] setStroke]; CGContextSetLineWidth(c, 2.4f); CGContextSetLineCap(c, kCGLineCapRound); CGContextSetLineJoin(c, kCGLineJoinRound);
        CGContextMoveToPoint(c, 6.5f, 12.5f); CGContextAddLineToPoint(c, 10.5f, 16.5f); CGContextAddLineToPoint(c, 17.5f, 7.5f); CGContextStrokePath(c);
    } else {
        CGContextSaveGState(c); CGContextAddPath(c, path); CGContextClip(c);
        CGXDrawVerticalGradient(c, r, @[[CGXTheme insetSurfaceColor], [CGXTheme cardColor]], nil);
        CGContextRestoreGState(c);
        [[CGXTheme cardStrokeColor] setStroke]; CGContextAddPath(c, path); CGContextSetLineWidth(c, 1); CGContextStrokePath(c);
    }
    CGPathRelease(path);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

// A table is the Markdown table (same look, font and wide-table scrolling).
- (NSString *)markdownOf:(id)node {
    if ([node isKindOfClass:[NSString class]]) {
        NSMutableString *s = [[node mutableCopy] autorelease];
        for (NSString *c in @[@"\\", @"|", @"*", @"_", @"`", @"[", @"]"]) [s replaceOccurrencesOfString:c withString:[@"\\" stringByAppendingString:c] options:0 range:NSMakeRange(0, s.length)];
        [s replaceOccurrencesOfString:@"\n" withString:@" " options:0 range:NSMakeRange(0, s.length)];
        return s;
    }
    NSString *t = CGXVType(node); NSDictionary *p = CGXVProps(node);
    NSMutableString *inner = [NSMutableString string];
    for (id k in CGXVKids(node)) {
        NSString *part = [self markdownOf:k];
        if (inner.length && part.length && ![CGXVType(k) isEqual:@"Cite"] && CGXVType(k) && !CGXVInline(k)) [inner appendString:@" "];
        [inner appendString:part];
    }
    if ([t isEqual:@"bold"] || [t isEqual:@"strong"] || [t isEqual:@"title"]) return inner.length ? [NSString stringWithFormat:@"**%@**", inner] : @"";
    if ([t isEqual:@"italic"] || [t isEqual:@"em"]) return inner.length ? [NSString stringWithFormat:@"*%@*", inner] : @"";
    if ([t isEqual:@"math"]) {
        NSString *tex = [CGXVStr(p[@"value"]) ?: [self plainOf:node] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (tex.length && [tex rangeOfString:@"\\)"].location == NSNotFound && [tex rangeOfString:@"\n"].location == NSNotFound) return [NSString stringWithFormat:@"\\(%@\\)", tex];
        return [self markdownOf:CGXMathReadableText(tex)];
    }
    if (CGXVStrike(t)) return inner.length ? [NSString stringWithFormat:@"~~%@~~", inner] : @"";
    if ([t isEqual:@"code"]) { // a code span takes its text literally: no escapes, a fence longer than any run of backticks in it
        NSString *code = [[self plainOf:node] stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        if (!code.length) return @"";
        NSString *fence = @"`"; while ([code rangeOfString:fence].location != NSNotFound) fence = [fence stringByAppendingString:@"`"];
        BOOL pad = [code hasPrefix:@"`"] || [code hasSuffix:@"`"];
        return [NSString stringWithFormat:pad ? @"%@ %@ %@" : @"%@%@%@", fence, code, fence];
    }
    if ([t isEqual:@"Link"]) {
        NSDictionary *state = CGXVDict(CGXVDict(_components[CGXVStr(p[@"__resolutionId"]) ?: @""])[@"state"]);
        NSURL *u = CGXVWebURL(CGXVStr(state[@"url"])) ?: CGXVWebURL(CGXVStr(p[@"url"]));
        NSString *title = inner.length ? inner : [self markdownOf:CGXVStr(state[@"title"]) ?: u.host ?: @""];
        return u ? [NSString stringWithFormat:@"[%@](%@)", title, [[u absoluteString] stringByReplacingOccurrencesOfString:@")" withString:@"%29"]] : title;
    }
    if ([t isEqual:@"Cite"]) {
        NSDictionary *state = CGXVDict(CGXVDict(_components[CGXVStr(p[@"__resolutionId"]) ?: @""])[@"state"]);
        NSArray *items = CGXVArray(state[@"items"]); NSURL *u = CGXVWebURL(CGXVStr(CGXVDict((items.count ? items[0] : nil))[@"url"]));
        return u ? [NSString stringWithFormat:@" [%@](%@)", [self markdownOf:[self citeLabel:items]], [[u absoluteString] stringByReplacingOccurrencesOfString:@")" withString:@"%29"]] : @"";
    }
    if ([t isEqual:@"Entity"] && !inner.length) return [self markdownOf:CGXVStr(p[@"value"]) ?: @""];
    if ([t isEqual:@"icon"]) {
        NSString *n = CGXVStr(p[@"name"]);
        return [n hasPrefix:@"check"] ? @"✓" : [n hasPrefix:@"x"] ? @"✕" : @"";
    }
    return inner;
}
- (CGXVItem *)tableItem:(id)node {
    NSMutableArray *rows = [NSMutableArray array]; NSUInteger cols = 0; BOOL header = NO; NSMutableArray *aligns = [NSMutableArray array];
    for (id r in CGXVKids(node)) {
        NSString *rt = CGXVType(r);
        NSArray *rowNodes = ([rt isEqual:@"table-header"] || [rt isEqual:@"table-body"] || [rt isEqual:@"thead"] || [rt isEqual:@"tbody"]) ? CGXVKids(r) : @[r];
        for (id row in rowNodes) {
            NSMutableArray *cells = [NSMutableArray array]; BOOL allHeader = YES;
            for (id c in CGXVKids(row)) {
                if (!CGXVType(c)) continue;
                NSDictionary *cp = CGXVProps(c);
                if (!CGXVTrue(cp[@"header"])) allHeader = NO;
                NSString *a = CGXVStr(cp[@"align"]);
                while (aligns.count <= cells.count) [aligns addObject:@""];
                if ([a isEqual:@"end"] || [a isEqual:@"right"]) aligns[cells.count] = @"r"; else if ([a isEqual:@"center"]) aligns[cells.count] = @"c";
                [cells addObject:[[self markdownOf:c] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
            }
            if (!cells.count) continue;
            if (!rows.count) header = allHeader;
            cols = MAX(cols, cells.count);
            [rows addObject:cells];
        }
    }
    if (!rows.count || !cols) return nil;
    NSMutableString *md = [NSMutableString string];
    void (^line)(NSArray *) = ^(NSArray *cells) {
        [md appendString:@"|"];
        for (NSUInteger i = 0; i < cols; i++) [md appendFormat:@" %@ |", i < cells.count && [cells[i] length] ? cells[i] : @" "];
        [md appendString:@"\n"];
    };
    NSArray *head = header ? rows[0] : [NSArray array];
    line(head.count ? head : rows[0]);
    [md appendString:@"|"];
    for (NSUInteger i = 0; i < cols; i++) { NSString *a = i < aligns.count ? aligns[i] : @""; [md appendString:[a isEqual:@"r"] ? @" ---: |" : [a isEqual:@"c"] ? @" :---: |" : @" --- |"]; }
    [md appendString:@"\n"];
    for (NSUInteger r = 1; r < rows.count; r++) line(rows[r]); // the first row is the header either way
    return [self markdownItem:md];
}
// A leaf drawn by the Markdown view (tables, code widgets), read by VoiceOver as its text.
- (CGXVItem *)markdownItem:(NSString *)md {
    CGXMarkdownView *m = [[CGXMarkdownView alloc] initWithFrame:CGRectZero];
    m.markdown = md; m.linkDelegate = self;
    [_markdowns addObject:m];
    [_readable addObject:[CGXMarkdownView readableTextFromMarkdown:md]];
    CGXVItem *it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVLeaf; it->view = m;
    return it;
}
// A code widget ({widget_type, language, content: the code}) as a fenced block, its
// fence longer than any run of backticks in the code.
- (CGXVItem *)codeWidgetItem:(NSDictionary *)w {
    NSString *code = CGXVStr(w[@"content"]); if (!code) return nil;
    NSUInteger longest = 0, run = 0;
    for (NSUInteger i = 0; i < code.length; i++) { run = [code characterAtIndex:i] == '`' ? run + 1 : 0; longest = MAX(longest, run); }
    NSString *fence = [@"" stringByPaddingToLength:MAX(3, longest + 1) withString:@"`" startingAtIndex:0];
    NSString *language = [[CGXVStr(w[@"language"]) ?: @"" componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsJoinedByString:@""];
    return [self markdownItem:[NSString stringWithFormat:@"%@%@\n%@\n%@", fence, language, [code hasSuffix:@"\n"] ? [code substringToIndex:code.length - 1] : code, fence]];
}

- (void)clear {
    for (CGXMarkdownView *m in _markdowns) m.linkDelegate = nil;
    if (_root) [_root->view removeFromSuperview];
    [_root release]; _root = nil;
    [_labels removeAllObjects]; [_markdowns removeAllObjects]; [_readable removeAllObjects];
    _measuredWidth = 0; _placedWidth = 0;
}

- (void)rebuild {
    if (_dying) return;
    [self clear];
    _count = 0;
    if (!_rendered.count) { [self setNeedsLayout]; return; }
    CGXVStyle st = [self bodyStyle];
    _root = [[CGXVItem alloc] init];
    _root->kind = CGXVStack; _root->gap = 12;
    _root->view = [[UIView alloc] initWithFrame:self.bounds];
    [self addChildren:_rendered to:_root style:st depth:0];
    if (!_root->kids.count) { _failed = YES; [_root release]; _root = nil; return; }
    [self addSubview:_root->view];
    [self setNeedsLayout];
}

#pragma mark Layout

- (CGFloat)heightForWidth:(CGFloat)width {
    if (!_root) return 0;
    if (width == _measuredWidth) return _measuredHeight;
    CGFloat h = 0; NSUInteger n = 0;
    for (CGXVItem *k in _root->kids) { h += CGXVHeight(k, CGXVWidthIn(k, width, YES)) + (n++ ? [self gapBefore:k] : 0); }
    _measuredWidth = width; _measuredHeight = ceil(h);
    return _measuredHeight;
}
// Paragraph rhythm at the top level: a little more air above titles.
- (CGFloat)gapBefore:(CGXVItem *)k {
    if (k->kind == CGXVText && ([(UILabel *)k->view accessibilityTraits] & UIAccessibilityTraitHeader)) return 18;
    if (k->kind == CGXVRule) return 4;
    return 12;
}
- (CGSize)sizeThatFits:(CGSize)size { CGFloat w = size.width > 0 ? size.width : 320; return CGSizeMake(w, [self heightForWidth:w]); }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying || !_root) return;
    CGFloat w = self.bounds.size.width, y = 0; NSUInteger n = 0;
    _root->view.frame = self.bounds;
    // The items depend only on the width: a host that relayouts on every pass (the answer
    // card) does not re-place the whole tree when the width is the same.
    if (w == _placedWidth) return;
    _placedWidth = w;
    for (CGXVItem *k in _root->kids) {
        if (n++) y += [self gapBefore:k];
        CGFloat cw = CGXVWidthIn(k, w, YES), ch = CGXVHeight(k, cw);
        CGXVPlace(k, CGRectMake(0, y, cw, ch));
        y += ch;
    }
}

- (NSString *)readableText { return [_readable componentsJoinedByString:@"\n"]; }

#pragma mark Interaction

- (CGXVItem *)itemForView:(UIView *)v in:(CGXVItem *)it {
    if (it->view == v) return it;
    for (CGXVItem *k in it->kids) { CGXVItem *f = [self itemForView:v in:k]; if (f) return f; }
    return nil;
}
- (void)invoke:(id)handler arguments:(NSArray *)args {
    if (!handler || !_script) return;
    CGFloat before = _measuredHeight, width = _measuredWidth;
    __block CGXVisualAnswerView *me = self; // set for this call only: the script may serve other views too
    _script.copyHandler = ^(NSString *text) { [me copyText:text]; };
    BOOL changed = [_script invoke:handler arguments:args];
    _script.copyHandler = nil;
    if (changed) {
        [self run];
        if (width > 0 && [self heightForWidth:width] != before && [_delegate respondsToSelector:@selector(visualAnswerViewDidChangeHeight:)]) [_delegate visualAnswerViewDidChangeHeight:self];
        [self setNeedsLayout];
    }
}
// Options of a select: strings, numbers or {label, value}; option children (option / radio)
// count too. At most 24.
static NSArray *CGXVOptions(NSDictionary *p, NSArray *kids, CGXVisualAnswerView *view) {
    NSMutableArray *out = [NSMutableArray array];
    NSArray *raw = CGXVArray(p[@"options"]) ?: CGXVArray(p[@"items"]);
    for (id o in raw) {
        if (out.count >= 24) break;
        if ([o isKindOfClass:[NSString class]] || [o isKindOfClass:[NSNumber class]]) [out addObject:@{@"label": [o description], @"value": o}];
        else if (CGXVDict(o)) { id v = o[@"value"] ?: o[@"id"] ?: o[@"label"]; NSString *l = CGXVStr(o[@"label"]) ?: CGXVStr(o[@"title"]) ?: [v description]; if (v && l.length) [out addObject:@{@"label": l, @"value": v}]; }
    }
    for (id k in kids) {
        if (out.count >= 24 || ![@[@"option", @"radio", @"Option"] containsObject:CGXVType(k) ?: @""]) continue;
        NSDictionary *kp = CGXVProps(k); NSString *l = [[view plainOf:k] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!l.length) l = CGXVStr(kp[@"label"]) ?: @"";
        id v = kp[@"value"] ?: l; if (l.length) [out addObject:@{@"label": l, @"value": v}];
    }
    return out;
}
- (CGXVItem *)inputItem:(NSString *)kind props:(NSDictionary *)p kids:(NSArray *)kids style:(CGXVStyle)st {
    CGXVInputView *v = [[[CGXVInputView alloc] initWithFrame:CGRectZero] autorelease];
    v.backgroundColor = [UIColor clearColor];
    NSString *labelText = CGXVStr(p[@"label"]) ?: CGXVStr(p[@"title"]);
    if (!labelText.length && ![kind isEqual:@"select"]) { NSString *plain = [[self plainOf:@{@"type": @"span", @"children": kids ?: @[]}] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]; if (plain.length) labelText = plain; }
    v->label = [[UILabel alloc] initWithFrame:CGRectZero];
    v->label.backgroundColor = [UIColor clearColor]; v->label.numberOfLines = 0;
    v->label.font = [UIFont systemFontOfSize:MAX(13, [CGXTheme bodyFont].pointSize - ([kind isEqual:@"switch"] ? 0 : 2))];
    v->label.textColor = [kind isEqual:@"switch"] ? [CGXTheme answerTextColor] : [CGXTheme answerSecondaryColor];
    v->label.text = labelText; v->label.isAccessibilityElement = NO;
    [v addSubview:v->label];
    CGXVItem *it = [[[CGXVItem alloc] init] autorelease]; it->kind = CGXVLeaf; it->view = [v retain]; it->props = [p retain];
    it->handler = [(p[@"onChange"] ?: p[@"onValueChange"] ?: p[@"onSubmit"] ?: p[@"onInput"]) retain];
    BOOL live = it->handler != nil && _script != nil && !CGXVTrue(p[@"disabled"]);
    if ([kind isEqual:@"switch"]) {
        UISwitch *sw = [[[UISwitch alloc] initWithFrame:CGRectZero] autorelease];
        sw.on = CGXVTrue(p[@"checked"]) || CGXVTrue(p[@"value"]) || CGXVTrue(p[@"on"]); sw.onTintColor = [CGXTheme jadeColor]; sw.enabled = live;
        sw.accessibilityLabel = labelText;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        v->control = [sw retain]; v->inline_ = YES;
    } else if ([kind isEqual:@"select"]) {
        NSArray *opts = CGXVOptions(p, kids, self); v->options = [opts retain];
        id value = p[@"value"] ?: p[@"selected"]; NSInteger sel = -1;
        for (NSUInteger i = 0; i < opts.count; i++) if ([[opts[i][@"value"] description] isEqual:[value description]]) sel = (NSInteger)i;
        NSUInteger chars = 0; for (NSDictionary *o in opts) chars += [o[@"label"] length];
        if (opts.count >= 2 && opts.count <= 4 && chars <= 32) {
            NSMutableArray *titles = [NSMutableArray array]; for (NSDictionary *o in opts) [titles addObject:o[@"label"]];
            CGXSegmentedControl *seg = [[[CGXSegmentedControl alloc] initWithItems:titles style:CGXSegmentedLight] autorelease];
            seg.selectedSegmentIndex = sel; seg.enabled = live; seg.accessibilityLabel = labelText;
            [seg addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
            v->control = [seg retain];
        } else { // many or long options: a button with the current one, choices in a sheet
            CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:[NSString stringWithFormat:@"%@  \u25BE", sel >= 0 ? opts[(NSUInteger)sel][@"label"] : (CGXVStr(p[@"placeholder"]) ?: CGXKitL(@"Choose…"))]];
            b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
            b.enabled = live && opts.count; b.accessibilityLabel = labelText.length ? labelText : CGXKitL(@"Choose…");
            b.accessibilityValue = sel >= 0 ? opts[(NSUInteger)sel][@"label"] : nil;
            [b addTarget:self action:@selector(chooseTapped:) forControlEvents:UIControlEventTouchUpInside];
            v->control = [b retain];
        }
        if (!opts.count) { [_readable addObject:labelText ?: @""]; }
    } else if ([kind isEqual:@"slider"]) {
        double lo = [p[@"min"] isKindOfClass:[NSNumber class]] ? [p[@"min"] doubleValue] : 0, hi = [p[@"max"] isKindOfClass:[NSNumber class]] ? [p[@"max"] doubleValue] : 100;
        if (!(hi > lo)) hi = lo + 1;
        UISlider *sl = [[[UISlider alloc] initWithFrame:CGRectZero] autorelease];
        sl.minimumValue = lo; sl.maximumValue = hi; sl.value = [p[@"value"] isKindOfClass:[NSNumber class]] ? [p[@"value"] floatValue] : lo;
        sl.minimumTrackTintColor = [CGXTheme jadeColor]; sl.continuous = NO; sl.enabled = live;
        sl.accessibilityLabel = labelText;
        [sl addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        v->control = [sl retain];
    } else {
        UITextField *tf = [[[UITextField alloc] initWithFrame:CGRectZero] autorelease];
        tf.borderStyle = UITextBorderStyleRoundedRect; tf.font = [UIFont systemFontOfSize:15]; tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.placeholder = CGXVStr(p[@"placeholder"]); tf.text = CGXVStr(p[@"value"]) ?: CGXVStr(p[@"defaultValue"]);
        tf.returnKeyType = UIReturnKeyDone; tf.enabled = live; tf.accessibilityLabel = labelText ?: tf.placeholder;
        if ([CGXVStr(p[@"inputType"]) ?: CGXVStr(p[@"type"]) isEqual:@"number"]) tf.keyboardType = UIKeyboardTypeDecimalPad;
        tf.delegate = (id<UITextFieldDelegate>)self;
        v->control = [tf retain];
    }
    [v addSubview:v->control];
    if (labelText.length) [_readable addObject:labelText];
    return it;
}
- (CGXVItem *)inputItemFor:(UIView *)control { return _root && control.superview ? [self itemForView:control.superview in:_root] : nil; }
- (void)switchChanged:(UISwitch *)sw { CGXVItem *it = [self inputItemFor:sw]; if (it) [self invoke:it->handler arguments:@[@(sw.on)]]; }
- (void)segmentChanged:(CGXSegmentedControl *)seg {
    CGXVItem *it = [self inputItemFor:seg]; CGXVInputView *v = (CGXVInputView *)seg.superview;
    if (it && seg.selectedSegmentIndex >= 0 && (NSUInteger)seg.selectedSegmentIndex < v->options.count) [self invoke:it->handler arguments:@[v->options[(NSUInteger)seg.selectedSegmentIndex][@"value"]]];
}
- (void)sliderChanged:(UISlider *)sl {
    CGXVItem *it = [self inputItemFor:sl]; if (!it) return;
    double v = sl.value, step = [it->props[@"step"] isKindOfClass:[NSNumber class]] ? [it->props[@"step"] doubleValue] : 0;
    if (step > 0) v = sl.minimumValue + round((v - sl.minimumValue) / step) * step;
    [self invoke:it->handler arguments:@[@(v)]];
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf { [tf resignFirstResponder]; return NO; }
- (void)textFieldDidEndEditing:(UITextField *)tf { CGXVItem *it = [self inputItemFor:tf]; if (it && ![tf.text isEqual:CGXVStr(it->props[@"value"]) ?: @""]) [self invoke:it->handler arguments:@[tf.text ?: @""]]; }
- (void)chooseTapped:(UIButton *)b {
    CGXVInputView *v = (CGXVInputView *)b.superview; if (![v isKindOfClass:[CGXVInputView class]] || !v->options.count) return;
    [_picking release]; _picking = [v retain];
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:v->label.text delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    sheet.tag = 7302;
    for (NSDictionary *o in v->options) [sheet addButtonWithTitle:o[@"label"]];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:CGXKitL(@"Cancel")];
    [sheet showFromRect:[self convertRect:b.bounds fromView:b] inView:self animated:YES];
}
- (void)checkTapped:(UIControl *)c {
    CGXVItem *it = _root ? [self itemForView:c in:_root] : nil;
    if (it) [self invoke:it->handler arguments:@[@(!it->checked)]];
}
- (void)buttonTapped:(UIButton *)b {
    CGXVItem *it = _root ? [self itemForView:b in:_root] : nil;
    if (it) [self invoke:it->handler arguments:@[]];
}
- (void)copyText:(NSString *)text {
    if (![text isKindOfClass:[NSString class]]) return;
    if ([_delegate respondsToSelector:@selector(visualAnswerView:didCopyText:)]) { [_delegate visualAnswerView:self didCopyText:text]; return; }
    [UIPasteboard generalPasteboard].string = text;
    UIView *host = self.window ?: self;
    [CGXHUD showText:CGXKitL(@"Copied") kind:CGXHUDDone inView:host seconds:0];
}

- (NSArray *)linksIn:(NSAttributedString *)s {
    NSMutableArray *out = [NSMutableArray array];
    if (!s.length) return out;
    [s enumerateAttribute:CGXVLinkAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        for (NSDictionary *l in CGXVArray(value)) if (![out containsObject:l]) [out addObject:l];
    }];
    return out;
}
static void CGXVSetExpandEnabled(UIView *v, BOOL enabled, id target) {
    for (UIView *s in v.subviews) {
        if ([s isKindOfClass:[UIButton class]] && [[(UIButton *)s actionsForTarget:target forControlEvent:UIControlEventTouchUpInside] containsObject:NSStringFromSelector(@selector(expandChart:))]) [(UIButton *)s setEnabled:enabled];
        else CGXVSetExpandEnabled(s, enabled, target);
    }
}
- (void)setProvisional:(BOOL)provisional {
    if (provisional == _provisional) return;
    _provisional = provisional;
    CGXVSetExpandEnabled(self, !provisional, self);
}
- (void)expandChart:(UIButton *)b {
    if (_provisional) return;
    NSDictionary *content = objc_getAssociatedObject(b, @selector(expandChart:));
    if (!content || ![_delegate respondsToSelector:@selector(visualAnswerView:didExpandChart:title:)]) return;
    NSString *title = [content[@"title"] isKindOfClass:[NSString class]] ? content[@"title"] : nil;
    // The page opens as the reader left the inline chart: hidden series, chosen point.
    CGXVChartBox *box = [b.superview isKindOfClass:[CGXVChartBox class]] ? (CGXVChartBox *)b.superview : nil;
    NSDictionary *state = [box->chart viewState];
    NSMutableDictionary *m = [[content mutableCopy] autorelease];
    if (state.count) m[@"cgxViewState"] = state;
    if (box && box->token) m[CGXChartTokenKey] = box->token; // the page hands back what the reader changed there
    [_delegate visualAnswerView:self didExpandChart:m title:title];
}
// The chart's own page closed: the inline chart it came from takes the page's hidden series
// and chosen point, so the answer shows what the reader left there.
static CGXVChartBox *CGXVChartBoxWithToken(UIView *v, NSString *token) {
    for (UIView *s in v.subviews) {
        if ([s isKindOfClass:[CGXVChartBox class]] && [((CGXVChartBox *)s)->token isEqual:token]) return (CGXVChartBox *)s;
        CGXVChartBox *b = CGXVChartBoxWithToken(s, token); if (b) return b;
    }
    return nil;
}
- (void)chartPageClosed:(NSNotification *)n {
    NSString *token = [n.userInfo[CGXChartTokenKey] isKindOfClass:[NSString class]] ? n.userInfo[CGXChartTokenKey] : nil;
    NSDictionary *state = n.userInfo[@"viewState"];
    if (!_script || !token || ![state isKindOfClass:[NSDictionary class]] || ![token hasPrefix:[NSString stringWithFormat:@"%p|", _script]]) return;
    [CGXVChartStates(_script, YES) setObject:state forKey:token]; // kept with the script, so a rebuilt tree or a card scrolled back shows it too
    CGXVChartBox *box = CGXVChartBoxWithToken(self, token);
    if (box) box->chart.viewState = state;
}
- (void)selectLink:(NSDictionary *)l { if ([_delegate respondsToSelector:@selector(visualAnswerView:didSelectLinkURL:title:)]) [_delegate visualAnswerView:self didSelectLinkURL:l[@"url"] title:l[@"title"]]; }

// Taps on a paragraph with links; controls (checkboxes, buttons) and tables keep theirs.
- (UILabel *)linkLabelAt:(UIGestureRecognizer *)g {
    for (UILabel *l in _labels) {
        if (!l.window || l.hidden || !CGRectContainsPoint(l.bounds, [g locationInView:l])) continue;
        return [self linksIn:l.attributedText].count ? l : nil;
    }
    return nil;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
    for (UIView *v = touch.view; v && v != self; v = v.superview) if ([v isKindOfClass:[UIControl class]] || [v isKindOfClass:[CGXMarkdownView class]] || [v isKindOfClass:[CGXChartView class]]) return NO;
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g { return g != _tap || [self linkLabelAt:g] != nil; }
- (void)tapped:(UITapGestureRecognizer *)g {
    UILabel *l = [self linkLabelAt:g];
    if (l) {
        NSArray *links = [self linksIn:l.attributedText];
        // Only citations here: the conversation shows their sources (site, date, excerpt).
        BOOL cites = links.count > 0; for (NSDictionary *x in links) if (![x[@"cite"] isEqual:@YES]) cites = NO;
        if (cites && [_delegate respondsToSelector:@selector(visualAnswerView:didSelectSources:)]) { [_delegate visualAnswerView:self didSelectSources:links]; return; }
        if (links.count == 1) { [self selectLink:links[0]]; return; }
        [_choice release]; _choice = [links copy];
        UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Links") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
        for (NSDictionary *x in links) [sheet addButtonWithTitle:x[@"title"]];
        sheet.cancelButtonIndex = [sheet addButtonWithTitle:CGXKitL(@"Cancel")];
        [sheet showFromRect:[self convertRect:l.bounds fromView:l] inView:self animated:YES];
    }
}
- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)index {
    if (sheet.tag == 7302) { // a select's choices
        CGXVInputView *v = [[_picking retain] autorelease]; [_picking release]; _picking = nil;
        CGXVItem *it = _root && v ? [self itemForView:v in:_root] : nil;
        if (it && index != sheet.cancelButtonIndex && index >= 0 && (NSUInteger)index < v->options.count) [self invoke:it->handler arguments:@[v->options[(NSUInteger)index][@"value"]]];
        return;
    }
    if (index != sheet.cancelButtonIndex && index >= 0 && (NSUInteger)index < _choice.count) [self selectLink:_choice[(NSUInteger)index]];
}
// A Mermaid diagram inside a markdown element switched to its code (or back): measure again.
- (void)markdownViewDidChangeHeight:(CGXMarkdownView *)view {
    if (_root) CGXVForgetHeights(_root);
    _measuredWidth = -1; _placedWidth = -1;
    [self setNeedsLayout];
    if ([_delegate respondsToSelector:@selector(visualAnswerViewDidChangeHeight:)]) [_delegate visualAnswerViewDidChangeHeight:self];
}
- (void)markdownView:(CGXMarkdownView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title { [self selectLink:@{@"url": url, @"title": title ?: url.absoluteString}]; }
@end
