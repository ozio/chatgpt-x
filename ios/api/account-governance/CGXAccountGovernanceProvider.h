#import "../transport/CGXSessionRequestTransport.h"
@protocol CGXAccountGovernanceWorkspace <NSObject>
// Native-only. The target is selected from a freshly observed server catalog.
// Raw token/cookies never cross the CGXSessionRequestTransport/public result boundary.
- (id<CGXAPITask>)selectWorkspace:(NSDictionary *)workspace context:(NSDictionary *)context completion:(CGXAPIReply)completion;
@end
@interface CGXAccountGovernanceProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)extension journalDirectory:(NSString *)directory capabilities:(NSSet *)capabilities error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
- (BOOL)bindPolicy:(NSDictionary *)policy context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
