#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
@interface CGXFamilySafetyNetwork:NSObject<CGXSessionRequestTransport>{CGXAPIWebAdapter*_adapter;NSString*_roots;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@end
