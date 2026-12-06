#import "CGXProgressView.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

// repeating-linear-gradient(-45deg, #2fae6c 0 6px, #93e2b8 6px 12px), stripes from x0 on.
static void CGXDrawStripes(CGContextRef ctx, CGRect b, CGFloat x0) {
    CGContextSetFillColorWithColor(ctx, CGXHex(0x2fae6c).CGColor); CGContextFillRect(ctx, b);
    CGContextSetFillColorWithColor(ctx, CGXHex(0x93e2b8).CGColor);
    for (CGFloat x = x0; x < b.size.width + b.size.height; x += 12) {
        CGContextMoveToPoint(ctx, x, b.size.height); CGContextAddLineToPoint(ctx, x + 6, b.size.height);
        CGContextAddLineToPoint(ctx, x + 6 + b.size.height, 0); CGContextAddLineToPoint(ctx, x + b.size.height, 0);
        CGContextClosePath(ctx);
    }
    CGContextFillPath(ctx);
}

// The barber pole without a rounded clip view (cornerRadius + clipsToBounds is an offscreen pass on
// every frame): one rounded rendering per pixel of the 12-pt stripe period, played by the image
// view (.35 s per period, as the moving stripe layer it replaces); cached per size.
static NSArray *CGXBarberFrames(CGSize size) {
    if (size.width < 1 || size.height < 1) return nil;
    static NSCache *cache;
    if (!cache) { cache = [[NSCache alloc] init]; cache.countLimit = 4; }
    NSString *key = [NSString stringWithFormat:@"%gx%g", size.width, size.height];
    NSArray *frames = [cache objectForKey:key];
    if (frames) return frames;
    CGFloat scale = [UIScreen mainScreen].scale, h = size.height;
    NSUInteger n = (NSUInteger)MAX(12, round(12 * scale));
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
    for (NSUInteger k = 0; k < n; k++) {
        UIGraphicsBeginImageContextWithOptions(size, NO, 0);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGPathRef p = CGXCreateRoundedRectPath(CGRectMake(0, 0, size.width, h), h / 2);
        CGContextAddPath(ctx, p); CGContextClip(ctx); CGPathRelease(p);
        // The stripe layer spanned -12 - h … w + 12 + h and moved 12 pt to the right per period.
        CGFloat origin = -12 - h + 12 * (CGFloat)k / n;
        CGContextTranslateCTM(ctx, origin, 0);
        CGXDrawStripes(ctx, CGRectMake(0, 0, size.width + 24 + 2 * h, h), -h);
        UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        if (img) [out addObject:img];
    }
    if (out.count != n) return nil;
    [cache setObject:out forKey:key];
    return out;
}

@interface CGXProgressFill : UIView { @public CGXProgressTint _tint; }
@end
@implementation CGXProgressFill
- (id)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    if (b.size.width < 1) return;
    CGFloat r = b.size.height / 2;
    CGPathRef p = CGXCreateRoundedRectPath(b, r);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, p); CGContextClip(ctx);
    BOOL amber = _tint == CGXProgressAmber;
    NSArray *c = amber ? [NSArray arrayWithObjects:CGXHex(0xffe39b), CGXHex(0xf6b52c), CGXHex(0xe59c0c), CGXHex(0xeda81a), nil]
                       : [NSArray arrayWithObjects:CGXHex(0xa6ecc4), CGXHex(0x42bb7a), CGXHex(0x27a463), CGXHex(0x33ad6c), nil];
    NSArray *l = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:.5], [NSNumber numberWithFloat:.51], [NSNumber numberWithFloat:1], nil];
    CGXDrawVerticalGradient(ctx, b, c, l);
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .5).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
    CGContextRestoreGState(ctx);
    CGContextAddPath(ctx, p);
    CGContextSetStrokeColorWithColor(ctx, CGXHexA(amber ? 0x8c5000 : 0x0a5a28, .35).CGColor);
    CGContextSetLineWidth(ctx, 1);
    CGContextStrokePath(ctx);
    CGPathRelease(p);
}
@end

