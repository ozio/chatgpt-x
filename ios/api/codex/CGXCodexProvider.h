#import "CGXCodexSession.h"
#import "CGXCodexDiff.h"
// Explicit standalone Codex provider. The app's ChatGPT composition/UI is not
// modified. Trusted context must match exactly; no URL, credential or arbitrary
// RPC, shell command, policy escalation or hardware enrollment in parameters.
@interface CGXCodexProvider:NSObject<CGXAPIProvider> {
 CGXCodexSession *_session;
 NSDictionary *_context;
 NSMutableSet *_active;
 BOOL _deactivated;
 NSMutableDictionary *_interactionState;
}
- (id)initWithSession:(CGXCodexSession*)session context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
