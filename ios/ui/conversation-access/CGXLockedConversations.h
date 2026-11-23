#import <UIKit/UIKit.h>

@class CGXAPICore;
@protocol CGXChatNavigator;

UIViewController *CGXCreateLockedConversations(CGXAPICore *core, id<CGXChatNavigator> navigator);
UIViewController *CGXCreateLockedConversationSettings(CGXAPICore *core);
UIViewController *CGXCreateLockConversation(CGXAPICore *core, NSString *conversationId, NSString *title, id<CGXChatNavigator> navigator);
NSArray *CGXLockedConversationPrivacyEntries(CGXAPICore *core);
