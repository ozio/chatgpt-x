#import "CGXCodexPairRelay.h"
#import "CGXCodexPairAgent.h"
#import "CGXCodexPairDebug.h"
#import "../../../auth/CGXOAuthCrypto.h"
static BOOL Integer(id v,uint64_t minimum,uint64_t maximum) {
    return CGXAPISchemaCheck(v,@{@"type":@"integer",@"minimum":@(minimum),@"maximum":@(maximum)},@{});
}
// Stream ids are plain lowercase RFC 4122 UUIDs, as the reference clients send.
static NSString *CGXCodexPairStreamID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString *s=[(NSString *)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}
@implementation CGXCodexPairCodec
- (id)initClient:(NSString *)client environment:(NSString *)environment {
    if((self=[super init])){if(!CGXCodexID(client)||!CGXCodexID(environment)){[self release];return nil;}_client=[client copy];_environment=[environment copy];}return self;
}
- (NSArray *)outgoing:(NSDictionary *)RPC error:(NSError **)error {
    RPC=CGXAPIJSONSnapshot(RPC,262144);if(!RPC)goto invalid;
    if([RPC[@"method"]isEqual:@"initialize"]||!_stream){[_stream release];_stream=[CGXCodexPairStreamID() copy];_outSequence=0;_lastSequence=0;_hasSequence=NO;[_assembly release];_assembly=nil;[_segment release];_segment=nil;[_cursor release];_cursor=nil;}
    if(_outSequence>=9007199254740991ULL)goto invalid;
    NSMutableDictionary *envelope=[NSMutableDictionary dictionaryWithDictionary:@{@"type":@"client_message",@"client_id":_client,@"env_id":_environment,@"stream_id":_stream,@"seq_id":@(++_outSequence),@"skip_history":@NO}];
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:RPC options:0 error:NULL];
    if(bytes.length<=16384){envelope[@"message"]=RPC;return @[envelope];}
    // Smaller segments than Desktop keep the existing iOS6 websocket queue and
    // decoder bounded. The wire segment fields and ordering remain identical.
    NSUInteger count=(bytes.length+12287)/12288;if(count>24)goto invalid;
    NSMutableArray *segments=[NSMutableArray array];
    for(NSUInteger i=0;i<count;i++){
        NSMutableDictionary *segment=[[envelope mutableCopy]autorelease];segment[@"type"]=@"client_message_chunk";segment[@"segment_id"]=@(i);segment[@"segment_count"]=@(count);segment[@"message_size_bytes"]=@(bytes.length);segment[@"message_chunk_base64"]=CGXCodexPairBase64([bytes subdataWithRange:NSMakeRange(i*12288,MIN((NSUInteger)12288,bytes.length-i*12288))]);[segments addObject:segment];
    }return segments;
