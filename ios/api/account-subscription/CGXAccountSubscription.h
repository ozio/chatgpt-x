#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
// Scoped billing adaptation only. No StoreKit restore, charge, cancel, auth or push registration.
NSDictionary *CGXAccountSubscriptionRegistry(NSDictionary *base, NSError **error);
NSDictionary *CGXAccountSubscriptionTiers(void);
NSURLRequest *CGXAccountSubscriptionRequest(NSString *route, NSDictionary *identity);
BOOL CGXAccountSubscriptionAllowedRequest(NSURLRequest *request);
NSDictionary *CGXAccountSubscriptionDecodeAccount(id raw, NSString *accountId, NSError **error);
NSDictionary *CGXAccountSubscriptionDecodeSubscription(id raw, NSError **error);
NSDictionary *CGXAccountSubscriptionHandoff(NSString *operation, NSDictionary *account, NSDictionary *subscription, NSError **error);
@interface CGXAccountSubscriptionNetwork : NSObject <CGXSessionRequestTransport> {
 CGXAPIWebAdapter *_adapter; NSString *_roots;
}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
@interface CGXAccountSubscriptionProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry;
// Trusted service-account identity; no owner or origin can be supplied by a public request.
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
