#import "CGXTheme.h"
#import "../localization/CGXLocalization.h"

NSString *const CGXThemeTextSizeDidChangeNotification = @"CGXThemeTextSizeDidChangeNotification";
NSString *const CGXThemeAppearanceDidChangeNotification = @"CGXThemeAppearanceDidChangeNotification";

BOOL CGXIsPad(void) {
    return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad;
}
UIColor *CGXHexA(unsigned rgb, CGFloat alpha) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xff) / 255.0 green:((rgb >> 8) & 0xff) / 255.0 blue:(rgb & 0xff) / 255.0 alpha:alpha];
}
UIColor *CGXHex(unsigned rgb) { return CGXHexA(rgb, 1); }

static NSParagraphStyle *CGXWrapStyle(NSTextAlignment alignment) {
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.alignment = alignment;
    ps.lineBreakMode = NSLineBreakByWordWrapping;
    return ps;
}

void CGXLabelSetText(UILabel *label, NSString *text) {
    label.numberOfLines = 0;
    if (!text.length) { label.attributedText = nil; label.text = text; return; }
    NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:label.font, NSFontAttributeName,
                       (label.textColor ? label.textColor : [UIColor blackColor]), NSForegroundColorAttributeName,
                       CGXWrapStyle(label.textAlignment), NSParagraphStyleAttributeName, nil];
    label.attributedText = [[[NSAttributedString alloc] initWithString:text attributes:a] autorelease];
}

// On an iPad «iPhone» in a kit string reads «iPad»; a model name («iPhone 5») stays.
static NSString *CGXKitDeviceText(NSString *text) {
    if (!text.length || !CGXIsPad() || [text rangeOfString:@"iPhone"].location == NSNotFound) return text;
    static NSRegularExpression *re = nil;
    if (!re) re = [[NSRegularExpression alloc] initWithPattern:@"iPhone(?! ?[0-9])" options:0 error:NULL];
    return [re stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"iPad"];
}

NSString *CGXKitL(NSString *english) {
    if (!english.length) return english;
    return CGXKitDeviceText([[NSBundle mainBundle] localizedStringForKey:english value:english table:@"Kit"]);
}

NSString *CGXKitCountL(NSString *key, NSUInteger n) {
    NSString *format = CGXKitL([NSString stringWithFormat:@"%@ (%@)", key, CGXPluralCategory(n)]);
    return [format stringByReplacingOccurrencesOfString:@"%lu" withString:[NSString stringWithFormat:@"%lu", (unsigned long)n]];
}

UIFont *CGXTextViewFont(UIFont *font) {
    CGFloat size = font ? font.pointSize : 16;
    NSString *name = font.fontName;
    if (font && ![name hasPrefix:@"."]) return font;
    BOOL bold = [name rangeOfString:@"Bold"].location != NSNotFound, italic = [name rangeOfString:@"Italic"].location != NSNotFound;
    NSString *named = bold ? (italic ? @"HelveticaNeue-BoldItalic" : @"HelveticaNeue-Bold") : (italic ? @"HelveticaNeue-Italic" : @"HelveticaNeue");
    UIFont *f = [UIFont fontWithName:named size:size];
    if (!f) f = [UIFont fontWithName:(bold ? @"Helvetica-Bold" : @"Helvetica") size:size];
    return f ? f : (font ? font : [UIFont systemFontOfSize:size]);
}

NSDictionary *CGXTextViewAttributes(UIFont *font, UIColor *color) {
    return [NSDictionary dictionaryWithObjectsAndKeys:CGXTextViewFont(font), NSFontAttributeName, (color ? color : [UIColor blackColor]), NSForegroundColorAttributeName, nil];
}

