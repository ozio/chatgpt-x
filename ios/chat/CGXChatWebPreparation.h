#import <UIKit/UIKit.h>
#import "CGXChatPreparation.h"
// Existing real-document WebPort implementation. No stock-engine fallback is
// selected by the production composition; research is a separate executable.
@interface CGXChatWebPreparation:NSObject<CGXChatPreparation,UIWebViewDelegate>
- (id)initWithHostView:(UIView*)host;
@end
