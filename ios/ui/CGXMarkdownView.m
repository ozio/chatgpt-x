#import "CGXMarkdownView.h"
#import "CGXInkFade.h"
#import "CGXMarkdownText.h"
#import "CGXTheme.h"
#import "CGXTextStackView.h"
#import "CGXSVGView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

static NSString *const CGXMDLinkAttribute = @"CGXMDLink";

static NSURL *CGXMDSafeURL(NSString *raw) {
    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length || t.length > 2048) return nil;
    NSURL *u = [NSURL URLWithString:t];
    NSString *scheme = [u.scheme lowercaseString];
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"mailto"]) return nil;
    if (![scheme isEqualToString:@"mailto"] && !u.host.length) return nil;
    return u;
}

typedef enum { CGXMDPara, CGXMDHeading2, CGXMDHeading3, CGXMDList, CGXMDQuote, CGXMDTable, CGXMDCode, CGXMDRule, CGXMDFigure } CGXMDKind;

#pragma mark - Inline

static NSDictionary *CGXMDBase(UIFont *font, UIColor *color, CGFloat lineHeight) {
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = lineHeight; ps.maximumLineHeight = lineHeight;
    return [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, color, NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil];
}

// "# " … "###### ": the level, or 0 for any other line.
static NSUInteger CGXMDHeadingLevel(NSString *l) {
    NSUInteger n = 0;
    while (n < l.length && n < 7 && [l characterAtIndex:n] == '#') n++;
    return n >= 1 && n <= 6 && n < l.length && [l characterAtIndex:n] == ' ' ? n : 0;
}

