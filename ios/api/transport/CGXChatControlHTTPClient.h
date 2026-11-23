#import "../generation/CGXChatOperationControls.h"
@class CGXAPIWebAdapter;
// Uses the existing private session authorization and native HTTP primitive.
// Independent connections allow Stop while the main generation stream is open.
@interface CGXChatControlHTTPClient:NSObject<CGXChatControlHTTP>{CGXAPIWebAdapter*_adapter;NSString*_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@end