invalid:if(error)*error=CGXCodexError(@"size_limit",NO);return nil;
}
- (NSDictionary *)heartbeat {if(!_stream||_outSequence>=9007199254740991ULL)return nil;return @{@"type":@"ping",@"client_id":_client,@"env_id":_environment,@"stream_id":_stream,@"seq_id":@(++_outSequence),@"state":@"foreground",@"skip_history":@YES,@"cursor":_cursor?:(id)NSNull.null};}
- (NSArray *)incoming:(NSDictionary *)raw error:(NSError **)error {
    int why=0;NSDictionary *e=nil;
    // A task history (thread/turns/list) can be large: up to 4 MB per message, sent whole
    // or in chunks of up to 150 KB (the reference client's limit per envelope).
    e=CGXAPIJSONSnapshot(raw,4194304+65536);if(!e){CGXCodexPairDebugLog(@"relay envelope too large");{why=1;goto invalid;}}
    if(!_stream||![e[@"client_id"]isEqual:_client]){CGXCodexPairDebugLog(@"relay envelope for another client");{why=2;goto invalid;}}
    // Messages of another stream (an earlier connection that resumed the same task) are
    // not ours: skip them, as the reference client does; they do not count in our sequence.
    if(![e[@"env_id"]isEqual:_environment]||![e[@"stream_id"]isEqual:_stream])return @[];
    NSString *type=e[@"type"];
    if([type isEqual:@"ack"]){if(!Integer(e[@"seq_id"],0,9007199254740991ULL)||[e[@"seq_id"]unsignedLongLongValue]>_outSequence){why=4;goto invalid;}return @[];}
    if(![@[@"server_message",@"server_message_chunk",@"pong"]containsObject:type]||!Integer(e[@"seq_id"],0,9007199254740991ULL)){why=5;goto invalid;}
    uint64_t seq=[e[@"seq_id"]unsignedLongLongValue];
    if([type isEqual:@"pong"]){if([e[@"status"]isEqual:@"unknown"])goto gap;if(![e[@"status"]isEqual:@"active"]){why=6;goto invalid;}}
    if(_hasSequence&&seq<=_lastSequence)return @[];
    if(_hasSequence&&seq!=_lastSequence+1){CGXCodexPairDebugLog([NSString stringWithFormat:@"relay sequence gap: %llu after %llu",(unsigned long long)seq,(unsigned long long)_lastSequence]);goto gap;}
    if([type isEqual:@"pong"]){if(_assembly)goto gap;_lastSequence=seq;_hasSequence=YES;return @[];}
    NSDictionary *message=e[@"message"];
    if([type isEqual:@"server_message_chunk"]){
        if(!Integer(e[@"segment_id"],0,127)||!Integer(e[@"segment_count"],2,128)||!Integer(e[@"message_size_bytes"],1,4194304)){why=7;goto invalid;}
        NSUInteger index=[e[@"segment_id"]unsignedIntegerValue],count=[e[@"segment_count"]unsignedIntegerValue];if(index>=count){why=8;goto invalid;}
        NSData *part=CGXCodexPairDecode64(e[@"message_chunk_base64"]);if(!part.length||part.length>153600){why=9;goto invalid;}
        if(!_assembly){if(index)goto gap;_assembly=[NSMutableData new];_segment=[e copy];_nextSegment=0;}
        if(![e[@"seq_id"]isEqual:_segment[@"seq_id"]]||![e[@"segment_count"]isEqual:_segment[@"segment_count"]]||![e[@"message_size_bytes"]isEqual:_segment[@"message_size_bytes"]]){why=10;goto invalid;}
        if(index<_nextSegment)return @[];if(index!=_nextSegment)goto gap;
        if(_assembly.length+part.length>[e[@"message_size_bytes"]unsignedIntegerValue]){why=11;goto invalid;}
        [_assembly appendData:part];_nextSegment++;
        if(_nextSegment<count)return @[];
        if(_assembly.length!=[e[@"message_size_bytes"]unsignedIntegerValue]){why=12;goto invalid;}
        id v=[NSJSONSerialization JSONObjectWithData:_assembly options:0 error:NULL];
        message=[v isKindOfClass:NSDictionary.class]?CGXAPIJSONSnapshot(v,4194304):nil;
        [_assembly release];_assembly=nil;[_segment release];_segment=nil;_nextSegment=0;
    }else if(_assembly)goto gap;
    if(![message isKindOfClass:NSDictionary.class]||(!message[@"method"]&&!message[@"result"]&&!message[@"error"])){why=13;goto invalid;}
    if(e[@"cursor"]&&e[@"cursor"]!=NSNull.null&&!CGXCodexText(e[@"cursor"],8192,NO)){why=14;goto invalid;}
    _lastSequence=seq;_hasSequence=YES;if([e[@"cursor"]isKindOfClass:NSString.class]){[_cursor release];_cursor=[e[@"cursor"]copy];}
    return @[message];
gap:if(error)*error=CGXCodexError(@"uncertain_outcome",YES);return nil;
invalid:CGXCodexPairDebugLog([NSString stringWithFormat:@"relay envelope invalid: check %d, type=%@, keys=%@, message keys=%@, cursor length=%lu",why,[e[@"type"]isKindOfClass:NSString.class]?e[@"type"]:@"?",[[e.allKeys sortedArrayUsingSelector:@selector(compare:)]componentsJoinedByString:@","],[e[@"message"]isKindOfClass:NSDictionary.class]?[[[e[@"message"]allKeys]sortedArrayUsingSelector:@selector(compare:)]componentsJoinedByString:@","]:NSStringFromClass([e[@"message"]class]),(unsigned long)([e[@"cursor"]isKindOfClass:NSString.class]?[e[@"cursor"]length]:0)]);
    if(error)*error=CGXCodexError(@"schema_mismatch",YES);return nil;
}
- (void)dealloc {[_client release];[_environment release];[_stream release];[_cursor release];[_assembly release];[_segment release];[super dealloc];}
@end

