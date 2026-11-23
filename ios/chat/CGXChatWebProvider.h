#import <UIKit/UIKit.h>
#import "../api/CGXAPICore.h"
// Internal normal on-phone website adapter. No credentials enter public DTOs.
@interface CGXChatWebProvider:NSObject<CGXAPIProvider,UIWebViewDelegate>
- (id)initWithNext:(id<CGXAPIProvider>)next hostView:(UIView*)view
 contextKey:(NSString*(^)(void))contextKey verifyWebOwner:(BOOL(^)(NSString*))verifyOwner;
// Explicit native navigation may load one page before the user presses Send.
- (void)prepareConversation:(NSString*)identifier;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
