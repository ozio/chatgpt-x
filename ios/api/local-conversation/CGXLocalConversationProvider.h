#import "../CGXAPICore.h"
#import "../../core/CGXFiles.h"
#import "../media/CGXLocalMediaPlatform.h"
#import "../dictation/CGXDictationStream.h"

// Platform effects pass through the app's trusted native host.
extern NSString *const CGXLocalConversationModuleID;
NSDictionary *CGXLocalConversationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
@interface CGXLocalConversationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next extension:(NSDictionary*)extension directory:(NSString*)directory vault:(CGXFiles*)vault platform:(id<CGXLocalMediaPlatform>)platform streaming:(id<CGXDictationStream>)streaming error:(NSError**)error;
// Trusted host only: successful current-scope Media/Vault records. Core-validated
// assets.acquire/download/upload/status results also establish this binding.
- (BOOL)bindAssets:(NSArray*)assets context:(NSDictionary*)context;
// Trusted host only: token is one-use and expires after300 monotonic seconds.
- (NSArray*)takeExportURLs:(NSString*)token context:(NSDictionary*)context;
// Trusted in-process image preview only; exact owner/generation binding, bounded
// PNG/JPEG bytes. No file path or data is added to the Core/JSON registry.
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString*)assetId context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
