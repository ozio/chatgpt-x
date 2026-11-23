#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXWorkspaceCollectionClient:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter*_adapter;NSString*_roots;NSDictionary*_policyContext,*_observedPolicy;NSUInteger _policyCredentialGeneration;NSTimeInterval _policyAt;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
// Source registration-country flag observed privately from settings/user.
// Unknown is omitted; absence never grants permission.
- (NSDictionary*)trustedAutoContextPolicyForContext:(NSDictionary*)context;
@end
