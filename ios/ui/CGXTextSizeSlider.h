// CGXTextSizeSlider — «Размер текста» slider (app.css .slider): small and large «A»
// at the ends, a jade-filled rail with a tick for each of the five CGXTextSize
// steps and the iOS 6 knob. Dragging snaps to the nearest step and sends
// UIControlEventValueChanged whenever the step changes. VoiceOver: adjustable.
#import <UIKit/UIKit.h>
#import "CGXTheme.h"

@interface CGXTextSizeSlider : UIControl
@property (nonatomic, assign) CGXTextSize value;      // CGXTextSizeXSmall … CGXTextSizeXLarge
@property (nonatomic, assign) BOOL showsStepName;    // «Обычный» under the knob row (+18 pt)
- (void)setValue:(CGXTextSize)value animated:(BOOL)animated;
- (CGFloat)heightForWidth:(CGFloat)width;            // 26, or 44 with the step name
+ (NSString *)titleForTextSize:(CGXTextSize)size;      // «Мелкий» … «Очень крупный» (CGXTheme's names are XS…XL)
@end
