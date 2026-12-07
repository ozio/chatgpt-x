#import "../account-features/CGXAccountFeatureCore.h"
#import "../transport/CGXSessionRequestTransport.h"
#import "../../core/CGXFiles.h"
@protocol CGXLocalMediaPlatform;
// Additions that share the chat session and compose over its base operation registry.
NSDictionary *CGXChatFeatureRegistry(NSDictionary *base, NSDictionary *suggestions, NSDictionary *autocomplete, NSError **error);
NSDictionary *CGXChatFeatureTiers(void);
// A followup_suggestions reply for one answer → {messageId, items:[{id,label,prompt,tier,sourceId}]}; nil when it is not one.
NSDictionary *CGXFollowupShelfDecode(id raw, NSString *messageId);
@interface CGXChatFeatureCore : CGXAccountFeatureCore
@end
@interface CGXChatFeatureProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry vault:(CGXFiles *)vault inboxDirectory:(NSString *)inbox journalDirectory:(NSString *)journal platform:(id<CGXLocalMediaPlatform>)platform;
// Trusted native identity, captured from serviceAccount; no editable public parameters.
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Current-owner loaded image bytes only, same boundary as the conversation preview.
- (void)setImagePreviewResolver:(NSData *(^)(NSString *assetId))resolver;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end

@interface CGXChatFeatureProvider (ImageLibrary)
// Also resolves a previously opened Library ID to its unchanged current-node cached asset.
- (NSData *)imagePreviewDataForAsset:(NSString *)assetId;
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString *)assetId;
@end
