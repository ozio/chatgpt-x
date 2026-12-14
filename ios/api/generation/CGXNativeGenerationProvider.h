#import "CGXNativeGenerationHost.h"
@class CGXAttachmentProvider;
NSSet *CGXChatGenerationCapabilities(BOOL files);
@interface CGXNativeGenerationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next generation:(id<CGXNativeGenerationHost>)generation media:(CGXAttachmentProvider*)media capabilities:(NSSet*)capabilities;
- (void)deactivate;
@end
