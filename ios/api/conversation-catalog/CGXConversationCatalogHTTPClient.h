#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
// Private transport; authorized requests and raw JSON never become UI DTOs.
@interface CGXConversationCatalogHTTPClient : NSObject <CGXSessionRequestTransport> {
    CGXAPIWebAdapter *_adapter;
    NSString *_roots;
}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
