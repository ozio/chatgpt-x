#import "CGXSessionRequestTransport.h"

@class CGXAPIWebAdapter;
BOOL CGXChatFeatureRequestAllowed(NSURLRequest *request);

// Private HTTP may return NSData in `data` for synthesize only. These bytes never cross Core.
@interface CGXChatFeatureHTTPClient : NSObject <CGXSessionRequestTransport>
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots;
// Last transport failure (main thread): URL path only (no query), transport cause, bytes read, framing.
- (NSDictionary *)diagnostics;
@end
