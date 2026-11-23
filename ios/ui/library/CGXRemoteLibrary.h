#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

BOOL CGXRemoteLibraryAvailable(CGXAPICore *core);
UIViewController *CGXCreateRemoteLibrary(CGXAPICore *core, id<CGXChatNavigator> navigator);
UIViewController *CGXCreateConversationFiles(CGXAPICore *core, NSString *conversationId, id<CGXChatNavigator> navigator);
