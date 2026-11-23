#import "../transport/CGXSessionRequestTransport.h"
#import "../generation/CGXNativeGenerationHost.h"
@class CGXAttachmentProvider, CGXFiles, CGXAPIWebAdapter;
NSDictionary *CGXConversationContentRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXConversationContentTiers(void);
BOOL CGXConversationContentMutation(NSString *operation);
// Exact private transport allowlist; raw SSE is normalized before returning.
BOOL CGXConversationContentLinkID(id value);
BOOL CGXConversationContentAllowedRequest(NSURLRequest *request);
NSURLRequest *CGXConversationContentRequest(NSString *action,NSDictionary *values,NSDictionary *identity,NSError **error);
NSDictionary *CGXConversationContentSummary(id raw,NSError **error);
NSDictionary *CGXConversationContentSSE(NSData *data,BOOL correction,NSError **error);
NSDictionary *CGXConversationContentSettings(id raw,NSError **error);
NSData *CGXConversationContentRender(NSData *source,NSDictionary *parameters,NSError **error);
@interface CGXConversationContentNetwork:NSObject<CGXSessionRequestTransport>
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
@protocol CGXMailCompositionPlatform <NSObject>
- (id<CGXAPITask>)compose:(NSDictionary*)parameters completion:(CGXAPIReply)reply;
@end
// Native system mail compose sheet; Send remains the user's final action.
@interface CGXMailComposer:NSObject<CGXMailCompositionPlatform>
- (id)initWithPresenter:(id)presenter;
@end
@interface CGXConversationContentProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry media:(CGXAttachmentProvider *)media generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles *)vault inboxDirectory:(NSString *)inbox journalDirectory:(NSString *)journal error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
- (void)setMailPresenter:(id)presenter; // non-retaining native UIViewController
- (void)setMailPlatform:(id<CGXMailCompositionPlatform>)platform;
- (void)setImagePreviewResolver:(NSData *(^)(NSString *assetId))resolver;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end

@interface CGXConversationContentProvider (ConnectorAuthorization)
// Browser host only: never expose authorization/callback URLs through public DTOs.
- (NSURL*)takeOAuthURLForToken:(NSString*)token context:(NSDictionary*)context;
- (BOOL)captureOAuthRedirect:(NSURL*)URL forToken:(NSString*)token context:(NSDictionary*)context error:(NSError**)error;
@end

@interface CGXConversationContentProvider (AppBlocks)
// Only an authenticated native renderer may issue these descriptors. A missing
// fresh authority resolver denies all RPCs; public JSON never grants authority.
- (NSString*)bindServiceAppBlockDescriptor:(NSDictionary*)descriptor context:(NSDictionary*)context error:(NSError**)error;
- (void)setAppBlockAuthorityResolver:(BOOL(^)(NSDictionary*descriptor,NSString*method,NSDictionary*params,NSDictionary*context))resolver;
@end
