// CGXComposeFieldView — one header field of an iOS 6 Mail compose sheet («Кому:»,
// «Тема:»), reused for the Codex new-task sheet («Где:», «Проект:», «Ветка:»,
// «Модель:»): grey label, the value in body ink (optional status lamp before it),
// a grey chevron when it opens a chooser, or a jade switch on the right. 44 pt
// rows separated by a hairline on white (dark: card colour); highlighted while
// pressed. Tapping reports UIControlEventTouchUpInside; the switch reports
// UIControlEventValueChanged on `toggle`. Light/dark, VoiceOver.
#import <UIKit/UIKit.h>
#import "CGXLampView.h"

@interface CGXComposeFieldView : UIControl
@property (nonatomic, copy) NSString *label;   // «Где:»
@property (nonatomic, copy) NSString *value;   // «MacBook Pro Николая»
@property (nonatomic, copy) NSString *placeholder; // grey value when value is empty
@property (nonatomic, assign) CGXLampState lamp; // Off hides it
@property (nonatomic, assign) BOOL showsChevron; // default YES
@property (nonatomic, assign) BOOL showsSwitch;  // replaces the chevron
@property (nonatomic, readonly) UISwitch *toggle;
+ (CGFloat)height; // 44
@end
