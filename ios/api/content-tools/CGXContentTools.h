#import "../CGXAPICore.h"
#import "../transport/CGXSessionRequestTransport.h"
@class CGXFiles,CGXAttachmentProvider,CGXAPIWebAdapter;
@protocol CGXLocalMediaPlatform;
NSDictionary *CGXContentToolsRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXContentToolsTiers(void);
BOOL CGXContentToolsMutation(NSString *operation);
NSURLRequest *CGXContentToolsRequest(NSString *route,NSDictionary *parameters);
BOOL CGXContentToolsAllowedRequest(NSURLRequest *request);
// Normalized original service references, never caller-supplied renderer authority.
NSDictionary *CGXContentToolsMessage(id raw,NSString *conversation,NSString *message,NSError **error);
NSArray *CGXContentToolsPlaces(NSDictionary *message,NSError **error);
NSArray *CGXContentToolsProducts(NSDictionary *message,NSError **error);
NSArray *CGXContentToolsImages(NSDictionary *message,NSError **error);
NSArray *CGXContentToolsTemplates(id raw,NSError **error);
@interface CGXContentToolsNetwork:NSObject<CGXSessionRequestTransport>
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
@end
@interface CGXContentToolsProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry vault:(CGXFiles *)vault media:(CGXAttachmentProvider *)media inboxDirectory:(NSString *)inbox playback:(id<CGXLocalMediaPlatform>)playback journalDirectory:(NSString *)directory error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Trusted host receives a frozen full original history only after authenticated
// current-context fetch and canonical branch validation. Never exposed via Core.
- (void)setHistoryObserver:(void(^)(NSDictionary *history,NSString *conversationId,NSDictionary *context))observer;
- (void)suspend;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
