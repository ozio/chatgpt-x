#import "CGXChatCodexScreens.h"
BOOL CGXChatCodexWorkspaceActionsAvailable(NSDictionary *status);
NSString *CGXChatCodexGoalTitle(id status);
UIViewController *CGXChatCodexWorkspacePage(id<CGXChatCodexBackend>backend,NSString *page,NSDictionary *parameters,void(^done)(NSDictionary*));
