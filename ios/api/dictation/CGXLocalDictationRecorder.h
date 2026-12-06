#import "CGXDictationRecorder.h"
#import "../../core/CGXAudio.h"
// Public AVFoundation only, reuses the accepted CGXAudio lifecycle. Constructing
// this adapter never starts a microphone. Only an explicit dictation.start does.
@interface CGXLocalDictationRecorder:NSObject<CGXDictationRecorder>{CGXAudio*_audio;NSString*_directory,*_externalID;NSTimer*_limit;}
- (id)initWithDirectory:(NSString*)directory error:(NSError**)error;
@end
