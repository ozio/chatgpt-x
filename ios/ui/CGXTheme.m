#import "CGXTheme.h"

NSString *const CGXThemeTextSizeDidChangeNotification = @"CGXThemeTextSizeDidChangeNotification";
NSString *const CGXThemeAppearanceDidChangeNotification = @"CGXThemeAppearanceDidChangeNotification";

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

NSString *CGXKitL(NSString *english) {
    if (!english.length) return english;
    return [[NSBundle mainBundle] localizedStringForKey:english value:english table:@"Kit"];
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

@implementation CGXTheme

#pragma mark - Text sizes

+ (CGXTextSize)textSize { return gTextSize; }
+ (void)setTextSize:(CGXTextSize)size {
    if (size > CGXTextSizeXLarge) size = CGXTextSizeXLarge;
    if (size == gTextSize) return;
    gTextSize = size;
    [[NSNotificationCenter defaultCenter] postNotificationName:CGXThemeTextSizeDidChangeNotification object:nil];
}
+ (UIFont *)bodyFontForSize:(CGXTextSize)size {
    static const CGFloat pts[] = {14, 15, 16, 19, 22};
    return [UIFont systemFontOfSize:pts[MIN((int)size, 4)]];
}
+ (CGFloat)bodyLineHeightForSize:(CGXTextSize)size answer:(BOOL)answer {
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
+ (void)setAppearance:(CGXAppearance)appearance {
    if (appearance != CGXAppearanceDark) appearance = CGXAppearanceLight;
    if (appearance == gAppearance) return;
    gAppearance = appearance;
    // iOS 6 tints the default status bar from the navigation bar; dark uses black (#app.dark #statusbar).
    [[UIApplication sharedApplication] setStatusBarStyle:(appearance == CGXAppearanceDark ? UIStatusBarStyleBlackOpaque : UIStatusBarStyleDefault) animated:YES];
    [[NSNotificationCenter defaultCenter] postNotificationName:CGXThemeAppearanceDidChangeNotification object:nil];
}
+ (UIColor *)contentBackgroundColor { return gAppearance == CGXAppearanceDark ? [self linenDarkColor] : [self linenLightColor]; }
+ (UIColor *)engravedTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xb8c9c0) : CGXHex(0x4b5d55); }
+ (UIColor *)noteTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xb8c9c0) : CGXHex(0x5f6f67); }
+ (UIColor *)metaTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xb8c9c0) : CGXHex(0x6b7a72); }
+ (UIColor *)engravedShadowColor { return gAppearance == CGXAppearanceDark ? [UIColor blackColor] : CGXHexA(0xffffff, .8); }
+ (CGSize)engravedShadowOffset { return gAppearance == CGXAppearanceDark ? CGSizeMake(0, -1) : CGSizeMake(0, 1); }
+ (UIColor *)answerTextColor { return gAppearance == CGXAppearanceDark ? CGXHex(0xe3ece7) : CGXHex(0x1d2924); }
+ (UIColor *)answerSecondaryColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x8fa39a) : CGXHex(0x6b7a72); }
+ (UIColor *)cardColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x1d2a24) : [UIColor whiteColor]; }
+ (UIColor *)cardHeldColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x24342c) : CGXHex(0xeef5f1); }
// Read-aloud player: graphite glass (iOS 6 media controls), deeper in dark appearance.
+ (UIColor *)readAloudTopColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x4a5257) : CGXHex(0x6a7379); }
+ (UIColor *)readAloudBottomColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x1c2023) : CGXHex(0x2b3134); }
+ (UIColor *)readAloudInkColor { return CGXHex(0xf6f8f9); }
+ (UIColor *)readAloudSecondaryInkColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x99a3a9) : CGXHex(0xaeb8be); }
+ (UIColor *)readAloudFailureInkColor { return CGXHex(0xffb3a6); }
+ (UIColor *)readAloudStrokeColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x050607) : CGXHex(0x15191b); }
+ (UIColor *)readAloudGrooveColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x0c0e0f) : CGXHex(0x181c1f); }
+ (UIColor *)readAloudFillColor { return CGXHex(0xf4f7f8); }
+ (UIColor *)cardStrokeColor { return gAppearance == CGXAppearanceDark ? CGXHex(0x2c3d35) : CGXHex(0xc7d2cc); }

#pragma mark - Palette

