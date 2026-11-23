#import "../CGXAPICore.h"

@protocol CGXLocalMediaPlatform <NSObject>
- (NSDictionary*)playback:(NSString*)action assetURL:(NSURL*)URL assetId:(NSString*)assetId rate:(NSNumber*)rate error:(NSError**)error;
- (id<CGXAPITask>)saveImages:(NSArray*)URLs completion:(CGXAPIReply)completion;
- (void)suspend;
@optional
- (BOOL)holdsPlayback; // suspend keeps the current player (app background)
@end
