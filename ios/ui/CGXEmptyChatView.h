// CGXEmptyChatView — new-chat state (app.css .empty-chat): the bare debossed brand
// mark (72 pt, CGXBrandMarkDebossed, light/dark artwork), title, hint, and
// a grouped "Temporary chat" row with a switch. The temporary variant greys the
// mark; the caller supplies the texts for each variant. `compact` is the
// keyboard-up variant on the iPhone.
#import <UIKit/UIKit.h>

@interface CGXEmptyChatView : UIView
@property (nonatomic, copy) NSString *title;        // "What can I help with?" / "Temporary chat"
@property (nonatomic, copy) NSString *message;
@property (nonatomic, assign) BOOL temporary;       // grey mark
@property (nonatomic, assign) BOOL showsTemporaryToggle;
// Compact: the phone's keyboard is up. A 52 pt mark, no top margin and no
// Temporary chat row (its switch stays in the hierarchy, faded out); the
// caller centres the view in the space left. Set it inside an animation block
// to fade the row. The iPad and the closed keyboard keep the full layout.
@property (nonatomic, assign) BOOL compact;
@property (nonatomic, readonly) UISwitch *temporarySwitch; // add a target for UIControlEventValueChanged
- (CGFloat)heightForWidth:(CGFloat)width;
@end
