#import "../transport/CGXSessionRequestTransport.h"
#import "../media/CGXLocalMediaPlatform.h"
#import "../generation/CGXNativeGenerationHost.h"
@class CGXFiles;
NSDictionary *CGXConversationConfigurationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXConversationConfigurationMutation(NSString *operation);
@interface CGXConversationConfigurationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP generation:(id<CGXNativeGenerationHost>)generation extension:(NSDictionary*)extension journalDirectory:(NSString*)directory vault:(CGXFiles*)vault inboxDirectory:(NSString*)inbox platform:(id<CGXLocalMediaPlatform>)platform capabilities:(NSSet*)capabilities error:(NSError**)error;
// Trusted existing runtime/capture boundaries, never public operation parameters.
// These methods accept no URLs/paths, credentials or editable account claims.
- (BOOL)bindVoiceSession:(NSString*)sessionId conversationId:(NSString*)conversationId context:(NSDictionary*)context error:(NSError**)error;
- (BOOL)applyVoiceEvent:(NSDictionary*)event sessionId:(NSString*)sessionId sequence:(NSUInteger)sequence context:(NSDictionary*)context error:(NSError**)error;
- (NSDictionary*)stageScanPages:(NSArray*)pages context:(NSDictionary*)context error:(NSError**)error;
// One-use host transfer relinquishes this provider's staged-page ownership.
- (NSArray*)takeScanPages:(NSString*)draftId context:(NSDictionary*)context error:(NSError**)error;
- (NSArray*)takeExportURLs:(NSString*)token context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
