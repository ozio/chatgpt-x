#import "RCSetupStepsView.h"
#import "RCTheme.h"
#import "RCGlyph.h"

@implementation RCSetupStep
@synthesize title = _title, detail = _detail, state = _state;
+ (RCSetupStep *)stepWithTitle:(NSString *)title detail:(NSString *)detail state:(RCSetupStepState)state {
    RCSetupStep *s = [[[self alloc] init] autorelease]; s.title = title; s.detail = detail; s.state = state; return s;
}
- (void)dealloc { [_title release]; [_detail release]; [super dealloc]; }
@end

static UIFont *RCStepTitleFont(void) { return [UIFont boldSystemFontOfSize:16]; }
static UIFont *RCStepDetailFont(void) { return [UIFont systemFontOfSize:14]; }

@interface RCSetupStepsView () { NSArray *_steps; NSMutableArray *_rows; }
@end

@implementation RCSetupStepsView
@synthesize dimsPending = _dimsPending;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _rows = [NSMutableArray new]; _dimsPending = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(render) name:RCThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_steps release]; [_rows release]; [super dealloc]; }

- (NSArray *)steps { return _steps; }
- (void)setSteps:(NSArray *)s { [_steps release]; _steps = [s copy]; [self render]; }
- (void)setDimsPending:(BOOL)d { _dimsPending = d; [self render]; }

+ (UIImage *)markFor:(RCSetupStepState)state number:(NSUInteger)n {
    BOOL dark = [RCTheme isDark];
    NSString *key = [NSString stringWithFormat:@"rc-step-%d-%lu-%d", (int)state, (unsigned long)(state == RCSetupStepPending ? n : 0), dark];
    return [RCTheme imageForKey:key size:CGSizeMake(24, 24) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGRect c = CGRectInset(r, 1, 1);
        UIColor *top = state == RCSetupStepDone ? RCHex(0x45c07f) : state == RCSetupStepFailed ? RCHex(0xe2574a) : RCHex(dark ? 0x5b7366 : 0xc3cec8);
        UIColor *bottom = state == RCSetupStepDone ? RCHex(0x1f8a57) : state == RCSetupStepFailed ? RCHex(0xa3261a) : RCHex(dark ? 0x3a4e43 : 0x8fa198);
        CGContextSaveGState(ctx); CGContextAddEllipseInRect(ctx, c); CGContextClip(ctx);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGColorRef cols[2] = { top.CGColor, bottom.CGColor };
        CFArrayRef arr = CFArrayCreate(NULL, (const void **)cols, 2, &kCFTypeArrayCallBacks); CGGradientRef g = CGGradientCreateWithColors(cs, arr, NULL);
        CGContextDrawLinearGradient(ctx, g, CGPointMake(0, c.origin.y), CGPointMake(0, CGRectGetMaxY(c)), 0);
        CGGradientRelease(g); CFRelease(arr); CGColorSpaceRelease(cs);
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:.22].CGColor); CGContextFillRect(ctx, CGRectMake(c.origin.x, c.origin.y, c.size.width, c.size.height / 2));
        CGContextRestoreGState(ctx);
        UIGraphicsPushContext(ctx);
        if (state == RCSetupStepDone) [RCGlyph drawGlyph:@"check" inRect:CGRectInset(c, 4, 4) color:[UIColor whiteColor]];
        else {
            NSString *t = state == RCSetupStepFailed ? @"!" : [NSString stringWithFormat:@"%lu", (unsigned long)n];
            UIFont *f = [UIFont boldSystemFontOfSize:13]; CGSize ts = [t sizeWithFont:f];
            [[UIColor whiteColor] set]; [t drawAtPoint:CGPointMake(floor(CGRectGetMidX(c) - ts.width / 2), floor(CGRectGetMidY(c) - ts.height / 2)) withFont:f];
        }
        UIGraphicsPopContext();
    }];
}

- (void)render {
    for (UIView *v in _rows) [v removeFromSuperview];
    [_rows removeAllObjects];
    BOOL dark = [RCTheme isDark];
    NSUInteger n = 0;
    for (RCSetupStep *s in _steps) {
        n++;
        UIView *row = [[[UIView alloc] initWithFrame:CGRectZero] autorelease]; row.backgroundColor = [UIColor clearColor];
        UIView *mark;
        if (s.state == RCSetupStepBusy) { UIActivityIndicatorView *a = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:dark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray] autorelease]; [a startAnimating]; mark = a; }
        else mark = [[[UIImageView alloc] initWithImage:[RCSetupStepsView markFor:s.state number:n]] autorelease];
        mark.tag = 101; [row addSubview:mark];
        UILabel *t = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease], *d = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        t.tag = 102; d.tag = 103;
        t.font = RCStepTitleFont(); d.font = RCStepDetailFont();
        for (UILabel *l in [NSArray arrayWithObjects:t, d, nil]) { l.backgroundColor = [UIColor clearColor]; l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping; l.shadowColor = [RCTheme engravedShadowColor]; l.shadowOffset = [RCTheme engravedShadowOffset]; [row addSubview:l]; }
        BOOL dim = _dimsPending && s.state == RCSetupStepPending;
        t.textColor = dim ? [RCTheme noteTextColor] : (dark ? RCHex(0xe3ece7) : RCHex(0x22362c));
        d.textColor = s.state == RCSetupStepFailed ? (dark ? RCHex(0xff8a7a) : [RCTheme errorInkColor]) : [RCTheme noteTextColor];
        RCLabelSetText(t, s.title); RCLabelSetText(d, s.detail.length ? s.detail : nil);
        NSString *state = s.state == RCSetupStepBusy ? RCL(@"in progress") : s.state == RCSetupStepDone ? RCL(@"done") : s.state == RCSetupStepFailed ? RCL(@"failed") : nil;
        row.isAccessibilityElement = YES;
        row.accessibilityLabel = [[NSArray arrayWithObjects:[NSString stringWithFormat:@"%lu. %@", (unsigned long)n, s.title ? s.title : @""], (state ? state : @""), (s.detail ? s.detail : @""), nil] componentsJoinedByString:@". "];
        [self addSubview:row]; [_rows addObject:row];
    }
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 0, tx = 36, tw = w - tx;
    NSUInteger i = 0;
    for (RCSetupStep *s in _steps) {
        CGFloat th = RCMeasureText(s.title, RCStepTitleFont(), tw).height, dh = s.detail.length ? RCMeasureText(s.detail, RCStepDetailFont(), tw).height : 0;
        CGFloat h = MAX(24, th + (dh ? 2 + dh : 0));
        if (apply && i < _rows.count) {
            UIView *row = [_rows objectAtIndex:i];
            row.frame = CGRectMake(0, y, w, h);
            UIView *mark = [row viewWithTag:101]; mark.frame = CGRectMake(0, MAX(0, floor((ceil(RCStepTitleFont().lineHeight) - 24) / 2)), 24, 24);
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
