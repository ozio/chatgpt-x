#import "../CGXAPICore.h"
@class CGXAPIWebAdapter;
@protocol CGXAttachmentHTTP <NSObject>
// kind: json, process, content (private same-origin auth), or blob (signed PUT).
// Results/URLs/bytes stay inside providers; DTOs contain only opaque handles.
- (id<CGXAPITask>)request:(NSURLRequest*)request kind:(NSString*)kind file:(NSString*)file
 context:(NSDictionary*)context completion:(CGXAPIReply)completion;
@optional
// Called only for a destination from authenticated /files metadata, never a DTO.
- (BOOL)admitSignedUploadRequest:(NSURLRequest*)request file:(NSString*)file context:(NSDictionary*)context;
@end
@interface CGXAttachmentHTTPClient:NSObject<CGXAttachmentHTTP>{CGXAPIWebAdapter*_adapter;NSString*_roots;NSSet*_storageHosts;NSDictionary*_diagnostics;NSMutableDictionary*_signedUploads;}
- (NSDictionary*)diagnostics;
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots storageHosts:(NSSet*)hosts;
@end
