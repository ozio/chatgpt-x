#import "CGXFollowUpListView.h"
#import "CGXGlyph.h"
#import "CGXTheme.h"

static const CGFloat CGXFollowUpGlyph = 18, CGXFollowUpGap = 8, CGXFollowUpPad = 10, CGXFollowUpMinRow = 44;
static const NSUInteger CGXFollowUpMaxLines = 3;

// Lines of `text` in `font` within `width`: words wrap, a word longer than a line breaks
// by characters, and text past the last line ends the last one with "…".
static NSArray *CGXFollowUpLines(NSString *text, UIFont *font, CGFloat width) {
    NSMutableArray *lines = [NSMutableArray array]; NSMutableString *line = [NSMutableString string];
    NSArray *words = [text componentsSeparatedByString:@" "]; BOOL cut = NO;
    for (NSUInteger w = 0; w < words.count && !cut; w++) {
        NSString *word = words[w]; if (!word.length) continue;
        NSString *joined = line.length ? [NSString stringWithFormat:@"%@ %@", line, word] : word;
        if ([joined sizeWithFont:font].width <= width) { [line setString:joined]; continue; }
        if (line.length) { [lines addObject:[[line copy] autorelease]]; [line setString:@""]; if (lines.count == CGXFollowUpMaxLines) { cut = YES; break; } }
        // The word alone, broken by characters while it is wider than the line.
        while ([word sizeWithFont:font].width > width && word.length > 1) {
            NSUInteger n = word.length - 1; while (n > 1 && [[word substringToIndex:n] sizeWithFont:font].width > width) n--;
            [lines addObject:[word substringToIndex:n]]; word = [word substringFromIndex:n];
            if (lines.count == CGXFollowUpMaxLines) { cut = YES; break; }
        }
        if (!cut) [line setString:word];
    }
    if (!cut && line.length) [lines addObject:[[line copy] autorelease]];
    else if (cut && lines.count) {
        NSString *last = lines.lastObject;
        while (last.length && [[last stringByAppendingString:@"…"] sizeWithFont:font].width > width) last = [last substringToIndex:last.length - 1];
        [lines replaceObjectAtIndex:lines.count - 1 withObject:[[last stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] stringByAppendingString:@"…"]];
    }
    return lines;
}

@interface CGXFollowUpRow : UIControl { NSString *_text; NSArray *_lines; CGFloat _lineWidth; }
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) BOOL active;
@end

@implementation CGXFollowUpRow
@synthesize text = _text, active = _active;
+ (UIFont *)font { return [CGXTheme bodyFont]; }
+ (CGFloat)lineHeight { return ceil([self font].lineHeight) + 2; }
+ (CGFloat)textWidthFor:(CGFloat)width { return MAX(40, width - CGXFollowUpGlyph - CGXFollowUpGap - 4); }
+ (CGFloat)heightForText:(NSString *)text width:(CGFloat)width {
    NSUInteger n = MAX((NSUInteger)1, CGXFollowUpLines(text ?: @"", [self font], [self textWidthFor:width]).count);
    return MAX(CGXFollowUpMinRow, n * [self lineHeight] + 2 * CGXFollowUpPad);
}
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; self.isAccessibilityElement = YES; }
    return self;
}
- (void)dealloc { [_text release]; [_lines release]; [super dealloc]; }
- (void)setText:(NSString *)t { [_text release]; _text = [t copy]; [_lines release]; _lines = nil; self.accessibilityLabel = t; [self setNeedsDisplay]; }
- (void)setActive:(BOOL)a { _active = a; self.enabled = a; [self setNeedsDisplay]; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; [self setNeedsDisplay]; }
- (void)layoutSubviews { [super layoutSubviews]; [_lines release]; _lines = nil; [self setNeedsDisplay]; }
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitButton | (_active ? 0 : UIAccessibilityTraitNotEnabled); }
- (NSString *)accessibilityHint { return _active ? CGXKitL(@"Puts this question in the message field") : CGXKitL(@"Available in the latest answer"); }
- (void)drawRect:(CGRect)rect {
    (void)rect; CGContextRef ctx = UIGraphicsGetCurrentContext(); CGRect b = self.bounds; BOOL dark = [CGXTheme isDark];
    if (self.highlighted && _active) {
        CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(b, 0, 2), 6); CGContextAddPath(ctx, p);
        CGContextSetFillColorWithColor(ctx, [CGXTheme insetSurfaceColor].CGColor); CGContextFillPath(ctx); CGPathRelease(p);
    }
    UIFont *font = [CGXFollowUpRow font]; CGFloat lh = [CGXFollowUpRow lineHeight], tw = [CGXFollowUpRow textWidthFor:b.size.width];
    if (!_lines || _lineWidth != tw) { [_lines release]; _lines = [CGXFollowUpLines(_text ?: @"", font, tw) retain]; _lineWidth = tw; }
    UIColor *ink = _active ? [CGXTheme answerTextColor] : [CGXTheme answerSecondaryColor];
    UIColor *mark = _active ? [CGXTheme linkColor] : [CGXTheme answerSecondaryColor];
    CGFloat top = MAX(CGXFollowUpPad, floor((b.size.height - _lines.count * lh) / 2));
    [CGXGlyph drawGlyph:@"followUp" inRect:CGRectMake(2, top + floor((lh - CGXFollowUpGlyph) / 2), CGXFollowUpGlyph, CGXFollowUpGlyph) color:mark];
    CGFloat x = 2 + CGXFollowUpGlyph + CGXFollowUpGap;
    for (NSUInteger i = 0; i < _lines.count; i++) {
        NSString *line = _lines[i]; CGFloat y = top + i * lh;
        [ink set]; CGSize s = [line drawAtPoint:CGPointMake(x, y + 1) withFont:font];
        // The dotted underline: a tappable suggestion, not a web link.
        CGFloat base = floor(y + 1 + font.ascender) + 2.5f;
        CGContextSaveGState(ctx);
        CGFloat dash[2] = {1.5f, 2.5f}; CGContextSetLineDash(ctx, 0, dash, 2); CGContextSetLineWidth(ctx, 1);
        CGContextSetStrokeColorWithColor(ctx, [(_active ? mark : ink) colorWithAlphaComponent:dark ? .7f : .6f].CGColor);
        CGContextMoveToPoint(ctx, x, base); CGContextAddLineToPoint(ctx, x + MIN(s.width, tw), base); CGContextStrokePath(ctx);
        CGContextRestoreGState(ctx);
    }
}
@end

