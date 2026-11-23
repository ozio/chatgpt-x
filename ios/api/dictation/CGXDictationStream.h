#import "../CGXAPICore.h"

@protocol CGXDictationStream <NSObject>
- (id<CGXAPITask>)start:(NSDictionary*)parameters context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (BOOL)stop:(NSError**)error;
- (void)cancel;
@end
