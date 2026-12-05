#import "CGXLaunchView.h"
#import "CGXTheme.h"
#import "CGXWelcomeViewController.h"

// Layout and light, shared with ios/ui/tools/render-launch.swift (keep in sync):
// only the logo canvas (CGXWelcomeViewController +logoImage), its mark centre on the
// middle of the view — no text. iPhone: canvas 108×110, mark 104 pt at 2, 0 (centre
// 54, 52); iPad: canvas 154×156, mark 150 pt at 2, 0 (centre 77, 75);
// light: ONE radial gradient from the mark centre to the corners (radius = half
// the diagonal, so it scales with the screen, iPhone or iPad). Along it a jade
// glow #3fd08a .28 eases out by 60 % while black eases in from 25 % to .45 at the
// corners; both are composited into the same stops (smoothstep easing, no
// plateau or ring between them).
static CGFloat CGXLaunchMarkCentre(void) { return CGXIsPad() ? 75 : 52; }

@interface CGXLaunchView () {
    UIImageView *_light, *_logo;
    CGSize _lightSize;
    BOOL _statusShown;
}
@end

@implementation CGXLaunchView
@synthesize appTitle = _appTitle, statusText = _statusText, finishing = _finishing;

+ (CGFloat)logoTopForHeight:(CGFloat)height { return round(height / 2) - CGXLaunchMarkCentre(); }

static CGFloat CGXLaunchEase(CGFloat x) { x = x < 0 ? 0 : (x > 1 ? 1 : x); return x * x * (3 - 2 * x); }

// Not cached: a full-screen image is needed once per launch.
+ (UIImage *)lightImageForSize:(CGSize)size {
    CGPoint c = CGPointMake(size.width / 2, [self logoTopForHeight:size.height] + CGXLaunchMarkCentre());
    return [self lightImageForSize:size centre:c];
}

+ (UIImage *)lightImageForSize:(CGSize)size centre:(CGPoint)c {
    enum { N = 13 };
    CGFloat comps[N * 4], locs[N];
    CGFloat jr = 0x3f / 255.0, jg = 0xd0 / 255.0, jb = 0x8a / 255.0;
    for (int i = 0; i < N; i++) {
        CGFloat u = (CGFloat)i / (N - 1);
        CGFloat glow = .28 * (1 - CGXLaunchEase(u / .6)), shade = .45 * CGXLaunchEase((u - .25) / .75);
        CGFloat a = 1 - (1 - glow) * (1 - shade), k = a > 0 ? glow * (1 - shade) / a : 0;
        locs[i] = u;
        comps[4 * i] = jr * k; comps[4 * i + 1] = jg * k; comps[4 * i + 2] = jb * k; comps[4 * i + 3] = a;
    }
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, N);
    // Reaches the farthest corner: half the diagonal when the centre is the middle.
    CGFloat dx = MAX(c.x, size.width - c.x), dy = MAX(c.y, size.height - c.y), radius = sqrt(dx * dx + dy * dy);
    CGContextDrawRadialGradient(ctx, g, c, 0, c, radius, kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(g);
    CGColorSpaceRelease(cs);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [CGXTheme drawerBackgroundColor];
        _appTitle = [@"ChatGPT X" copy];
        _light = [[UIImageView alloc] initWithFrame:self.bounds];
        [self addSubview:_light];
        _logo = [[UIImageView alloc] initWithImage:[CGXWelcomeViewController logoImage]];
        [self addSubview:_logo];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = _appTitle;
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_light release]; [_logo release];
    [_appTitle release]; [_statusText release];
    [super dealloc];
}

- (void)setAppTitle:(NSString *)appTitle {
    if (_appTitle == appTitle || [_appTitle isEqualToString:appTitle]) return;
    [_appTitle release]; _appTitle = [appTitle copy];
    if (_statusShown) [self applyStatus]; else self.accessibilityLabel = _appTitle;
}

- (void)setStatusText:(NSString *)statusText {
    if (_statusText == statusText || [_statusText isEqualToString:statusText]) return;
    [_statusText release]; _statusText = [statusText copy];
    if (_statusShown) [self applyStatus];
}

// VoiceOver only: the splash itself shows nothing but the mark.
- (void)applyStatus {
    NSString *s = _statusText.length ? _statusText : CGXKitL(@"Restoring session…");
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _appTitle ? _appTitle : @"", s];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_finishing) return;
    CGSize s = self.bounds.size;
    if (s.height < 1) return;
    if (!CGSizeEqualToSize(s, _lightSize)) { _lightSize = s; _light.image = [CGXLaunchView lightImageForSize:s]; }
    _light.frame = self.bounds;
    CGSize ls = _logo.image ? _logo.image.size : CGSizeMake(108, 110);
    CGFloat top = [CGXLaunchView logoTopForHeight:s.height]; // the same spot as in the launch image
    _logo.transform = CGAffineTransformIdentity;
    _logo.frame = CGRectMake(round((s.width - ls.width) / 2), top, ls.width, ls.height);
}

- (void)showStatusAfterDelay:(NSTimeInterval)delay {
    if (_finishing) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(revealStatus) object:nil];
    [self performSelector:@selector(revealStatus) withObject:nil afterDelay:delay];
}

- (void)revealStatus {
    if (_finishing || _statusShown) return;
    _statusShown = YES;
    [self applyStatus];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
}

- (void)finish:(CGXLaunchFinish)finish completion:(void (^)(void))completion {
    if (_finishing) return;
    _finishing = YES;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(revealStatus) object:nil];
    self.userInteractionEnabled = NO;
    void (^done)(void) = [[completion copy] autorelease];
    if (finish == CGXLaunchFinishWelcome) {
        CGFloat dy = [CGXWelcomeViewController logoTopForHeight:self.bounds.size.height] - _logo.frame.origin.y;
        [UIView animateWithDuration:.5 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            _light.alpha = 0;
            _logo.frame = CGRectOffset(_logo.frame, 0, dy);
        } completion:^(BOOL f) {
            (void)f;
            [UIView animateWithDuration:.25 animations:^{ self.alpha = 0; } completion:^(BOOL f2) {
                (void)f2; [self removeFromSuperview]; if (done) done();
            }];
        }];
    } else {
        [UIView animateWithDuration:.4 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            self.alpha = 0;
            _logo.transform = CGAffineTransformMakeScale(1.12, 1.12);
        } completion:^(BOOL f) {
            (void)f; [self removeFromSuperview]; if (done) done();
        }];
    }
}
@end
