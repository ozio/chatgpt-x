#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXAccountControlsClient : NSObject <CGXSessionRequestTransport> { CGXAPIWebAdapter *_adapter; NSString *_roots; NSDictionary *_policyContext; NSMutableDictionary *_observedPolicy; NSUInteger _policyCredentialGeneration; NSTimeInterval _policyAt; }
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
// Private host-only eligibility observations from successful authenticated reads.
// Contains booleans only, never custom instructions, account IDs or credentials.
// Exact Core context + credential generation and a five-minute monotonic TTL.
- (NSDictionary *)trustedPreferencesPolicyForContext:(NSDictionary *)context;
@end
