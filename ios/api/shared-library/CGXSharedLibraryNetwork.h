#import "../transport/CGXSessionRequestTransport.h"
@class CGXAPIWebAdapter;
#import "CGXSharedLibraryTransfer.h"
@interface CGXSharedLibraryNetwork:NSObject<CGXSessionRequestTransport,CGXSharedLibraryHTTP>{CGXAPIWebAdapter*_adapter;NSString*_roots;NSSet*_contentHosts;CGXSharedLibraryTransfer*_transfer;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
// Optional explicit trusted host set for private signed note-content URLs.
// These hosts receive neither Authorization nor session cookies.
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots contentHosts:(NSSet*)hosts;
@end
