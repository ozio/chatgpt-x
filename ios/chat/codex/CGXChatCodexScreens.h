#import <UIKit/UIKit.h>
#import "CGXChatCodexModel.h"
UIViewController*CGXChatCodexHome(id<CGXChatCodexBackend>backend);
UIViewController*CGXChatCodexForm(id<CGXChatCodexBackend>backend,NSString*page,NSDictionary*parameters,void(^done)(NSDictionary*result));
UIViewController*CGXChatCodexTask(id<CGXChatCodexBackend>backend,NSString*thread,NSString*title);
void CGXChatCodexAlert(NSString*title,NSString*message,NSString*action,BOOL input,void(^done)(NSString*text));
NSString*CGXChatCodexError(NSError*error);

UIViewController*CGXChatCodexReadOnlyTask(id<CGXChatCodexBackend>backend,NSString*parent,NSString*thread,NSString*title);
