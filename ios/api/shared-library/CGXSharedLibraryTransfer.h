#import "../CGXAPICore.h"
@class CGXAPIWebAdapter;
@protocol CGXSharedLibraryHTTP <NSObject>
// kind: json, process, content (private same-origin auth), or blob (signed PUT).
// Results/URLs/bytes stay inside providers; DTOs contain only opaque handles.
- (id<CGXAPITask>)request:(NSURLRequest*)request kind:(NSString*)kind file:(NSString*)file
 context:(NSDictionary*)context completion:(CGXAPIReply)completion;
@end
@interface CGXSharedLibraryTransfer:NSObject<CGXSharedLibraryHTTP>{CGXAPIWebAdapter*_adapter;NSString*_roots;NSSet*_storageHosts;}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots storageHosts:(NSSet*)hosts;
@end
