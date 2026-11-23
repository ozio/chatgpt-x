#import "CGXGroupConversationCore.h"
#import "CGXGroupConversationPolicy.h"
#import <dispatch/dispatch.h>
@implementation CGXGroupConversationCore
- (id<CGXAPITask>)perform:(NSString *)operation parameters:(NSDictionary *)parameters event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
 NSString*op=[[operation copy]autorelease];
 if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}
 [[self retain]autorelease];NSUInteger generation=[self.diagnostics[@"generation"]unsignedIntegerValue];
 return [super perform:op parameters:parameters event:event completion:^(NSDictionary *r,NSError *e){
  if(generation!=[self.diagnostics[@"generation"]unsignedIntegerValue]){r=nil;e=CGXAPIError(@"stale_context",CGXGroupConversationMutation(op)?@"possible":@"none");}
  if(CGXGroupConversationMutation(op)&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");
  if(reply)reply(r,e);
 }];
}
@end
