#import "CGXDictationStream.h"
#import "../CGXAPIWebAdapter.h"
#import "CGXDictationAudioCapture.h"
@interface CGXStreamingDictationProvider:NSObject<CGXDictationStream>
// Nil capture selects concrete iOS6 AudioQueue capture. Host refuses hardware.
// Nil capabilities is the closed default. Trusted admission: dictation.streaming.
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots capture:(id<CGXDictationPCMSource>)capture capabilities:(NSSet *)capabilities error:(NSError **)error;
// Trusted host supplies the exact Core owner/workspace key and generation.
- (BOOL)bindContext:(NSDictionary *)context;
- (NSDictionary *)diagnostics;
@end