CGSize CGXMeasureText(NSString *text, UIFont *font, CGFloat width) {
    if (!text.length || !font) return CGSizeZero;
    NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, CGXWrapStyle(NSTextAlignmentLeft), NSParagraphStyleAttributeName, nil];
    CGRect r = [[[[NSAttributedString alloc] initWithString:text attributes:a] autorelease] boundingRectWithSize:CGSizeMake(width, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
    return CGSizeMake(ceil(r.size.width), ceil(r.size.height));
}

NSString *CGXDisplayText(NSString *text) {
    if (!text || [text rangeOfString:@"\u20BD"].location == NSNotFound) return text;
    return [text stringByReplacingOccurrencesOfString:@"\u20BD" withString:CGXKitL(@"RUB")];
}

void CGXDrawVerticalGradient(CGContextRef ctx, CGRect rect, NSArray *colors, NSArray *locations) {
    if (colors.count == 0) return;
    if (colors.count == 1) { CGContextSetFillColorWithColor(ctx, [[colors objectAtIndex:0] CGColor]); CGContextFillRect(ctx, rect); return; }
    NSMutableArray *cg = [NSMutableArray arrayWithCapacity:colors.count];
    for (UIColor *c in colors) [cg addObject:(id)c.CGColor];
    CGFloat *locs = NULL;
    if (locations.count == colors.count) {
        locs = malloc(sizeof(CGFloat) * colors.count);
        for (NSUInteger i = 0; i < colors.count; i++) locs[i] = [[locations objectAtIndex:i] floatValue];
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColors(space, (CFArrayRef)cg, locs);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, rect);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, CGRectGetMinY(rect)), CGPointMake(0, CGRectGetMaxY(rect)), 0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
    CGColorSpaceRelease(space);
    free(locs);
}

CGPathRef CGXCreateRoundedRectPath(CGRect r, CGFloat radius) {
    radius = MIN(radius, MIN(r.size.width, r.size.height) / 2);
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, CGRectGetMinX(r) + radius, CGRectGetMinY(r));
    CGPathAddArcToPoint(p, NULL, CGRectGetMaxX(r), CGRectGetMinY(r), CGRectGetMaxX(r), CGRectGetMaxY(r), radius);
    CGPathAddArcToPoint(p, NULL, CGRectGetMaxX(r), CGRectGetMaxY(r), CGRectGetMinX(r), CGRectGetMaxY(r), radius);
    CGPathAddArcToPoint(p, NULL, CGRectGetMinX(r), CGRectGetMaxY(r), CGRectGetMinX(r), CGRectGetMinY(r), radius);
    CGPathAddArcToPoint(p, NULL, CGRectGetMinX(r), CGRectGetMinY(r), CGRectGetMaxX(r), CGRectGetMinY(r), radius);
    CGPathCloseSubpath(p);
    return p;
}

static CGXTextSize gTextSize = CGXTextSizeNormal;
static CGXAppearance gAppearance = CGXAppearanceLight;

// iOS 6 grouped cells: selected background must round only its outer corners.
@interface CGXGroupedSelectionView : UIView { CGXGroupedRowPosition _position; }
- (id)initWithPosition:(CGXGroupedRowPosition)position;
@end
@implementation CGXGroupedSelectionView
- (id)initWithPosition:(CGXGroupedRowPosition)position {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 300, 44)])) { _position = position; self.opaque = NO; self.contentMode = UIViewContentModeRedraw; }
    return self;
}
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = CGRectInset(self.bounds, 1, 0);
    CGFloat r = 8, minX = CGRectGetMinX(b), maxX = CGRectGetMaxX(b), minY = CGRectGetMinY(b), maxY = CGRectGetMaxY(b);
    BOOL top = _position == CGXGroupedRowTop || _position == CGXGroupedRowSingle;
    BOOL bottom = _position == CGXGroupedRowBottom || _position == CGXGroupedRowSingle;
    if (top) minY += 1;
    if (bottom) maxY -= 1;
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, minX, (minY + maxY) / 2);
    if (top) { CGPathAddArcToPoint(p, NULL, minX, minY, maxX, minY, r); CGPathAddArcToPoint(p, NULL, maxX, minY, maxX, maxY, r); }
    else { CGPathAddLineToPoint(p, NULL, minX, minY); CGPathAddLineToPoint(p, NULL, maxX, minY); }
    if (bottom) { CGPathAddArcToPoint(p, NULL, maxX, maxY, minX, maxY, r); CGPathAddArcToPoint(p, NULL, minX, maxY, minX, minY, r); }
    else { CGPathAddLineToPoint(p, NULL, maxX, maxY); CGPathAddLineToPoint(p, NULL, minX, maxY); }
    CGPathCloseSubpath(p);
    CGContextAddPath(ctx, p);
    CGContextClip(ctx);
    CGXDrawVerticalGradient(ctx, CGRectMake(minX, minY, maxX - minX, maxY - minY), [NSArray arrayWithObjects:CGXHex(0x3cb67b), CGXHex(0x13804c), nil], nil);
    CGPathRelease(p);
}
@end

