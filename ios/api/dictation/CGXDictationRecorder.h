#import <Foundation/Foundation.h>

@protocol CGXDictationRecorder <NSObject>
- (BOOL)start:(NSString*)recording maxDurationMS:(NSUInteger)maximum error:(NSError**)error;
- (void)stop;
- (void)cancel;
- (void)suspend;
- (NSDictionary*)snapshot; // no URL: state, recordingId, durationMS, bytes, assetId
- (NSData*)recordingData:(NSString*)identifier error:(NSError**)error;
@end
