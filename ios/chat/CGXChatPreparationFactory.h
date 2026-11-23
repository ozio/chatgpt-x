#import <UIKit/UIKit.h>
#import "CGXChatPreparation.h"
// One implementation per process. Never retry or switch a generation after dispatch.
id<CGXChatPreparation> CGXChatCreatePreparation(UIView*host,NSString*roots);
