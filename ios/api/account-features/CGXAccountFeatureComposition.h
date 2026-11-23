#import "CGXAccountFeatureCore.h"
#import "CGXAccountFeatureAdmission.h"
#import "../transport/CGXSessionRequestTransport.h"
#import "../generation/CGXNativeGenerationHost.h"
@class CGXAPIWebAdapter,CGXFiles;
@protocol CGXNativeGenerationHost,CGXLocalMediaPlatform;
// The host supplies the conversation services registry and providers.
@interface CGXAccountFeatureComposition:NSObject
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)extensions
 adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next
 generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault inboxDirectory:(NSString*)inbox
 platform:(id<CGXLocalMediaPlatform>)platform directory:(NSString*)directory
 capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport error:(NSError**)error;
@property(nonatomic,readonly)NSDictionary *registry;
@property(nonatomic,readonly)id<CGXAPIProvider> provider;
// Trusted native host only: access typed binders on the corresponding provider.
// Identity, eligibility, recent-auth, scanner/runtime and private authorization
// observations are never manufactured from editable phone-facing parameters.
- (id<CGXAPIProvider>)providerForModule:(NSString*)module;
// Concrete private networks for host-only proofs/observations; never passed to UI.
// With an injected test transport this returns that transport instead.
- (id<CGXSessionRequestTransport>)networkForModule:(NSString*)module;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
