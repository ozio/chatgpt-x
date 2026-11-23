#import "CGXPersonalizationHTTPClient.h"
@interface CGXPersonalizationProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)extension journalDirectory:(NSString *)directory capabilities:(NSSet *)capabilities error:(NSError **)error;
// Trusted composition host only: policy from actual account/workspace checks.
// {eligible:bool,historyEligible:bool}; exact owner/workspace/generation binding.
// No policy means memory writes are unavailable. Never pass editable UI flags.
- (BOOL)bindMemoryPolicy:(NSDictionary *)policy context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
