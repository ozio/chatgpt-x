#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
// Preview authority is derived only from a freshly authenticated voice catalogue.
// The opaque token is removed before GET; preview requests carry no credentials.
@protocol CGXConversationConfigurationPreviewHTTP<CGXSessionRequestTransport>
- (BOOL)bindPreviewURL:(NSURL*)URL token:(NSString*)token context:(NSDictionary*)context error:(NSError**)error;
- (void)clearPreviewBindings;
@end
@interface CGXConversationConfigurationClient:NSObject<CGXConversationConfigurationPreviewHTTP>{CGXAPIWebAdapter*_adapter;NSString*_roots;NSMutableDictionary*_previews;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@end
