#import "CGXRemoteLibraryHTTPClient.h"
#import "../attachments/CGXAttachmentProvider.h"
@interface CGXRemoteLibraryProvider:NSObject<CGXAPIProvider,CGXRemoteAttachmentSource>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP media:(CGXAttachmentProvider*)media
 extension:(NSDictionary*)extension capabilities:(NSSet*)capabilities clock:(NSTimeInterval(^)(void))clock error:(NSError**)error;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
