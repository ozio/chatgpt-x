#import "../CGXAPICore.h"

@protocol CGXNativeGenerationHost <NSObject>
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)plan context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
@end
