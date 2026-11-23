#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

BOOL CGXSharedConversationAvailable(CGXAPICore *core);
UIViewController *CGXCreateSharedConversation(CGXAPICore *core, NSString *shareId);
NSString *CGXShareIDFromURL(NSURL *url);
NSDictionary *CGXSharePresentationDiagnostics(void);
void CGXPresentConversationShare(UIViewController *host, CGXAPICore *core, NSDictionary *conversation);
