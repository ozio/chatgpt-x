#import "../conversation-capabilities/CGXConversationCapabilities.h"
#import "../extended-features/CGXExtendedFeatureComposition.h"
// Source-backed explicit API admission; each provider retains exact private
// identity, policy, fresh permission/catalog and durable operation guards.
NSDictionary *CGXExtendedFeatureCapabilities(NSDictionary *extensions);
NSDictionary *CGXExtendedFeatureTiers(NSDictionary *extensions);
@interface CGXNativeCapabilityCore:CGXConversationCapabilitiesCore
- (void)setLiveContextSource:(NSDictionary*(^)(void))source;
@end
@class CGXWorkspaceContextHost,CGXFamilySafetyProvider;
@interface CGXFamilyAccessPolicy:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary*)registry family:(CGXFamilySafetyProvider*)family;
- (BOOL)bindIdentity:(NSDictionary*)identity context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
@interface CGXWorkspaceLifecycleObserver:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next adapter:(CGXAPIWebAdapter*)adapter host:(CGXWorkspaceContextHost*)host;
- (void)setWorkspaceChanged:(void(^)(void))changed;
- (void)setAudioWillStart:(void(^)(void))callback;
- (void)setWorkspaceAllowed:(BOOL(^)(void))allowed;
- (void)setAssetDidValidate:(void(^)(NSString*,NSDictionary*,NSDictionary*))observer;
@end
NSDictionary *CGXNativeCapabilityRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXNativeCapabilityTiers(void);
