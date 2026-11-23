#import "CGXChatCodexScreens.h"
#import "CGXChatCodexPairPayload.h"
// Public code data only. The scanner never opens the decoded URL or sends it.
UIViewController *CGXChatCodexPairScreen(id<CGXChatCodexBackend>backend,NSString *code,BOOL scan);
UIViewController *CGXChatCodexPairScanner(void(^done)(NSString *code));
UIViewController *CGXChatCodexPairAuthorization(id<CGXChatCodexBackend>backend,NSURL *URL,void(^done)(BOOL authorized));
NSString *CGXChatCodexPairAuthorizationFailureText(NSDictionary *diagnostic);
