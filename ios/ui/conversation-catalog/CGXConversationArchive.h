#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

BOOL CGXConversationArchiveAvailable(CGXAPICore *core);
UIViewController *CGXCreateConversationArchive(CGXAPICore *core, id<CGXChatNavigator> navigator);
