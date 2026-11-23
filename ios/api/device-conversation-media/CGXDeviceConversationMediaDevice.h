#import "CGXDeviceConversationMedia.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreLocation/CoreLocation.h>
// Public iOS6 hardware only, explicit requests only. No location caching or upload.
@interface CGXDeviceConversationMediaDevice:NSObject<CGXDeviceConversationMediaPlatform,CLLocationManagerDelegate>
// Optional trusted scanner viewfinder. Owns no UIKit screen; preview lifetime is capture only.
- (AVCaptureSession *)captureSession;
@end
