#import "CGXCodexCloud.h"
// Shared private authority. No network or credential storage; no descriptions
// containing tokens. Expiry and the entire trusted snapshot are rechecked.
@interface CGXCodexCloudBinding:NSObject {
 CGXCodexCloudCredentialSource _source;
 NSDictionary *_snapshot;
 BOOL _invalidated;
}
- (id)initWithSource:(CGXCodexCloudCredentialSource)source error:(NSError**)error;
- (BOOL)current;
- (NSDictionary*)context;
- (NSDictionary*)headers;
- (NSDictionary*)socketHeaders;
- (void)invalidate;
@end

@interface CGXCodexCloudWire:CGXCodexWSS<CGXCodexCloudIO> {
 CGXCodexCloudBinding *_binding;
 NSMutableSet *_reads;
 NSUInteger _readEpoch,_HTTPWorkers;
 BOOL _halted;
}
- (id)initWithBinding:(CGXCodexCloudBinding*)binding roots:(NSString*)roots error:(NSError**)error;
@end

@interface CGXCodexCloudProtocol:CGXCodexProtocol
@end
@interface CGXCodexCloudSession:CGXCodexSession {
 CGXCodexCloudBinding *_binding;
}
- (id)initWithIO:(id<CGXCodexCloudIO>)wire binding:(CGXCodexCloudBinding*)binding contracts:(NSDictionary*)contracts directory:(NSString*)directory error:(NSError**)error;
@end
