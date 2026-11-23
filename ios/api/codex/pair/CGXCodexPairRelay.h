#import "CGXCodexPair.h"
#import "../CGXCodexTransport.h"
@interface CGXCodexPairCodec : NSObject {
    NSString *_client,*_environment,*_stream,*_cursor; uint64_t _outSequence,_lastSequence; BOOL _hasSequence;
    NSMutableData *_assembly; NSDictionary *_segment; NSUInteger _nextSegment;
}
- (id)initClient:(NSString *)client environment:(NSString *)environment;
- (NSArray *)outgoing:(NSDictionary *)RPC error:(NSError **)error;
// [] is a duplicate or incomplete segment; nil is an invalid frame or gap.
- (NSDictionary *)heartbeat;
- (NSArray *)incoming:(NSDictionary *)envelope error:(NSError **)error;
@end
@interface CGXCodexPairRelay : CGXCodexWSS {
    CGXCodexPairCredentials _source; NSDictionary *_snapshot,*_grant,*_identity;
    NSData *_scalar; CGXCodexPairCodec *_codec;
    BOOL _proofSent,_relayReady,_refreshing; void(^_relayOpened)(NSError *); void(^_relayClosed)(NSError *);
    void(^_refresher)(void(^)(NSDictionary *grant,NSError *error));
}
// As in the reference client, a fresh remote-control token is fetched (device-key
// refresh, no password) before every relay connection. The block returns the new
// grant ({token, expiry, scopes, clientId, accountUserId}) or an error.
@property(nonatomic,copy)void(^refresher)(void(^done)(NSDictionary *grant,NSError *error));
- (id)initWithSource:(CGXCodexPairCredentials)source snapshot:(NSDictionary *)snapshot
    grant:(NSDictionary *)grant identity:(NSDictionary *)identity scalar:(NSData *)scalar
    environment:(NSString *)environment roots:(NSString *)roots;
@end
