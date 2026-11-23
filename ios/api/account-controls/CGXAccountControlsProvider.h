#import "CGXAccountControlsClient.h"
@protocol CGXAccountControlsLocationCache <NSObject>
// Clears only the current account's cached precise location. No GPS acquisition.
- (BOOL)clearPreciseLocationForContext:(NSDictionary*)context error:(NSError**)error;
@end
@interface CGXAccountControlsProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary*)extension journalDirectory:(NSString*)directory capabilities:(NSSet*)capabilities error:(NSError**)error;
- (BOOL)bindIdentity:(NSDictionary*)identity context:(NSDictionary*)context;
// Optional booleans webSearch/imageCreation/location/automaticMemoryManagement;
// missing eligibility denies the associated setting write.
- (BOOL)bindPreferencesPolicy:(NSDictionary*)policy context:(NSDictionary*)context;
- (BOOL)bindLocationCache:(id<CGXAccountControlsLocationCache>)cache context:(NSDictionary*)context;
// Private host data: headers, purpose, userId, recentAuthentication,
// contactConfirmed, expiresAt. Bound to exactly one lowercase operation UUID.
- (BOOL)bindAccountAuthorization:(NSDictionary*)authorization operationId:(NSString*)operationId command:(NSString*)command context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
