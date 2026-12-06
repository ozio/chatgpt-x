#import <UIKit/UIKit.h>

@class CGXAPICore;
@protocol CGXChatNavigator;

BOOL CGXProjectCreateAvailable(CGXAPICore *core);
UIViewController *CGXCreateProjectEditor(CGXAPICore *core, NSDictionary *project, void (^saved)(NSString *projectId));
// Project actions for the project screen title menu: [{key, title, destructive?}].
NSArray *CGXProjectManagementActions(CGXAPICore *core, NSDictionary *project);
void CGXRunProjectManagementAction(UIViewController *host, CGXAPICore *core, NSString *key, NSDictionary *project, id<CGXChatNavigator> navigator, void (^changed)(NSString *change));
