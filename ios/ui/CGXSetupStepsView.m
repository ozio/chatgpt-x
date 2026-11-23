#import "CGXSetupStepsView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

@implementation CGXSetupStep
@synthesize title = _title, detail = _detail, state = _state;
+ (CGXSetupStep *)stepWithTitle:(NSString *)title detail:(NSString *)detail state:(CGXSetupStepState)state {
    CGXSetupStep *s = [[[self alloc] init] autorelease]; s.title = title; s.detail = detail; s.state = state; return s;
}
- (void)dealloc { [_title release]; [_detail release]; [super dealloc]; }
@end

static UIFont *CGXStepTitleFont(void) { return [UIFont boldSystemFontOfSize:16]; }
static UIFont *CGXStepDetailFont(void) { return [UIFont systemFontOfSize:14]; }

@interface CGXSetupStepsView () { NSArray *_steps; NSMutableArray *_rows; }
@end

@implementation CGXSetupStepsView
@synthesize dimsPending = _dimsPending;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _rows = [NSMutableArray new]; _dimsPending = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(render) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_steps release]; [_rows release]; [super dealloc]; }

- (NSArray *)steps { return _steps; }
- (void)setSteps:(NSArray *)s { [_steps release]; _steps = [s copy]; [self render]; }
- (void)setDimsPending:(BOOL)d { _dimsPending = d; [self render]; }

+ (UIImage *)markFor:(CGXSetupStepState)state number:(NSUInteger)n {
    BOOL dark = [CGXTheme isDark];
    NSString *key = [NSString stringWithFormat:@"rc-step-%d-%lu-%d", (int)state, (unsigned long)(state == CGXSetupStepPending ? n : 0), dark];
    return [CGXTheme imageForKey:key size:CGSizeMake(24, 24) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGRect c = CGRectInset(r, 1, 1);
        UIColor *top = state == CGXSetupStepDone ? CGXHex(0x45c07f) : state == CGXSetupStepFailed ? CGXHex(0xe2574a) : CGXHex(dark ? 0x5b7366 : 0xc3cec8);
        UIColor *bottom = state == CGXSetupStepDone ? CGXHex(0x1f8a57) : state == CGXSetupStepFailed ? CGXHex(0xa3261a) : CGXHex(dark ? 0x3a4e43 : 0x8fa198);
        CGContextSaveGState(ctx); CGContextAddEllipseInRect(ctx, c); CGContextClip(ctx);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGColorRef cols[2] = { top.CGColor, bottom.CGColor };
        CFArrayRef arr = CFArrayCreate(NULL, (const void **)cols, 2, &kCFTypeArrayCallBacks); CGGradientRef g = CGGradientCreateWithColors(cs, arr, NULL);
        CGContextDrawLinearGradient(ctx, g, CGPointMake(0, c.origin.y), CGPointMake(0, CGRectGetMaxY(c)), 0);
        CGGradientRelease(g); CFRelease(arr); CGColorSpaceRelease(cs);
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:.22].CGColor); CGContextFillRect(ctx, CGRectMake(c.origin.x, c.origin.y, c.size.width, c.size.height / 2));
        CGContextRestoreGState(ctx);
        UIGraphicsPushContext(ctx);
        if (state == CGXSetupStepDone) [CGXGlyph drawGlyph:@"check" inRect:CGRectInset(c, 4, 4) color:[UIColor whiteColor]];
        else {
            NSString *t = state == CGXSetupStepFailed ? @"!" : [NSString stringWithFormat:@"%lu", (unsigned long)n];
            UIFont *f = [UIFont boldSystemFontOfSize:13]; CGSize ts = [t sizeWithFont:f];
            [[UIColor whiteColor] set]; [t drawAtPoint:CGPointMake(floor(CGRectGetMidX(c) - ts.width / 2), floor(CGRectGetMidY(c) - ts.height / 2)) withFont:f];
        }
        UIGraphicsPopContext();
    }];
}

- (void)render {
    for (UIView *v in _rows) [v removeFromSuperview];
    [_rows removeAllObjects];
    BOOL dark = [CGXTheme isDark];
    NSUInteger n = 0;
    for (CGXSetupStep *s in _steps) {
        n++;
        UIView *row = [[[UIView alloc] initWithFrame:CGRectZero] autorelease]; row.backgroundColor = [UIColor clearColor];
        UIView *mark;
        if (s.state == CGXSetupStepBusy) { UIActivityIndicatorView *a = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:dark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray] autorelease]; [a startAnimating]; mark = a; }
        else mark = [[[UIImageView alloc] initWithImage:[CGXSetupStepsView markFor:s.state number:n]] autorelease];
        mark.tag = 101; [row addSubview:mark];
        UILabel *t = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease], *d = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        t.tag = 102; d.tag = 103;
        t.font = CGXStepTitleFont(); d.font = CGXStepDetailFont();
        for (UILabel *l in [NSArray arrayWithObjects:t, d, nil]) { l.backgroundColor = [UIColor clearColor]; l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping; l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset]; [row addSubview:l]; }
        BOOL dim = _dimsPending && s.state == CGXSetupStepPending;
        t.textColor = dim ? [CGXTheme noteTextColor] : (dark ? CGXHex(0xe3ece7) : CGXHex(0x22362c));
        d.textColor = s.state == CGXSetupStepFailed ? (dark ? CGXHex(0xff8a7a) : [CGXTheme errorInkColor]) : [CGXTheme noteTextColor];
        CGXLabelSetText(t, s.title); CGXLabelSetText(d, s.detail.length ? s.detail : nil);
        NSString *state = s.state == CGXSetupStepBusy ? CGXKitL(@"in progress") : s.state == CGXSetupStepDone ? CGXKitL(@"done") : s.state == CGXSetupStepFailed ? CGXKitL(@"failed") : nil;
        row.isAccessibilityElement = YES;
        row.accessibilityLabel = [[NSArray arrayWithObjects:[NSString stringWithFormat:@"%lu. %@", (unsigned long)n, s.title ? s.title : @""], (state ? state : @""), (s.detail ? s.detail : @""), nil] componentsJoinedByString:@". "];
        [self addSubview:row]; [_rows addObject:row];
    }
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 0, tx = 36, tw = w - tx;
    NSUInteger i = 0;
    for (CGXSetupStep *s in _steps) {
        CGFloat th = CGXMeasureText(s.title, CGXStepTitleFont(), tw).height, dh = s.detail.length ? CGXMeasureText(s.detail, CGXStepDetailFont(), tw).height : 0;
        CGFloat h = MAX(24, th + (dh ? 2 + dh : 0));
        if (apply && i < _rows.count) {
            UIView *row = [_rows objectAtIndex:i];
            row.frame = CGRectMake(0, y, w, h);
            UIView *mark = [row viewWithTag:101]; mark.frame = CGRectMake(0, MAX(0, floor((ceil(CGXStepTitleFont().lineHeight) - 24) / 2)), 24, 24);
            [row viewWithTag:102].frame = CGRectMake(tx, 0, tw, th);
            [row viewWithTag:103].frame = CGRectMake(tx, th + 2, tw, dh);
        }
        y += h + 14; i++;
    }
    return MAX(0, y - 14);
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layoutForWidth:w apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)s { return CGSizeMake(s.width, [self heightForWidth:s.width]); }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutForWidth:self.bounds.size.width apply:YES]; }
@end
