#import <UIKit/UIKit.h>
#import "../../api/CGXAPICore.h"
// Native selectable text. Only explicit Copy writes to the system clipboard.
@interface CGXMessageTextController:UIViewController
- (id)initWithCore:(CGXAPICore *)core message:(NSDictionary *)message;
- (id)initWithCore:(CGXAPICore *)core message:(NSDictionary *)message block:(NSDictionary *)block;
@end
NSAttributedString *CGXAttributedMessageBlock(NSDictionary *block,CGFloat fontSize);
void CGXApplyControlAccessibility(UIView *view,NSString *label,NSString *hint,BOOL enabled);
