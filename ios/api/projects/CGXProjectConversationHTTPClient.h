#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXProjectConversationHTTPClient:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter*_adapter;NSString*_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@end