@interface CGXThemeActivityPopoverHolder : NSObject <UIPopoverControllerDelegate>
@property (nonatomic, retain) UIPopoverController *popover;
@end
@implementation CGXThemeActivityPopoverHolder
@synthesize popover = _popover;
+ (instancetype)shared {
    static CGXThemeActivityPopoverHolder *h = nil;
    if (!h) h = [[self alloc] init];
    return h;
}
- (void)popoverControllerDidDismissPopover:(UIPopoverController *)popover {
    if (popover == _popover) { _popover.delegate = nil; [_popover release]; _popover = nil; }
}
- (void)dealloc { _popover.delegate = nil; [_popover release]; [super dealloc]; }
@end

@implementation CGXTheme

#pragma mark - Device idiom

+ (BOOL)isPad { return CGXIsPad(); }
+ (CGFloat)readingColumnMaxWidth { return CGXIsPad() ? 700.0f : CGFLOAT_MAX; }
+ (void)presentFormSheet:(UIViewController *)controller fromViewController:(UIViewController *)presenter animated:(BOOL)animated completion:(void (^)(void))completion {
    if (!controller || !presenter) return;
    if (CGXIsPad()) {
        controller.modalPresentationStyle = UIModalPresentationFormSheet;
    }
    [presenter presentViewController:controller animated:animated completion:completion];
}
+ (void)presentActivityController:(UIActivityViewController *)activity fromViewController:(UIViewController *)presenter anchorView:(UIView *)anchor {
    if (!activity || !presenter) return;
    if (CGXIsPad()) {
        CGXThemeActivityPopoverHolder *h = [CGXThemeActivityPopoverHolder shared];
        [self dismissActivityPopoverAnimated:NO];
        UIPopoverController *pop = [[[UIPopoverController alloc] initWithContentViewController:activity] autorelease];
        pop.delegate = h;
        h.popover = pop;
        UIView *host = (anchor && anchor.window) ? anchor : presenter.view;
        CGRect rect = (anchor && anchor.window) ? anchor.bounds : CGRectMake(floor(host.bounds.size.width / 2), floor(host.bounds.size.height / 2), 1, 1);
        [pop presentPopoverFromRect:rect inView:host permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
        return;
    }
    [presenter presentViewController:activity animated:YES completion:nil];
}
+ (void)dismissActivityPopoverAnimated:(BOOL)animated {
    CGXThemeActivityPopoverHolder *h = [CGXThemeActivityPopoverHolder shared];
    if (!h.popover) return;
    h.popover.delegate = nil; [h.popover dismissPopoverAnimated:animated]; h.popover = nil;
}

#pragma mark - Text sizes

+ (CGXTextSize)textSize { return gTextSize; }
+ (void)setTextSize:(CGXTextSize)size {
    if (size > CGXTextSizeXLarge) size = CGXTextSizeXLarge;
    if (size == gTextSize) return;
    gTextSize = size;
    [[NSNotificationCenter defaultCenter] postNotificationName:CGXThemeTextSizeDidChangeNotification object:nil];
}
+ (UIFont *)bodyFontForSize:(CGXTextSize)size {
    static const CGFloat phonePts[] = {14, 15, 16, 19, 22};
    static const CGFloat padPts[]   = {15, 16, 17, 20, 24};
    const CGFloat *pts = CGXIsPad() ? padPts : phonePts;
    return [UIFont systemFontOfSize:pts[MIN((int)size, 4)]];
}
+ (CGFloat)bodyLineHeightForSize:(CGXTextSize)size answer:(BOOL)answer {
    if (CGXIsPad()) {
        static const CGFloat padBubble[] = {19, 21, 22, 27, 31};
        static const CGFloat padAnswer[] = {20, 22, 24, 27, 31};
        return (answer ? padAnswer : padBubble)[MIN((int)size, 4)];
    }
    static const CGFloat lh[] = {18, 20, 21, 26, 29};
    if (size == CGXTextSizeNormal && answer) return 22;
    return lh[MIN((int)size, 4)];
}
+ (UIFont *)bodyFont { return [self bodyFontForSize:gTextSize]; }
+ (CGFloat)bodyLineHeight:(BOOL)answer { return [self bodyLineHeightForSize:gTextSize answer:answer]; }
+ (NSString *)nameForTextSize:(CGXTextSize)size {
    NSArray *n = [NSArray arrayWithObjects:@"XS", @"S", @"M", @"L", @"XL", nil];
    return [n objectAtIndex:MIN((int)size, 4)];
}

#pragma mark - Appearance

+ (CGXAppearance)appearance { return gAppearance; }
+ (BOOL)isDark { return gAppearance == CGXAppearanceDark; }
+ (CGXBarVariant)defaultBarVariant { return gAppearance == CGXAppearanceDark ? CGXBarVariantDark : CGXBarVariantJade; }
+ (void)setAppearance:(CGXAppearance)appearance {
    if (appearance != CGXAppearanceDark) appearance = CGXAppearanceLight;
    if (appearance == gAppearance) return;
    gAppearance = appearance;
    // iOS 6 tints the status bar on iPhone only; iPad always keeps a black status bar.
    UIStatusBarStyle sbStyle = (CGXIsPad() || appearance == CGXAppearanceDark) ? UIStatusBarStyleBlackOpaque : UIStatusBarStyleDefault;
    [[UIApplication sharedApplication] setStatusBarStyle:sbStyle animated:YES];
    [self applyAppearance];
    [[NSNotificationCenter defaultCenter] postNotificationName:CGXThemeAppearanceDidChangeNotification object:nil];
}
+ (UIColor *)contentBackgroundColor { return gAppearance == CGXAppearanceDark ? [self linenGraphiteDeepColor] : [self linenLightColor]; }
+ (UIColor *)drawerBackgroundColor { return gAppearance == CGXAppearanceDark ? [self linenGraphiteColor] : [self linenDarkColor]; }
+ (UIColor *)paperBackgroundColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x1a1b1d) : [UIColor whiteColor]; }
+ (UIColor *)groupedCellColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x232427) : [UIColor whiteColor]; }
+ (UIColor *)groupedSeparatorColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x313236) : CGXHex(0xc6d1cb); }
+ (UIColor *)engravedTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xa9aaaf) : CGXHex(0x4b5d55); }
+ (UIColor *)noteTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xa9aaaf) : CGXHex(0x5f6f67); }
+ (UIColor *)metaTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xa9aaaf) : CGXHex(0x6b7a72); }
+ (UIColor *)engravedShadowColor { return gAppearance == CGXAppearanceDark ? [UIColor blackColor] : CGXHexA(0xffffff, .8); }
+ (CGSize)engravedShadowOffset { return gAppearance == CGXAppearanceDark ? CGSizeMake(0, -1) : CGSizeMake(0, 1); }
+ (UIColor *)answerTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xe8e8ea) : CGXHex(0x1d2924); }
+ (UIColor *)answerSecondaryColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x9a9ba0) : CGXHex(0x6b7a72); }
+ (UIColor *)cardColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x232427) : [UIColor whiteColor]; }
+ (UIColor *)cardHeldColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x2c2d30) : CGXHex(0xeef5f1); }
// Read-aloud player: graphite glass (iOS 6 media controls), deeper in dark appearance.
+ (UIColor *)readAloudTopColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x4a5257) : CGXHex(0x6a7379); }
+ (UIColor *)readAloudBottomColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x1c2023) : CGXHex(0x2b3134); }
+ (UIColor *)readAloudInkColor { return CGXHex(0xf6f8f9); }
+ (UIColor *)readAloudSecondaryInkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x99a3a9) : CGXHex(0xaeb8be); }
+ (UIColor *)readAloudFailureInkColor { return CGXHex(0xffb3a6); }
+ (UIColor *)readAloudStrokeColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x050607) : CGXHex(0x15191b); }
+ (UIColor *)readAloudGrooveColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x0c0e0f) : CGXHex(0x181c1f); }
+ (UIColor *)readAloudFillColor { return CGXHex(0xf4f7f8); }
+ (UIColor *)cardStrokeColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x333438) : CGXHex(0xc7d2cc); }

