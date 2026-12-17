// CGXEmptyChatView — new-chat state (app.css .empty-chat): the bare debossed brand
// mark (72 pt, CGXBrandMarkDebossed, light/dark artwork), title, hint, and
// a grouped "Temporary chat" row with a switch. The temporary variant greys the
// mark; the caller supplies the texts for each variant. `compact` is the
// keyboard-up variant on phones and short tablet panes.
#import <UIKit/UIKit.h>

@interface CGXEmptyChatView : UIView
@property (nonatomic, copy) NSString *title;        // "What can I help with?" / "Temporary chat"
@property (nonatomic, copy) NSString *message;
@property (nonatomic, assign) BOOL temporary;       // grey mark
@property (nonatomic, assign) BOOL showsTemporaryToggle;
// Compact: keyboard up. A 52 pt mark, no top margin and no
// Temporary chat row (its switch stays in the hierarchy, faded out); the
// caller centres the view in the space left. Set it inside an animation block
// to fade the row. Keep the full layout on iPad whenever it fits.
@property (nonatomic, assign) BOOL compact;
@property (nonatomic, readonly) UISwitch *temporarySwitch; // add a target for UIControlEventValueChanged
- (CGFloat)fullHeightForWidth:(CGFloat)width; // measure without changing the switch or its animation
- (CGFloat)heightForWidth:(CGFloat)width;
@end
