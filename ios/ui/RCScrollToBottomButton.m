#import "RCScrollToBottomButton.h"
#import "RCTheme.h"
#import "RCGlyph.h"

@interface RCScrollToBottomButton () { UIImageView *_disc, *_dot; BOOL _shown; }
@end

@implementation RCScrollToBottomButton
@synthesize hasNewContent = _hasNewContent, shown = _shown;

+ (CGSize)preferredSize { return CGSizeMake(44, 44); }

// Disc 36 pt with a soft drop (0 1px 3px rgba(0,0,0,.38)) inside a 40 × 41 image.
+ (UIImage *)discImagePressed:(BOOL)pressed {
    BOOL dark = [RCTheme isDark];
    NSString *key = [NSString stringWithFormat:@"scroll-bottom-%d-%d", dark, pressed];
    return [RCTheme imageForKey:key size:CGSizeMake(40, 41) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        (void)r;
        CGRect disc = CGRectMake(2, 1.5, 36, 36);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 3, RCHexA(0, dark ? .6 : .38).CGColor);
        CGContextSetFillColorWithColor(ctx, RCHex(dark ? 0x22302a : 0xf2f6f4).CGColor);
        CGContextFillEllipseInRect(ctx, disc);
        CGContextRestoreGState(ctx);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, disc); CGContextClip(ctx);
        NSArray *fill = dark
            ? (pressed ? [NSArray arrayWithObjects:RCHex(0x26352e), RCHex(0x1a2621), nil] : [NSArray arrayWithObjects:RCHex(0x34483f), RCHex(0x22302a), nil])
            : (pressed ? [NSArray arrayWithObjects:RCHex(0xdfe8e3), RCHex(0xcbd9d1), nil] : [NSArray arrayWithObjects:RCHex(0xffffff), RCHex(0xe4ece8), nil]);
        RCDrawVerticalGradient(ctx, disc, fill, nil);
        CGContextSetFillColorWithColor(ctx, RCHexA(0xffffff, dark ? .10 : .9).CGColor); // inner top light
        CGContextFillRect(ctx, CGRectMake(disc.origin.x, disc.origin.y + 1, disc.size.width, 1));
        CGContextRestoreGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, RCHex(dark ? 0x101a15 : 0x9fb1a7).CGColor);
        CGContextSetLineWidth(ctx, 1);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(disc, .5, .5));
        // The prototype's "up" arrow (shaft and head), turned to point down.
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, CGRectGetMidX(disc), CGRectGetMidY(disc) + .5);
        CGContextRotateCTM(ctx, M_PI);
        [RCGlyph drawGlyph:@"up" inRect:CGRectMake(-9, -9, 18, 18) color:(dark ? RCHex(0x7fdcab) : [RCTheme jadeColor])];
        CGContextRestoreGState(ctx);
    }];
}

// "New below": a 10-pt jade lamp with a light ring, at the disc's top right.
+ (UIImage *)dotImage {
    BOOL dark = [RCTheme isDark];
    return [RCTheme imageForKey:(dark ? @"scroll-bottom-dot-dark" : @"scroll-bottom-dot") size:CGSizeMake(12, 12) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetFillColorWithColor(ctx, RCHex(dark ? 0x22302a : 0xffffff).CGColor);
        CGContextFillEllipseInRect(ctx, r);
        CGRect lamp = CGRectInset(r, 1.5, 1.5);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, lamp); CGContextClip(ctx);
        RCDrawVerticalGradient(ctx, lamp, [NSArray arrayWithObjects:RCHex(0x7fdcab), RCHex(0x1e9656), nil], nil);
        CGContextRestoreGState(ctx);
    }];
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _disc = [[UIImageView alloc] initWithFrame:CGRectZero];
        _disc.userInteractionEnabled = NO;
        [self addSubview:_disc];
        _dot = [[UIImageView alloc] initWithFrame:CGRectZero];
        _dot.userInteractionEnabled = NO;
        _dot.hidden = YES;
        [self addSubview:_dot];
        self.alpha = 0;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = RCL(@"Scroll to the latest message");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshLook) name:RCThemeAppearanceDidChangeNotification object:nil];
        [self refreshLook];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_disc release]; [_dot release]; [super dealloc]; }

- (void)refreshLook {
    _disc.image = [RCScrollToBottomButton discImagePressed:self.highlighted];
    _dot.image = [RCScrollToBottomButton dotImage];
}
- (void)setHighlighted:(BOOL)h { BOOL was = self.highlighted; [super setHighlighted:h]; if (was != h) _disc.image = [RCScrollToBottomButton discImagePressed:h]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    _disc.frame = CGRectMake(floor(CGRectGetMidX(b) - 20), floor(CGRectGetMidY(b) - 20.5), 40, 41);
    _dot.frame = CGRectMake(CGRectGetMinX(_disc.frame) + 27, CGRectGetMinY(_disc.frame), 12, 12);
}

- (void)setHasNewContent:(BOOL)v {
    if (v == _hasNewContent) return;
    _hasNewContent = v;
    _dot.hidden = !v;
    self.accessibilityValue = v ? RCL(@"New messages below") : nil;
}

- (void)setShown:(BOOL)shown animated:(BOOL)animated {
    if (shown == _shown) return;
    _shown = shown;
    self.userInteractionEnabled = shown;
    self.accessibilityElementsHidden = !shown;
    void (^apply)(void) = ^{ self.alpha = shown ? 1 : 0; self.transform = shown ? CGAffineTransformIdentity : CGAffineTransformMakeScale(.6, .6); };
    if (!animated) { apply(); return; }
    if (shown && self.alpha < .01) self.transform = CGAffineTransformMakeScale(.6, .6);
    [UIView animateWithDuration:.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:apply completion:nil];
}
@end
