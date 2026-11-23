#import <UIKit/UIKit.h>
#import "../CGXChatPreparation.h"
@interface CGXChatStockPreparation:NSObject<CGXChatPreparation,UIWebViewDelegate>
- (id)initWithHostView:(UIView*)host roots:(NSString*)roots;
@end
