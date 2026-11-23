#import "CGXAccountPrivacyCore.h"
#import "CGXAccountPrivacyPolicy.h"
@implementation CGXAccountPrivacyCore
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
 return [super perform:op parameters:p event:event completion:^(NSDictionary *r,NSError *e){
  if(CGXIsAccountPrivacyMutation(op)&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");
  if(reply)reply(r,e);
 }];
}
@end
