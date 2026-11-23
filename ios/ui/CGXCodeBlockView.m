#import "CGXCodeBlockView.h"
#import "CGXTextStackView.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXCodeBlockView () { NSString *_code; UILabel *_lang; CGXTextStackView *_text; UIImageView *_head, *_box; UIButton *_copy; UIScrollView *_scroll; CGSize _textSize; BOOL _dying; }
@end

@implementation CGXCodeBlockView
@synthesize code = _code, copyEnabled = _copyEnabled, delegate = _delegate, blockIndex = _blockIndex;

+ (UIFont *)codeFont {
    UIFont *f = [UIFont fontWithName:@"Menlo-Regular" size:11.5];
    return f ? f : [UIFont fontWithName:@"Courier" size:12];
}

static NSAttributedString *CGXHighlight(NSString *code) {
    UIFont *font = [CGXCodeBlockView codeFont];
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = 16; ps.maximumLineHeight = 16;
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:code attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, CGXHex(0xd8efe2), NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil]] autorelease];
    NSArray *rules = [NSArray arrayWithObjects:
        [NSArray arrayWithObjects:@"\\b(import|from|with|as|for|in|if|else|elif|return|def|class|print|open|float|sum|len|list|let|var|const|function|NSString|alloc|init|initWithFormat|release|self)\\b", CGXHex(0xf3b95f), nil],
        [NSArray arrayWithObjects:@"@?\"[^\"\\n]*\"|'[^'\\n]*'", CGXHex(0x9fe0a9), nil],
        [NSArray arrayWithObjects:@"//[^\\n]*|#[^\\n]*", CGXHex(0x7c958a), nil], nil];
    for (NSArray *rule in rules) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:[rule objectAtIndex:0] options:0 error:NULL];
        for (NSTextCheckingResult *m in [re matchesInString:code options:0 range:NSMakeRange(0, code.length)])
            [s addAttribute:NSForegroundColorAttributeName value:[rule objectAtIndex:1] range:m.range];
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
        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.showsVerticalScrollIndicator = NO;
        _scroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        _scroll.alwaysBounceHorizontal = NO;
        [self addSubview:_scroll];
        // Long code is a stack of labels and at most 1800 pt wide: on the iPhone 5 a
        // layer beyond the GPU texture limit (2048 pt at 2x) is not drawn.
        _text = [[CGXTextStackView alloc] initWithFrame:CGRectZero];
        _text.attributedText = CGXHighlight(_code);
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

- (void)dealloc { _dying = YES; [_code release]; [_lang release]; [_text release]; [_head release]; [_box release]; [_copy release]; [_scroll release]; [super dealloc]; }

- (void)setCopyEnabled:(BOOL)v { _copyEnabled = v; _copy.hidden = !v; }
- (CGFloat)heightForWidth:(CGFloat)width { return 26 + 8 + _textSize.height + 8 + 1; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying) return;
    CGFloat w = self.bounds.size.width;
    _box.frame = self.bounds;
    _head.frame = CGRectMake(0, 0, w, 27);
    _lang.frame = CGRectMake(8, 0, w - 100, 26);
    _copy.frame = CGRectMake(w - 84, 0, 84, 26);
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
