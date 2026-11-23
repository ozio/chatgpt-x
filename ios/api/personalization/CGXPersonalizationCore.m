#import "CGXPersonalizationCore.h"
#import "CGXPersonalizationPolicy.h"
@implementation CGXPersonalizationCore
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    return [super perform:op parameters:p event:event completion:^(NSDictionary *r,NSError *e) {
        if (CGXIsPersonalizationMutation(op) && [@[@"cancelled",@"stale_context",@"invalid_response"] containsObject:e.userInfo[@"code"]] && [e.userInfo[@"dispatch"] isEqual:@"none"]) e=CGXAPIError(e.userInfo[@"code"],@"possible");
        if (reply) reply(r,e);
    }];
}
@end