// `code`, **bold**, *italic*, ~~struck~~, [text](url)
static NSRange CGXMDClosing(NSString*src,NSString*token,NSUInteger start) {
    for(NSUInteger i=start;i<src.length;i++){
        unichar c=[src characterAtIndex:i];
        if(c=='\\'&&i+1<src.length&&CGXMarkdownEscapable([src characterAtIndex:i+1])){i++;continue;}
        if(c=='`'){NSRange e=[src rangeOfString:@"`" options:0 range:NSMakeRange(i+1,src.length-i-1)];if(e.location!=NSNotFound){i=e.location;continue;}}
        if([src rangeOfString:token options:NSAnchoredSearch range:NSMakeRange(i,src.length-i)].location==i)return NSMakeRange(i,token.length);
    }
    return NSMakeRange(NSNotFound,0);
}
// LaTeX as readable text: the commands answers use most, without a math layout engine.
NSString *CGXMathReadableText(NSString *tex) {
    if (!tex.length) return @"";
    NSMutableString *s = [[tex mutableCopy] autorelease];
    NSRegularExpression *frac = CGXCachedRegex(@"\\\\[dt]?frac\\{([^{}]*)\\}\\{([^{}]*)\\}", 0);
    NSCharacterSet *plain = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    for (int pass = 0; pass < 4; pass++) {
        NSArray *ms = [frac matchesInString:s options:0 range:NSMakeRange(0, s.length)];
        if (!ms.count) break;
        for (NSTextCheckingResult *m in [ms reverseObjectEnumerator]) {
            NSMutableArray *parts = [NSMutableArray array];
            for (NSUInteger k = 1; k <= 2; k++) { NSString *x = [s substringWithRange:[m rangeAtIndex:k]]; [parts addObject:[x rangeOfCharacterFromSet:plain].location == NSNotFound ? x : [NSString stringWithFormat:@"(%@)", x]]; }
            [s replaceCharactersInRange:m.range withString:[parts componentsJoinedByString:@"/"]];
        }
    }
    NSRegularExpression *sqrt = CGXCachedRegex(@"\\\\sqrt\\{([^{}]*)\\}", 0);
    [sqrt replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"√($1)"];
    NSRegularExpression *wrap = CGXCachedRegex(@"\\\\(?:text|mathrm|mathbf|operatorname|textbf|mathit)\\{([^{}]*)\\}", 0);
    [wrap replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
    NSDictionary *map = @{@"\\times": @"×", @"\\cdot": @"·", @"\\div": @"÷", @"\\pm": @"±", @"\\approx": @"≈", @"\\neq": @"≠", @"\\ne": @"≠",
                          @"\\leq": @"≤", @"\\le": @"≤", @"\\geq": @"≥", @"\\ge": @"≥", @"\\infty": @"∞", @"\\to": @"→", @"\\rightarrow": @"→",
                          @"\\Rightarrow": @"⇒", @"\\leftarrow": @"←", @"\\sum": @"∑", @"\\prod": @"∏", @"\\int": @"∫", @"\\partial": @"∂",
                          @"\\alpha": @"α", @"\\beta": @"β", @"\\gamma": @"γ", @"\\delta": @"δ", @"\\Delta": @"Δ", @"\\epsilon": @"ε", @"\\theta": @"θ",
                          @"\\lambda": @"λ", @"\\mu": @"μ", @"\\pi": @"π", @"\\sigma": @"σ", @"\\Sigma": @"Σ", @"\\phi": @"φ", @"\\omega": @"ω", @"\\Omega": @"Ω",
                          @"\\%": @"%", @"\\,": @" ", @"\\;": @" ", @"\\quad": @"  ", @"\\left": @"", @"\\right": @"", @"\\{": @"{", @"\\}": @"}", @"\\$": @"$"};
    NSArray *keys = [[map allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return a.length > b.length ? NSOrderedAscending : a.length < b.length ? NSOrderedDescending : NSOrderedSame; }];
    for (NSString *k in keys) [s replaceOccurrencesOfString:k withString:map[k] options:0 range:NSMakeRange(0, s.length)];
    // Powers and indices: Unicode super- and subscripts when every character has one, else ^(…) / _(…).
    NSDictionary *sup = @{@"0": @"⁰", @"1": @"¹", @"2": @"²", @"3": @"³", @"4": @"⁴", @"5": @"⁵", @"6": @"⁶", @"7": @"⁷", @"8": @"⁸", @"9": @"⁹",
                          @"n": @"ⁿ", @"i": @"ⁱ", @"+": @"⁺", @"-": @"⁻", @"=": @"⁼", @"(": @"⁽", @")": @"⁾", @"x": @"ˣ", @"k": @"ᵏ", @"t": @"ᵗ"};
    NSDictionary *sub = @{@"0": @"₀", @"1": @"₁", @"2": @"₂", @"3": @"₃", @"4": @"₄", @"5": @"₅", @"6": @"₆", @"7": @"₇", @"8": @"₈", @"9": @"₉",
                          @"i": @"ᵢ", @"j": @"ⱼ", @"n": @"ₙ", @"k": @"ₖ", @"m": @"ₘ", @"a": @"ₐ", @"e": @"ₑ", @"o": @"ₒ", @"x": @"ₓ", @"t": @"ₜ",
                          @"+": @"₊", @"-": @"₋", @"=": @"₌", @"(": @"₍", @")": @"₎"};
    for (NSString *mark in @[@"^", @"_"]) {
        NSDictionary *map = [mark isEqual:@"^"] ? sup : sub;
        NSRegularExpression *re = CGXCachedRegex([NSString stringWithFormat:@"\\%@(?:\\{([^{}]*)\\}|([A-Za-z0-9+\\-]))", mark], 0);
        NSArray *ms = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
        for (NSTextCheckingResult *m in [ms reverseObjectEnumerator]) {
            NSRange r = [m rangeAtIndex:1].location != NSNotFound ? [m rangeAtIndex:1] : [m rangeAtIndex:2];
            NSString *body = [[s substringWithRange:r] stringByReplacingOccurrencesOfString:@" " withString:@""];
            NSMutableString *mapped = [NSMutableString string];
            for (NSUInteger k = 0; k < body.length && mapped; k++) { NSString *ch = map[[body substringWithRange:NSMakeRange(k, 1)]]; if (ch) [mapped appendString:ch]; else mapped = nil; }
            NSString *repl = mapped.length ? mapped : (body.length == 1 ? [mark stringByAppendingString:body] : [NSString stringWithFormat:@"%@(%@)", mark, body]);
            [s replaceCharactersInRange:m.range withString:repl];
        }
    }
    [s replaceOccurrencesOfString:@"{" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"}" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// A display formula opens with $$, \[ or the service's $begin:math:display$; returns its opener.
static NSString *CGXMDMathOpener(NSString *line) {
    NSString *t = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    for (NSString *o in @[@"$begin:math:display$", @"$$", @"\\["]) if ([t hasPrefix:o]) return o;
    return nil;
}
static NSAttributedString *CGXMDInlineDepth(NSString *src, NSDictionary *base, BOOL forceBold,NSUInteger depth,NSSet *citationURLs) {
    if(depth>8)return [[[NSAttributedString alloc]initWithString:CGXMarkdownUnescape(src) attributes:base]autorelease];
    UIFont *font = [base objectForKey:NSFontAttributeName];
    CGFloat size = font.pointSize;
    BOOL dark = [CGXTheme isDark];
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease];
    NSMutableString *run = [NSMutableString string];
    void (^flush)(void) = ^{
        if (!run.length) return;
        NSMutableDictionary *a = [[base mutableCopy] autorelease];
        if (forceBold) [a setObject:[UIFont boldSystemFontOfSize:size] forKey:NSFontAttributeName];
        [out appendAttributedString:[[[NSAttributedString alloc] initWithString:run attributes:a] autorelease]];
        [run setString:@""];
    };
    NSUInteger i = 0, n = src.length;
    while (i < n) {
        unichar c = [src characterAtIndex:i];
        NSRange rest = NSMakeRange(i + 1, n - i - 1);
        // Inline math: \( … \) and the service's $begin:math:text$ … $end:math:text$ placeholders.
        NSRange mathBody = NSMakeRange(NSNotFound, 0); NSUInteger mathEnd = 0;
        if (c == '\\' && i + 1 < n && [src characterAtIndex:i + 1] == '(') {
            NSRange e = [src rangeOfString:@"\\)" options:0 range:NSMakeRange(i + 2, n - i - 2)];
            if (e.location != NSNotFound) { mathBody = NSMakeRange(i + 2, e.location - i - 2); mathEnd = NSMaxRange(e); }
        } else if (c == '$' && [src rangeOfString:@"$begin:math:" options:NSAnchoredSearch range:NSMakeRange(i, n - i)].location == i) {
            NSRange opener = [src rangeOfString:@"$" options:0 range:NSMakeRange(i + 1, n - i - 1)];
            NSRange e = opener.location == NSNotFound ? opener : [src rangeOfString:@"$end:math:" options:0 range:NSMakeRange(NSMaxRange(opener), n - NSMaxRange(opener))];
            NSRange closer = e.location == NSNotFound ? e : [src rangeOfString:@"$" options:0 range:NSMakeRange(e.location + 1, n - e.location - 1)];
            if (closer.location != NSNotFound) { mathBody = NSMakeRange(NSMaxRange(opener), e.location - NSMaxRange(opener)); mathEnd = NSMaxRange(closer); }
        }
        if (mathBody.location != NSNotFound) {
            flush();
            NSMutableDictionary *a = [[base mutableCopy] autorelease];
            [a setObject:[UIFont italicSystemFontOfSize:size] forKey:NSFontAttributeName];
            [out appendAttributedString:[[[NSAttributedString alloc] initWithString:CGXMathReadableText([src substringWithRange:mathBody]) attributes:a] autorelease]];
            i = mathEnd; continue;
        }
        // "\" before ASCII punctuation: the character itself, never a delimiter (\. \, \* \_ \\ \`).
        if (c == '\\' && i + 1 < n && CGXMarkdownEscapable([src characterAtIndex:i + 1])) { [run appendFormat:@"%C", [src characterAtIndex:i + 1]]; i += 2; continue; }
        if (c == '`') {
            NSRange e = [src rangeOfString:@"`" options:0 range:rest];
            if (e.location != NSNotFound) {
                flush();
                NSMutableDictionary *a = [[base mutableCopy] autorelease];
                UIFont *mono = [UIFont fontWithName:@"Menlo-Regular" size:size - 3]; if (!mono) mono = [UIFont fontWithName:@"Courier" size:size - 2];
                [a setObject:mono forKey:NSFontAttributeName];
                [a setObject:CGXHex(dark ? 0x26352e : 0xedf2ef) forKey:NSBackgroundColorAttributeName];
                NSString *code = [src substringWithRange:NSMakeRange(i + 1, e.location - i - 1)];
                [out appendAttributedString:[[[NSAttributedString alloc] initWithString:code attributes:a] autorelease]];
                i = e.location + 1; continue;
            }
        }
        if (c == '~' && i + 1 < n && [src characterAtIndex:i + 1] == '~') {
            NSRange e = CGXMDClosing(src, @"~~", i+2);
            if (e.location != NSNotFound && e.location > i + 2) {
                flush();
                NSMutableDictionary *a = [[base mutableCopy] autorelease];
                [a setObject:[NSNumber numberWithInt:NSUnderlineStyleSingle] forKey:NSStrikethroughStyleAttributeName];
                [out appendAttributedString:CGXMDInlineDepth([src substringWithRange:NSMakeRange(i+2,e.location-i-2)],a,NO,depth+1,citationURLs)];
                i = e.location + 2; continue;
            }
        }
        if (c == '*' && i + 1 < n && [src characterAtIndex:i + 1] == '*') {
            NSRange e = CGXMDClosing(src, @"**", i+2);
            if (e.location != NSNotFound && e.location > i + 2) {
                flush();
                NSMutableDictionary *a = [[base mutableCopy] autorelease];
                [a setObject:[UIFont boldSystemFontOfSize:size] forKey:NSFontAttributeName];
                [out appendAttributedString:CGXMDInlineDepth([src substringWithRange:NSMakeRange(i+2,e.location-i-2)],a,NO,depth+1,citationURLs)];
                i = e.location + 2; continue;
            }
        }
        if (c == '*' && !(i + 1 < n && [src characterAtIndex:i + 1] == ' ')) {
            NSRange e = CGXMDClosing(src, @"*", i+1);
            if (e.location != NSNotFound && e.location > i + 1) {
                flush();
                NSMutableDictionary *a = [[base mutableCopy] autorelease];
                [a setObject:[UIFont italicSystemFontOfSize:size] forKey:NSFontAttributeName];
                [out appendAttributedString:CGXMDInlineDepth([src substringWithRange:NSMakeRange(i+1,e.location-i-1)],a,NO,depth+1,citationURLs)];
                i = e.location + 1; continue;
            }
        }
        if (c == '[') {
            NSRange mid = CGXMDClosing(src, @"](", i+1);
            NSRange end = mid.location == NSNotFound ? mid : CGXMarkdownFindUnescaped(src, @")", NSMakeRange(mid.location + 2, n - mid.location - 2));
            if (mid.location != NSNotFound && end.location != NSNotFound) {
                flush();
                NSMutableDictionary *a = [[base mutableCopy] autorelease];
                [a setObject:[UIFont boldSystemFontOfSize:size] forKey:NSFontAttributeName];
                [a setObject:(dark ? CGXHex(0x7fdcab) : CGXHex(0x1c7449)) forKey:NSForegroundColorAttributeName];
                [a setObject:[NSNumber numberWithInt:NSUnderlineStyleSingle] forKey:NSUnderlineStyleAttributeName];
                NSURL *url = CGXMDSafeURL(CGXMarkdownUnescape([src substringWithRange:NSMakeRange(mid.location + 2, end.location - mid.location - 2)]));
                if (url) [a setObject:url forKey:CGXMDLinkAttribute];
                [out appendAttributedString:CGXMDInlineDepth([src substringWithRange:NSMakeRange(i+1,mid.location-i-1)],a,NO,depth+1,citationURLs)];
                i = end.location + 1; continue;
            }
        }
        [run appendFormat:@"%C", c];
        i++;
    }
    flush();
    return out;
}

static NSAttributedString *CGXMDInline(NSString*src,NSDictionary*base,BOOL forceBold,NSSet *citationURLs){return CGXMDInlineDepth(src,base,forceBold,0,citationURLs);}

static CGFloat CGXMDTextHeight(NSAttributedString *s, CGFloat width) {
    if (!s.length) return 0;
    return ceil([s boundingRectWithSize:CGSizeMake(width, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height);
}

static NSArray *CGXMDLinksIn(NSAttributedString *s) {
    NSMutableArray *links = [NSMutableArray array];
    if (!s.length) return links;
    [s enumerateAttribute:CGXMDLinkAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        if (!value) return;
        NSString *title = [[s.string substringWithRange:range] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [links addObject:[NSDictionary dictionaryWithObjectsAndKeys:value, @"url", (title.length ? title : [value absoluteString]), @"title", nil]];
    }];
    return links;
}

static UILabel *CGXMDLabel(NSAttributedString *s) {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.numberOfLines = 0;
    l.lineBreakMode = NSLineBreakByWordWrapping;
    l.attributedText = s;
    if (CGXMDLinksIn(s).count) {
        l.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitLink;
        l.accessibilityHint = CGXKitL(@"Opens the link");
    }
    return l;
}

#pragma mark - Block views

// Text blocks (paragraphs, headings, lists, code) are plain containers with no
// drawing of their own: a view that implements -drawRect: gets a full-size bitmap
// even when it draws nothing, which doubled the memory of every answer and made
// the GPU blend an extra transparent layer under each label. Only rules, quotes
// and tables draw (CGXMDDrawnBlock). Heights are cached per width: measuring and
// laying out the same block used to run the text system twice per pass.
// _srcStart/_srcEnd: the source lines the block was parsed from ([start, end), end = the line the
// parser went on with), so a streaming answer reuses finished blocks (see -rebuild). _tail: the label
// the cursor would follow after this block (nil after code, tables, rules and figures). _frames: the
// label frames measured for _framesWidth, so laying out does not run the text system again.
@interface CGXMDBlock : UIView { @public CGXMDKind _kind; CGFloat _top, _bottom; NSMutableArray *_labels; NSArray *_rows; BOOL _ordered; CGFloat _cachedWidth, _cachedHeight;
    NSUInteger _srcStart, _srcEnd; UILabel *_tail; NSArray *_frames; CGFloat _framesWidth, _framesHeight; int _links; }
- (CGFloat)heightForWidth:(CGFloat)w;
@end
@interface CGXMDDrawnBlock : CGXMDBlock
@end

@implementation CGXMDBlock
- (id)initWithKind:(CGXMDKind)k { if ((self = [super initWithFrame:CGRectZero])) { _kind = k; _labels = [[NSMutableArray alloc] init]; _cachedWidth = -1; _framesWidth = -1; _srcEnd = NSNotFound; self.backgroundColor = [UIColor clearColor]; } return self; }
- (void)dealloc { [_labels release]; [_rows release]; [_frames release]; [super dealloc]; }
- (void)invalidateHeight { _cachedWidth = -1; _framesWidth = -1; }

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    if (_kind == CGXMDRule) return 9;
    if (_kind == CGXMDFigure) { // a drawn picture (```svg): its own width, its own aspect
        CGXSVGView *v = [_labels lastObject];
        CGFloat h = [v heightForWidth:w];
        if (apply) v.frame = CGRectMake(0, 0, [v preferredWidthForWidth:w], h);
        return h;
    }
    if (_kind == CGXMDCode) {
        CGXCodeBlockView *cb = [_labels lastObject];
        if (apply) cb.frame = CGRectMake(0, 0, w, self.bounds.size.height);
        return [cb heightForWidth:w];
    }
    if (_framesWidth == w && _frames) { // measured at this width already: place the labels, measure nothing
        if (apply) for (NSUInteger i = 0; i < _frames.count && i < _labels.count; i++) [[_labels objectAtIndex:i] setFrame:[[_frames objectAtIndex:i] CGRectValue]];
        return _framesHeight;
    }
    NSMutableArray *fr = [NSMutableArray arrayWithCapacity:_labels.count];
    CGFloat result;
    if (_kind == CGXMDList) {
        // Markers "10." and longer get a wider column instead of wrapping the dot.
        CGFloat mw = 18;
        for (NSUInteger i = 0; i + 1 < _labels.count; i += 2) mw = MAX(mw, ceil([[[_labels objectAtIndex:i] attributedText] size].width) + 1);
        CGFloat y = 0;
        for (NSUInteger i = 0; i + 1 < _labels.count; i += 2) {
            UILabel *mark = [_labels objectAtIndex:i], *text = [_labels objectAtIndex:i + 1];
            NSUInteger level = i / 2 < _rows.count ? [[_rows objectAtIndex:i / 2] unsignedIntegerValue] : 0; // nested items step in
            CGFloat x = MIN(level * 20.0, w / 3), tw = w - x - mw - 4;
            CGFloat h = CGXMDTextHeight(text.attributedText, tw);
            [fr addObject:[NSValue valueWithCGRect:CGRectMake(x, y, mw, CGXMDTextHeight(mark.attributedText, mw))]];
            [fr addObject:[NSValue valueWithCGRect:CGRectMake(x + mw + 4, y, tw, h)]];
            y += h + (i + 2 < _labels.count ? 4 : 0);
        }
        result = y;
    } else if (_kind == CGXMDQuote) {
        UILabel *l = [_labels lastObject];
        CGFloat h = CGXMDTextHeight(l.attributedText, w - 13);
        if (l) [fr addObject:[NSValue valueWithCGRect:CGRectMake(13, 2, w - 13, h)]];
        result = h + 4;
    } else {
        UILabel *l = [_labels lastObject];
        CGFloat h = CGXMDTextHeight(l.attributedText, w);
        if (l) [fr addObject:[NSValue valueWithCGRect:CGRectMake(0, 0, w, h)]];
        result = h;
    }
    if (fr.count == _labels.count) { [_frames release]; _frames = [fr copy]; _framesWidth = w; _framesHeight = result; }
    if (apply) for (NSUInteger i = 0; i < fr.count && i < _labels.count; i++) [[_labels objectAtIndex:i] setFrame:[[fr objectAtIndex:i] CGRectValue]];
    return result;
}
- (CGFloat)heightForWidth:(CGFloat)w {
    if (w != _cachedWidth) { _cachedHeight = [self layout:w apply:NO]; _cachedWidth = w; }
    return _cachedHeight;
}
- (void)layoutSubviews { [super layoutSubviews]; [self layout:self.bounds.size.width apply:YES]; }
@end

@implementation CGXMDDrawnBlock
- (id)initWithKind:(CGXMDKind)k { if ((self = [super initWithKind:k])) { self.opaque = NO; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (_kind == CGXMDRule) {
        CGContextSetFillColorWithColor(ctx, [CGXTheme cardStrokeColor].CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 4, self.bounds.size.width, 1 / UIScreen.mainScreen.scale));
    } else if (_kind == CGXMDQuote) {
        CGContextSetFillColorWithColor(ctx, CGXHex(0x8fcdb0).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 0, 3, self.bounds.size.height));
    }
}
@end

#pragma mark - Tables

// Tables keep the body font. Each column takes the width its text needs, up to a
// cap where it starts to wrap. When the columns fit, the table fills the answer;
// when they fit after wrapping the long ones, those wrap; otherwise the table keeps
// its widths and scrolls sideways inside the answer, with a fade on the cut edge.
@interface CGXMDTableGrid : UIView { @public NSArray *_rows, *_labels; NSArray *_cols; CGFloat _headerHeight; }
@end
@implementation CGXMDTableGrid
- (id)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)dealloc { [_rows release]; [_labels release]; [_cols release]; [super dealloc]; }
- (void)drawRect:(CGRect)rect {
    if (!_cols.count) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    BOOL dark = [CGXTheme isDark];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, w, _headerHeight), [NSArray arrayWithObjects:CGXHex(dark ? 0x2a3a33 : 0xf6f9f7), CGXHex(dark ? 0x22302a : 0xe4ebe7), nil], nil);
    CGContextSetStrokeColorWithColor(ctx, CGXHex(dark ? 0x2c3d35 : 0xcfd9d4).CGColor);
    CGContextSetLineWidth(ctx, 1);
    CGContextStrokeRect(ctx, CGRectMake(.5, .5, w - 1, h - 1));
    CGFloat x = 0;
    for (NSUInteger c = 0; c + 1 < _cols.count; c++) { x += [[_cols objectAtIndex:c] floatValue]; CGContextMoveToPoint(ctx, x + .5, 0); CGContextAddLineToPoint(ctx, x + .5, h); }
    NSUInteger li = 0;
    for (NSUInteger r = 0; r + 1 < _rows.count; r++) {
        li += [[_rows objectAtIndex:r] count];
        if (li >= _labels.count) break;
        CGFloat y = [[_labels objectAtIndex:li] frame].origin.y - 4 + .5;
        CGContextMoveToPoint(ctx, 0, y); CGContextAddLineToPoint(ctx, w, y);
    }
    CGContextStrokePath(ctx);
}
@end

