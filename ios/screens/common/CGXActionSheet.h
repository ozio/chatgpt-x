#import <UIKit/UIKit.h>

// Stock action sheet with a block; buttons: index 0… in order, destructive → -2, cancel → -1.
// On iPad, omits the Cancel button (tap outside cancels) and presents in a UIPopoverController
// when anchored from a bar button item or rect.
void CGXShowActionSheet(UIView *view, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title));
void CGXShowActionSheetFromBarButtonItem(UIBarButtonItem *item, UIView *fallbackView, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title));
void CGXShowActionSheetFromRect(CGRect rect, UIView *view, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title));
