#import "../transport/CGXSessionRequestTransport.h"
#import "../generation/CGXNativeGenerationHost.h"
@interface CGXWorkspaceIntegrationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP generation:(id<CGXNativeGenerationHost>)generation extension:(NSDictionary*)extension journalDirectory:(NSString*)directory capabilities:(NSSet*)capabilities error:(NSError**)error;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
