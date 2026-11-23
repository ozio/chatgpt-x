#import "../CGXAPICore.h"
@class CGXFiles,CGXAttachmentProvider;
NSDictionary *CGXOfflineTranscriptionRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXOfflineTranscriptionOperations(void);
NSDictionary *CGXOfflineTranscriptionTiers(void);
BOOL CGXOfflineTranscriptionMutation(NSString *operation);
// Offline recorded WAV/AAC-M4A only, en-US, <=30s/8MiB. No URL/path authority,
// microphone capture, remote fallback, automatic model downloads or Siri parity.
@interface CGXOfflineTranscriptionProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next registry:(NSDictionary *)registry vault:(CGXFiles *)vault media:(CGXAttachmentProvider *)media modelsDirectory:(NSString *)directory error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Native host only: descriptors from current-owner Core-validated acquisition,
// download/upload, or audio.recording.attach. Caller asset IDs confer no ownership.
- (BOOL)bindAssets:(NSArray *)assets context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
