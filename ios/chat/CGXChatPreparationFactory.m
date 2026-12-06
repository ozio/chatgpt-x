#import "CGXChatPreparationFactory.h"
#import "CGXChatWebPreparation.h"
#import "stock/CGXChatStockPreparation.h"
#import "../auth/CGXAuthEngine.h"
id<CGXChatPreparation> CGXChatCreatePreparation(UIView*host,NSString*roots){
 NSDictionary*engine=CGXAuthEngine();BOOL injected=[engine[@"modernWebKit"]boolValue]||[engine[@"modernJSC"]boolValue]||[engine[@"secureBridge"]boolValue];
 return injected?(id)[[[CGXChatWebPreparation alloc]initWithHostView:host]autorelease]:(id)[[[CGXChatStockPreparation alloc]initWithHostView:host roots:roots]autorelease];
}
