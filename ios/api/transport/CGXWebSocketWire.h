#import "../CGXAPICore.h"

// Shared client frame encoding and server frame decoding.
NSString *CGXEncodeBase64(NSData *data);
NSString *CGXWebSocketExpectedAccept(NSString *key);
NSData *CGXWebSocketFrameWithMask(NSUInteger opcode,NSData *payload,NSData *mask,NSError **error);
NSData *CGXWebSocketMaskedFrame(NSUInteger opcode,NSData *payload,NSError **error);
@interface CGXWebSocketFrameReader:NSObject{NSMutableData *_buffer,*_fragment;NSUInteger _fragmentOpcode,_count;BOOL _closed;}
- (NSArray *)append:(NSData *)bytes error:(NSError **)error;
@end
