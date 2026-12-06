#import "CGXConversationServicesCore.h"
#import "../../core/CGXFiles.h"
#import "../media/CGXLocalMediaPlatform.h"
#import "../dictation/CGXDictationAudioCapture.h"
#import "../transport/CGXSessionRequestTransport.h"
#import "../generation/CGXNativeGenerationHost.h"
@class CGXAPIWebAdapter,CGXAttachmentProvider,CGXFiles;
@protocol CGXNativeGenerationHost;
// Conversation service composition for the ordinary app.
// Calls go through the context observer, local conversation, account privacy,
// project conversations, conversation tools, remote library, personalization
// and the catalog before falling through to the next provider.
// The library shares the attachment provider. Projects and tools share native generation.
//
// Capabilities are default-denied. `admission` (bundled conversation-services-admission.json)
// names each operation with a tier; only candidate_read, handoff and
// live_verified (with an evidence record) are granted. A narrow allowlist also
// accepts source-backed user_action with explicit confirmation and provider guards.
// Tiers are evidence labels, not proof of service eligibility.
//
// Personal memory/text-training policies may be bound only by the fresh, identity-
// scoped preflight wrapper. Workspace/media-training availability is not inferred.
// The trusted host binds the actual project workspace identity when it is known.
@interface CGXConversationServicesComposition:NSObject
#if defined(CGX_CHAT_ACCEPTANCE)
- (id<CGXAPIProvider>)catalogForFixture;
- (id<CGXAPIProvider>)conversationToolsForFixture;
#endif
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)extensions admission:(NSDictionary*)manifest
 adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next media:(CGXAttachmentProvider*)media
 generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault directory:(NSString*)directory
 platform:(id<CGXLocalMediaPlatform>)platform capture:(id<CGXDictationPCMSource>)capture error:(NSError**)error;
// Same composition with one injected private transport for every module (offline fixtures);
// nil selects the real per-module networks. The adapter still authorizes streaming dictation.
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)extensions admission:(NSDictionary*)manifest
 adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next media:(CGXAttachmentProvider*)media
 generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault directory:(NSString*)directory
 platform:(id<CGXLocalMediaPlatform>)platform capture:(id<CGXDictationPCMSource>)capture transport:(id<CGXSessionRequestTransport>)transport error:(NSError**)error;
@property(nonatomic,readonly)NSDictionary *registry;   // base + seven extensions
@property(nonatomic,readonly)id<CGXAPIProvider> provider; // top of the chain, for CGXConversationServicesCore
@property(nonatomic,readonly)NSDictionary *tiers;      // admission for each conversation service operation
@property(nonatomic,readonly)NSString *preferencesPath; // local conversation preferences path
// Trusted host only: exact authenticated user/workspace and Core context.
// Unknown workspace must not be represented by an invented identifier.
// Trusted upload metadata from the owner-bound Media journal, never UI JSON.
// Private native preflight only; never call from public parameters or cached UI eligibility.
- (BOOL)bindMemoryPolicy:(NSDictionary*)policy context:(NSDictionary*)context;
- (BOOL)bindPrivacyPolicy:(NSDictionary*)policy context:(NSDictionary*)context;
- (BOOL)bindProjectUploadedFiles:(NSArray*)files context:(NSDictionary*)context;
- (BOOL)bindProjectIdentity:(NSDictionary*)identity context:(NSDictionary*)context;
// Interruption, background, logout, context change, teardown: cancels every conversation service
// call, suspends the player and closes the streaming recorder. Idempotent.
- (void)deactivate;
// Trusted host only: a one-use images.export share token → revalidated vault file URLs (exact current Core context).
- (NSArray*)exportURLsForToken:(NSString*)token;
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString*)assetId;
- (NSDictionary*)diagnostics;
@end
