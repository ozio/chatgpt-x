#import "CGXConversationContent.h"
#import "../CGXAPIOperations.h"
#import "../attachments/CGXAttachmentProvider.h"
#import "../../core/CGXFiles.h"
#import "../../chat/CGXChatNativePolicy.h"

@class CGXConversationContentCall;
@interface CGXConversationContentProvider () {
    id<CGXAPIProvider> _next;
    id<CGXMailCompositionPlatform> _mail;
    id<CGXSessionRequestTransport> _HTTP;
    CGXAttachmentProvider *_media;
    id<CGXNativeGenerationHost> _generation;
    CGXFiles *_vault;
    CGXAPIOperations *_journal;
    NSString *_inbox;
    NSDictionary *_registry, *_ops, *_identity, *_context, *_summary;
    NSMutableDictionary *_documents, *_flows, *_appBlocks;
    NSMutableSet *_calls;
    BOOL _transitioning;
    NSData *(^_preview)(NSString *);
    BOOL (^_appAuthority)(NSDictionary *, NSString *, NSDictionary *, NSDictionary *);
}
- (BOOL)current:(CGXConversationContentCall *)call;
- (void)finish:(CGXConversationContentCall *)call result:(NSDictionary *)result error:(NSError *)error;
- (BOOL)reserve:(CGXConversationContentCall *)call;
- (void)adopt:(id<CGXAPITask>)task call:(CGXConversationContentCall *)call;
- (void)request:(NSString *)action values:(NSDictionary *)values call:(CGXConversationContentCall *)call consume:(void (^)(id))consume;
- (void)next:(NSString *)operation parameters:(NSDictionary *)parameters call:(CGXConversationContentCall *)call consume:(void (^)(NSDictionary *))consume;
@end

@interface CGXConversationContentCall : NSObject <CGXAPITask> {
@public
    CGXConversationContentProvider *owner;
    NSString *op;
    NSDictionary *p, *ctx;
    CGXAPIReply reply;
    CGXAPIEvent event;
    id<CGXAPITask> child;
    BOOL terminal, possible, reserved;
    NSUInteger epoch;
}
@end

NSDictionary *CGXContentDictionary(id value);
NSString *CGXNewContentIdentifier(void);

@interface CGXConversationContentProvider (MemoryAndPresentation)
- (void)settings:(CGXConversationContentCall *)call consume:(void (^)(NSDictionary *))consume;

- (void)memory:(CGXConversationContentCall *)call;
- (void)visual:(CGXConversationContentCall *)call;
@end

@interface CGXConversationContentProvider (WritingAndCanvas)
- (void)writing:(CGXConversationContentCall *)call;
- (void)canvas:(CGXConversationContentCall *)call;
@end

@interface CGXConversationContentProvider (Images)
- (void)render:(CGXConversationContentCall *)call;
- (void)imageEdit:(CGXConversationContentCall *)call;
@end

@interface CGXConversationContentProvider (ConnectorAuthorizationDispatch)
- (void)connector:(CGXConversationContentCall *)call;
@end

@interface CGXConversationContentProvider (AppBlocksDispatch)
- (void)appBlock:(CGXConversationContentCall *)call;
@end
