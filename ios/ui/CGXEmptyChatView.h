// CGXEmptyChatView — new-chat state (app.css .empty-chat): the bare debossed brand
// mark (72 pt, CGXBrandMarkDebossed, light/dark artwork), title, hint, and
// a grouped "Temporary chat" row with a switch. The temporary variant greys the
// mark; the caller supplies the texts for each variant.
#import <UIKit/UIKit.h>

@interface CGXEmptyChatView : UIView
@property (nonatomic, copy) NSString *title;        // "What can I help with?" / "Temporary chat"
@property (nonatomic, copy) NSString *message;
@property (nonatomic, assign) BOOL temporary;       // grey mark
@property (nonatomic, assign) BOOL showsTemporaryToggle;
@property (nonatomic, readonly) UISwitch *temporarySwitch; // add a target for UIControlEventValueChanged
- (CGFloat)heightForWidth:(CGFloat)width;
@end