// The determinate fill is a rounded pill inside the track (no clip needed); the indeterminate
// stripe is CGXBarberFrames in _pole.
@interface CGXProgressView () { CGXProgressFill *_fill; UIImageView *_pole; NSArray *_poleFrames; }
@end

@implementation CGXProgressView
@synthesize progress = _progress, tint = _tint, indeterminate = _indeterminate;

- (id)initWithFrame:(CGRect)frame {
    if (frame.size.height < 1) frame.size.height = 9;
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        _fill = [[CGXProgressFill alloc] initWithFrame:CGRectZero];
        _fill.userInteractionEnabled = NO;
        [self addSubview:_fill];
        _pole = [[UIImageView alloc] initWithFrame:self.bounds];
        _pole.hidden = YES;
        [self addSubview:_pole];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitUpdatesFrequently;
    }
    return self;
}
- (void)dealloc { [_fill release]; [_pole release]; [_poleFrames release]; [super dealloc]; }

- (void)setTint:(CGXProgressTint)t { _tint = t; _fill->_tint = t; [_fill setNeedsDisplay]; }
- (void)setProgress:(CGFloat)p { [self setProgress:p animated:NO]; }
- (void)setProgress:(CGFloat)p animated:(BOOL)animated {
    _progress = MAX(0, MIN(1, p));
    self.accessibilityValue = [NSString stringWithFormat:@"%d %%", (int)lround(_progress * 100)];
    if (animated && !_indeterminate) [UIView animateWithDuration:.35 delay:0 options:UIViewAnimationOptionCurveLinear | UIViewAnimationOptionBeginFromCurrentState animations:^{ [self layoutFill]; } completion:nil];
    else [self setNeedsLayout];
}
- (void)setIndeterminate:(BOOL)v { _indeterminate = v; _fill.hidden = v; _pole.hidden = !v; [self setNeedsLayout]; [self updateMotion]; }

- (void)layoutFill {
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    if (_indeterminate) { _pole.frame = self.bounds; return; }
    _fill.frame = CGRectMake(0, 0, (_progress > 0 ? MAX(h, w * _progress) : 0), h);
    [_fill setNeedsDisplay];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutFill];
    [self updateMotion];
}

- (void)didMoveToWindow { [super didMoveToWindow]; [_pole stopAnimating]; [self updateMotion]; } // restarts from frame 0, as the moved stripe did

// The stripe moves one period per .35 s while the bar is in a window; outside it rests on frame 0.
- (void)updateMotion {
    if (!_indeterminate) { if (_poleFrames) { [_pole stopAnimating]; _pole.animationImages = nil; _pole.image = nil; [_poleFrames release]; _poleFrames = nil; } return; }
    NSArray *frames = CGXBarberFrames(self.bounds.size);
    if (frames != _poleFrames) {
        [_pole stopAnimating];
        [_poleFrames release]; _poleFrames = [frames retain];
        _pole.animationImages = frames; _pole.animationDuration = .35; _pole.animationRepeatCount = 0;
        _pole.image = frames.count ? [frames objectAtIndex:0] : nil;
    }
    if (self.window && frames.count) { if (!_pole.isAnimating) [_pole startAnimating]; }
    else [_pole stopAnimating];
}

- (void)drawRect:(CGRect)rect {
    // track: linear-gradient(#bcc7c1, #e8eeeb), inset shadow, white highlight under
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    CGPathRef p = CGXCreateRoundedRectPath(b, b.size.height / 2);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, p); CGContextClip(ctx);
    BOOL dark = [CGXTheme isDark];
    CGXDrawVerticalGradient(ctx, b, [NSArray arrayWithObjects:CGXHex(dark ? 0x101814 : 0xbcc7c1), CGXHex(dark ? 0x2a3a33 : 0xe8eeeb), nil], nil);
    CGContextSetFillColorWithColor(ctx, CGXHexA(0, .2).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
    CGContextRestoreGState(ctx);
    CGPathRelease(p);
}
@end
