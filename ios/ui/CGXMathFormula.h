#import <UIKit/UIKit.h>

// A TeX formula typeset with iosMath in Latin Modern Math (third-party/iosmath): its box
// around the baseline and its drawing. +formulaWithTeX: returns nil when iosMath does not
// accept the TeX, the formula is too long, or the font bundle (mathFonts.bundle) is not
// in the app: the caller then shows the formula as readable text (CGXMathReadableText).
// Results are cached by TeX, size and style.
@interface CGXMathFormula : NSObject
+ (CGXMathFormula *)formulaWithTeX:(NSString *)tex fontSize:(CGFloat)size display:(BOOL)display;
@property (nonatomic, readonly) CGFloat width, ascent, descent;
// Draws with the baseline's left end at `origin` (UIKit coordinates of the current
// context), scaled by `scale` around that point.
- (void)drawAtBaseline:(CGPoint)origin scale:(CGFloat)scale color:(UIColor *)color;
@end

// Whether iosMath parses this TeX (no typesetting, no font): for tests and fallbacks.
BOOL CGXMathParses(NSString *tex);
