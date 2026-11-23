#import "../transport/CGXSessionRequestTransport.h"
@interface CGXConversationCatalogProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)extension
 journalDirectory:(NSString *)directory capabilities:(NSSet *)capabilities error:(NSError **)error;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
