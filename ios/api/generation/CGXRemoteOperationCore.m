#import "CGXRemoteOperationCore.h"
@implementation CGXRemoteOperationCore
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 BOOL remote=[op isEqual:@"messages.stop"]||[op isEqual:@"dictation.retry"];
 return[super perform:op parameters:p event:event completion:^(NSDictionary*r,NSError*e){
  if(remote&&[@[@"cancelled",@"stale_context"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");if(reply)reply(r,e);
 }];
}
@end