static UIImage *CGXMDFadeImage(BOOL towardRight) {
    // Drawn once per theme and side (every table used to draw two on every rebuild).
    UIColor *card = [CGXTheme cardColor];
    NSString *key = [NSString stringWithFormat:@"md-table-fade-%d-%@", towardRight, card];
    return [CGXTheme imageForKey:key size:CGSizeMake(28, 1) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect rect) {
    (void)ctx; (void)rect; CGFloat w = 28;
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![card getRed:&r green:&g blue:&b alpha:&a]) { CGFloat white = 1; [card getWhite:&white alpha:&a]; r = g = b = white; }
    for (int i = 0; i < (int)w; i++) {
        CGFloat t = (i + .5) / w; t = towardRight ? t : 1 - t;
        [[UIColor colorWithRed:r green:g blue:b alpha:t * t * .95] setFill];
        UIRectFill(CGRectMake(i, 0, 1, 1));
    }
    }];
}

@interface CGXMDTableBlock : CGXMDBlock <UIScrollViewDelegate> { UIScrollView *_scroll; CGXMDTableGrid *_grid; UIImageView *_fadeLeft, *_fadeRight; NSArray *_natural; CGFloat _appliedWidth; }
- (void)addCell:(UILabel *)l;
@end
@implementation CGXMDTableBlock
- (id)initWithKind:(CGXMDKind)k {
    if ((self = [super initWithKind:k])) {
        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.showsVerticalScrollIndicator = NO; _scroll.scrollsToTop = NO; _scroll.directionalLockEnabled = YES;
        _scroll.backgroundColor = [UIColor clearColor]; _scroll.delegate = self;
        _scroll.indicatorStyle = [CGXTheme isDark] ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
        [self addSubview:_scroll];
        _grid = [[CGXMDTableGrid alloc] initWithFrame:CGRectZero];
        [_scroll addSubview:_grid];
        _fadeLeft = [[UIImageView alloc] initWithImage:CGXMDFadeImage(NO)]; _fadeRight = [[UIImageView alloc] initWithImage:CGXMDFadeImage(YES)];
        for (UIImageView *f in [NSArray arrayWithObjects:_fadeLeft, _fadeRight, nil]) { f.userInteractionEnabled = NO; f.hidden = YES; [self addSubview:f]; }
    }
    return self;
}
- (void)dealloc { _scroll.delegate = nil; [_scroll release]; [_grid release]; [_fadeLeft release]; [_fadeRight release]; [_natural release]; [super dealloc]; }
- (void)addCell:(UILabel *)l { [_grid addSubview:l]; [_labels addObject:l]; }
- (void)setRows:(NSArray *)rows { [_rows release]; _rows = [rows retain]; [_grid->_rows release]; _grid->_rows = [rows retain]; }

