#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

BOOL CGXProjectsAvailable(CGXAPICore *core);
UIViewController *CGXCreateProjectList(CGXAPICore *core, id<CGXChatNavigator> navigator);
UIViewController *CGXCreateProject(CGXAPICore *core, NSString *projectId, id<CGXChatNavigator> navigator);
void CGXRememberProject(NSDictionary *project);
NSArray *CGXRecentProjects(void);
void CGXResetCollectionSession(void);
