#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXConversationAccessClient:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter *_adapter;NSString *_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
// Private boolean proof only; bearer/JWT claims never leave this adapter.
- (BOOL)validatePasswordReauthenticationForAccount:(NSString *)account user:(NSString *)user context:(NSDictionary *)context issuedAt:(NSTimeInterval)issuedAt;
@end