static CGFloat CGXMDTablePad = 12; // 6 pt either side of a cell's text

// Single-line width of each column, capped where long text should wrap instead.
- (NSArray *)natural {
    if (_natural) return _natural;
    NSUInteger cols = 0;
    for (NSArray *r in _rows) cols = MAX(cols, r.count);
    CGFloat cap = CGXIsPad() ? 300 : 210, *w = calloc(cols ? cols : 1, sizeof(CGFloat));
    NSUInteger li = 0;
    for (NSArray *r in _rows) {
        for (NSUInteger c = 0; c < r.count && li < _labels.count; c++, li++) {
            NSAttributedString *t = [[_labels objectAtIndex:li] attributedText];
            CGFloat tw = t.length ? ceil([t boundingRectWithSize:CGSizeMake(100000, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width) : 0;
            w[c] = MAX(w[c], MIN(cap, tw + CGXMDTablePad + 1));
        }
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger c = 0; c < cols; c++) [out addObject:[NSNumber numberWithFloat:MAX(w[c], 36)]];
    free(w);
    _natural = [out copy];
    return _natural;
}

- (NSArray *)columnsForWidth:(CGFloat)avail {
    NSArray *nat = [self natural];
    NSUInteger n = nat.count;
    CGFloat total = 0, floorSum = 0, slack = 0, floorCap = CGXIsPad() ? 120 : 96;
    for (NSNumber *v in nat) { CGFloat f = v.floatValue; total += f; floorSum += MIN(f, floorCap); slack += f - MIN(f, floorCap); }
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
    if (total <= avail) {           // fits: stretch every column in proportion
        for (NSNumber *v in nat) [out addObject:[NSNumber numberWithFloat:floor(v.floatValue * avail / total)]];
    } else if (floorSum <= avail && slack > 0) { // fits once the long columns wrap
        CGFloat extra = avail - floorSum;
        for (NSNumber *v in nat) { CGFloat f = MIN(v.floatValue, floorCap); [out addObject:[NSNumber numberWithFloat:floor(f + (v.floatValue - f) * extra / slack)]]; }
    } else return nat;               // too wide: keep the widths and scroll
    CGFloat used = 0; for (NSNumber *v in out) used += v.floatValue;
    if (n) [out replaceObjectAtIndex:n - 1 withObject:[NSNumber numberWithFloat:[[out lastObject] floatValue] + (avail - used)]];
    return out;
}

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    // Cells never change once the block is built: lay out (and redraw the grid) once per width.
    if (apply && w == _appliedWidth && _appliedWidth > 0) return [self heightForWidth:w];
    NSArray *cols = [self columnsForWidth:w];
    if (!cols.count) return 0;
    CGFloat y = 0, total = 0, header = 0;
    for (NSNumber *v in cols) total += v.floatValue;
    NSUInteger li = 0, ri = 0;
    for (NSArray *r in _rows) {
        CGFloat rh = 0;
        for (NSUInteger c = 0; c < r.count && li + c < _labels.count; c++) rh = MAX(rh, CGXMDTextHeight([[_labels objectAtIndex:li + c] attributedText], [[cols objectAtIndex:c] floatValue] - CGXMDTablePad));
        rh += 8;
        CGFloat x = 0;
        for (NSUInteger c = 0; c < r.count && li + c < _labels.count; c++) {
            CGFloat cw = [[cols objectAtIndex:c] floatValue];
            if (apply) [[_labels objectAtIndex:li + c] setFrame:CGRectMake(x + 6, y + 4, cw - CGXMDTablePad, rh - 8)];
            x += cw;
        }
        li += r.count; y += rh;
        if (ri++ == 0) header = y;
    }
    CGFloat h = y + 1;
    if (apply) {
        [_grid->_labels release]; _grid->_labels = [_labels copy];
        [_grid->_cols release]; _grid->_cols = [cols retain];
        _grid->_headerHeight = header;
        _scroll.frame = CGRectMake(0, 0, w, h);
        _grid.frame = CGRectMake(0, 0, total, h);
        _scroll.contentSize = CGSizeMake(total, h);
        if (_scroll.contentOffset.x > MAX(0, total - w)) _scroll.contentOffset = CGPointMake(MAX(0, total - w), 0);
        _fadeLeft.frame = CGRectMake(0, 1, 28, h - 2); _fadeRight.frame = CGRectMake(w - 28, 1, 28, h - 2);
        [_grid setNeedsDisplay];
        [self updateFades];
        _appliedWidth = w;
    }
    return h;
}
- (void)updateFades {
    CGFloat x = _scroll.contentOffset.x, max = _scroll.contentSize.width - _scroll.bounds.size.width;
    _fadeLeft.hidden = x <= 1;
    _fadeRight.hidden = max <= 1 || x >= max - 1;
}
- (void)scrollViewDidScroll:(UIScrollView *)s { [self updateFades]; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window && _scroll.contentSize.width > _scroll.bounds.size.width + 1) [_scroll flashScrollIndicators]; }
@end

