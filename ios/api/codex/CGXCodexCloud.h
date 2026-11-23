#import "CGXCodexAPI.h"

// Trusted in-process session authority, called only on the main thread. Returns
// nil when signed out/unvalidated; otherwise exactly {context,userId,accessToken,
// expiresAt}. Context has the same four keys as CGXCodexAPI; connection MUST be
// "codex-cloud". The owner must already be validated by the existing ChatGPT
// session. Rotate credentialGeneration and recreate this API on any auth change.
// Never supply these values through perform parameters or a phone-facing bridge.
// The source must be cheap and side-effect free: it never signs in or refreshes.
typedef NSDictionary*(^CGXCodexCloudCredentialSource)(void);

@protocol CGXCodexCloudIO<CGXCodexTransport>
// Trusted transport injection for offline fixtures; paths come only from the
// hosted adapter. Production always uses the fixed HTTPS origin below.
- (id<CGXAPITask>)readPath:(NSString*)path completion:(CGXAPIReply)completion;
@end

// Main-thread lifetime and calls, matching CGXCodexAPI. Retain returned tasks
// only for cancellation; explicitly deactivate before discarding the owner.
@interface CGXCodexCloud:NSObject {
 id _binding;
 id<CGXCodexCloudIO> _wire;
 CGXCodexSession *_session;
 CGXCodexProvider *_provider;
 NSMutableDictionary *_catalog,*_cursors,*_selections;
 NSMutableSet *_active;
 NSString *_catalogRevision;
 id _catalogCall;
 BOOL _deactivated,_catalogBusy;
}
- (id)initWithCredentials:(CGXCodexCloudCredentialSource)credentials roots:(NSString*)CAFile contracts:(NSDictionary*)contracts privateDirectory:(NSString*)directory error:(NSError**)error;
- (id)initWithIO:(id<CGXCodexCloudIO>)IO credentials:(CGXCodexCloudCredentialSource)credentials contracts:(NSDictionary*)contracts privateDirectory:(NSString*)directory error:(NSError**)error;
- (id<CGXAPITask>)perform:(NSString*)operation parameters:(NSDictionary*)parameters event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (BOOL)matchesContext:(NSDictionary*)context;
- (void)deactivate;
@end