#pragma mark - Palette

+ (UIColor *)inkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xececee) : CGXHex(0x1d2924); }
+ (UIColor *)secondaryInkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x9a9ba0) : CGXHex(0x6b7a72); }
+ (UIColor *)headerInkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xa9aaaf) : CGXHex(0x4b5d55); }
+ (UIColor *)linkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x7fdcab) : CGXHex(0x1c7449); }
+ (UIColor *)jadeColor { return CGXHex(0x1f8a57); }
+ (UIColor *)warningInkColor { return CGXHex(0xa26b00); }
+ (UIColor *)errorInkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xff7a6e) : CGXHex(0xa3261a); }
+ (UIColor *)attentionInkColor { return [self isDark] ? CGXHex(0x8fbaf0) : CGXHex(0x2d6db3); }
+ (UIColor *)successInkColor { return [self isDark] ? CGXHex(0x6fd39a) : CGXHex(0x1d7f46); }
+ (UIColor *)cautionInkColor { return [self isDark] ? CGXHex(0xf0b64e) : CGXHex(0xa26b00); }
+ (UIColor *)insetSurfaceColor { return [self isDark] ? CGXHex(0x2a2b2e) : CGXHex(0xf1f4f2); }
+ (UIColor *)trackColor { return [self isDark] ? CGXHex(0x3a3b3f) : CGXHex(0xdde4e0); }
+ (NSArray *)chartSeriesColors {
    if ([self isDark]) return [NSArray arrayWithObjects:CGXHex(0x5fcf92), CGXHex(0x7fb2f0), CGXHex(0xf0b64e), CGXHex(0xe98bd0), CGXHex(0xa99bf2), CGXHex(0xff8a7a), nil];
    return [NSArray arrayWithObjects:CGXHex(0x1f8a57), CGXHex(0x2d6db3), CGXHex(0xd08a00), CGXHex(0xb5428f), CGXHex(0x6a55c8), CGXHex(0xc8402f), nil];
}
+ (UIColor *)cardBorderColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x333438) : CGXHex(0xc7d2cc); }
+ (UIColor *)hairlineColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x313236) : CGXHex(0xdfe6e2); }
+ (UIColor *)textShadowLight { return CGXHexA(0xffffff, .8); }
+ (UIColor *)linenLightColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-light.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0xe8eee9);
}
+ (UIColor *)linenDarkColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-dark.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0x1e4838);
}
+ (UIColor *)linenGraphiteColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-graphite.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0x252629);
}
+ (UIColor *)linenGraphiteDeepColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-graphite-deep.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0x18191b);
}