#pragma mark - View

@interface CGXMarkdownView () <UIActionSheetDelegate> { NSString *_markdown; NSMutableArray *_blocks; UILabel *_cursorLabel; NSAttributedString *_cursorBase; CGXInkFade *_ink; NSUInteger _inkPainted; NSTimer *_inkTimer; NSArray *_choice; UITapGestureRecognizer *_tap; BOOL _dying; CGFloat _cachedWidth, _cachedHeight; NSArray *_lines; NSString *_env; }
@end

@implementation CGXMarkdownView
@synthesize citationURLs = _citationURLs;
@synthesize copyCodeEnabled = _copyCodeEnabled, showsCursor = _showsCursor, cursorOn = _cursorOn, codeDelegate = _codeDelegate, linkDelegate = _linkDelegate;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _blocks = [[NSMutableArray alloc] init];
        _cursorOn = YES;
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        _tap.enabled = NO;
        [self addGestureRecognizer:_tap];
    }
    return self;
}
- (void)dealloc { [_citationURLs release]; _dying = YES; [_tap removeTarget:self action:NULL]; [self removeGestureRecognizer:_tap]; [_tap release]; [_markdown release]; [_blocks release]; [_cursorBase release]; [_ink release]; [_choice release]; [_lines release]; [_env release]; [super dealloc]; }

#pragma mark - Links

- (NSArray *)links {
    NSMutableArray *all = [NSMutableArray array];
    for (CGXMDBlock *b in _blocks) for (id l in b->_labels) if ([l isKindOfClass:[UILabel class]]) [all addObjectsFromArray:CGXMDLinksIn([(UILabel *)l attributedText])];
    return all;
}

- (void)setLinkDelegate:(id<CGXMarkdownViewDelegate>)d { _linkDelegate = d; [self updateTap]; }
// Whether any label has a link; remembered per block (a block's links never change once built).
- (BOOL)hasLinks {
    for (CGXMDBlock *b in _blocks) {
        if (!b->_links) {
            b->_links = 1;
            for (id l in b->_labels) if ([l isKindOfClass:[UILabel class]] && CGXMDLinksIn([(UILabel *)l attributedText]).count) { b->_links = 2; break; }
        }
        if (b->_links == 2) return YES;
    }
    return NO;
}
- (void)updateTap { _tap.enabled = _linkDelegate != nil && [self hasLinks]; }

- (void)selectLink:(NSDictionary *)link {
    if ([_linkDelegate respondsToSelector:@selector(markdownView:didSelectLinkURL:title:)]) [_linkDelegate markdownView:self didSelectLinkURL:[link objectForKey:@"url"] title:[link objectForKey:@"title"]];
}

- (void)tapped:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    // The label under the finger (paragraph, list item, quote, heading or table cell).
    UILabel *hit = nil;
    for (CGXMDBlock *b in _blocks) {
        if (!CGRectContainsPoint(b.frame, [g locationInView:self])) continue;
        CGPoint p = [g locationInView:b];
        CGFloat best = 10000;
        for (id l in b->_labels) {
            if (![l isKindOfClass:[UILabel class]]) continue;
            CGRect f = CGRectInset([b convertRect:[(UILabel *)l bounds] fromView:l], -4, -6); // table cells sit in a scroll view
            if (CGRectContainsPoint(f, p)) { hit = l; break; }
            CGFloat d = fabs(CGRectGetMidY(f) - p.y);
            if (d < best && p.y >= f.origin.y - 6 && p.y <= CGRectGetMaxY(f) + 6) { best = d; hit = l; }
        }
        break;
    }
    NSArray *links = hit ? CGXMDLinksIn(hit.attributedText) : nil;
    if (!links.count) return;
    if (links.count == 1) { [self selectLink:[links objectAtIndex:0]]; return; }
    [_choice release]; _choice = [links copy];
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Links") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    for (NSDictionary *l in links) [sheet addButtonWithTitle:[l objectForKey:@"title"]];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:CGXKitL(@"Cancel")];
    [sheet showInView:self.window ? self.window : self];
}

- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)index {
    if (index != sheet.cancelButtonIndex && index >= 0 && (NSUInteger)index < _choice.count) [self selectLink:[_choice objectAtIndex:(NSUInteger)index]];
    [_choice release]; _choice = nil;
}

- (NSString *)markdown { return _markdown; }
- (void)setMarkdown:(NSString *)md { if ([md isEqualToString:_markdown]) return; [_markdown release]; _markdown = [md copy]; [self rebuildReusing:YES]; }
- (void)setCopyCodeEnabled:(BOOL)v { if (v == _copyCodeEnabled) return; _copyCodeEnabled = v; [self rebuild]; }
- (void)setShowsCursor:(BOOL)v { if (v == _showsCursor) return; _showsCursor = v; if (!v) [self stopInk]; [self rebuildReusing:YES]; }
- (void)setCursorOn:(BOOL)v { if (v == _cursorOn) return; _cursorOn = v; [self paintCursorLabel]; } // same glyph, another colour: no new size

