#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

NSArray *CGXConversationActions(CGXAPICore *core, NSDictionary *conversation);
// Which actions the account allows, read once for a whole list: CGXConversationActions asks
// for eight operation tiers, and only the row's ID and "archived" change from row to row.
typedef struct { BOOL always, archive, unarchive, share; } CGXConversationActionAccess;
CGXConversationActionAccess CGXConversationActionAccessFor(CGXAPICore *core);
// The same answer as CGXConversationActions(core, conversation).count > 0.
BOOL CGXConversationHasActions(CGXConversationActionAccess access, NSDictionary *conversation);
void CGXRunConversationAction(UIViewController *host, CGXAPICore *core, NSString *action, NSDictionary *conversation, id<CGXChatNavigator> navigator);
