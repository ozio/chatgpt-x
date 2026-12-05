// CGXTitleView — navigation bar title with an optional second line (app.css .tv-inner):
// "Новый чат" over "● Готов к отправке" / "● Подготовка отправки… 42 с" / "GPT-5 ▾".
// Tappable (UIControlEventTouchUpInside) when the second line is a model picker.
#import <UIKit/UIKit.h>
#import "CGXLampView.h"
#import "CGXTheme.h"

@interface CGXTitleView : UIControl
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;     // nil → single-line ("solo") title
@property (nonatomic, assign) BOOL animatesSubtitleAppearance; // opt-in unfold when a previously unknown model becomes known
@property (nonatomic, assign) BOOL showsLamp;
@property (nonatomic, assign) CGXLampState lampState;
@property (nonatomic, assign) BOOL showsCaret;      // model picker affordance
@property (nonatomic, assign) CGXBarVariant variant; // text shadow follows the bar
- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle lamp:(CGXLampState)lamp showsLamp:(BOOL)showsLamp caret:(BOOL)caret;
// Width for a navigation bar title view: 200 pt on iPhone, 340 pt on iPad (iOS 6 does not widen it).
+ (CGFloat)defaultWidth;
@end