#pragma mark - Image cache

+ (UIImage *)imageForKey:(NSString *)key size:(CGSize)size capInsets:(UIEdgeInsets)caps drawing:(void (^)(CGContextRef, CGRect))draw {
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [[NSMutableDictionary alloc] init];
    UIImage *img = [cache objectForKey:key];
    if (img) return img;
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    draw(UIGraphicsGetCurrentContext(), CGRectMake(0, 0, size.width, size.height));
    img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    // Stretch, never the iOS 6 default (tile): a tiled stretchable image in a UIImageView
    // that keeps resizing (a streaming answer card) crashed UIKit on iOS 6.1.4 (device).
    if (!UIEdgeInsetsEqualToEdgeInsets(caps, UIEdgeInsetsZero)) img = [img resizableImageWithCapInsets:caps resizingMode:UIImageResizingModeStretch];
    if (img) [cache setObject:img forKey:key];
    return img;
}

+ (UIImage *)appIconImage:(CGFloat)points {
    NSString *name = points > 64 ? @"rc-app-icon-72.png" : (points > 40 ? @"rc-app-icon-57.png" : @"rc-app-icon-29.png");
    UIImage *img = [UIImage imageNamed:name];
    if (!img && points > 64) img = [UIImage imageNamed:@"rc-app-icon-57.png"];
    if (img) return img;
    NSString *key = [NSString stringWithFormat:@"appicon-fallback-%g", points];
    return [self imageForKey:key size:CGSizeMake(points, points) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGPathRef p = CGXCreateRoundedRectPath(r, points * .18);
        CGContextAddPath(ctx, p); CGContextClip(ctx); CGPathRelease(p);
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(0x7fdcab), CGXHex(0x1e9656), nil], nil);
    }];
}

+ (void)drawBrandMark:(CGXBrandMark)mark inRect:(CGRect)r grey:(BOOL)grey {
    NSString *name = mark == CGXBrandMarkEmbossedWhite ? @"rc-mark-embossed-white.png"
        : mark == CGXBrandMarkEmbossedEmerald ? @"rc-mark-embossed-emerald.png"
        : [self isDark] ? @"rc-mark-debossed-dark.png" : @"rc-mark-debossed-light.png";
    UIImage *src = [UIImage imageNamed:name];
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    if (!src) {
        // Artwork missing: the app tile with its iOS 6 corner, inset like the mark's padding.
        src = [self appIconImage:57];
        r = CGRectInset(r, round(r.size.width * .125), round(r.size.height * .125));
        CGPathRef p = CGXCreateRoundedRectPath(r, r.size.width * .18);
        CGContextAddPath(ctx, p); CGContextClip(ctx); CGPathRelease(p);
    }
    CGContextBeginTransparencyLayer(ctx, NULL);
    [src drawInRect:r];
    if (grey) {
        // -webkit-filter: grayscale(1): keep luminosity, drop colour, then cut back to the mark's alpha
        CGContextSetBlendMode(ctx, kCGBlendModeColor);
        CGContextSetFillColorWithColor(ctx, [UIColor grayColor].CGColor);
        CGContextFillRect(ctx, r);
        [src drawInRect:r blendMode:kCGBlendModeDestinationIn alpha:1];
    }
    CGContextEndTransparencyLayer(ctx);
    CGContextRestoreGState(ctx);
}