@implementation CGXCodexPairRelay
- (id)initWithSource:(CGXCodexPairCredentials)source snapshot:(NSDictionary *)snapshot grant:(NSDictionary *)grant identity:(NSDictionary *)identity scalar:(NSData *)scalar environment:(NSString *)environment roots:(NSString *)roots {
    // Bypass only the generic host initializer. This separate transport admits
    // exactly the pinned first-party relay; generic app-server rules stay intact.
    if((self=[super init])){
        if(!source||!CGXCodexID(grant[@"clientId"])||!CGXCodexID(environment)||!CGXCodexText(grant[@"token"],16384,NO)||!CGXCodexPath(roots)||(scalar&&scalar.length!=32)||(!scalar&&![identity[@"protectionClass"]isEqual:CGXCodexPairAgentProtectionClass])){[self release];return nil;}
        _source=[source copy];_snapshot=[snapshot retain];_grant=[grant copy];_identity=[identity copy];_scalar=[scalar copy];_roots=[roots copy];_URL=[[NSURL URLWithString:@"wss://chatgpt.com/backend-api/codex/remote/control/client"]retain];_outgoing=[NSMutableArray new];_codec=[[CGXCodexPairCodec alloc]initClient:grant[@"clientId"]environment:environment];
    }return self;
}
- (BOOL)channelIsCurrent {
    return _source&&[_source()isEqual:_snapshot]&&[_snapshot[@"expiresAt"]doubleValue]>[NSDate.date timeIntervalSince1970]+5&&[_grant[@"expiry"]doubleValue]>[NSDate.date timeIntervalSince1970]+5;
}
- (NSDictionary *)handshakeHeaders {
    if(![self channelIsCurrent])return nil;
    return @{@"Authorization":[@"Bearer "stringByAppendingString:_snapshot[@"accessToken"]],@"ChatGPT-Account-Id":_snapshot[@"context"][@"workspace"],@"originator":@"legacy_ios6",@"User-Agent":@"LegacyClient/1 (iOS 6; Codex)",@"x-codex-client-id":_grant[@"clientId"],@"x-codex-protocol-version":@"3",@"x-codex-client-session-token":[@"Bearer "stringByAppendingString:_grant[@"token"]]};
}
- (NSString *)handshakeProtocol {return nil;}
- (void)fail:(NSError *)e {
    void(^ready)(NSError *)=[[_relayOpened copy]autorelease];[_relayOpened release];_relayOpened=nil;
    void(^closed)(NSError *)=[[_relayClosed copy]autorelease];[_relayClosed release];_relayClosed=nil;[self close];
    if(ready)ready(e);else if(closed)closed(e);
}
- (void)heartbeat {
    if(!_relayReady)return;if(![self channelIsCurrent]){[self fail:CGXCodexError(@"stale_context",NO)];return;}NSDictionary *ping=[_codec heartbeat];NSError *e=nil;if(ping&&![super send:ping error:&e]){[self fail:e];return;}[self performSelector:@selector(heartbeat)withObject:nil afterDelay:15];
}
- (void)challengeTimedOut {if(!_relayReady)[self fail:CGXCodexError(@"timeout",NO)];}
@synthesize refresher=_refresher;
- (void)traceHandshake:(NSData *)head {
    NSString *s=[[[NSString alloc]initWithData:head encoding:NSASCIIStringEncoding]autorelease];NSArray *lines=[s componentsSeparatedByString:@"\r\n"];
    NSMutableArray *names=[NSMutableArray array];NSSet *plain=[NSSet setWithArray:@[@"content-type",@"content-length",@"server",@"cf-ray",@"upgrade",@"connection",@"sec-websocket-extensions",@"sec-websocket-protocol",@"x-request-id",@"x-oai-request-id"]];
    for(NSUInteger i=1;i<lines.count;i++){NSString *l=lines[i];NSRange r=[l rangeOfString:@":"];if(!r.length)continue;NSString *k=[[l substringToIndex:r.location]lowercaseString];[names addObject:[plain containsObject:k]?[l stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]:k];}
    CGXCodexPairDebugLog([NSString stringWithFormat:@"relay handshake ← %@ | %@",lines.count?lines[0]:@"?",[names componentsJoinedByString:@" | "]]);
}
- (void)traceClose:(NSData *)payload {
    NSUInteger code=payload.length>=2?(((const unsigned char*)payload.bytes)[0]<<8|((const unsigned char*)payload.bytes)[1]):0;
    NSString *reason=payload.length>2?[[[NSString alloc]initWithData:[payload subdataWithRange:NSMakeRange(2,payload.length-2)]encoding:NSUTF8StringEncoding]autorelease]:@"";
    CGXCodexPairDebugLog([NSString stringWithFormat:@"relay closed by server: code %lu reason \"%@\"",(unsigned long)code,reason.length>200?[reason substringToIndex:200]:reason]);
}
- (void)traceFailure:(NSString *)code {CGXCodexPairDebugLog([@"relay transport ended: " stringByAppendingString:code]);}
- (void)open:(void(^)(NSDictionary *))receive closed:(void(^)(NSError *))closed ready:(void(^)(NSError *))ready {
    if(_refresher&&!_refreshing&&!_relayOpened&&!_running){
        _refreshing=YES;[self retain];CGXCodexPairDebugLog(@"relay: refreshing the remote-control token before connecting");
        void(^r)(NSDictionary *)=[[receive copy]autorelease];void(^c)(NSError *)=[[closed copy]autorelease];void(^d)(NSError *)=[[ready copy]autorelease];
        _refresher(^(NSDictionary *grant,NSError *e){
            if(grant){[_grant release];_grant=[grant copy];}
            CGXCodexPairDebugLog(grant?@"relay: token refreshed":[NSString stringWithFormat:@"relay: refresh failed (%@)",e.userInfo[@"code"]?:@"?"]);
            if(!grant&&([e.userInfo[@"code"]isEqual:@"device_key_unavailable"]||[_grant[@"expiry"]doubleValue]<=[NSDate.date timeIntervalSince1970]+15)){_refreshing=NO;if(d)d(e?:CGXCodexError(@"expired",NO));[self release];return;}
            [self openRelay:r closed:c ready:d];_refreshing=NO;[self release];
        });return;
    }
    [self openRelay:receive closed:closed ready:ready];
}
- (void)openRelay:(void(^)(NSDictionary *))receive closed:(void(^)(NSError *))closed ready:(void(^)(NSError *))ready {
    CGXCodexPairDebugLog(@"relay: opening WebSocket");
    if(_relayOpened||_running){if(ready)ready(CGXCodexError(@"conflict",NO));return;}
    _proofSent=NO;_relayReady=NO;_relayOpened=[ready copy];[_relayClosed release];_relayClosed=[closed copy];
    [super open:^(NSDictionary *raw){
        if(!_relayReady){
            if(_proofSent||![raw[@"type"]isEqual:@"device_key_challenge"]||![raw[@"purpose"]isEqual:@"remote_control_client_websocket"]){[self fail:CGXCodexError(@"schema_mismatch",NO)];return;}
            NSDictionary *payload=CGXCodexPairConnectionPayload(raw,_grant[@"accountUserId"]?:_snapshot[@"accountUserId"],_grant[@"clientId"],_grant[@"token"],_grant[@"expiry"],[NSDate.date timeIntervalSince1970]);
            NSDictionary *proof=payload?CGXCodexPairSignProof(_identity,_scalar,payload):nil;
            if(!proof){CGXCodexPairDebugLog(payload?@"relay: device key could not sign":@"relay: connection challenge rejected");[self fail:CGXCodexError(payload?@"device_key_unavailable":@"schema_mismatch",NO)];return;}
            NSMutableDictionary *response=[[proof mutableCopy]autorelease];response[@"type"]=@"device_key_proof";NSError *e=nil;
            if(![super send:response error:&e]){[self fail:e];return;}
            CGXCodexPairDebugLog(@"relay: device-key proof sent");_proofSent=YES;_relayReady=YES;[self performSelector:@selector(heartbeat)withObject:nil afterDelay:15];[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(challengeTimedOut)object:nil];
            void(^opened)(NSError *)=[[_relayOpened copy]autorelease];[_relayOpened release];_relayOpened=nil;if(opened)opened(nil);return;
        }
        CGXCodexPairDebugLog([NSString stringWithFormat:@"relay ← %@ seq=%@%@",[raw[@"type"]isKindOfClass:NSString.class]?raw[@"type"]:@"?",raw[@"seq_id"]?:@"-",[raw[@"status"]isKindOfClass:NSString.class]?[@" status=" stringByAppendingString:raw[@"status"]]:@""]);
        NSError *e=nil;NSArray *messages=[_codec incoming:raw error:&e];
        if(!messages){CGXCodexPairDebugLog([NSString stringWithFormat:@"relay envelope rejected: %@",e.userInfo[@"code"]]);[self fail:e];return;}for(NSDictionary *message in messages){CGXCodexPairDebugLog([NSString stringWithFormat:@"relay message: %@",[message[@"method"]isKindOfClass:NSString.class]?[NSString stringWithFormat:@"%@%@ keys=%@",message[@"id"]?@"request ":@"notification ",message[@"method"],[[message.allKeys sortedArrayUsingSelector:@selector(compare:)]componentsJoinedByString:@","]]:message[@"error"]?[NSString stringWithFormat:@"error code=%@",[message[@"error"]isKindOfClass:NSDictionary.class]?message[@"error"][@"code"]:@"?"]:[message[@"result"]isKindOfClass:NSDictionary.class]?[NSString stringWithFormat:@"result keys=%@",[[[message[@"result"]allKeys]sortedArrayUsingSelector:@selector(compare:)]componentsJoinedByString:@","]]:@"result"]);if(receive)receive(message);}
    }closed:^(NSError *e){[self fail:e];}ready:^(NSError *e){if(e){[self fail:e];return;}[self performSelector:@selector(challengeTimedOut)withObject:nil afterDelay:10];}];
}
- (BOOL)send:(NSDictionary *)message error:(NSError **)error {
    if(!_relayReady||![self channelIsCurrent]){if(error)*error=CGXCodexError(@"unavailable",NO);return NO;}
    NSArray *segments=[_codec outgoing:message error:error];if(!segments)return NO;
    @synchronized(self){if(_outgoing.count+segments.count>32){if(error)*error=CGXCodexError(@"size_limit",NO);return NO;}for(NSDictionary *segment in segments){if(![super send:segment error:error])return NO;CGXCodexPairDebugLog([NSString stringWithFormat:@"relay → %@ seq=%@%@",segment[@"type"],segment[@"seq_id"],[message[@"method"]isKindOfClass:NSString.class]?[@" method=" stringByAppendingString:message[@"method"]]:message[@"id"]?@" response":@""]);}}
    return YES;
}
- (void)close {[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(heartbeat)object:nil];[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(challengeTimedOut)object:nil];_relayReady=NO;
    // An owner-initiated close before the proof must not leave the next openRelay answering "conflict".
    [_relayOpened release];_relayOpened=nil;[_relayClosed release];_relayClosed=nil;[super close];}
- (NSString *)description {return @"<CGXCodexPairRelay private>";}
- (void)dealloc {[self close];[_refresher release];[_relayOpened release];[_relayClosed release];[_source release];[_snapshot release];[_grant release];[_identity release];[_scalar release];[_codec release];[super dealloc];}
@end