+ (NSString *)plainTextFromMarkdown:(NSString *)md { return CGXMarkdownPlainText(md); }

+ (NSString *)readableTextFromMarkdown:(NSString *)md { return CGXMarkdownReadableText(md); }

- (CGXMDBlock *)addBlock:(CGXMDKind)kind top:(CGFloat)top bottom:(CGFloat)bottom {
    BOOL draws = kind == CGXMDRule || kind == CGXMDQuote;
    Class cls = kind == CGXMDTable ? [CGXMDTableBlock class] : draws ? [CGXMDDrawnBlock class] : [CGXMDBlock class];
    CGXMDBlock *b = [[[cls alloc] initWithKind:kind] autorelease];
    b->_top = top; b->_bottom = bottom;
    [self addSubview:b];
    [_blocks addObject:b];
    return b;
}

- (void)setCitationURLs:(NSSet *)urls { if ([_citationURLs isEqual:urls]) return; [_citationURLs release]; _citationURLs = [urls copy]; [self rebuild]; }
- (void)reload { [self rebuild]; }

#ifdef CGX_PERF_PROBE
extern void CGXPerfProbeSample(NSString *key, double seconds);
#endif
- (void)rebuild { [self rebuildReusing:NO]; }
- (void)rebuildReusing:(BOOL)reuse {
#ifdef CGX_PERF_PROBE
    CFAbsoluteTime perf0 = CFAbsoluteTimeGetCurrent(); [self parseReusing:reuse]; CGXPerfProbeSample(reuse ? @"mdRebuild" : @"mdRebuildFull", CFAbsoluteTimeGetCurrent() - perf0);
#else
    [self parseReusing:reuse];
#endif
}

// Blocks created since `from` that have no source range yet get [start, end).
static void CGXMDMarkSource(NSArray *blocks, NSUInteger from, NSUInteger start, NSUInteger end) {
    for (NSUInteger k = from; k < blocks.count; k++) { CGXMDBlock *b = [blocks objectAtIndex:k]; if (b->_srcEnd == NSNotFound) { b->_srcStart = start; b->_srcEnd = end; } }
}