@interface CGXFollowUpListView () { NSArray *_items; NSMutableArray *_rows; }
@end

@implementation CGXFollowUpListView
@synthesize enabled = _enabled, delegate = _delegate;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor]; _enabled = YES; _rows = [[NSMutableArray alloc] init];
        self.accessibilityIdentifier = @"answer.followups";
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeTextSizeDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_items release]; [_rows release]; [super dealloc]; }
- (NSArray *)items { return _items; }
- (void)setItems:(NSArray *)items {
    if ([items isEqual:_items]) return;
    [_items release]; _items = [items copy];
    for (UIView *r in _rows) [r removeFromSuperview]; [_rows removeAllObjects];
    for (NSUInteger i = 0; i < _items.count; i++) {
        CGXFollowUpRow *r = [[[CGXFollowUpRow alloc] initWithFrame:CGRectZero] autorelease];
        r.text = [_items[i] isKindOfClass:NSString.class] ? _items[i] : @""; r.active = _enabled; r.tag = (NSInteger)i;
        r.accessibilityIdentifier = [NSString stringWithFormat:@"answer.followup.%lu", (unsigned long)i];
        [r addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:r]; [_rows addObject:r];
    }
    [self setNeedsLayout];
}
- (void)setEnabled:(BOOL)e { _enabled = e; for (CGXFollowUpRow *r in _rows) r.active = e; }
- (void)refresh { for (CGXFollowUpRow *r in _rows) { r.text = r.text; [r setNeedsDisplay]; } [self setNeedsLayout]; }
- (CGFloat)heightForWidth:(CGFloat)width {
    CGFloat h = 0; for (CGXFollowUpRow *r in _rows) h += [CGXFollowUpRow heightForText:r.text width:width];
    return h;
}
- (CGSize)sizeThatFits:(CGSize)s { return CGSizeMake(s.width, [self heightForWidth:s.width]); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat y = 0, w = self.bounds.size.width;
    for (CGXFollowUpRow *r in _rows) { CGFloat h = [CGXFollowUpRow heightForText:r.text width:w]; r.frame = CGRectMake(0, y, w, h); [r setNeedsDisplay]; y += h; }
}
- (void)tapped:(CGXFollowUpRow *)r {
    if (!_enabled || r.tag < 0 || (NSUInteger)r.tag >= _items.count) return;
    [_delegate followUpList:self didSelectItemAtIndex:(NSUInteger)r.tag];
}
@end
