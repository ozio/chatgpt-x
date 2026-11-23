#import "CGXChatPreparationFactory.h"
#import "CGXChatWebPreparation.h"
#import "stock/CGXChatStockPreparation.h"
#import "../auth/CGXAuthEngine.h"
#ifdef CGX_USE_YOZORA
#import "../yozora/CGXYozoraPreparation.h"
#endif
id<CGXChatPreparation> CGXChatCreatePreparation(UIView*host,NSString*roots){
#ifdef CGX_USE_YOZORA
 (void)host;
 return [[[CGXYozoraPreparation alloc]initWithRoots:roots]autorelease];
#else
 NSDictionary*engine=CGXAuthEngine();BOOL injected=[engine[@"modernWebKit"]boolValue]||[engine[@"modernJSC"]boolValue]||[engine[@"secureBridge"]boolValue];
 return injected?(id)[[[CGXChatWebPreparation alloc]initWithHostView:host]autorelease]:(id)[[[CGXChatStockPreparation alloc]initWithHostView:host roots:roots]autorelease];
#endif
}
