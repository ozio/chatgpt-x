#import "CGXCodeBlockView.h"
#import "CGXTextStackView.h"
#import "CGXTheme.h"
#import "CGXCodeHighlight.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXCodeBlockView () { NSString *_code; UILabel *_lang; CGXTextStackView *_text; UIImageView *_head, *_box; UIButton *_copy, *_switch; UIScrollView *_scroll; CGSize _textSize; BOOL _dying; }
@end

@implementation CGXCodeBlockView
@synthesize code = _code, copyEnabled = _copyEnabled, delegate = _delegate, blockIndex = _blockIndex;

// Code follows the text size: 11.5 pt beside 15 pt body text, in half points.
+ (UIFont *)codeFont {
    CGFloat size = MAX(10, round([CGXTheme bodyFont].pointSize * .77 * 2) / 2);
    UIFont *f = [UIFont fontWithName:@"Menlo-Regular" size:size];
    return f ? f : [UIFont fontWithName:@"Courier" size:size + .5f];
}

// Colours per token class (CGXCodeHighlight) on the dark code panel.
static NSAttributedString *CGXHighlight(NSString *code, NSString *language) {
    UIFont *font = [CGXCodeBlockView codeFont];
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = ps.maximumLineHeight = round(font.pointSize * 1.39);
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:code attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, CGXHex(0xd8efe2), NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil]] autorelease];
    NSDictionary *colors = @{@(CGXCodeTokenKeyword): CGXHex(0xf3b95f), @(CGXCodeTokenString): CGXHex(0x9fe0a9), @(CGXCodeTokenComment): CGXHex(0x7c958a),
                             @(CGXCodeTokenNumber): CGXHex(0xf09a8a), @(CGXCodeTokenType): CGXHex(0x8fd3e8), @(CGXCodeTokenTag): CGXHex(0x8fd3e8)};
    for (NSArray *t in CGXCodeTokens(code, language, 60000)) {
        UIColor *c = colors[t[1]];
        if (c) [s addAttribute:NSForegroundColorAttributeName value:c range:[t[0] rangeValue]];
    }
    return s;
}

- (id)initWithCode:(NSString *)code language:(NSString *)language {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 280, 60)])) {
        _code = [code copy]; _blockIndex = -1;
        // Rounded box as stretchable images, not cornerRadius + clipsToBounds: a
        // masked layer is rendered offscreen on every frame while the chat scrolls.
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _box = [[UIImageView alloc] initWithImage:[CGXTheme imageForKey:@"code-box" size:CGSizeMake(17, 17) capInsets:UIEdgeInsetsMake(8, 8, 8, 8) drawing:^(CGContextRef ctx, CGRect r) {
            CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(r, .5, .5), 6.5);
            CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, CGXHex(0x1b2b24).CGColor); CGContextFillPath(ctx);
            CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, CGXHex(0x10241b).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
            CGPathRelease(p);
        }]];
        [self addSubview:_box];
        _lang = [[UILabel alloc] initWithFrame:CGRectZero];
        _lang.backgroundColor = [UIColor clearColor];
        NSDictionary *la = [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:11], NSFontAttributeName, CGXHex(0xa9c4b6), NSForegroundColorAttributeName, [NSNumber numberWithFloat:.5], NSKernAttributeName, nil];
        _lang.attributedText = [[[NSAttributedString alloc] initWithString:[(language.length ? language : CGXKitL(@"code")) uppercaseString] attributes:la] autorelease];
        _lang.shadowColor = [UIColor blackColor]; _lang.shadowOffset = CGSizeMake(0, -1);
        [self addSubview:_lang];
        _copy = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _copy.titleLabel.font = [UIFont boldSystemFontOfSize:11];
        [_copy setTitle:CGXKitL(@"Copy") forState:UIControlStateNormal];
        [_copy setTitleColor:CGXHex(0xe6f4ec) forState:UIControlStateNormal];
        [_copy setTitleColor:CGXHex(0x7fdcab) forState:UIControlStateHighlighted];
        _copy.titleLabel.shadowOffset = CGSizeMake(0, -1);
        [_copy setTitleShadowColor:[UIColor blackColor] forState:UIControlStateNormal];
        _copy.accessibilityLabel = CGXKitL(@"Copy code");
        [_copy addTarget:self action:@selector(copyCode) forControlEvents:UIControlEventTouchUpInside];
        _copy.hidden = YES;
        [self addSubview:_copy];
        _switch = [[UIButton buttonWithType:UIButtonTypeCustom] retain]; // header action left of Copy (setSwitchTitle:)
        _switch.titleLabel.font = [UIFont boldSystemFontOfSize:11];
        [_switch setTitleColor:CGXHex(0xe6f4ec) forState:UIControlStateNormal];
        [_switch setTitleColor:CGXHex(0x7fdcab) forState:UIControlStateHighlighted];
        _switch.titleLabel.shadowOffset = CGSizeMake(0, -1);
        [_switch setTitleShadowColor:[UIColor blackColor] forState:UIControlStateNormal];
        _switch.hidden = YES;
        [self addSubview:_switch];
        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.showsVerticalScrollIndicator = NO;
        _scroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        _scroll.alwaysBounceHorizontal = NO;
        [self addSubview:_scroll];
        // Long code is a stack of labels and at most 1800 pt wide: on the iPhone 5 a
        // layer beyond the GPU texture limit (2048 pt at 2x) is not drawn.
        _text = [[CGXTextStackView alloc] initWithFrame:CGRectZero];
        _text.attributedText = CGXHighlight(_code, language);
        _text.isAccessibilityElement = YES;
        _text.accessibilityLabel = _code;
        [_scroll addSubview:_text];
        CGFloat tw = 0;
        for (NSAttributedString *chunk in [CGXTextStackView chunksOfAttributedString:_text.attributedText]) tw = MAX(tw, [chunk boundingRectWithSize:CGSizeMake(1800, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width);
        tw = MIN(1800, ceil(tw));
        _textSize = CGSizeMake(tw, [_text heightForWidth:tw]);
        // Header strip with the box's rounded top corners and its border on top.
        _head = [[UIImageView alloc] initWithImage:[CGXTheme imageForKey:@"code-head-rounded" size:CGSizeMake(17, 27) capInsets:UIEdgeInsetsMake(0, 8, 0, 8) drawing:^(CGContextRef ctx, CGRect r) {
            CGPathRef outline = CGXCreateRoundedRectPath(CGRectMake(.5, .5, r.size.width - 1, r.size.height + 10), 6.5);
            CGContextSaveGState(ctx);
            CGContextAddPath(ctx, outline); CGContextClip(ctx);
            CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, r.size.width, 26), [NSArray arrayWithObjects:CGXHex(0x3a5045), CGXHex(0x26392f), nil], nil);
            CGContextSetFillColorWithColor(ctx, CGXHex(0x0c1a13).CGColor);
            CGContextFillRect(ctx, CGRectMake(0, 26, r.size.width, 1));
            CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .08).CGColor);
            CGContextFillRect(ctx, CGRectMake(0, 1, r.size.width, 1));
            CGContextRestoreGState(ctx);
            CGContextAddPath(ctx, outline); CGContextSetStrokeColorWithColor(ctx, CGXHex(0x10241b).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
            CGPathRelease(outline);
        }]];
        [self insertSubview:_head aboveSubview:_box];
    }
    return self;
}

