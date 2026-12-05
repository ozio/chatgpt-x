#import "../../ios/api/codex/pair/CGXCodexPair.h"
#import "../../ios/api/codex/pair/CGXCodexPairRelay.h"
#import "../../ios/api/codex/CGXCodexOperation.h"
#import "../../ios/auth/CGXOAuthCrypto.h"
#import "../../ios/api/codex/pair/CGXCodexPairOAuth.h"
#import "../../ios/api/codex/pair/CGXCodexPairAgent.h"
#import "../../ios/api/codex/pair/CGXCodexPairCrypto.h"
#import "../../ios/api/codex/CGXCodexTransport.h"
#import "../../ios/api/transport/CGXWebSocketWire.h"
#import <Security/Security.h>
// Pairing flow against an injected fake service, with the device key in the
// host's real ssh-agent. Shapes follow live observations of 2026-11-17: the
// first challenge has device_identity_hash null, and the service's
// account_user_id differs from the session JWT's chatgpt_account_user_id.
static BOOL Verify(NSString *spkiBase64,NSString *payloadBase64,NSString *derBase64){
    NSData *spki=CGXCodexPairDecode64(spkiBase64);if(spki.length!=91)return NO;
    NSDictionary *attrs=@{(id)kSecAttrKeyType:(id)kSecAttrKeyTypeECSECPrimeRandom,(id)kSecAttrKeyClass:(id)kSecAttrKeyClassPublic,(id)kSecAttrKeySizeInBits:@256};
    SecKeyRef key=SecKeyCreateWithData((CFDataRef)[spki subdataWithRange:NSMakeRange(26,65)],(CFDictionaryRef)attrs,NULL);if(!key)return NO;
    BOOL ok=SecKeyVerifySignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(CFDataRef)CGXCodexPairDecode64(payloadBase64),(CFDataRef)CGXCodexPairDecode64(derBase64),NULL);CFRelease(key);return ok;
}
static NSUInteger assertions;
#define A(...) do{assertions++;if(!(__VA_ARGS__)){fprintf(stderr,"PAIR_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
@interface Vault:NSObject<CGXCodexPairVault>{@public NSDictionary *value;BOOL fail;}
@end
@implementation Vault
- (NSDictionary *)load:(NSError **)e{(void)e;return value?:@{};}
- (BOOL)save:(NSDictionary *)v error:(NSError **)e{if(fail){if(e)*e=CGXCodexError(@"storage_failure",NO);return NO;}[value release];value=[CGXAPIJSONSnapshot(v,65536)retain];return YES;}
- (void)dealloc{[value release];[super dealloc];}
@end
@interface IO:NSObject<CGXCodexPairIO>{@public NSMutableArray *calls;CGXAPIReply pending;BOOL stopped;}
- (void)result:(NSDictionary *)result error:(NSError *)error;
@end
@implementation IO
- (id)init{if((self=[super init]))calls=[NSMutableArray new];return self;}
- (id<CGXAPITask>)request:(NSString *)endpoint parameters:(NSDictionary *)p headers:(NSDictionary *)h completion:(CGXAPIReply)cb{A(!pending&&!stopped);[calls addObject:@{@"endpoint":endpoint,@"parameters":p,@"headers":h}];pending=[cb copy];return nil;}
- (void)result:(NSDictionary *)r error:(NSError *)e{CGXAPIReply cb=[[pending copy]autorelease];[pending release];pending=nil;A(cb!=nil);cb(r,e);}
- (void)invalidate{stopped=YES;}
- (void)dealloc{[calls release];[pending release];[super dealloc];}
@end
static NSDictionary *account;static NSDictionary *last;static NSError *issue;
static void Call(CGXCodexPair *p,NSString *op,NSDictionary *params){[last release];last=nil;[issue release];issue=nil;[p perform:op parameters:params completion:^(NSDictionary *r,NSError *e){last=[r retain];issue=[e retain];}];}
static NSString *JWT(NSDictionary *claims){NSData *d=[NSJSONSerialization dataWithJSONObject:claims options:0 error:NULL];return [NSString stringWithFormat:@"header.%@.signature",[CGXOAuthCrypto base64urlStringForData:d]];}
static NSString *Query(NSString *URL,NSString *key){for(NSString *p in [[NSURL URLWithString:URL].query componentsSeparatedByString:@"&"]){NSArray *a=[p componentsSeparatedByString:@"="];if([a[0]isEqual:key])return[a[1]stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];}return nil;}
static NSString *ISO(NSTimeInterval now){NSDateFormatter *f=[[[NSDateFormatter alloc]init]autorelease];f.locale=[[[NSLocale alloc]initWithLocaleIdentifier:@"en_US_POSIX"]autorelease];f.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];f.dateFormat=@"yyyy-MM-dd'T'HH:mm:ss'Z'";return[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:now]];}
static NSDictionary *Start(Vault *v,BOOL refresh){long long now=(long long)[NSDate.date timeIntervalSince1970];NSMutableDictionary *c=[@{@"purpose":@"remote_control_client_enrollment",@"audience":@"remote_control_client_enrollment",@"account_user_id":@"user",@"client_id":@"client",@"target_origin":@"https://chatgpt.com",@"target_path":refresh?@"/backend-api/codex/remote/control/client/refresh/finish":@"/backend-api/codex/remote/control/client/enroll/finish",@"challenge_id":@"challenge",@"challenge_token":@"challenge-token",@"nonce":[CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto randomDataOfLength:32]],@"challenge_expires_at":@(now+120)}mutableCopy];c[@"device_identity_hash"]=refresh?CGXCodexPairIdentityHash(v->value[@"identity"]):(id)NSNull.null;return@{@"account_user_id":@"user",@"client_id":@"client",@"device_key_challenge":[c autorelease]};}
static NSDictionary *Finish(void){return@{@"account_user_id":@"user",@"client_id":@"client",@"remote_control_token":@"remote-token",@"expires_at":ISO([NSDate.date timeIntervalSince1970]+3600),@"scopes":@[@"remote_control_controller_websocket"]};}
static CGXCodexPair *New(IO *io,Vault *vault,NSDictionary *contracts,NSString *directory){NSError *e=nil;CGXCodexPair *p=[[CGXCodexPair alloc]initWithCredentials:^NSDictionary *{return account;}IO:io vault:vault roots:@"/fixture/roots.pem"contracts:contracts directory:directory error:&e];A(p&&!e);return p;}
int main(int argc,const char **argv){NSAutoreleasePool *pool=[NSAutoreleasePool new];A(argc==4);CGXCodexPairAgentConfigure(@"/usr/bin",@(argv[3]));
    {   // Relay handshake as the live proxy sends it: several Set-Cookie lines are fine,
        // a repeated upgrade-deciding header is not.
        NSString *key=@"dGhlIHNhbXBsZSBub25jZQ==",*accept=CGXWebSocketExpectedAccept(key);
        NSString *live=[NSString stringWithFormat:@"HTTP/1.1 101 Switching Protocols\r\nConnection: upgrade\r\nsec-websocket-accept: %@\r\nupgrade: websocket\r\nset-cookie: a=1\r\nset-cookie: b=2\r\nset-cookie: c=3\r\nx-codex-websocket-max-message-bytes: 1048576\r\n\r\n",accept];
        NSError *e=nil;A(CGXCodexHandshake([live dataUsingEncoding:NSASCIIStringEncoding],key,&e)&&!e);
        NSString *twice=[live stringByReplacingOccurrencesOfString:@"upgrade: websocket\r\n" withString:@"upgrade: websocket\r\nUpgrade: h2c\r\n"];
        A(!CGXCodexHandshake([twice dataUsingEncoding:NSASCIIStringEncoding],key,&e));
        NSString *accept2=[live stringByReplacingOccurrencesOfString:@"upgrade: websocket\r\n" withString:@"upgrade: websocket\r\nSec-WebSocket-Accept: x\r\n"];
        A(!CGXCodexHandshake([accept2 dataUsingEncoding:NSASCIIStringEncoding],key,&e));
    }
    NSDictionary *contracts=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL];
    account=[@{@"context":@{@"owner":@"owner",@"workspace":@"workspace",@"connection":@"codex-cloud",@"credentialGeneration":@1},@"accountEmailDigest":@"0123456789abcdef",@"accountUserId":@"user__workspace",@"accessToken":@"fixture-access-token",@"expiresAt":@([NSDate.date timeIntervalSince1970]+7200)}retain];
    IO *io=[IO new];Vault *vault=[Vault new];CGXCodexPair *pair=New(io,vault,contracts,@(argv[2]));
    Call(pair,@"codex.pair.capability",@{});A([last[@"keyProtectionClass"]isEqual:CGXCodexPairAgentProtectionClass]&&[last[@"osProtectedNonextractable"]boolValue]&&[last[@"deviceKeyDependencyInstalled"]boolValue]);
    Call(pair,@"codex.pair.enroll",@{@"operationID":@"early"});A([issue.userInfo[@"code"]isEqual:@"login_required"]&&!io->calls.count);
    Call(pair,@"codex.pair.callback",@{@"url":@"not-a-callback"});A([issue.userInfo[@"oauthFailure"][@"reason"]isEqual:@"invalid_callback"]&&!io->calls.count);
    Call(pair,@"codex.pair.authorize",@{});NSString *state=Query(last[@"url"],@"state");A(state.length>32);A([Query(last[@"url"],@"scope")isEqual:@"codex.remote_control.enroll"]);A([Query(last[@"url"],@"max_age")isEqual:@"0"]);
    Call(pair,@"codex.pair.callback",@{@"url":@"http://localhost:1455/auth/callback?state=wrong&code=code"});A(issue&&!io->calls.count);
    A([issue.userInfo[@"oauthFailure"][@"reason"]isEqual:@"state_mismatch"]);
    A([vault->value[@"lastOAuthError"]isEqual:issue.userInfo[@"oauthFailure"]]);
    Call(pair,@"codex.pair.callback",@{@"url":[NSString stringWithFormat:@"http://localhost:1455/auth/callback?state=%@&code=DO_NOT_RETAIN",state]});
    [io result:nil error:CGXCodexPairOAuthFailure(@"network_unavailable",NO,@"token_exchange",@{@"transportCode":@6})];
    A([vault->value[@"lastOAuthError"][@"transportCode"]isEqual:@6]&&[[vault->value description]rangeOfString:@"DO_NOT_RETAIN"].location==NSNotFound);
    [pair invalidate];[pair release];[io release];io=[IO new];pair=New(io,vault,contracts,@(argv[2]));
    A([[pair status][@"lastOAuthError"][@"stage"]isEqual:@"token_exchange"]);
    Call(pair,@"codex.pair.authorize",@{});state=Query(last[@"url"],@"state");
    Call(pair,@"codex.pair.callback",@{@"url":[NSString stringWithFormat:@"http://localhost:1455/auth/callback?state=%@&code=code",state]});A([io->calls.lastObject[@"endpoint"]isEqual:@"oauth"]);
    long long now=(long long)[NSDate.date timeIntervalSince1970];NSString *stepUp=JWT(@{@"https://api.openai.com/auth":@{@"chatgpt_account_user_id":@"user__workspace"},@"scope":@"codex.remote_control.enroll",@"iat":@(now),@"pwd_auth_time":@(now*1000),@"exp":@(now+300)});[io result:@{@"access_token":stepUp}error:nil];A(!issue&&[last[@"authorized"]boolValue]);
    A(!vault->value[@"lastOAuthError"]&&[[pair status][@"lastOAuthError"]count]==0);
    Call(pair,@"codex.pair.enroll",@{@"operationID":@"enroll-1"});A([io->calls.lastObject[@"endpoint"]isEqual:@"enroll.start"]);A([vault->value[@"phase"]isEqual:@"enroll_start_pending"]);
    [io result:Start(vault,NO)error:nil];NSDictionary *body=io->calls.lastObject[@"parameters"];A([io->calls.lastObject[@"endpoint"]isEqual:@"enroll.finish"]);A([body[@"device_identity"][@"protection_class"]isEqual:CGXCodexPairAgentProtectionClass]);A(!body[@"privateKey"]&&!body[@"scalar"]&&!vault->value[@"scalar"]);
    {NSDictionary *proof=body[@"device_key_proof"];A([proof[@"challenge_token"]isEqual:@"challenge-token"]&&[proof[@"key_id"]isEqual:body[@"device_identity"][@"key_id"]]);
     A(Verify(body[@"device_identity"][@"public_key_spki_der_base64"],proof[@"signed_payload_base64"],proof[@"signature_der_base64"]));
     NSDictionary *signedJSON=[NSJSONSerialization JSONObjectWithData:CGXCodexPairDecode64(proof[@"signed_payload_base64"])options:0 error:NULL];
     A([signedJSON[@"domain"]isEqual:@"codex-device-key-sign-payload/v1"]&&[signedJSON[@"payload"][@"accountUserId"]isEqual:@"user"]&&[signedJSON[@"payload"][@"deviceIdentitySha256Base64url"]isEqual:CGXCodexPairIdentityHash(vault->value[@"identity"])]);
     A(CGXCodexPairAgentHasKey(CGXCodexPairDecode64(body[@"device_identity"][@"public_key_spki_der_base64"])));A([vault->value[@"accountUserId"]isEqual:@"user"]);}A([body[@"step_up_token"]isEqual:stepUp]);A([vault->value[@"phase"]isEqual:@"enroll_finish_pending"]);[io result:Finish()error:nil];A(!issue&&[last[@"enrolled"]boolValue]);
    Call(pair,@"codex.pair.claim",@{@"code":@"ABCDEF-1234",@"operationID":@"claim-1"});A([io->calls.lastObject[@"parameters"]isEqual:@{@"pairing_code":@"ABCDEF-1234",@"client_id":@"client"}]);A(![[vault->value description]containsString:@"ABCDEF-1234"]);
    [io result:@{@"client_id":@"client",@"server_id":@"server",@"environment_id":@"environment"}error:nil];A(!issue&&[last[@"confirmed"]boolValue]);Call(pair,@"codex.pair.claim",@{@"code":@"ABCDEF-1234",@"operationID":@"claim-1"});A([issue.userInfo[@"code"]isEqual:@"duplicate_operation"]);
    {
        // The enrollment and token survived, but the process holding the key did not.
        CGXCodexPairAgentConfigure(@"/usr/bin",[@(argv[3]) stringByAppendingString:@"-missing"]);
        NSDictionary *saved=[[vault->value copy]autorelease];
        NSUInteger requestCount=io->calls.count;
        A([[pair status][@"deviceKeyLost"]boolValue]&&[[pair status][@"tokenCurrent"]boolValue]);
        Call(pair,@"codex.pair.refresh",@{@"operationID":@"refresh-without-key"});
        A([issue.userInfo[@"code"]isEqual:@"device_key_unavailable"]&&[issue.userInfo[@"dispatch"]isEqual:@"none"]);
        A(io->calls.count==requestCount&&[vault->value isEqual:saved]);

        NSError *factoryError=nil;
        CGXCodexAPI *api=[pair newAPIForEnvironment:@"environment" error:&factoryError];
        A(api&&!factoryError);
        __block BOOL stopped=NO;
        [api perform:@"codex.session.connect" parameters:@{} event:nil completion:^(NSDictionary *r,NSError *e){
            A(!r&&[e.userInfo[@"code"]isEqual:@"device_key_unavailable"]&&[e.userInfo[@"dispatch"]isEqual:@"none"]);
            stopped=YES;
        }];
        A(stopped&&io->calls.count==requestCount&&[vault->value isEqual:saved]);
        [api deactivate];[api release];
        CGXCodexPairAgentConfigure(@"/usr/bin",@(argv[3]));
        A(![[pair status][@"deviceKeyLost"]boolValue]);
    }
    Call(pair,@"codex.pair.environments",@{});A([io->calls.lastObject[@"endpoint"]isEqual:@"environments"]);A([io->calls.lastObject[@"parameters"][@"clientId"]isEqual:@"client"]);[io result:@{@"items":@[@{@"env_id":@"environment",@"display_name":@"Mac"}],@"cursor":NSNull.null}error:nil];A(!issue&&[last[@"data"][0][@"name"]isEqual:@"Mac"]);
    Call(pair,@"codex.pair.claim",@{@"code":@"SECOND-1234",@"manual":@YES,@"operationID":@"claim-2"});A([io->calls.lastObject[@"parameters"]isEqual:@{@"manual_pairing_code":@"SECOND-1234",@"client_id":@"client"}]);[io result:nil error:CGXCodexError(@"network_unavailable",YES)];A([vault->value[@"phase"]isEqual:@"uncertain"]);NSUInteger requests=io->calls.count;Call(pair,@"codex.pair.claim",@{@"code":@"SECOND-1234",@"operationID":@"claim-3"});A(issue&&io->calls.count==requests);
    [pair invalidate];[pair release];[io release];io=[IO new];pair=New(io,vault,contracts,@(argv[2]));A([[pair status][@"state"]isEqual:@"uncertain"]);Call(pair,@"codex.pair.refresh",@{@"operationID":@"refresh-1"});A([io->calls.lastObject[@"endpoint"]isEqual:@"refresh.start"]);[io result:Start(vault,YES)error:nil];A([io->calls.lastObject[@"endpoint"]isEqual:@"refresh.finish"]);[io result:Finish()error:nil];A(!issue&&[[pair status][@"state"]isEqual:@"paired"]);
    NSUInteger refreshed=io->calls.count;Call(pair,@"codex.pair.refresh",@{@"operationID":@"refresh-1"});A([issue.userInfo[@"code"]isEqual:@"duplicate_operation"]&&io->calls.count==refreshed);
    Call(pair,@"codex.pair.forget-host",@{@"environmentId":@"environment"});A(!issue&&[[pair status][@"data"]count]==0&&![last[@"serverRevoked"]boolValue]);
    Call(pair,@"codex.pair.environments",@{});[io result:@{@"items":@[@{@"env_id":@"environment",@"display_name":@"Hidden"}],@"cursor":NSNull.null}error:nil];A(!issue&&[last[@"data"]count]==0);
    Call(pair,@"codex.pair.claim",@{@"code":@"THIRD-1234",@"operationID":@"claim-4"});NSDictionary *previous=[account retain];[account release];NSMutableDictionary *other=[[previous mutableCopy]autorelease];other[@"accountUserId"]=@"another";account=[other copy];[io result:@{@"client_id":@"client",@"server_id":@"server",@"environment_id":@"foreign"}error:nil];A([issue.userInfo[@"code"]isEqual:@"stale_context"]);A(![[vault->value description]containsString:@"foreign"]);[account release];account=previous;[pair invalidate];[pair release];[io release];
    io=[IO new];pair=New(io,vault,contracts,@(argv[2]));A([[pair status][@"state"]isEqual:@"uncertain"]);Call(pair,@"codex.pair.forget-local",@{@"confirmed":@1});A(issue!=nil);{NSData *spki=CGXCodexPairDecode64(vault->value[@"identity"][@"publicKeySpkiDerBase64"]);A(CGXCodexPairAgentHasKey(spki));
    Call(pair,@"codex.pair.forget-local",@{@"confirmed":@YES});A(!issue&&!io->calls.count&&[vault->value[@"phase"]isEqual:@"not_enrolled"]);A(!CGXCodexPairAgentHasKey(spki));}
    // A rejected finish (HTTP 400, nothing granted) allows a fresh enrollment after
    // a new authorization instead of leaving the setup "unconfirmed".
    #define AUTHORIZE() do{Call(pair,@"codex.pair.authorize",@{});NSString *st=Query(last[@"url"],@"state");Call(pair,@"codex.pair.callback",@{@"url":[NSString stringWithFormat:@"http://localhost:1455/auth/callback?state=%@&code=code",st]});long long t=(long long)[NSDate.date timeIntervalSince1970];[io result:@{@"access_token":JWT(@{@"https://api.openai.com/auth":@{@"chatgpt_account_user_id":@"user__workspace"},@"scope":@"codex.remote_control.enroll",@"iat":@(t),@"pwd_auth_time":@(t*1000),@"exp":@(t+300)})}error:nil];A(!issue);}while(0)
    AUTHORIZE();Call(pair,@"codex.pair.enroll",@{@"operationID":@"enroll-2"});[io result:Start(vault,NO)error:nil];A([io->calls.lastObject[@"endpoint"]isEqual:@"enroll.finish"]);
    [io result:nil error:CGXCodexError(@"invalid_request",NO)];A([vault->value[@"phase"]isEqual:@"rejected"]);
    AUTHORIZE();NSUInteger before=io->calls.count;Call(pair,@"codex.pair.enroll",@{@"operationID":@"enroll-3"});A(!issue&&io->calls.count==before+1&&[io->calls.lastObject[@"endpoint"]isEqual:@"enroll.start"]);
    // A challenge the app refuses never reaches enroll.finish: rejected, not uncertain.
    {NSMutableDictionary *bad=[[Start(vault,NO)mutableCopy]autorelease];NSMutableDictionary *ch=[[bad[@"device_key_challenge"]mutableCopy]autorelease];ch[@"target_path"]=@"/elsewhere";bad[@"device_key_challenge"]=ch;
     [io result:bad error:nil];A([issue.userInfo[@"code"]isEqual:@"schema_mismatch"]&&![issue.userInfo[@"dispatch"]isEqual:@"possible"]);A([vault->value[@"phase"]isEqual:@"rejected"]);A(io->calls.count==before+1);}
    // Relay challenge (camelCase, as sent on the WebSocket): signed as received.
    {NSDictionary *identity=vault->value[@"identity"];long long t=(long long)[NSDate.date timeIntervalSince1970];
     NSDictionary *challenge=@{@"type":@"device_key_challenge",@"purpose":@"remote_control_client_websocket",@"audience":@"remote_control_client_websocket",@"accountUserId":@"user",@"clientId":@"client",@"targetOrigin":@"https://chatgpt.com",@"targetPath":@"/backend-api/codex/remote/control/client",@"sessionId":@"session",@"nonce":[CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto randomDataOfLength:32]],@"tokenSha256Base64url":[CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto sha256:[@"remote-token" dataUsingEncoding:NSUTF8StringEncoding]]],@"tokenExpiresAt":@(t+3600),@"scopes":@[@"remote_control_controller_websocket"]};
     NSDictionary *payload=CGXCodexPairConnectionPayload(challenge,@"user",@"client",@"remote-token",@(t+3600),t);A(payload);
     NSDictionary *proof=CGXCodexPairSignProof(identity,nil,payload);A(proof&&Verify(identity[@"publicKeySpkiDerBase64"],proof[@"signedPayloadBase64"],proof[@"signatureDerBase64"]));
     NSMutableDictionary *other=[[challenge mutableCopy]autorelease];other[@"clientId"]=@"someone-else";A(!CGXCodexPairConnectionPayload(other,@"user",@"client",@"remote-token",@(t+3600),t));
     other=[[challenge mutableCopy]autorelease];other[@"tokenExpiresAt"]=@"2026-11-17T12:00:00Z";A(CGXCodexPairConnectionPayload(other,@"user",@"client",@"remote-token",@(t+3600),t));}
    Call(pair,@"codex.pair.forget-local",@{@"confirmed":@YES});A(!issue);
    [pair invalidate];[pair release];[io release];[vault release];[account release];[last release];[issue release];
    CGXCodexPairCodec *codec=[[CGXCodexPairCodec alloc]initClient:@"client"environment:@"environment"];NSError *e=nil;NSArray *out=[codec outgoing:@{@"id":@1,@"method":@"initialize",@"params":@{}}error:&e];A(out.count==1&&!e);NSDictionary *envelope=out[0];A([envelope[@"seq_id"]isEqual:@1]&&[envelope[@"type"]isEqual:@"client_message"]);NSString *stream=envelope[@"stream_id"];
    {   // Reference shapes: lowercase RFC 4122 stream id; heartbeat carries cursor (null before one arrives).
        NSString *sid=out[0][@"stream_id"];A(sid.length==36&&[sid isEqual:sid.lowercaseString]&&[[NSRegularExpression regularExpressionWithPattern:@"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"options:0 error:NULL]numberOfMatchesInString:sid options:0 range:NSMakeRange(0,36)]==1);
    }
    {   // A message of another stream (an earlier connection) is skipped, not an error.
        NSDictionary *foreign=@{@"type":@"server_message",@"client_id":@"client",@"env_id":@"environment",@"stream_id":@"other-stream",@"seq_id":@40,@"message":@{@"method":@"turn/started",@"params":@{}}};
        NSError *fe=nil;A([[codec incoming:foreign error:&fe]count]==0&&!fe);
    }
    {   // A 140 KB chunk (about 187 K characters of base64) decodes.
        NSMutableData *big=[NSMutableData dataWithLength:140000]; ((unsigned char *)big.mutableBytes)[0]=1;
        A(CGXCodexPairDecode64(CGXCodexPairBase64(big)).length==140000);
    }
    NSDictionary *incoming=@{@"type":@"server_message",@"client_id":@"client",@"env_id":@"environment",@"stream_id":stream,@"seq_id":@1,@"message":@{@"id":@1,@"result":@{}}};A([[codec incoming:incoming error:&e]count]==1&&!e);A([[codec incoming:incoming error:&e]count]==0&&!e);
    NSMutableDictionary *pong=[[incoming mutableCopy]autorelease];pong[@"type"]=@"pong";pong[@"seq_id"]=@1;pong[@"status"]=@"active";A([[codec incoming:pong error:&e]count]==0&&!e);pong[@"status"]=@"unknown";A(![codec incoming:pong error:&e]&&[e.userInfo[@"code"]isEqual:@"uncertain_outcome"]);e=nil;
    NSMutableDictionary *gap=[[incoming mutableCopy]autorelease];gap[@"seq_id"]=@3;A(![codec incoming:gap error:&e]&&[e.userInfo[@"code"]isEqual:@"uncertain_outcome"]);
    NSMutableDictionary *foreign=[[incoming mutableCopy]autorelease];foreign[@"client_id"]=@"other";A(![codec incoming:foreign error:&e]);
    NSData *message=[NSJSONSerialization dataWithJSONObject:@{@"id":@2,@"result":@{@"value":@"日本語"}}options:0 error:NULL];NSMutableDictionary *chunk=[NSMutableDictionary dictionaryWithDictionary:@{@"type":@"server_message_chunk",@"client_id":@"client",@"env_id":@"environment",@"stream_id":stream,@"seq_id":@2,@"segment_id":@0,@"segment_count":@2,@"message_size_bytes":@(message.length),@"message_chunk_base64":CGXCodexPairBase64([message subdataWithRange:NSMakeRange(0,5)])}];e=nil;A([[codec incoming:chunk error:&e]count]==0&&!e);chunk[@"segment_id"]=@1;chunk[@"message_chunk_base64"]=CGXCodexPairBase64([message subdataWithRange:NSMakeRange(5,message.length-5)]);NSArray *result=[codec incoming:chunk error:&e];A([result[0][@"result"][@"value"]isEqual:@"日本語"]&&!e);NSDictionary *ping=[codec heartbeat];A([ping[@"type"]isEqual:@"ping"]&&[ping[@"seq_id"]isEqual:@2]&&ping[@"cursor"]==NSNull.null);pong[@"seq_id"]=@3;pong[@"status"]=@"active";A([[codec incoming:pong error:&e]count]==0&&!e);NSMutableDictionary *afterPong=[[incoming mutableCopy]autorelease];afterPong[@"seq_id"]=@4;A([[codec incoming:afterPong error:&e]count]==1&&!e);[codec release];
    printf("CODEX_PAIR_OK assertions=%lu\n",(unsigned long)assertions);[pool drain];return 0;
}