+ (UIImage *)brandMarkImage:(CGXBrandMark)mark size:(CGFloat)points grey:(BOOL)grey {
    BOOL dark = mark == CGXBrandMarkDebossed && [self isDark];
    NSString *key = [NSString stringWithFormat:@"brandmark-%d-%g-%d-%d", mark, points, grey, dark];
    return [self imageForKey:key size:CGSizeMake(points, points) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        (void)ctx; [CGXTheme drawBrandMark:mark inRect:r grey:grey];
    }];
}

#pragma mark - Bars

static void CGXDrawBar(CGContextRef ctx, CGRect r, unsigned c0, unsigned c1, unsigned c2, unsigned c3, unsigned hi, CGFloat hiAlpha, unsigned border, BOOL borderBottom) {
    NSArray *colors = [NSArray arrayWithObjects:CGXHex(c0), CGXHex(c1), CGXHex(c2), CGXHex(c3), nil];
    NSArray *locs = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:.5], [NSNumber numberWithFloat:.51], [NSNumber numberWithFloat:1], nil];
    CGXDrawVerticalGradient(ctx, r, colors, locs);
    CGFloat px = 1.0 / [UIScreen mainScreen].scale;
    CGContextSetFillColorWithColor(ctx, CGXHexA(hi, hiAlpha).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, borderBottom ? 0 : px, r.size.width, px * (borderBottom ? 1 : 1)));
    CGContextSetFillColorWithColor(ctx, CGXHex(border).CGColor);
    CGContextFillRect(ctx, borderBottom ? CGRectMake(0, r.size.height - px, r.size.width, px) : CGRectMake(0, 0, r.size.width, px));
}

+ (CGXBarVariant)effectiveBarVariant:(CGXBarVariant)variant {
    if (gAppearance == CGXAppearanceDark && (variant == CGXBarVariantJade || variant == CGXBarVariantSide)) {
        return CGXBarVariantDark;
    }
    return variant;
}

+ (UIImage *)navigationBarBackgroundForVariant:(CGXBarVariant)variant {
    CGXBarVariant eff = [self effectiveBarVariant:variant];
    NSString *key = [NSString stringWithFormat:@"navbar-%d", eff];
    return [self imageForKey:key size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        if (eff == CGXBarVariantTemporary) CGXDrawBar(ctx, r, 0x8b969c, 0x5b666c, 0x4b555b, 0x3a4348, 0xffffff, .4, 0x1d2326, YES);
        else if (eff == CGXBarVariantDark) CGXDrawBar(ctx, r, 0x4a4a4c, 0x2a2a2c, 0x1c1c1e, 0x111111, 0xffffff, .2, 0x000000, YES);
        else if (eff == CGXBarVariantSide) CGXDrawBar(ctx, r, 0x56806e, 0x2d5646, 0x1f4537, 0x173729, 0xc8ffe1, .28, 0x06140d, YES);
        else CGXDrawBar(ctx, r, 0x6fcf9f, 0x36a774, 0x23935f, 0x1a7f51, 0xdcffec, .55, 0x0d4f33, YES);
    }];
}

+ (UIImage *)toolbarBackground {
    BOOL dark = gAppearance == CGXAppearanceDark;
    return [self imageForKey:(dark ? @"toolbar-dark" : @"toolbar") size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        if (dark) CGXDrawBar(ctx, r, 0x4a4a4c, 0x2a2a2c, 0x1c1c1e, 0x111111, 0xffffff, .18, 0x000000, NO);
        else CGXDrawBar(ctx, r, 0x5cc391, 0x2a9a68, 0x1f8b5b, 0x187a4f, 0xdcffec, .45, 0x0d4f33, NO);
    }];
}

+ (UIImage *)barShadow {
    return [self imageForKey:@"barshadow" size:CGSizeMake(1, 3) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHexA(0, .3), CGXHexA(0, 0), nil], nil);
    }];
}

