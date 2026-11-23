#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
NSDictionary *CGXPasskeyManagementRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXPasskeyManagementTiers(void);
BOOL CGXPasskeyManagementMutation(NSString *operation);
NSURLRequest *CGXPasskeyManagementRequest(NSString *route,NSDictionary *identity,NSString *factorId);
BOOL CGXPasskeyManagementAllowedRequest(NSURLRequest *request);
NSDictionary *CGXPasskeyManagementPasskeys(id raw,NSError **error);
// Private native-token evidence only; never accepted as registry input. The
// original disable-factor flow requires millisecond pwd_auth_time <240s old
// plus https://api.openai.com/mfa.required == yes. Does not initiate reauth.
BOOL CGXPasskeyManagementRecentToken(NSString *authorization,NSTimeInterval now);
BOOL CGXPasskeyManagementTokenMatches(NSString *authorization,NSDictionary *identity);
@interface CGXPasskeyManagementNetwork:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter *_adapter;NSString *_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
@interface CGXPasskeyManagementProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry journalDirectory:(NSString *)directory error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
