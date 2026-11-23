#import "CGXExtendedFeatureCore.h"
#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
// Native host composes this above its existing account-feature providers and registry.
// Empty capabilities never imply service admission or account/policy binding.
@interface CGXExtendedFeatureComposition:NSObject
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)extensions adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next directory:(NSString*)directory capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport contentHosts:(NSSet*)contentHosts error:(NSError**)error;
// Native host may supply a workspace transition transport that rebinds the
// shared account namespace after the original exchange. Nil keeps prior behavior.
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)extensions adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next directory:(NSString*)directory capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport contentHosts:(NSSet*)contentHosts workspaceTransport:(id<CGXSessionRequestTransport>)workspaceTransport error:(NSError**)error;
@property(nonatomic,readonly)NSDictionary *registry;
@property(nonatomic,readonly)id<CGXAPIProvider> provider;
- (id<CGXAPIProvider>)providerForModule:(NSString*)module;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