+ (UIColor *)barButtonTintForVariant:(CGXBarVariant)variant {
    CGXBarVariant eff = [self effectiveBarVariant:variant];
    if (eff == CGXBarVariantJade) return CGXHex(0x1f8656);
    if (eff == CGXBarVariantSide) return CGXHex(0x234b3b);
    if (eff == CGXBarVariantDark) return CGXHex(0x3a3a3c);
    return CGXHex(0x4b555b);
}

+ (NSDictionary *)navigationTitleAttributes:(CGXBarVariant)variant {
    CGXBarVariant eff = [self effectiveBarVariant:variant];
    return [NSDictionary dictionaryWithObjectsAndKeys:
            [UIFont boldSystemFontOfSize:20], UITextAttributeFont,
            [UIColor whiteColor], UITextAttributeTextColor,
            (eff == CGXBarVariantJade ? CGXHexA(0x00371c, .65) : CGXHexA(0, .7)), UITextAttributeTextShadowColor,
            [NSValue valueWithUIOffset:UIOffsetMake(0, -1)], UITextAttributeTextShadowOffset, nil];
}

+ (void)styleNavigationBar:(UINavigationBar *)bar variant:(CGXBarVariant)variant {
    CGXBarVariant eff = [self effectiveBarVariant:variant];
    [bar setBackgroundImage:[self navigationBarBackgroundForVariant:eff] forBarMetrics:UIBarMetricsDefault];
    bar.tintColor = eff == CGXBarVariantJade ? CGXHex(0x23935f) : (eff == CGXBarVariantSide ? CGXHex(0x1f4537) : (eff == CGXBarVariantTemporary ? CGXHex(0x4b555b) : CGXHex(0x1c1c1e)));
    bar.titleTextAttributes = [self navigationTitleAttributes:eff];
    if ([bar respondsToSelector:@selector(setShadowImage:)]) bar.shadowImage = [self barShadow];
}

+ (void)styleToolbar:(UIToolbar *)toolbar {
    [toolbar setBackgroundImage:[self toolbarBackground] forToolbarPosition:UIToolbarPositionAny barMetrics:UIBarMetricsDefault];
    toolbar.tintColor = gAppearance == CGXAppearanceDark ? CGXHex(0x1c1c1e) : CGXHex(0x1f8b5b);
}

+ (void)styleDarkSearchBar:(UISearchBar *)bar {
    BOOL dark = gAppearance == CGXAppearanceDark;
    bar.tintColor = dark ? CGXHex(0x222326) : CGXHex(0x234a3b);
    bar.backgroundImage = [self imageForKey:(dark ? @"searchbar-graphite" : @"searchbar-dark") size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        if (dark) CGXDrawBar(ctx, r, 0x3d3e42, 0x2e2f33, 0x26272a, 0x222326, 0xffffff, .10, 0x000000, YES);
        else CGXDrawBar(ctx, r, 0x2c5143, 0x234a3b, 0x1f4535, 0x183a2d, 0xffffff, .12, 0x0a2219, YES);
    }];
}

+ (void)applyAppearance {
    BOOL dark = gAppearance == CGXAppearanceDark;
    CGXBarVariant v = dark ? CGXBarVariantDark : CGXBarVariantJade;
    if (CGXIsPad()) {
        [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleBlackOpaque animated:NO];
    }
    UINavigationBar *nav = [UINavigationBar appearance];
    [nav setBackgroundImage:[self navigationBarBackgroundForVariant:v] forBarMetrics:UIBarMetricsDefault];
    [nav setTintColor:dark ? CGXHex(0x1c1c1e) : CGXHex(0x23935f)];
    [nav setTitleTextAttributes:[self navigationTitleAttributes:v]];
    [nav setShadowImage:[self barShadow]];

    UIToolbar *tb = [UIToolbar appearance];
    [tb setBackgroundImage:[self toolbarBackground] forToolbarPosition:UIToolbarPositionAny barMetrics:UIBarMetricsDefault];
    [tb setTintColor:dark ? CGXHex(0x1c1c1e) : CGXHex(0x1f8b5b)];

    UIBarButtonItem *bbi = [UIBarButtonItem appearance];
    UIColor *bbTint = [self barButtonTintForVariant:v];
    [bbi setTintColor:bbTint];
    NSDictionary *bt = [NSDictionary dictionaryWithObjectsAndKeys:
                        [UIFont boldSystemFontOfSize:12], UITextAttributeFont,
                        [UIColor whiteColor], UITextAttributeTextColor,
                        (dark ? CGXHexA(0, .7) : CGXHexA(0x002d16, .7)), UITextAttributeTextShadowColor,
                        [NSValue valueWithUIOffset:UIOffsetMake(0, -1)], UITextAttributeTextShadowOffset, nil];
    [bbi setTitleTextAttributes:bt forState:UIControlStateNormal];

    [[UISwitch appearance] setOnTintColor:CGXHex(0x2ea96a)];
    [[UISegmentedControl appearance] setTintColor:dark ? CGXHex(0x3a3a3c) : CGXHex(0x23905e)];
    [[UISearchBar appearance] setTintColor:dark ? CGXHex(0x26272a) : CGXHex(0xa7b7af)];
    [[UIProgressView appearance] setProgressTintColor:CGXHex(0x33ad6c)];
    [[UISlider appearance] setMinimumTrackTintColor:CGXHex(0x1f9a5a)];
    // Temporary-chat and dark bars recolour their own bar buttons.
    [[UIBarButtonItem appearanceWhenContainedIn:[UINavigationBar class], nil] setTintColor:bbTint];
}

