// CGXTheme — ChatGPT X "jade glass" iOS 6 look in one place.
// Colours, fonts, metrics and text-size steps come from the approved prototype
// (design/uxui/css/kit.css, app.css). UIKit + CoreGraphics only, MRC, iOS 6.0+.
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif
BOOL CGXIsPad(void);
UIColor *CGXHex(unsigned rgb);
// Kit strings are written in English (the bundle development region). An app supplies
// other languages in its "Kit" strings table, keyed by the English text; without
// an entry the English text is shown.
NSString *CGXKitL(NSString *english);
// A count in words from Kit.strings: "<key> (one|few|many|other)", each with %lu
// (see CGXCountL in CGXLocalization.h): CGXKitCountL(@"%lu images", 21) → «21 изображение».
NSString *CGXKitCountL(NSString *key, NSUInteger n);
UIColor *CGXHexA(unsigned rgb, CGFloat alpha);
// Fills rect with a vertical gradient. colors: UIColor array; locations: NSNumber 0…1 (nil = evenly spaced).
// Text prepared for iOS 6 system fonts: they have no ₽ (U+20BD, Unicode 7.0), shown as "RUB".
// Display only; copy and send the original string.
NSString *CGXDisplayText(NSString *text);
// iOS 6.1.4 (device-verified): plain UILabel.text and -sizeWithFont: disagree on line
// breaks, so a multi-line label draws the boundary word clipped or truncated. Multi-line
// labels get an attributed string (label font, colour, alignment, word wrap) and are
// measured with the same attributes. Later font/textColor/shadow changes still apply.
void CGXLabelSetText(UILabel *label, NSString *text);
CGSize CGXMeasureText(NSString *text, UIFont *font, CGFloat width);
// iOS 6.1.4 (device-verified): UITextView draws through WebKit, which does not know
// the private system font (".HelveticaNeueUI") inside an attributed string and
// falls back to Times. Text views get the same face by name. A nil font is the
// 16 pt body font (an empty UITextView may return nil from -font).
UIFont *CGXTextViewFont(UIFont *font);
// Attributes for -[UITextView setAttributedText:] (the only setter that keeps "\n" on iOS 6).
NSDictionary *CGXTextViewAttributes(UIFont *font, UIColor *color);
void CGXDrawVerticalGradient(CGContextRef ctx, CGRect rect, NSArray *colors, NSArray *locations);
// Rounded-rect path helper (radius clamped to half the shorter side).
CGPathRef CGXCreateRoundedRectPath(CGRect rect, CGFloat radius) CF_RETURNS_RETAINED;
#ifdef __cplusplus
}
#endif

typedef enum {
    CGXTextSizeXSmall = 0, // iPhone 14/18, iPad 15/20
    CGXTextSizeSmall,      // iPhone 15/20, iPad 16/22
    CGXTextSizeNormal,     // iPhone 16/21 (22), iPad 17/22 (24)
    CGXTextSizeLarge,      // iPhone 19/26, iPad 20/27
    CGXTextSizeXLarge      // iPhone 22/29, iPad 24/31
} CGXTextSize;

typedef enum {
    CGXBarVariantJade = 0,   // normal green jade glass (black glass in dark appearance)
    CGXBarVariantTemporary,  // graphite: temporary chat
    CGXBarVariantDark,       // black glass: dark appearance / media
    CGXBarVariantSide        // iPad master column: dark jade glass (black glass in dark)
} CGXBarVariant;

typedef enum {
    CGXGroupedRowSingle = 0, CGXGroupedRowTop, CGXGroupedRowMiddle, CGXGroupedRowBottom
} CGXGroupedRowPosition;

extern NSString *const CGXThemeTextSizeDidChangeNotification;
extern NSString *const CGXThemeAppearanceDidChangeNotification;

typedef enum {
    CGXAppearanceLight = 0, // default
    CGXAppearanceDark       // app.css #app.dark: black & graphite with jade accent
} CGXAppearance;

