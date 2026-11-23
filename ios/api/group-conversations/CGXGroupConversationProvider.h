#import "../transport/CGXSessionRequestTransport.h"
@interface CGXGroupConversationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)extension journalDirectory:(NSString *)directory capabilities:(NSSet *)capabilities error:(NSError **)error;
// Trusted native identity; never sourced from Core operation parameters.
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Calpico account-user ID comes from trusted native messaging identity, not public parameters.
- (BOOL)bindMessagingIdentity:(NSString *)accountUserId context:(NSDictionary *)context;
// Native sharing boundary; never a Core response or durable journal field.
- (NSString *)bindInvitationURL:(NSString *)URL context:(NSDictionary *)context;
- (NSURL *)inviteURLForHandle:(NSString *)handle context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
