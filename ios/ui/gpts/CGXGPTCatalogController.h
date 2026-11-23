#import <UIKit/UIKit.h>

@class CGXAPICore;
@protocol CGXChatNavigator;

UIViewController *CGXCreateGPTCatalog(CGXAPICore *core, id<CGXChatNavigator> navigator);
