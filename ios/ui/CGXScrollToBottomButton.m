#import "CGXScrollToBottomButton.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

@interface CGXScrollToBottomButton () { UIImageView *_disc, *_dot; BOOL _shown; }
@end

@implementation CGXScrollToBottomButton
@synthesize hasNewContent = _hasNewContent, shown = _shown;

+ (CGSize)preferredSize { return CGSizeMake(44, 44); }

// A glass disc of `d` pt with a soft drop (0 1px 3px rgba(0,0,0,.38)) and a jade glyph,
// turned by `angle`, in a (d + 4) × (d + 5) image: this button's look, shared with
// other small round controls over content (the Mermaid code switch).
static UIImage *CGXGlassDisc(NSString *glyph, CGFloat d, CGFloat angle, BOOL pressed) {
    BOOL dark = [CGXTheme isDark];
    NSString *key = [NSString stringWithFormat:@"glass-disc-%@-%.0f-%.2f-%d-%d", glyph, d, angle, dark, pressed];
    return [CGXTheme imageForKey:key size:CGSizeMake(d + 4, d + 5) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        (void)r;
        CGRect disc = CGRectMake(2, 1.5, d, d);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 3, CGXHexA(0, dark ? .6 : .38).CGColor);
        CGContextSetFillColorWithColor(ctx, CGXHex(dark ? 0x22302a : 0xf2f6f4).CGColor);
        CGContextFillEllipseInRect(ctx, disc);
        CGContextRestoreGState(ctx);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, disc); CGContextClip(ctx);
        NSArray *fill = dark
            ? (pressed ? [NSArray arrayWithObjects:CGXHex(0x26352e), CGXHex(0x1a2621), nil] : [NSArray arrayWithObjects:CGXHex(0x34483f), CGXHex(0x22302a), nil])
            : (pressed ? [NSArray arrayWithObjects:CGXHex(0xdfe8e3), CGXHex(0xcbd9d1), nil] : [NSArray arrayWithObjects:CGXHex(0xffffff), CGXHex(0xe4ece8), nil]);
        CGXDrawVerticalGradient(ctx, disc, fill, nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, dark ? .10 : .9).CGColor); // inner top light
        CGContextFillRect(ctx, CGRectMake(disc.origin.x, disc.origin.y + 1, disc.size.width, 1));
        CGContextRestoreGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, CGXHex(dark ? 0x101a15 : 0x9fb1a7).CGColor);
        CGContextSetLineWidth(ctx, 1);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(disc, .5, .5));
        CGFloat g = round(d / 2);
        CGContextSaveGState(ctx);
        CGContextTranslateCTM(ctx, CGRectGetMidX(disc), CGRectGetMidY(disc) + .5);
        CGContextRotateCTM(ctx, angle);
        [CGXGlyph drawGlyph:glyph inRect:CGRectMake(-g / 2, -g / 2, g, g) color:(dark ? CGXHex(0x7fdcab) : [CGXTheme jadeColor])];
        CGContextRestoreGState(ctx);
    }];
}
+ (UIImage *)glassDiscWithGlyph:(NSString *)glyph diameter:(CGFloat)diameter pressed:(BOOL)pressed { return CGXGlassDisc(glyph, diameter, 0, pressed); }
// Disc 36 pt with the prototype's "up" arrow (shaft and head), turned to point down.
+ (UIImage *)discImagePressed:(BOOL)pressed { return CGXGlassDisc(@"up", 36, M_PI, pressed); }

// "New below": a 10-pt jade lamp with a light ring, at the disc's top right.
+ (UIImage *)dotImage {
    BOOL dark = [CGXTheme isDark];
    return [CGXTheme imageForKey:(dark ? @"scroll-bottom-dot-dark" : @"scroll-bottom-dot") size:CGSizeMake(12, 12) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetFillColorWithColor(ctx, CGXHex(dark ? 0x22302a : 0xffffff).CGColor);
        CGContextFillEllipseInRect(ctx, r);
        CGRect lamp = CGRectInset(r, 1.5, 1.5);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, lamp); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, lamp, [NSArray arrayWithObjects:CGXHex(0x7fdcab), CGXHex(0x1e9656), nil], nil);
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
        self.accessibilityLabel = CGXKitL(@"Scroll to the latest message");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshLook) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refreshLook];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_disc release]; [_dot release]; [super dealloc]; }

- (void)refreshLook {
    _disc.image = [CGXScrollToBottomButton discImagePressed:self.highlighted];
    _dot.image = [CGXScrollToBottomButton dotImage];
}
- (void)setHighlighted:(BOOL)h { BOOL was = self.highlighted; [super setHighlighted:h]; if (was != h) _disc.image = [CGXScrollToBottomButton discImagePressed:h]; }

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
    self.accessibilityValue = v ? CGXKitL(@"New messages below") : nil;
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
