#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

NSArray *CGXConversationActions(CGXAPICore *core, NSDictionary *conversation);
void CGXRunConversationAction(UIViewController *host, CGXAPICore *core, NSString *action, NSDictionary *conversation, id<CGXChatNavigator> navigator);
