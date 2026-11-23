#import <UIKit/UIKit.h>

// Stock action sheet with a block; buttons: index 0… in order, cancel → -1.
void CGXShowActionSheet(UIView *view, NSString *title, NSArray *buttons, NSString *destructive, void (^chosen)(NSInteger index, NSString *title));
