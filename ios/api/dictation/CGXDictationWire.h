#import "../CGXAPICore.h"

// Dictation service upgrade and transcript events.
BOOL CGXDictationValidateHandshake(NSData *header,NSString *key,NSError **error);
@interface CGXDictationTranscript:NSObject{NSMutableArray *_order;NSMutableDictionary *_utterances;NSDictionary *_last;NSString *_sessionID;long long _sequence;NSUInteger _count;BOOL _started,_closed;}
- (NSDictionary *)consume:(NSDictionary *)message closing:(BOOL)closing error:(NSError **)error;
- (NSString *)text:(BOOL)includePartial error:(NSError **)error;
- (BOOL)started;
- (BOOL)closed;
@end