#pragma mark - Grouped tables

+ (void)styleGroupedTableView:(UITableView *)table {
    UIView *bg = [[[UIView alloc] initWithFrame:table.bounds] autorelease];
    bg.backgroundColor = [self contentBackgroundColor];
    table.backgroundView = bg;
    table.separatorColor = [self groupedSeparatorColor];
}

+ (CGXGroupedRowPosition)positionForRow:(NSInteger)row count:(NSInteger)count {
    if (count <= 1) return CGXGroupedRowSingle;
    if (row == 0) return CGXGroupedRowTop;
    if (row == count - 1) return CGXGroupedRowBottom;
    return CGXGroupedRowMiddle;
}

+ (void)styleGroupedCell:(UITableViewCell *)cell position:(CGXGroupedRowPosition)position {
    cell.backgroundColor = [self groupedCellColor];
    cell.selectedBackgroundView = [[[CGXGroupedSelectionView alloc] initWithPosition:position] autorelease];
    cell.textLabel.textColor = [self inkColor];
    cell.textLabel.highlightedTextColor = [UIColor whiteColor];
    cell.detailTextLabel.textColor = [self isDark] ? CGXHex(0x7fdcab) : CGXHex(0x3c6f57);
    cell.detailTextLabel.highlightedTextColor = [UIColor whiteColor];
}

+ (UIView *)checkmarkAccessoryView {
    BOOL dark = gAppearance == CGXAppearanceDark;
    UIImage *img = [self imageForKey:(dark ? @"cell-check-dark" : @"cell-check") size:CGSizeMake(16, 16) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetStrokeColorWithColor(ctx, (dark ? CGXHex(0x3fbf7f) : CGXHex(0x1f7d52)).CGColor);
        CGContextSetLineWidth(ctx, 3);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextMoveToPoint(ctx, 2.5, 8.5); CGContextAddLineToPoint(ctx, 6.5, 12.5); CGContextAddLineToPoint(ctx, 13.5, 3);
        CGContextStrokePath(ctx);
        (void)r;
    }];
    UIImage *hi = [self imageForKey:@"cell-check-hi" size:CGSizeMake(16, 16) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);
        CGContextSetLineWidth(ctx, 3);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextMoveToPoint(ctx, 2.5, 8.5); CGContextAddLineToPoint(ctx, 6.5, 12.5); CGContextAddLineToPoint(ctx, 13.5, 3);
        CGContextStrokePath(ctx);
        (void)r;
    }];
    UIImageView *v = [[[UIImageView alloc] initWithImage:img highlightedImage:hi] autorelease];
    v.isAccessibilityElement = NO;
    return v;
}

+ (UIView *)groupedHeaderViewWithTitle:(NSString *)title width:(CGFloat)width {
    CGFloat inset = CGXIsPad() ? (width <= 560 ? 40 : (width >= 740 ? 54 : 42)) : 20;
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(inset, 17, width - inset * 2, 21)] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.font = [UIFont boldSystemFontOfSize:16];
    l.textColor = [self engravedTextColor];
    l.shadowColor = [self engravedShadowColor];
    l.shadowOffset = [self engravedShadowOffset];
    l.text = title;
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [v addSubview:l];
    return v;
}

@end
