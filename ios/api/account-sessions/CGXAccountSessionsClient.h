#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
// Private HTTP context adds accountId/userId to Core key/generation. No raw token API.
@interface CGXAccountSessionsClient:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter *_adapter;NSString *_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