// Bare brand mark (no tile, border or drop shadow): the app icon's silhouette as
// transparent artwork in ios/ui/Resources (rc-mark-*@2x.png, 288 px = 144 pt,
// ~12.5 % padding on each side, the silhouette ~75 % of the square). The small
// app headers keep +appIconImage:.
typedef enum {
    CGXBrandMarkDebossed = 0,    // engraved into the linen (empty chat); light or dark artwork by appearance
    CGXBrandMarkEmbossedEmerald, // raised emerald, for light backgrounds
    CGXBrandMarkEmbossedWhite    // raised white, for dark linen (welcome, launch)
} CGXBrandMark;

@interface CGXTheme : NSObject
// Installs the UIAppearance proxies (navigation bar, toolbar, bar buttons, switch,
// segmented control, search bar, progress view). Call once before the first window.
+ (void)applyAppearance;

// Device idiom helpers (iPad 2/3/4, iPad mini on iOS 6).
+ (BOOL)isPad;
+ (CGFloat)readingColumnMaxWidth; // 700 pt on iPad, CGFLOAT_MAX on iPhone
// Present a modal controller as UIModalPresentationFormSheet on iPad (540×620), full screen on iPhone.
+ (void)presentFormSheet:(UIViewController *)controller fromViewController:(UIViewController *)presenter animated:(BOOL)animated completion:(void (^)(void))completion;
// Present UIActivityViewController safely on iOS 6 (UIPopoverController on iPad, modal on iPhone).
+ (void)presentActivityController:(UIActivityViewController *)activity fromViewController:(UIViewController *)presenter anchorView:(UIView *)anchor;
// Close that popover, if one is open: call it before replacing the screen it points at (a popover outlives its presenter).
+ (void)dismissActivityPopoverAnimated:(BOOL)animated;

// Text size step for message/answer bodies (persisted by the caller, not here).
+ (CGXTextSize)textSize;
+ (void)setTextSize:(CGXTextSize)size; // posts CGXThemeTextSizeDidChangeNotification
+ (UIFont *)bodyFontForSize:(CGXTextSize)size;
+ (CGFloat)bodyLineHeightForSize:(CGXTextSize)size answer:(BOOL)answer;
+ (UIFont *)bodyFont;
+ (CGFloat)bodyLineHeight:(BOOL)answer;
+ (NSString *)nameForTextSize:(CGXTextSize)size;

// Appearance. Dark follows the prototype's #app.dark: black status bar, graphite linen,
// black-glass bars, graphite cards/cells/composer, with jade strictly as the accent.
+ (CGXAppearance)appearance;
+ (void)setAppearance:(CGXAppearance)appearance; // also updates status bar and appearance proxies
+ (BOOL)isDark;
+ (CGXBarVariant)defaultBarVariant;   // CGXBarVariantDark in dark, CGXBarVariantJade in light
+ (UIColor *)contentBackgroundColor;  // light linen / deep graphite linen
+ (UIColor *)drawerBackgroundColor;   // dark green linen / graphite linen
+ (UIColor *)paperBackgroundColor;    // white / #1a1b1d
+ (UIColor *)groupedCellColor;        // white / #232427
+ (UIColor *)groupedSeparatorColor;   // #c6d1cb / #313236
+ (UIColor *)engravedTextColor;       // group heads, empty states: #4b5d55 / #a9aaaf
+ (UIColor *)noteTextColor;           // notes, footers: #5f6f67 / #a9aaaf
+ (UIColor *)metaTextColor;           // message meta: #6b7a72 / #a9aaaf
+ (UIColor *)engravedShadowColor;     // white .8 / black
+ (CGSize)engravedShadowOffset;       // (0, 1) / (0, -1)
+ (UIColor *)answerTextColor;         // #1d2924 / #e8e8ea
+ (UIColor *)answerSecondaryColor;    // "ChatGPT", reasoning: #6b7a72 / #9a9ba0
+ (UIColor *)cardColor;               // #fff / #232427
+ (UIColor *)cardHeldColor;           // #eef5f1 / #2c2d30
+ (UIColor *)cardStrokeColor;         // #c7d2cc / #333438

