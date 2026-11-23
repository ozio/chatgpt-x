#import "../chat-feature-extensions/CGXChatFeatureExtensions.h"
@class CGXDeviceConversationMediaProvider, CGXFiles, CGXAttachmentProvider;
NSDictionary *CGXConversationCapabilitiesRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXConversationCapabilitiesTiers(void);
@interface CGXConversationCapabilitiesCore:CGXChatFeatureCore
@end
// Observes only Core-validated outcomes; public input cannot grant draft/asset
// ownership or mint completion notices. Forwards all earlier provider hooks.
@interface CGXConversationCapabilityObserver:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next local:(CGXDeviceConversationMediaProvider *)local media:(CGXAttachmentProvider *)media vault:(CGXFiles *)vault;
// Sink is the existing project provider, bound to the same trusted identity.
- (void)setProjectUploadBinder:(BOOL(^)(NSArray *files,NSDictionary *context))binder;
@end
