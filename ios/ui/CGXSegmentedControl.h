// CGXSegmentedControl — kit.css .seg in two looks: jade (on jade bars and drawer
// panels) and light (.seg.light: white-to-mist segments, jade selected segment)
// for grouped screens on linen («Меньше | Обычно | Больше», library tabs, GPT
// categories). Own UIControl: no private UIKit; UIControlEventValueChanged.
#import <UIKit/UIKit.h>

typedef enum { CGXSegmentedLight = 0, CGXSegmentedJade } CGXSegmentedStyle;

@interface CGXSegmentedControl : UIControl
- (id)initWithItems:(NSArray *)titles style:(CGXSegmentedStyle)style;
@property (nonatomic, copy) NSArray *items;                // NSString titles
@property (nonatomic, assign) CGXSegmentedStyle style;
@property (nonatomic, assign) NSInteger selectedSegmentIndex; // -1: none
+ (CGFloat)height;                                         // 30
@end