// Palette (kit.css / app.css names in comments).
+ (UIColor *)inkColor;          // #1d2924 (light) / #ececee (dark)
+ (UIColor *)secondaryInkColor; // #6b7a72 (light) / #9a9ba0 (dark)
+ (UIColor *)headerInkColor;    // #4b5d55
+ (UIColor *)linkColor;         // #1c7449 (light) / #7fdcab (dark)
// Read-aloud player (graphite glass): gradient ends, title/time/failure ink,
// bottom stroke, progress groove and fill.
+ (UIColor *)readAloudTopColor;
+ (UIColor *)readAloudBottomColor;
+ (UIColor *)readAloudInkColor;
+ (UIColor *)readAloudSecondaryInkColor;
+ (UIColor *)readAloudFailureInkColor;
+ (UIColor *)readAloudStrokeColor;
+ (UIColor *)readAloudGrooveColor;
+ (UIColor *)readAloudFillColor;
+ (UIColor *)jadeColor;         // #1f8a57 accents, "on" glyphs
+ (UIColor *)warningInkColor;   // #a26b00 "answer incomplete"
+ (UIColor *)errorInkColor;     // #a3261a
+ (UIColor *)attentionInkColor; // #2d6db3 / #8fbaf0 «waits for you» (Mail unread blue): Codex task rows
// Visual answers (CGXVisualAnswerView) and charts (CGXChartView).
+ (UIColor *)successInkColor;   // #1d7f46 / #6fd39a "success" text and icons
+ (UIColor *)cautionInkColor;   // #a26b00 / #f0b64e "warning" text and icons (readable in dark)
+ (UIColor *)insetSurfaceColor; // #f1f4f2 / #2a2b2e a box on the answer card ("surface-secondary/tertiary")
+ (UIColor *)trackColor;        // #dde4e0 / #3a3b3f bar and meter tracks
+ (NSArray *)chartSeriesColors; // UIColor list, readable on the card in both appearances
+ (UIColor *)cardBorderColor;   // #c7d2cc
+ (UIColor *)hairlineColor;     // #dfe6e2
+ (UIColor *)linenLightColor;   // pattern: rc-linen-light.png on #e8eee9
+ (UIColor *)linenDarkColor;    // pattern: rc-linen-dark.png on #1e4838
+ (UIColor *)linenGraphiteColor;     // pattern: rc-linen-graphite.png on #252629
+ (UIColor *)linenGraphiteDeepColor; // pattern: rc-linen-graphite-deep.png on #18191b
+ (UIColor *)textShadowLight;   // rgba(255,255,255,.8) for engraved text on linen

// Bars.
+ (UIImage *)navigationBarBackgroundForVariant:(CGXBarVariant)variant;
+ (UIImage *)toolbarBackground;
+ (UIColor *)barButtonTintForVariant:(CGXBarVariant)variant;
+ (void)styleNavigationBar:(UINavigationBar *)bar variant:(CGXBarVariant)variant;
+ (void)styleToolbar:(UIToolbar *)toolbar;
+ (void)styleDarkSearchBar:(UISearchBar *)bar; // drawer search: dark green (light) / graphite (dark)

// Grouped tables (iOS 6 grouped look, green selection, linen behind).
+ (void)styleGroupedTableView:(UITableView *)table;
+ (void)styleGroupedCell:(UITableViewCell *)cell position:(CGXGroupedRowPosition)position;
+ (CGXGroupedRowPosition)positionForRow:(NSInteger)row count:(NSInteger)count;
+ (UIView *)groupedHeaderViewWithTitle:(NSString *)title width:(CGFloat)width;
+ (UIView *)checkmarkAccessoryView; // jade check (kit.css .cell .check) instead of the blue iOS 6 one

// Cached resizable images for custom controls.
+ (UIImage *)imageForKey:(NSString *)key size:(CGSize)size capInsets:(UIEdgeInsets)caps drawing:(void (^)(CGContextRef ctx, CGRect rect))draw;
+ (UIImage *)appIconImage:(CGFloat)points; // 29, 57, or 72 pt (rounded app tile); drawn fallback if the PNG is missing
// Bare mark, points × points, cached per mark, size, grey and (debossed) appearance.
// grey: luminosity only (temporary chat). Without the PNG: the app tile, so a build
// missing the artwork still shows the logo.
+ (UIImage *)brandMarkImage:(CGXBrandMark)mark size:(CGFloat)points grey:(BOOL)grey;
+ (void)drawBrandMark:(CGXBrandMark)mark inRect:(CGRect)rect grey:(BOOL)grey; // into the current UIKit context
@end