- (void)dealloc { _dying = YES; [_code release]; [_lang release]; [_text release]; [_head release]; [_box release]; [_copy release]; [_switch release]; [_scroll release]; [super dealloc]; }

- (void)setCopyEnabled:(BOOL)v { _copyEnabled = v; _copy.hidden = !v; [self setNeedsLayout]; }
- (void)setSwitchTitle:(NSString *)title accessibilityLabel:(NSString *)label target:(id)target action:(SEL)action {
    [_switch removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
    if (target && action) [_switch addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [_switch setTitle:title forState:UIControlStateNormal];
    _switch.accessibilityLabel = label ?: title;
    _switch.hidden = !title.length;
    [self setNeedsLayout];
}

- (CGFloat)heightForWidth:(CGFloat)width { return 26 + 8 + _textSize.height + 8 + 1; } // the font was chosen at init: a new text size builds a new view
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying) return;
    CGFloat w = self.bounds.size.width;
    _box.frame = self.bounds;
    _head.frame = CGRectMake(0, 0, w, 27);
    CGFloat right = _copy.hidden ? w : w - 84;
    _copy.frame = CGRectMake(w - 84, 0, 84, 26);
    CGFloat sw = _switch.hidden ? 0 : ceil([_switch sizeThatFits:CGSizeMake(200, 26)].width) + 24;
    _switch.frame = CGRectMake(right - sw + (_copy.hidden ? -4 : 8), 0, sw, 26);
    _lang.frame = CGRectMake(8, 0, MAX(0, CGRectGetMinX(_switch.hidden ? _copy.frame : _switch.frame) - 16), 26);
    _scroll.frame = CGRectMake(1, 27, MAX(0, w - 2), MAX(0, self.bounds.size.height - 28)); // inside the 1-pt border
    _text.frame = CGRectMake(9, 8, _textSize.width, _textSize.height);
    _scroll.contentSize = CGSizeMake(_textSize.width + 18, _scroll.bounds.size.height);
}

- (void)copyCode {
    if ([_delegate respondsToSelector:@selector(codeBlockViewShouldCopy:)] && ![_delegate codeBlockViewShouldCopy:self]) return;
    [UIPasteboard generalPasteboard].string = _code;
    if ([_delegate respondsToSelector:@selector(codeBlockViewDidCopy:)]) [_delegate codeBlockViewDidCopy:self];
}
@end
