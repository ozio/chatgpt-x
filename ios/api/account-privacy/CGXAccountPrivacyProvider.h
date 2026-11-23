#import "CGXAccountPrivacyHTTPClient.h"
@interface CGXAccountPrivacyProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)extension journalDirectory:(NSString *)directory capabilities:(NSSet *)capabilities error:(NSError **)error;
// Trusted composition host: current account/workspace training entitlement, not UI flags.
- (BOOL)bindPrivacyPolicy:(NSDictionary *)policy context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
