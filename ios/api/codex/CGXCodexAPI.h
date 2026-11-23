#import "CGXCodexProvider.h"
#import "CGXCodexTransport.h"
// Standalone API composition, deliberately not installed in ChatGPT's provider
// chain or UI. Main-thread lifetime and calls; retain tasks only for cancellation.
// Context is trusted, exact {owner: ChatGPT login email, workspace: account ID,
// connection: opaque configured host ID, credentialGeneration: positive integer}.
// Loading credentials and rotating/recreating this object belong to the trusted
// account/connection owner. Deactivation permanently fences this instance.
@interface CGXCodexAPI:NSObject {
 CGXCodexProvider *_provider;
 NSDictionary *_context;
}
- (id)initWithTransport:(id<CGXCodexTransport>)transport contracts:(NSDictionary*)contracts context:(NSDictionary*)context privateDirectory:(NSString*)directory error:(NSError**)error;
- (id)initWithURL:(NSURL*)URL capabilityToken:(NSString*)token roots:(NSString*)roots contracts:(NSDictionary*)contracts context:(NSDictionary*)context privateDirectory:(NSString*)directory error:(NSError**)error;
- (id<CGXAPITask>)perform:(NSString*)operation parameters:(NSDictionary*)parameters event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (BOOL)matchesContext:(NSDictionary*)context;
- (void)deactivate;
@end
