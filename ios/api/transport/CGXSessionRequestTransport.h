#import "../CGXAPICore.h"

// Executes a request in the supplied account context.
// The client keeps credentials, raw bytes and provider response data within the API layer.
@protocol CGXSessionRequestTransport <NSObject>
- (id<CGXAPITask>)request:(NSURLRequest *)request context:(NSDictionary *)context completion:(CGXAPIReply)completion;
@end
