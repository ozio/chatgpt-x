#import "CGXPartView.h"
#import "CGXTheme.h"

@interface CGXPartView () { NSMutableArray *_roleLabels; BOOL _drawsContent; }
@end

@implementation CGXPartView
@synthesize dashed = _dashed, plainFill = _plainFill, fillTop = _fillTop, fillBottom = _fillBottom, delegate = _delegate;

+ (UIColor *)colorForRole:(CGXPartTextRole)role {
    BOOL dark = [CGXTheme isDark];
    switch (role) {
        case CGXPartTextTitle: return dark ? CGXHex(0xe3ece7) : CGXHex(0x1d2924);
        case CGXPartTextBody: return dark ? CGXHex(0xb8c9c0) : CGXHex(0x3f5249);
        case CGXPartTextLink: return dark ? CGXHex(0x7fdcab) : CGXHex(0x1c7449);
        default: return dark ? CGXHex(0x8fa39a) : CGXHex(0x6b7a72);
    }
}

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 274, 60);
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        _fillTop = 0xfdfefd; _fillBottom = 0xf1f5f3;
        _roleLabels = [[NSMutableArray alloc] init];
        // Only a part that draws its own content (hairlines, footers at laid-out positions) is
        // redrawn on every layout; the plain box depends on the size (contentMode redraw), the fill
        // setters and the appearance, so an image part's progress no longer redraws it.
        IMP base = [CGXPartView instanceMethodForSelector:@selector(drawContent:)], baseDraw = [CGXPartView instanceMethodForSelector:@selector(drawRect:)];
        _drawsContent = [self methodForSelector:@selector(drawContent:)] != base || [self methodForSelector:@selector(drawRect:)] != baseDraw;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyAppearance) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_roleLabels release]; [super dealloc]; }

- (UILabel *)labelWithRole:(CGXPartTextRole)role font:(UIFont *)font {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.font = font;
    l.textColor = [CGXPartView colorForRole:role];
    l.tag = role;
    [self addSubview:l];
    [_roleLabels addObject:l];
    return l;
}

- (void)applyAppearance {
    for (UILabel *l in _roleLabels) l.textColor = [CGXPartView colorForRole:(CGXPartTextRole)l.tag];
    [self setNeedsDisplay];
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(BOOL)apply { return 50; }
- (CGFloat)heightForWidth:(CGFloat)width { return [self layoutForWidth:width apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutForWidth:self.bounds.size.width apply:YES]; if (_drawsContent) [self setNeedsDisplay]; }
- (void)setDashed:(BOOL)v { if (v == _dashed) return; _dashed = v; [self setNeedsDisplay]; }
- (void)setPlainFill:(BOOL)v { if (v == _plainFill) return; _plainFill = v; [self setNeedsDisplay]; }
- (void)setFillTop:(unsigned)v { if (v == _fillTop) return; _fillTop = v; [self setNeedsDisplay]; }
- (void)setFillBottom:(unsigned)v { if (v == _fillBottom) return; _fillBottom = v; [self setNeedsDisplay]; }
- (void)notifyHeightChange { [self setNeedsLayout]; if ([_delegate respondsToSelector:@selector(partViewDidChangeHeight:)]) [_delegate partViewDidChangeHeight:self]; }
- (void)drawContent:(CGContextRef)ctx {}

- (void)drawHairlineAtY:(CGFloat)y context:(CGContextRef)ctx {
    CGContextSetFillColorWithColor(ctx, CGXHex([CGXTheme isDark] ? 0x2c3d35 : 0xe0e7e3).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, y, self.bounds.size.width, 1));
}

- (void)drawFooterFromY:(CGFloat)y context:(CGContextRef)ctx {
    BOOL dark = [CGXTheme isDark];
    CGXDrawVerticalGradient(ctx, CGRectMake(0, y, self.bounds.size.width, self.bounds.size.height - y),
                           [NSArray arrayWithObjects:CGXHex(dark ? 0x22302a : 0xfbfcfb), CGXHex(dark ? 0x1a2621 : 0xeef3f0), nil], nil);
    [self drawHairlineAtY:y context:ctx];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    BOOL dark = [CGXTheme isDark];
    CGRect b = CGRectInset(self.bounds, .5, .5);
    CGPathRef p = CGXCreateRoundedRectPath(b, 8);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, p); CGContextClip(ctx);
    if (dark) CGXDrawVerticalGradient(ctx, self.bounds, [NSArray arrayWithObjects:CGXHex(0x22302a), CGXHex(0x1d2a24), nil], nil);
    else if (_plainFill) { CGContextSetFillColorWithColor(ctx, CGXHex(_fillTop).CGColor); CGContextFillRect(ctx, self.bounds); }
    else CGXDrawVerticalGradient(ctx, self.bounds, [NSArray arrayWithObjects:CGXHex(_fillTop), CGXHex(_fillBottom), nil], nil);
    [self drawContent:ctx];
    CGContextRestoreGState(ctx);
    if (_dashed) { CGFloat d[2] = {3, 2}; CGContextSetLineDash(ctx, 0, d, 2); }
    CGContextAddPath(ctx, p);
    CGContextSetStrokeColorWithColor(ctx, CGXHex(dark ? 0x3d5248 : 0xb7c5be).CGColor);
    CGContextSetLineWidth(ctx, 1);
    CGContextStrokePath(ctx);
    CGPathRelease(p);
}
@end
