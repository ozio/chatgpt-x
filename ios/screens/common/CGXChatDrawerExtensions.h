#import "CGXChatNavigator.h"
#import <UIKit/UIKit.h>

@class CGXAPICore;
NSArray *CGXChatDrawerExtensionEntries(CGXAPICore *core);
UIViewController *CGXChatDrawerExtensionScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> navigator);