// A streaming answer grows at its end, so the blocks before the last one or two do not change.
// With reuse, finished blocks whose source lines are unchanged are kept as they are (labels,
// code views, measured heights) and parsing resumes after them: a stream tick costs the tail of
// the answer, not all of it. A block is kept only if its own lines, the line that ended it and
// the line after that (a list looks one line ahead) are all unchanged; a block that ran to the
// end of the text (a paragraph still being written, an unclosed fence) is always parsed again.
// Anything else (theme, fonts, citations, code copying) rebuilds everything.
- (void)parseReusing:(BOOL)reuse {
    _cachedWidth = -1;
    UIFont *body = [CGXTheme bodyFont];
    CGFloat size = body.pointSize, lh = [CGXTheme bodyLineHeight:YES];
    BOOL dark = [CGXTheme isDark];
    UIColor *ink = [CGXTheme answerTextColor];
    NSDictionary *base = CGXMDBase(body, ink, lh);
    NSArray *lines = [CGXDisplayText(_markdown ? _markdown : @"") componentsSeparatedByString:@"\n"];
    NSString *env = [NSString stringWithFormat:@"%@|%g|%g|%d|%@|%d|%p|%p", body.fontName, size, lh, dark, ink, _copyCodeEnabled, _citationURLs, _codeDelegate];
    NSUInteger keep = 0;
    if (reuse && _lines && [env isEqualToString:_env]) {
        NSUInteger same = 0, n = MIN(lines.count, _lines.count);
        while (same < n && [[lines objectAtIndex:same] isEqualToString:[_lines objectAtIndex:same]]) same++;
        while (keep < _blocks.count) { CGXMDBlock *b = [_blocks objectAtIndex:keep]; if (b->_srcEnd == NSNotFound || b->_srcEnd + 1 >= same) break; keep++; }
    }
    // The cursor's label may sit in a kept block: give it back its plain text first.
    if (_cursorLabel && _cursorBase) for (NSUInteger k = 0; k < keep; k++) { CGXMDBlock *b = [_blocks objectAtIndex:k]; if ([b->_labels containsObject:_cursorLabel]) { _cursorLabel.attributedText = _cursorBase; [b invalidateHeight]; break; } }
    for (NSUInteger k = keep; k < _blocks.count; k++) [[_blocks objectAtIndex:k] removeFromSuperview];
    [_blocks removeObjectsInRange:NSMakeRange(keep, _blocks.count - keep)];
    _cursorLabel = nil;
    [_cursorBase release]; _cursorBase = nil;
    [_lines release]; _lines = [lines retain];
    [_env release]; _env = [env copy];
    NSMutableArray *para = [NSMutableArray array];
    NSUInteger paraStart = 0;
    CGXMDBlock *lastKept = keep ? [_blocks objectAtIndex:keep - 1] : nil;
    UILabel *lastText = lastKept ? lastKept->_tail : nil;
    NSInteger codeBlocks = 0; // blockIndex: position among non-empty fences (content.copyCode)
    for (CGXMDBlock *b in _blocks) if (b->_kind == CGXMDCode && [(CGXCodeBlockView *)[b->_labels lastObject] blockIndex] >= 0) codeBlocks++;
    NSRegularExpression *listRe = CGXCachedRegex(@"^([ \\t]*)([-*+]|(\\d{1,9})[.)])[ \\t]+", 0);
    NSUInteger i = lastKept ? lastKept->_srcEnd : 0, markFrom = _blocks.count, markStart = i;
    while (YES) {
        CGXMDMarkSource(_blocks, markFrom, markStart, i); // what the previous pass made
        NSString *l = i < lines.count ? [lines objectAtIndex:i] : nil;
        BOOL isList = l && [listRe firstMatchInString:l options:0 range:NSMakeRange(0, l.length)] != nil;
        BOOL special = !l || CGXMDMathOpener(l) || CGXMarkdownIsRule(l) || [l hasPrefix:@"```"] || CGXMDHeadingLevel(l) || [l hasPrefix:@">"] || isList || [l hasPrefix:@"|"] || ![l stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length;
        if (special && para.count) {
            // A huge paragraph is cut into several labels (GPU texture limit on iPhone 5).
            NSArray *chunks = [CGXTextStackView chunksOfAttributedString:CGXMDInline([para componentsJoinedByString:@" "], base, NO, _citationURLs)];
            NSUInteger first = _blocks.count;
            for (NSUInteger c = 0; c < chunks.count; c++) {
                CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:(c + 1 == chunks.count ? 9 : 0)];
                UILabel *lab = CGXMDLabel([chunks objectAtIndex:c]);
                [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab; b->_tail = lab;
            }
            CGXMDMarkSource(_blocks, first, paraStart, i);
            [para removeAllObjects];
        }
        if (!l) break;
        markFrom = _blocks.count; markStart = i;
        if (CGXMarkdownIsRule(l)) { [self addBlock:CGXMDRule top:2 bottom:9]; lastText = nil; i++; continue; }
        if (CGXMDMathOpener(l)) {
            // Display math: centred, as readable text, up to its closing mark (or the end while it streams).
            NSString *opener = CGXMDMathOpener(l);
            NSString *closer = [opener isEqual:@"$$"] ? @"$$" : [opener isEqual:@"\\["] ? @"\\]" : @"$end:math:display$";
            NSString *t = [l stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableString *tex = [NSMutableString stringWithString:[t substringFromIndex:opener.length]];
            NSRange end = [tex rangeOfString:closer];
            i++;
            for (NSUInteger extra = 0; end.location == NSNotFound && i < lines.count && extra < 80; extra++, i++) { [tex appendFormat:@"\n%@", [lines objectAtIndex:i]]; end = [tex rangeOfString:closer]; }
            if (end.location != NSNotFound) [tex deleteCharactersInRange:NSMakeRange(end.location, tex.length - end.location)];
            NSString *shown = CGXMathReadableText(tex);
            if (shown.length) {
                NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
                ps.alignment = NSTextAlignmentCenter; ps.minimumLineHeight = lh + 2; ps.maximumLineHeight = lh + 2;
                NSDictionary *ma = @{NSFontAttributeName: [UIFont italicSystemFontOfSize:size + 1], NSForegroundColorAttributeName: ink, NSParagraphStyleAttributeName: ps};
                CGXMDBlock *b = [self addBlock:CGXMDPara top:2 bottom:10];
                UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:shown attributes:ma] autorelease]);
                [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab; b->_tail = lab;
            }
            continue;
        }
        if ([l hasPrefix:@"```"]) {
            NSString *lang = [[l substringFromIndex:3] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *code = [NSMutableArray array];
            i++;
            while (i < lines.count && ![[lines objectAtIndex:i] hasPrefix:@"```"]) { [code addObject:[lines objectAtIndex:i]]; i++; }
            i++;
            // An SVG picture is drawn, not listed; one it cannot read stays code.
            NSString *body = [code componentsJoinedByString:@"\n"];
            BOOL svgish = [lang caseInsensitiveCompare:@"svg"] == NSOrderedSame || (([lang caseInsensitiveCompare:@"xml"] == NSOrderedSame || [lang caseInsensitiveCompare:@"html"] == NSOrderedSame || !lang.length) && [[body stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] hasPrefix:@"<svg"]);
            CGXSVGView *picture = svgish && i <= lines.count ? [CGXSVGView viewWithSVG:body] : nil;
            if (picture) {
                CGXMDBlock *b = [self addBlock:CGXMDFigure top:4 bottom:12];
                [b addSubview:picture]; [b->_labels addObject:picture];
                lastText = nil;
                continue;
            }
            CGXCodeBlockView *cb = [[[CGXCodeBlockView alloc] initWithCode:body language:lang] autorelease];
            cb.copyEnabled = _copyCodeEnabled;
            cb.delegate = _codeDelegate;
            cb.blockIndex = cb.code.length ? codeBlocks++ : -1;
            CGXMDBlock *b = [self addBlock:CGXMDCode top:2 bottom:10];
            [b addSubview:cb]; [b->_labels addObject:cb];
            lastText = nil;
            continue;
        }
        if (CGXMDHeadingLevel(l)) {
            // # and ## are section titles (# a step larger); ### and deeper are run-in headings.
            NSUInteger level = CGXMDHeadingLevel(l);
            BOOL h2 = level <= 2;
            NSDictionary *hb = level == 1 ? CGXMDBase([UIFont boldSystemFontOfSize:size + 5], ink, lh + 5) : h2 ? CGXMDBase([UIFont boldSystemFontOfSize:size + 3], ink, lh + 2) : CGXMDBase([UIFont boldSystemFontOfSize:(level == 3 ? size : size - 1)], (dark ? ink : CGXHex(0x2c3d35)), lh - 1);
            CGXMDBlock *b = [self addBlock:(h2 ? CGXMDHeading2 : CGXMDHeading3) top:(h2 ? 4 : 12) bottom:(h2 ? 8 : 6)];
            NSString *title = [l substringFromIndex:level + 1];
            NSRegularExpression *closing = CGXCachedRegex(@"[ \\t]+#+[ \\t]*$", 0);
            title = [closing stringByReplacingMatchesInString:title options:0 range:NSMakeRange(0, title.length) withTemplate:@""];
            UILabel *lab = CGXMDLabel(CGXMDInline(title, hb, YES, _citationURLs));
            [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab; b->_tail = lab;
            i++; continue;
        }
        if ([l hasPrefix:@">"]) {
            // Consecutive "> " lines are one quote; a bare ">" separates its paragraphs.
            NSMutableArray *paras = [NSMutableArray array]; NSMutableArray *cur = [NSMutableArray array];
            while (i < lines.count && [[lines objectAtIndex:i] hasPrefix:@">"]) {
                NSString *q = [[[lines objectAtIndex:i] substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (q.length) [cur addObject:q]; else if (cur.count) { [paras addObject:[cur componentsJoinedByString:@" "]]; [cur removeAllObjects]; }
                i++;
            }
            if (cur.count) [paras addObject:[cur componentsJoinedByString:@" "]];
            if (!paras.count) continue;
            NSMutableDictionary *qb = [[CGXMDBase([UIFont italicSystemFontOfSize:size], (dark ? CGXHex(0xb8c9c0) : CGXHex(0x3f5249)), lh) mutableCopy] autorelease];
            CGXMDBlock *b = [self addBlock:CGXMDQuote top:0 bottom:9];
            UILabel *lab = CGXMDLabel(CGXMDInline([paras componentsJoinedByString:@"\n"], qb, NO, _citationURLs));
            [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab; b->_tail = lab;
            continue;
        }
        if (isList) {
            // Items nest by indentation (up to four levels); an indented line under an item
            // continues it; a blank line keeps the list going when the list goes on after it.
            CGXMDBlock *b = [self addBlock:CGXMDList top:0 bottom:9];
            NSMutableArray *indents = [NSMutableArray array], *levels = [NSMutableArray array], *texts = [NSMutableArray array], *marks = [NSMutableArray array];
            NSUInteger counters[8] = {0};
            BOOL topNumbered = NO;
            while (i < lines.count) {
                NSString *li = [lines objectAtIndex:i];
                NSTextCheckingResult *m = [listRe firstMatchInString:li options:0 range:NSMakeRange(0, li.length)];
                BOOL blank = ![li stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length;
                if (!m) {
                    if (blank) {
                        NSString *next = i + 1 < lines.count ? [lines objectAtIndex:i + 1] : nil;
                        if (next && ([listRe firstMatchInString:next options:0 range:NSMakeRange(0, next.length)] || ([next hasPrefix:@"  "] && texts.count))) { i++; continue; }
                        break;
                    }
                    if (([li hasPrefix:@" "] || [li hasPrefix:@"\t"]) && texts.count && !CGXMarkdownIsRule(li)) { // continuation of the last item
                        NSString *more = [li stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                        if ([more hasPrefix:@"```"] || [more hasPrefix:@"|"]) break;
                        [texts replaceObjectAtIndex:texts.count - 1 withObject:[[texts lastObject] stringByAppendingFormat:@" %@", more]];
                        i++; continue;
                    }
                    break;
                }
                NSString *lead = [li substringWithRange:[m rangeAtIndex:1]];
                BOOL numbered = [m rangeAtIndex:3].location != NSNotFound;
                if (!lead.length && texts.count && numbered != topNumbered) break; // "1." after "•" starts a new list
                if (!lead.length) topNumbered = numbered;
                NSUInteger indent = [[lead stringByReplacingOccurrencesOfString:@"\t" withString:@"    "] length];
                while (indents.count && indent < [[indents lastObject] unsignedIntegerValue]) [indents removeLastObject];
                if (!indents.count || indent > [[indents lastObject] unsignedIntegerValue] + 1) [indents addObject:[NSNumber numberWithUnsignedInteger:indent]];
                NSUInteger level = MIN(indents.count - 1, (NSUInteger)3);
                for (NSUInteger k = level + 1; k < 8; k++) counters[k] = 0;
                NSString *mark;
                if ([m rangeAtIndex:3].location != NSNotFound) {
                    NSUInteger written = (NSUInteger)[[li substringWithRange:[m rangeAtIndex:3]] longLongValue];
                    counters[level] = counters[level] ? counters[level] + 1 : written; // a list starts at its first number
                    mark = [NSString stringWithFormat:@"%lu.", (unsigned long)counters[level]];
                } else mark = level == 0 ? @"•" : level == 1 ? @"◦" : @"–"; // "▪" draws as an emoji on iOS 6
                [levels addObject:[NSNumber numberWithUnsignedInteger:level]];
                [marks addObject:mark];
                [texts addObject:[li substringFromIndex:m.range.length]];
                i++;
            }
            b->_rows = [levels copy];
            for (NSUInteger k = 0; k < texts.count; k++) {
                UILabel *ml = CGXMDLabel([[[NSAttributedString alloc] initWithString:[marks objectAtIndex:k] attributes:base] autorelease]);
                ml.textAlignment = NSTextAlignmentRight;
                UILabel *tl = CGXMDLabel(CGXMDInline([texts objectAtIndex:k], base, NO, _citationURLs));
                [b addSubview:ml]; [b addSubview:tl]; [b->_labels addObject:ml]; [b->_labels addObject:tl];
                lastText = tl; b->_tail = tl;
            }
            continue;
        }
        if ([l hasPrefix:@"|"]) {
            NSMutableArray *rows = [NSMutableArray array];
            NSRegularExpression *sep = CGXCachedRegex(@"^\\|[-| :]+\\|$", 0);
            while (i < lines.count && [[lines objectAtIndex:i] hasPrefix:@"|"]) {
                NSString *r = [[lines objectAtIndex:i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                i++;
                if ([sep firstMatchInString:r options:0 range:NSMakeRange(0, r.length)]) continue;
                NSString *inner = [r substringWithRange:NSMakeRange(1, MAX((NSInteger)r.length - 2, 0))];
                NSMutableArray *cells = [NSMutableArray array];
                for (NSString *c in [inner componentsSeparatedByString:@"|"]) [cells addObject:[c stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
                [rows addObject:cells];
            }
            CGXMDTableBlock *b = (CGXMDTableBlock *)[self addBlock:CGXMDTable top:2 bottom:10];
            [b setRows:rows];
            NSUInteger r = 0;
            for (NSArray *row in rows) {
                for (NSString *c in row) [b addCell:CGXMDLabel(CGXMDInline(c, base, r == 0, _citationURLs))];
                r++;
            }
            lastText = nil;
            continue;
        }
        if (![l stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length) { i++; continue; }
        if (!para.count) paraStart = i;
        [para addObject:l];
        i++;
    }
    if (_showsCursor) {
        if (!lastText || ![[_blocks lastObject] isKindOfClass:[CGXMDBlock class]] || ((CGXMDBlock *)[_blocks lastObject])->_kind == CGXMDCode || ((CGXMDBlock *)[_blocks lastObject])->_kind == CGXMDTable) {
            CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:0];
            UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:@"" attributes:base] autorelease]);
            [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab;
        }
        _cursorLabel = lastText;
        _cursorBase = [lastText.attributedText retain];
        if (!_ink) _ink = [[CGXInkFade alloc] init];
        [_ink noteText:_cursorBase.string];
        [self applyCursor];
        [self updateInkTimer];
    }
    [self updateTap];
    [self setNeedsLayout];
}

// Streaming text arrives like ink: the piece that came last fades in (CGXInkFade).
// Only the cursor's label grows, so only it is recoloured, at most 20 times a second and
// only when a fading piece reached its next alpha step; the timer stops as soon as nothing fades.
- (void)updateInkTimer {
    BOOL want = _showsCursor && _cursorLabel && self.window && [_ink isFading];
    if (want && !_inkTimer) _inkTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 20 target:self selector:@selector(inkTick) userInfo:nil repeats:YES];
    else if (!want && _inkTimer) { [_inkTimer invalidate]; _inkTimer = nil; }
}
- (void)stopInk { [_ink reset]; [_inkTimer invalidate]; _inkTimer = nil; if (_cursorLabel && _cursorBase && !_dying) [self paintCursorLabel]; }
// The moving pieces are placed once the cursor's label has its frame (the label is new on
// every stream tick; the pieces live on this view and outlast it).
- (void)showInk {
    if (!_ink || !_cursorLabel || !_showsCursor) return;
    [_cursorLabel.superview layoutIfNeeded];
    [_ink showInLabel:_cursorLabel host:self];
}
- (void)inkTick {
    if (_ink && [_ink signature] == _inkPainted) { [self updateInkTimer]; return; }
#ifdef CGX_PERF_PROBE
    CFAbsoluteTime perf0 = CFAbsoluteTimeGetCurrent(); [self paintCursorLabel]; [_cursorLabel.superview layoutIfNeeded]; CGXPerfProbeSample(@"inkPaint", CFAbsoluteTimeGetCurrent() - perf0);
#else
    [self paintCursorLabel];
#endif
    [self showInk];
    [self updateInkTimer];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (!self.window) [self stopInk]; }

- (void)paintCursorLabel {
    if (!_cursorLabel || !_cursorBase) return;
    _inkPainted = _ink ? [_ink signature] : 0;
    NSMutableAttributedString *s = [[_cursorBase mutableCopy] autorelease];
    NSDictionary *a = CGXMDBase([CGXTheme bodyFont], (_cursorOn ? CGXHex(0x2fae6c) : [UIColor clearColor]), [CGXTheme bodyLineHeight:YES]);
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"▌" attributes:a] autorelease]];
    _cursorLabel.attributedText = _ink ? [_ink hide:s] : s;
}

- (void)applyCursor {
    if (!_cursorLabel || !_cursorBase) return;
    [self paintCursorLabel];
    for (CGXMDBlock *b in _blocks) if ([b->_labels containsObject:_cursorLabel]) [b invalidateHeight];
    _cachedWidth = -1;
}

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 0;
    for (NSUInteger i = 0; i < _blocks.count; i++) {
        CGXMDBlock *b = [_blocks objectAtIndex:i];
        BOOL last = i + 1 == _blocks.count;
        if (b->_kind == CGXMDCode) {
            CGXCodeBlockView *cb = [b->_labels lastObject];
            CGFloat h = [cb heightForWidth:w + 8];
            y += b->_top;
            if (apply) { b.frame = CGRectMake(-4, y, w + 8, h); cb.frame = b.bounds; [b setNeedsLayout]; }
            y += h + (last ? 0 : b->_bottom);
            continue;
        }
        if (i > 0 || b->_kind == CGXMDHeading3) y += (i == 0 ? 0 : b->_top);
        CGFloat h = [b heightForWidth:w];
        if (apply) { CGRect f = CGRectMake(0, y, w, h); if (!CGRectEqualToRect(b.frame, f)) b.frame = f; [b setNeedsLayout]; }
        y += h + (last ? 0 : b->_bottom);
    }
    return y;
}
- (CGFloat)heightForWidth:(CGFloat)width {
    if (width != _cachedWidth) { _cachedHeight = [self layout:width apply:NO]; _cachedWidth = width; }
    return _cachedHeight;
}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }
- (void)layoutSubviews { [super layoutSubviews]; if (_dying) return; [self layout:self.bounds.size.width apply:YES]; [self showInk]; }
@end
