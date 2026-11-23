#import "CGXAccountGovernanceProvider.h"
@class CGXAPIWebAdapter;
@interface CGXAccountGovernanceNetwork:NSObject<CGXSessionRequestTransport,CGXAccountGovernanceWorkspace>{CGXAPIWebAdapter*_adapter;NSString*_roots;}
// Override only in the trusted native host. Runs on main immediately before
// persisting a proven exchange; no user callback is interposed before commit.
- (BOOL)canCommitWorkspace:(NSDictionary*)workspace context:(NSDictionary*)context;
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@end
