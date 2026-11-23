#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXGroupConversationNetwork:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter *_adapter;NSString *_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
