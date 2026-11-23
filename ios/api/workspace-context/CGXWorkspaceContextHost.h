#import "../CGXAPIWebAdapter.h"
#import "../account-governance/CGXAccountGovernanceNetwork.h"
// Private native boundary. Preserves the existing owner's initial legacy journal
// namespace; any other authenticated account gets its own explicit account key.
@interface CGXWorkspaceContextHost:NSObject
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter session:(CGXWebSession*)session directory:(NSString*)directory error:(NSError**)error;
- (BOOL)synchronizeAccountScope:(NSError**)error;
- (NSDictionary*)identity;
- (NSDictionary*)liveContext;
- (NSString*)messagingIdentity;
- (NSDictionary*)diagnostics;
@end
// Same authenticated account/context as the shared adapter, with the explicit
// account header required by family and Library endpoints. No token getter.
@interface CGXWorkspaceAwareWebAdapter:CGXAPIWebAdapter
- (id)initWithBase:(CGXAPIWebAdapter*)base session:(CGXWebSession*)session roots:(NSString*)roots;
@end
@interface CGXWorkspaceGovernanceClient:CGXAccountGovernanceNetwork
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots host:(CGXWorkspaceContextHost*)host;
- (void)setWorkspaceAllowed:(BOOL(^)(void))allowed;
- (void)setContextChanged:(void(^)(void))changed;
@end
