#import "CGXChatFeatureExtensions.h"
#import "../CGXAPIOperations.h"
#import "../CGXAPISchema.h"
#import "../media/CGXLocalMediaPlatform.h"
#import "../transport/CGXChatFeatureHTTPClient.h"

@class CGXChatFeatureCall;
@interface CGXChatFeatureProvider () {
    id<CGXAPIProvider> _next;
    id<CGXSessionRequestTransport> _HTTP;
    NSDictionary *_registry, *_ops, *_identity, *_context;
    CGXFiles *_vault;
    CGXAPIOperations *_journal, *_skillIndex;
    id<CGXLocalMediaPlatform> _platform;
    NSString *_inbox, *_catalogId, *_audioAsset, *_heldKey;
    NSDictionary *_catalog, *_audioKey, *_heldIdentity;
    NSMutableSet *_calls;
    NSMutableDictionary *_completions, *_imageItems, *_imageAssets, *_imageByLibrary, *_prediction;
    NSData *(^_preview)(NSString *);
    NSUInteger _sequence, _requests;
    NSString *_shelfOutcome; // the last follow-up shelf reply: status and the service's short detail, no text of the chat
    BOOL _transitioning;
}
- (BOOL)current:(CGXChatFeatureCall *)call;
- (void)finish:(CGXChatFeatureCall *)call result:(NSDictionary *)result error:(NSError *)error;
- (void)cancel:(CGXChatFeatureCall *)call;
- (NSURLRequest *)requestPath:(NSString *)path;
- (void)request:(NSURLRequest *)request call:(CGXChatFeatureCall *)call consume:(void (^)(id raw))consume;
- (void)next:(NSString *)operation parameters:(NSDictionary *)parameters call:(CGXChatFeatureCall *)call consume:(CGXAPIReply)consume;
@end

@interface CGXChatFeatureCall : NSObject <CGXAPITask> {
@public
    CGXChatFeatureProvider *owner;
    NSString *op;
    NSDictionary *p, *ctx;
    CGXAPIReply reply;
    id<CGXAPITask> child;
    BOOL terminal, reserved, possible;
    NSDictionary *plan;
    NSUInteger serial;
}
@end

@interface CGXChatFeatureProvider (Composer)
- (void)catalog:(CGXChatFeatureCall *)call;
- (void)autocomplete:(CGXChatFeatureCall *)call;
- (void)prediction:(CGXChatFeatureCall *)call;
- (void)followupShelf:(CGXChatFeatureCall *)call;
@end

@interface CGXChatFeatureProvider (Skills)
- (void)skills:(CGXChatFeatureCall *)call;
- (id)pendingSkill:(NSString *)skill context:(NSDictionary *)context error:(NSError **)error;
- (void)skillMutation:(CGXChatFeatureCall *)call;
@end

@interface CGXChatFeatureProvider (CodexCatalog)
- (void)codex:(CGXChatFeatureCall *)call;
@end

@interface CGXChatFeatureProvider (ImageLibraryRequests)
- (void)images:(CGXChatFeatureCall *)call;
- (void)openImage:(CGXChatFeatureCall *)call;
@end

@interface CGXChatFeatureProvider (ReadAloud)
- (void)readAloud:(CGXChatFeatureCall *)call;
@end

BOOL CGXIsBoundedFeatureText(id value, NSUInteger limit, BOOL allowsEmpty);
NSString *CGXNewFeatureIdentifier(void);
NSString *CGXEscapeFeatureQueryValue(NSString *value);
NSError *CGXFeatureRequestError(NSError *error);
