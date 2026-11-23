#import "CGXConversationCatalogCore.h"
#import "CGXConversationCatalogPolicy.h"
@implementation CGXConversationCatalogCore
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    // Core cancellation runs before child cancellation. The new provider owns
    // durable mutation identities; never report definitely-unsent on this path.
    return [super perform:op parameters:p event:event completion:^(NSDictionary *r, NSError *e) {
        if (CGXIsConversationCatalogMutation(op) && [@[@"cancelled", @"stale_context", @"invalid_response"] containsObject:e.userInfo[@"code"]]
            && [e.userInfo[@"dispatch"] isEqual:@"none"]) e = CGXAPIError(e.userInfo[@"code"], @"possible");
        if (reply) reply(r, e);
    }];
}
@end