+ (UIColor *)inkColor { return CGXHex(0x1d2924); }
+ (UIColor *)secondaryInkColor { return CGXHex(0x6b7a72); }
+ (UIColor *)headerInkColor { return CGXHex(0x4b5d55); }
+ (UIColor *)linkColor { return CGXHex(0x1c7449); }
+ (UIColor *)jadeColor { return CGXHex(0x1f8a57); }
+ (UIColor *)warningInkColor { return CGXHex(0xa26b00); }
+ (UIColor *)errorInkColor { return CGXHex(0xa3261a); }
+ (UIColor *)attentionInkColor { return [self isDark] ? CGXHex(0x8fbaf0) : CGXHex(0x2d6db3); }
+ (UIColor *)cardBorderColor { return CGXHex(0xc7d2cc); }
+ (UIColor *)hairlineColor { return CGXHex(0xdfe6e2); }
+ (UIColor *)textShadowLight { return CGXHexA(0xffffff, .8); }
+ (UIColor *)linenLightColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-light.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0xe8eee9);
}
+ (UIColor *)linenDarkColor {
    UIImage *img = [UIImage imageNamed:@"rc-linen-dark.png"];
    return img ? [UIColor colorWithPatternImage:img] : CGXHex(0x1e4838);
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
    UIImage *img = [UIImage imageNamed:(points > 40 ? @"rc-app-icon-57.png" : @"rc-app-icon-29.png")];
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

+ (UIImage *)navigationBarBackgroundForVariant:(CGXBarVariant)variant {
    NSString *key = [NSString stringWithFormat:@"navbar-%d", variant];
    return [self imageForKey:key size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        if (variant == CGXBarVariantTemporary) CGXDrawBar(ctx, r, 0x8b969c, 0x5b666c, 0x4b555b, 0x3a4348, 0xffffff, .4, 0x1d2326, YES);
        else if (variant == CGXBarVariantDark) CGXDrawBar(ctx, r, 0x4a4a4c, 0x2a2a2c, 0x1c1c1e, 0x111111, 0xffffff, .2, 0x000000, YES);
        else CGXDrawBar(ctx, r, 0x6fcf9f, 0x36a774, 0x23935f, 0x1a7f51, 0xdcffec, .55, 0x0d4f33, YES);
    }];
}

+ (UIImage *)toolbarBackground {
    return [self imageForKey:@"toolbar" size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawBar(ctx, r, 0x5cc391, 0x2a9a68, 0x1f8b5b, 0x187a4f, 0xdcffec, .45, 0x0d4f33, NO);
    }];
}

+ (UIImage *)barShadow {
    return [self imageForKey:@"barshadow" size:CGSizeMake(1, 3) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHexA(0, .3), CGXHexA(0, 0), nil], nil);
    }];
}

+ (UIColor *)barButtonTintForVariant:(CGXBarVariant)variant {
    return variant == CGXBarVariantJade ? CGXHex(0x1f8656) : CGXHex(0x4b555b);
}

+ (NSDictionary *)navigationTitleAttributes:(CGXBarVariant)variant {
    return [NSDictionary dictionaryWithObjectsAndKeys:
            [UIFont boldSystemFontOfSize:20], UITextAttributeFont,
            [UIColor whiteColor], UITextAttributeTextColor,
            (variant == CGXBarVariantJade ? CGXHexA(0x00371c, .65) : CGXHexA(0, .6)), UITextAttributeTextShadowColor,
            [NSValue valueWithUIOffset:UIOffsetMake(0, -1)], UITextAttributeTextShadowOffset, nil];
}

+ (void)styleNavigationBar:(UINavigationBar *)bar variant:(CGXBarVariant)variant {
    [bar setBackgroundImage:[self navigationBarBackgroundForVariant:variant] forBarMetrics:UIBarMetricsDefault];
    bar.tintColor = variant == CGXBarVariantJade ? CGXHex(0x23935f) : (variant == CGXBarVariantTemporary ? CGXHex(0x4b555b) : CGXHex(0x1c1c1e));
    bar.titleTextAttributes = [self navigationTitleAttributes:variant];
    if ([bar respondsToSelector:@selector(setShadowImage:)]) bar.shadowImage = [self barShadow];
}

+ (void)styleToolbar:(UIToolbar *)toolbar {
    [toolbar setBackgroundImage:[self toolbarBackground] forToolbarPosition:UIToolbarPositionAny barMetrics:UIBarMetricsDefault];
    toolbar.tintColor = CGXHex(0x1f8b5b);
}

+ (void)styleDarkSearchBar:(UISearchBar *)bar {
    bar.tintColor = CGXHex(0x234a3b);
    bar.backgroundImage = [self imageForKey:@"searchbar-dark" size:CGSizeMake(8, 44) capInsets:UIEdgeInsetsMake(0, 3, 0, 3) drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawBar(ctx, r, 0x2c5143, 0x234a3b, 0x1f4535, 0x183a2d, 0xffffff, .12, 0x0a2219, YES);
    }];
}

+ (void)applyAppearance {
    UINavigationBar *nav = [UINavigationBar appearance];
    [nav setBackgroundImage:[self navigationBarBackgroundForVariant:CGXBarVariantJade] forBarMetrics:UIBarMetricsDefault];
    [nav setTintColor:CGXHex(0x23935f)];
    [nav setTitleTextAttributes:[self navigationTitleAttributes:CGXBarVariantJade]];
    [nav setShadowImage:[self barShadow]];

    UIToolbar *tb = [UIToolbar appearance];
    [tb setBackgroundImage:[self toolbarBackground] forToolbarPosition:UIToolbarPositionAny barMetrics:UIBarMetricsDefault];
    [tb setTintColor:CGXHex(0x1f8b5b)];

    UIBarButtonItem *bbi = [UIBarButtonItem appearance];
    [bbi setTintColor:CGXHex(0x1f8656)];
    NSDictionary *bt = [NSDictionary dictionaryWithObjectsAndKeys:
                        [UIFont boldSystemFontOfSize:12], UITextAttributeFont,
                        [UIColor whiteColor], UITextAttributeTextColor,
                        CGXHexA(0x002d16, .7), UITextAttributeTextShadowColor,
                        [NSValue valueWithUIOffset:UIOffsetMake(0, -1)], UITextAttributeTextShadowOffset, nil];
    [bbi setTitleTextAttributes:bt forState:UIControlStateNormal];

    [[UISwitch appearance] setOnTintColor:CGXHex(0x2ea96a)];
    [[UISegmentedControl appearance] setTintColor:CGXHex(0x23905e)];
    [[UISearchBar appearance] setTintColor:CGXHex(0xa7b7af)];
    [[UIProgressView appearance] setProgressTintColor:CGXHex(0x33ad6c)];
    [[UISlider appearance] setMinimumTrackTintColor:CGXHex(0x1f9a5a)];
    // Temporary-chat and dark bars recolour their own bar buttons.
    [[UIBarButtonItem appearanceWhenContainedIn:[UINavigationBar class], nil] setTintColor:CGXHex(0x1f8656)];
}

#pragma mark - Grouped tables

+ (void)styleGroupedTableView:(UITableView *)table {
    UIView *bg = [[[UIView alloc] initWithFrame:table.bounds] autorelease];
    bg.backgroundColor = [self contentBackgroundColor];
    table.backgroundView = bg;
    table.separatorColor = CGXHex(0xc6d1cb);
}

+ (CGXGroupedRowPosition)positionForRow:(NSInteger)row count:(NSInteger)count {
    if (count <= 1) return CGXGroupedRowSingle;
    if (row == 0) return CGXGroupedRowTop;
    if (row == count - 1) return CGXGroupedRowBottom;
    return CGXGroupedRowMiddle;
}

+ (void)styleGroupedCell:(UITableViewCell *)cell position:(CGXGroupedRowPosition)position {
    cell.selectedBackgroundView = [[[CGXGroupedSelectionView alloc] initWithPosition:position] autorelease];
    cell.textLabel.textColor = [self inkColor];
    cell.textLabel.highlightedTextColor = [UIColor whiteColor];
    cell.detailTextLabel.textColor = CGXHex(0x3c6f57);
    cell.detailTextLabel.highlightedTextColor = [UIColor whiteColor];
}

+ (UIView *)checkmarkAccessoryView {
    UIImage *img = [self imageForKey:@"cell-check" size:CGSizeMake(16, 16) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetStrokeColorWithColor(ctx, CGXHex(0x1f7d52).CGColor);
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
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(20, 17, width - 40, 21)] autorelease];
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
