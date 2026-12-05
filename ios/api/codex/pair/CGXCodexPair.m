#import "CGXCodexPair.h"
#import "CGXCodexPairAgent.h"
#import "CGXCodexPairDebug.h"
#import "CGXCodexPairOAuth.h"
#import "CGXCodexPairRelay.h"
#import "../CGXCodexOperation.h"
#import "../CGXCodexRequestPolicy.h"
#import "../../../auth/CGXOAuthCrypto.h"
#include <math.h>
static NSString *const Software=@"software_exportable";
static NSTimeInterval Now(void){return [NSDate.date timeIntervalSince1970];}
static BOOL Snapshot(NSDictionary *s) {
    if(!CGXCodexKeys(s,@[@"context",@"accountUserId",@"accessToken",@"expiresAt"],@[@"accountEmailDigest"])||(s[@"accountEmailDigest"]&&!CGXCodexText(s[@"accountEmailDigest"],128,NO))||!CGXCodexKeys(s[@"context"],@[@"owner",@"workspace",@"connection",@"credentialGeneration"],@[]))return NO;
    NSDictionary *c=s[@"context"];for(NSString *k in @[@"owner",@"workspace"])if(!CGXCodexID(c[k]))return NO;
    return CGXCodexID(s[@"accountUserId"])&&CGXCodexText(s[@"accessToken"],16384,NO)&&[s[@"accessToken"]rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound&&CGXAPISchemaCheck(c[@"credentialGeneration"],@{@"type":@"integer",@"minimum":@1},@{})&&CGXAPISchemaCheck(s[@"expiresAt"],@{@"type":@"number"},@{})&&[s[@"expiresAt"]doubleValue]>Now()+15;
}
static void Use(CGXCodexOperation *c,id<CGXAPITask>(^start)(void)) {
    if(c->done)return;NSUInteger serial=++c->serial;id<CGXAPITask> t=start();
    if(!c->done&&serial==c->serial){[c->task release];c->task=[t retain];}
}
static NSNumber *Expiry(id string) {
    if(!CGXCodexText(string,40,NO))return nil;
    NSDateFormatter *f=[[[NSDateFormatter alloc]init]autorelease];f.locale=[[[NSLocale alloc]initWithLocaleIdentifier:@"en_US_POSIX"]autorelease];f.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];
    for(NSString *format in @[@"yyyy-MM-dd'T'HH:mm:ss'Z'",@"yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",@"yyyy-MM-dd'T'HH:mm:ssZZZZZ"]){f.dateFormat=format;NSDate *d=[f dateFromString:string];if(d)return @((long long)floor(d.timeIntervalSince1970));}return nil;
}
@interface CGXCodexPair ()
- (BOOL)save:(NSError **)error;
- (void)enroll:(BOOL)refresh call:(CGXCodexOperation *)call;
- (void)claim:(NSString *)code manual:(BOOL)manual operation:(NSString *)identifier call:(CGXCodexOperation *)call;
- (void)request:(NSString *)endpoint parameters:(NSDictionary *)parameters call:(CGXCodexOperation *)call done:(CGXAPIReply)done;
@end
// One paired computer as the environment list reports it (openai remote-control
// environments: name, online, busy, os, arch, app_server_version, last_seen_at,
// client_type, installation_id). Only well-typed public fields are kept; the local
// name and server id of an already known entry survive a refresh.
static NSDictionary *CGXCodexPairHost(NSDictionary *item,NSString *name,NSArray *known){
    NSMutableDictionary *h=[NSMutableDictionary dictionaryWithDictionary:@{@"env_id":item[@"env_id"],@"name":name}];
    for(NSString *k in @[@"os",@"arch",@"app_server_version",@"last_seen_at",@"client_type",@"installation_id",@"kind"])if(CGXCodexText(item[k],256,NO))h[k]=item[k];
    for(NSString *k in @[@"online",@"busy"])if(CGXAPISchemaCheck(item[k],@{@"type":@"boolean"},@{}))h[k]=item[k];
    for(NSDictionary *old in known)if([old isKindOfClass:NSDictionary.class]&&[old[@"env_id"]isEqual:item[@"env_id"]]){if(CGXCodexText(old[@"alias"],64,NO))h[@"alias"]=old[@"alias"];if(CGXCodexID(old[@"server_id"]))h[@"server_id"]=old[@"server_id"];}
    return h;
}
@implementation CGXCodexPair
- (id)initWithCredentials:(CGXCodexPairCredentials)source IO:(id<CGXCodexPairIO>)IO vault:(id<CGXCodexPairVault>)vault roots:(NSString *)roots contracts:(NSDictionary *)contracts directory:(NSString *)directory error:(NSError **)error {
    if(!(self=[super init]))return nil;
    NSDictionary *s=NSThread.isMainThread&&source?CGXAPIJSONSnapshot(source(),32768):nil;
    if(!Snapshot(s)||!IO||!vault||!contracts||!CGXCodexPath(directory)||!CGXCodexPath(roots)){if(error)*error=CGXCodexError(@"not_authenticated",NO);[self release];return nil;}
    _source=[source copy];_snapshot=[s retain];_IO=[IO retain];_vault=[vault retain];_roots=[roots copy];_contracts=[contracts retain];_directory=[directory copy];_calls=[NSMutableSet new];
    NSDictionary *saved=[vault load:error];if(!saved){[self release];return nil;}
    NSString *owner=s[@"context"][@"owner"],*workspace=s[@"context"][@"workspace"],*user=s[@"accountUserId"];
    if(!owner||!workspace||!user){if(error)*error=CGXCodexError(@"not_authenticated",NO);[self release];return nil;}
    NSDictionary *scope=@{@"owner":owner,@"workspace":workspace,@"accountUserId":user};
    if(saved.count) {
        if(![saved[@"scope"]isEqual:scope]||![saved[@"schema"]isEqual:@1]||!CGXCodexKeys(saved,@[@"schema",@"scope",@"phase",@"environments"],@[@"scalar",@"identity",@"clientId",@"accountUserId",@"grant",@"lastClaim",@"issue",@"forgotten",@"lastSetup",@"lastOAuthError"])||![@[@"not_enrolled",@"enrolled",@"paired",@"enroll_start_pending",@"enroll_finish_pending",@"refresh_start_pending",@"refresh_finish_pending",@"claim_pending",@"uncertain",@"rejected"]containsObject:saved[@"phase"]]||![saved[@"environments"]isKindOfClass:NSArray.class]||[saved[@"environments"]count]>16)goto corrupt;
        if(saved[@"lastOAuthError"]&&!CGXCodexPairOAuthSafeDiagnostic(saved[@"lastOAuthError"]))goto corrupt;
        if(saved[@"lastSetup"]&&(!CGXCodexKeys(saved[@"lastSetup"],@[@"operationID",@"refresh"],@[])||!CGXCodexID(saved[@"lastSetup"][@"operationID"])||!CGXAPISchemaCheck(saved[@"lastSetup"][@"refresh"],@{@"type":@"boolean"},@{})))goto corrupt;
        if(saved[@"forgotten"]){if(![saved[@"forgotten"]isKindOfClass:NSArray.class]||[saved[@"forgotten"]count]>16)goto corrupt;for(id item in saved[@"forgotten"])if(!CGXCodexID(item))goto corrupt;}
        if(saved[@"scalar"]){NSData *key=CGXCodexPairDecode64(saved[@"scalar"]);if(key.length!=32||![CGXCodexPairBase64(CGXCodexPairSPKI(key))isEqual:saved[@"identity"][@"publicKeySpkiDerBase64"]]||![saved[@"identity"][@"protectionClass"]isEqual:Software]||!CGXCodexPairIdentityHash(saved[@"identity"]))goto corrupt;}
        else if(saved[@"identity"]){if(![saved[@"identity"][@"protectionClass"]isEqual:CGXCodexPairAgentProtectionClass]||!CGXCodexPairIdentityHash(saved[@"identity"]))goto corrupt;}
        else if(saved[@"clientId"]||saved[@"grant"])goto corrupt;
        if(saved[@"clientId"]&&!CGXCodexID(saved[@"clientId"]))goto corrupt;
        if(saved[@"accountUserId"]&&(!CGXCodexID(saved[@"accountUserId"])||!saved[@"clientId"]))goto corrupt;
        if(saved[@"grant"]&&(!CGXCodexKeys(saved[@"grant"],@[@"token",@"expiry",@"scopes"],@[])||!CGXCodexText(saved[@"grant"][@"token"],16384,NO)||![saved[@"grant"][@"scopes"]isEqual:@[@"remote_control_controller_websocket"]]||!CGXAPISchemaCheck(saved[@"grant"][@"expiry"],@{@"type":@"integer",@"minimum":@1},@{})))goto corrupt;
        for(id e in saved[@"environments"])if(![e isKindOfClass:NSDictionary.class]||!CGXCodexID(e[@"env_id"])||!CGXCodexText(e[@"name"],256,NO))goto corrupt;
        _record=[saved mutableCopy];
        if([saved[@"phase"]hasSuffix:@"_pending"]){_record[@"phase"]=@"uncertain";if(![self save:error]){[self release];return nil;}}
    }else _record=[@{@"schema":@1,@"scope":scope,@"phase":@"not_enrolled",@"environments":@[]}mutableCopy];
    return self;
corrupt:if(error)*error=CGXCodexError(@"storage_failure",NO);[self release];return nil;
}
- (BOOL)current {
    if(!NSThread.isMainThread||_stopped||!_source)return NO;
    NSDictionary *s=CGXAPIJSONSnapshot(_source(),32768);return Snapshot(s)&&[s isEqual:_snapshot];
}
- (BOOL)save:(NSError **)error {
    if(![self current]||![_vault save:_record error:error]){if(error&&!*error)*error=CGXCodexError(@"stale_context",NO);return NO;}return YES;
}
// The class the next or current key has: the agent is used whenever OpenSSH is installed.
- (NSString *)keyClass {
    NSString *c=_record[@"identity"][@"protectionClass"];
    return c?:(CGXCodexPairAgentInstalled()?CGXCodexPairAgentProtectionClass:Software);
}
// An agent-held key is gone after the agent stopped (usually an iPhone restart).
- (BOOL)keyLost {
    NSDictionary *i=_record[@"identity"];
    return [i[@"protectionClass"]isEqual:CGXCodexPairAgentProtectionClass]&&_record[@"clientId"]&&!CGXCodexPairAgentHasKey(CGXCodexPairDecode64(i[@"publicKeySpkiDerBase64"]));
}
- (NSDictionary *)status {
    BOOL valid=[self current];
    return @{@"available":@(valid),@"state":valid?(_record[@"phase"]?:@"not_enrolled"):@"unavailable",@"busy":@(_calls.count>0),@"enrolled":@(valid&&_record[@"grant"]!=nil),@"hasClient":@(valid&&_record[@"clientId"]!=nil&&(_record[@"grant"]||![_record[@"phase"]isEqual:@"rejected"])),@"tokenCurrent":@(valid&&[_record[@"grant"][@"expiry"]doubleValue]>Now()+15),@"keyProtectionClass":[self keyClass],@"hardwareSecureEnclave":@NO,@"osProtectedNonextractable":@([[self keyClass]isEqual:CGXCodexPairAgentProtectionClass]),@"deviceKeyDependencyInstalled":@(CGXCodexPairAgentInstalled()),@"deviceKeyLost":@([self keyLost]),@"serviceAdmissionVerified":@(valid&&_record[@"grant"]!=nil),@"claimUncertain":@(_record[@"lastClaim"]&&![_record[@"lastClaim"][@"confirmed"]boolValue]),@"authorizationReady":@(_stepUp&&Now()-_stepUpAt<300),@"data":valid?(_record[@"environments"]?:@[]):@[],@"issue":_record[@"issue"]?:@"",@"lastOAuthError":CGXCodexPairOAuthSafeDiagnostic(_record[@"lastOAuthError"])?:@{}};
}
- (NSDictionary *)headers {
    if(![self current])return nil;
    return @{@"Authorization":[@"Bearer "stringByAppendingString:_snapshot[@"accessToken"]],@"ChatGPT-Account-Id":_snapshot[@"context"][@"workspace"]};
}
- (void)request:(NSString *)endpoint parameters:(NSDictionary *)p call:(CGXCodexOperation *)c done:(CGXAPIReply)done {
    if(![self current]){[c finish:nil error:CGXCodexError(@"stale_context",NO)];return;}
    Use(c,^id<CGXAPITask>{return [_IO request:endpoint parameters:p headers:[self headers]completion:^(NSDictionary *r,NSError *e){
        if(c->done)return;if(![self current]){[c finish:nil error:CGXCodexError(@"stale_context",NO)];return;}done(r,e);
    }];});
}
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)raw completion:(CGXAPIReply)cb {
    if(!cb)return nil;
    NSDictionary *p=CGXAPIJSONSnapshot(raw,16384);
    if(![self current]){cb(nil,CGXCodexError(@"stale_context",NO));return nil;}
    if(!p){cb(nil,CGXCodexError(@"invalid_request",NO));return nil;}
    if([@[@"codex.pair.capability",@"codex.pair.status"]containsObject:op]){cb(p.count?nil:[self status],p.count?CGXCodexError(@"invalid_request",NO):nil);return nil;}
    if(_calls.count){cb(nil,CGXCodexError(@"conflict",NO));return nil;}
    BOOL refresh=[op isEqual:@"codex.pair.refresh"];
    BOOL setup=refresh||[op isEqual:@"codex.pair.enroll"];
    if(setup){
        if(!CGXCodexKeys(p,@[@"operationID"],@[])||!CGXCodexID(p[@"operationID"])){cb(nil,CGXCodexError(@"invalid_request",NO));return nil;}
        if([_record[@"lastSetup"][@"operationID"]isEqual:p[@"operationID"]]){cb(nil,CGXCodexError(@"duplicate_operation",NO));return nil;}
        if(refresh&&(!_record[@"clientId"]||!_record[@"identity"])){cb(nil,CGXCodexError(@"not_found",NO));return nil;}
        // Check before starting a refresh or touching the saved pairing record.
        if(refresh&&[self keyLost]){cb(nil,CGXCodexError(@"device_key_unavailable",NO));return nil;}
    }
    CGXCodexOperation *c=[[[CGXCodexOperation alloc]init]autorelease];[_calls addObject:c];NSUInteger epoch=_epoch;
    BOOL mutation=[@[@"codex.pair.enroll",@"codex.pair.refresh",@"codex.pair.claim",@"codex.pair.callback"]containsObject:op];
    c->reply=[^(NSDictionary *r,NSError *e){[_calls removeObject:c];if(epoch!=_epoch||![self current]){r=nil;e=CGXCodexError(@"stale_context",NO);}else if(e&&mutation){BOOL possible=[e.userInfo[@"dispatch"]isEqual:@"possible"];if([_record[@"phase"]hasSuffix:@"_pending"]){_record[@"phase"]=possible?@"uncertain":@"rejected";}_record[@"issue"]=e.userInfo[@"code"]?:@"unavailable";
        if([op isEqual:@"codex.pair.callback"]){NSDictionary *diagnostic=CGXCodexPairOAuthSafeDiagnostic(e.userInfo[@"oauthFailure"]);if(diagnostic)_record[@"lastOAuthError"]=diagnostic;}
        NSError *storage=nil;if(![self save:&storage])e=storage;}
        if([@[@"not_authenticated",@"service_challenge",@"rate_limited"]containsObject:e.userInfo[@"code"]]){_stopped=YES;[_IO invalidate];}
        cb(r,e);
    }copy];
    if([op isEqual:@"codex.pair.authorize"]) {
        if(p.count)goto invalid;[_authorization release];_authorization=[[CGXCodexPairOAuth alloc]initWithWorkspace:_snapshot[@"context"][@"workspace"]];
        NSURL *URL=[_authorization URL];[c finish:URL?@{@"url":URL.absoluteString}:nil error:URL?nil:CGXCodexError(@"unavailable",NO)];return c;
    }
    if([op isEqual:@"codex.pair.callback"]) {
        if(!CGXCodexKeys(p,@[@"url"],@[])||!CGXCodexText(p[@"url"],8192,NO)||!_authorization)goto invalid;
        NSError *e=nil;NSDictionary *exchange=[_authorization consume:[NSURL URLWithString:p[@"url"]]error:&e];
        if(!exchange){[c finish:nil error:e];return c;}
        [self request:@"oauth"parameters:exchange call:c done:^(NSDictionary *r,NSError *error){
            if(error){[c finish:nil error:error];return;}
            NSString *token=r[@"access_token"];
            if(!CGXCodexPairStepUp(token,_snapshot[@"accountUserId"],Now())){[c finish:nil error:CGXCodexPairOAuthFailure(@"not_authenticated",NO,@"token_validation",@{@"reason":@"token_claims_mismatch"})];return;}
            [_record removeObjectForKey:@"lastOAuthError"];[_record removeObjectForKey:@"issue"];NSError *storage=nil;if(![self save:&storage]){[c finish:nil error:storage];return;}
            [_stepUp release];_stepUp=[token copy];_stepUpAt=Now();[_authorization release];_authorization=nil;
            [c finish:@{@"authorized":@YES}error:nil];
        }];return c;
    }
    if([op isEqual:@"codex.pair.cancel-authorization"]) {
        if(p.count)goto invalid;[_authorization release];_authorization=nil;[_stepUp release];_stepUp=nil;[c finish:@{}error:nil];return c;
    }
    if(setup) {
        // A rejected enrollment never produced a grant: start over with a new client.
        if(!refresh&&!_record[@"grant"]&&[_record[@"phase"]isEqual:@"rejected"]){[_record removeObjectForKey:@"clientId"];[_record removeObjectForKey:@"accountUserId"];}
        if(!refresh&&(_record[@"clientId"]||[_record[@"phase"]isEqual:@"uncertain"])) { [c finish:nil error:CGXCodexError(@"uncertain_outcome",NO)];return c; }
        if(!refresh&&!CGXCodexPairStepUp(_stepUp,_snapshot[@"accountUserId"],Now())){[c finish:nil error:CGXCodexError(@"login_required",NO)];return c;}
        _record[@"lastSetup"]=@{@"operationID":p[@"operationID"],@"refresh":@(refresh)};[self enroll:refresh call:c];return c;
    }
    if([op isEqual:@"codex.pair.claim"]) {
        if(!CGXCodexKeys(p,@[@"code",@"operationID"],@[@"manual"])||!CGXCodexID(p[@"operationID"])||!CGXCodexPairCode(p[@"code"])||(p[@"manual"]&&!CGXAPISchemaCheck(p[@"manual"],@{@"type":@"boolean"},@{})))goto invalid;
        if(!_record[@"grant"]||[_record[@"phase"]isEqual:@"uncertain"]||[_record[@"phase"]hasSuffix:@"_pending"]){[c finish:nil error:CGXCodexError(@"uncertain_outcome",NO)];return c;}
        if(_record[@"lastClaim"]&&![_record[@"lastClaim"][@"confirmed"]boolValue]&&[_record[@"lastClaim"][@"codeSHA256"]isEqual:CGXCodexDigest(CGXCodexPairCode(p[@"code"]))]){[c finish:nil error:CGXCodexError(@"uncertain_outcome",NO)];return c;}
        if([_record[@"lastClaim"][@"operationID"]isEqual:p[@"operationID"]]){[c finish:nil error:CGXCodexError(@"duplicate_operation",NO)];return c;}
        [self claim:CGXCodexPairCode(p[@"code"])manual:[p[@"manual"]boolValue]operation:p[@"operationID"]call:c];return c;
    }
    if([op isEqual:@"codex.pair.environments"]) {
        if(!CGXCodexKeys(p,@[],@[@"cursor"])||!_record[@"clientId"]||(p[@"cursor"]&&!CGXCodexText(p[@"cursor"],2048,NO)))goto invalid;
        NSMutableDictionary *query=[NSMutableDictionary dictionaryWithObject:_record[@"clientId"]forKey:@"clientId"];if(p[@"cursor"])query[@"cursor"]=p[@"cursor"];
        [self request:@"environments"parameters:query call:c done:^(NSDictionary *r,NSError *e){
            if(e){[c finish:nil error:e];return;}
            if(![r[@"items"]isKindOfClass:NSArray.class]||[r[@"items"]count]>100||(r[@"cursor"]&&r[@"cursor"]!=NSNull.null&&!CGXCodexText(r[@"cursor"],2048,NO))){[c finish:nil error:CGXCodexError(@"schema_mismatch",NO)];return;}
            NSMutableArray *a=p[@"cursor"]?[[(_record[@"environments"]?:@[])mutableCopy]autorelease]:[NSMutableArray array];for(id item in r[@"items"]){
                if(![item isKindOfClass:NSDictionary.class]||!CGXCodexID(item[@"env_id"])){[c finish:nil error:CGXCodexError(@"schema_mismatch",NO)];return;}
                NSString *name=CGXCodexText(item[@"display_name"],256,NO)?item[@"display_name"]:CGXCodexText(item[@"name"],256,NO)?item[@"name"]:item[@"env_id"];
                BOOL duplicate=NO;for(NSDictionary *host in a)if([host[@"env_id"]isEqual:item[@"env_id"]])duplicate=YES;
                if(!duplicate&&a.count<16&&![_record[@"forgotten"]containsObject:item[@"env_id"]])[a addObject:CGXCodexPairHost(item,name,_record[@"environments"])];
            }
            _record[@"environments"]=a;NSError *storage=nil;if(![self save:&storage]){[c finish:nil error:storage];return;}
            [c finish:@{@"data":a,@"nextCursor":r[@"cursor"]?:NSNull.null,@"previousClaimConfirmed":@NO}error:nil];
        }];return c;
    }
    if([op isEqual:@"codex.pair.rename-host"]) {
        // A name shown only on this iPhone; an empty name returns to the computer's own.
        if(!CGXCodexKeys(p,@[@"environmentId",@"name"],@[])||!CGXCodexID(p[@"environmentId"])||![p[@"name"]isKindOfClass:NSString.class]||[p[@"name"]length]>64)goto invalid;
        NSString *name=[p[@"name"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSMutableArray *a=[NSMutableArray array];BOOL found=NO;
        for(NSDictionary *host in _record[@"environments"]){if(![host[@"env_id"]isEqual:p[@"environmentId"]]){[a addObject:host];continue;}found=YES;NSMutableDictionary *h=[[host mutableCopy]autorelease];if(name.length)h[@"alias"]=name;else[h removeObjectForKey:@"alias"];[a addObject:h];}
        if(!found){[c finish:nil error:CGXCodexError(@"not_found",NO)];return c;}
        _record[@"environments"]=a;NSError *e=nil;BOOL saved=[self save:&e];[c finish:saved?@{}:nil error:e];return c;
    }
    if([op isEqual:@"codex.pair.forget-host"]) {
        if(!CGXCodexKeys(p,@[@"environmentId"],@[])||!CGXCodexID(p[@"environmentId"]))goto invalid;
        NSMutableArray *a=[NSMutableArray array];BOOL found=NO;for(NSDictionary *host in _record[@"environments"]){if([host[@"env_id"]isEqual:p[@"environmentId"]])found=YES;else[a addObject:host];}
        if(!found){[c finish:nil error:CGXCodexError(@"not_found",NO)];return c;}
        NSMutableArray *forgotten=[[(_record[@"forgotten"]?:@[])mutableCopy]autorelease];if(![forgotten containsObject:p[@"environmentId"]])[forgotten addObject:p[@"environmentId"]];if(forgotten.count>16)[forgotten removeObjectAtIndex:0];_record[@"environments"]=a;_record[@"forgotten"]=forgotten;
        NSError *e=nil;BOOL saved=[self save:&e];[c finish:saved?@{@"serverRevoked":@NO}:nil error:e];return c;
    }
    if([op isEqual:@"codex.pair.forget-local"]) {
        if(!CGXCodexKeys(p,@[@"confirmed"],@[])||!CGXAPISchemaCheck(p[@"confirmed"],@{@"type":@"boolean",@"enum":@[@YES]},@{}))goto invalid;
        if([_record[@"identity"][@"protectionClass"]isEqual:CGXCodexPairAgentProtectionClass])CGXCodexPairAgentRemoveKey(CGXCodexPairDecode64(_record[@"identity"][@"publicKeySpkiDerBase64"]));
        [_authorization release];_authorization=nil;[_stepUp release];_stepUp=nil;NSDictionary *scope=[[_record[@"scope"]retain]autorelease];[_record removeAllObjects];[_record addEntriesFromDictionary:@{@"schema":@1,@"scope":scope,@"phase":@"not_enrolled",@"environments":@[]}];
        NSError *e=nil;BOOL saved=[self save:&e];[c finish:saved?@{@"serverRevoked":@NO}:nil error:e];return c;
    }
invalid:[c finish:nil error:[op isEqual:@"codex.pair.callback"]?CGXCodexPairOAuthFailure(@"invalid_request",NO,@"callback",@{@"reason":@"invalid_callback"}):CGXCodexError(@"invalid_request",NO)];return c;
}
- (void)enroll:(BOOL)refresh call:(CGXCodexOperation *)c {
    // The service accepts only protected device keys; an unenrolled in-app
    // (software_exportable) key from older builds is dropped.
    if(!refresh&&_record[@"scalar"]&&!_record[@"grant"]){[_record removeObjectForKey:@"scalar"];[_record removeObjectForKey:@"identity"];}
    // A key the agent lost (restart) cannot finish a new enrollment either.
    if(!refresh&&[self keyLost]&&!_record[@"grant"])[_record removeObjectForKey:@"identity"];
    if(!refresh&&!_record[@"identity"]) {
        if(!CGXCodexPairAgentInstalled()){CGXCodexPairDebugLog(@"enroll local failure: OpenSSH (ssh-agent) not installed");[c finish:nil error:CGXCodexError(@"dependency_missing",NO)];return;}
        NSString *keyID=NSProcessInfo.processInfo.globallyUniqueString;NSData *SPKI=CGXCodexPairAgentCreateKey(keyID);
        if(!SPKI){CGXCodexPairDebugLog(@"enroll local failure: device key not created");[c finish:nil error:CGXCodexError(@"device_key_unavailable",NO)];return;}
        _record[@"identity"]=@{@"algorithm":@"ecdsa_p256_sha256",@"keyId":keyID,@"protectionClass":CGXCodexPairAgentProtectionClass,@"publicKeySpkiDerBase64":CGXCodexPairBase64(SPKI)};
    }
    _record[@"phase"]=refresh?@"refresh_start_pending":@"enroll_start_pending";NSError *storage=nil;
    if(![self save:&storage]){[c finish:nil error:storage];return;}
    NSString *step=refresh?@"refresh.start":@"enroll.start";
    [self request:step parameters:refresh?@{@"client_id":_record[@"clientId"]}:@{}call:c done:^(NSDictionary *start,NSError *e){
        if(e){[c finish:nil error:e];return;}
        // The enrollment's account user is the one the server reports for this
        // authenticated request (as in the reference client). It is a different
        // identifier from the session JWT's chatgpt_account_user_id claim.
        NSString *server=start[@"account_user_id"],*session=_snapshot[@"accountUserId"];
        CGXCodexPairDebugLog([NSString stringWithFormat:@"enroll account_user_id: server len=%lu, session len=%lu, %@",(unsigned long)([server isKindOfClass:NSString.class]?server.length:0),(unsigned long)session.length,[server isEqual:session]?@"equal":([server isKindOfClass:NSString.class]&&server.length&&[session hasPrefix:server])?@"server is a prefix of session":@"different"]);
        if(!CGXCodexID(server)||!CGXCodexID(start[@"client_id"])||(refresh&&![start[@"client_id"]isEqual:_record[@"clientId"]])||(refresh&&_record[@"accountUserId"]&&![server isEqual:_record[@"accountUserId"]])){CGXCodexPairDebugLog(@"enroll local failure: start response account/client shape");[c finish:nil error:CGXCodexError(@"schema_mismatch",NO)];return;}
        _record[@"clientId"]=start[@"client_id"];_record[@"accountUserId"]=server;
        NSDictionary *challenge=start[@"device_key_challenge"],*payload=CGXCodexPairEnrollmentPayload(challenge,_record[@"identity"],server,_record[@"clientId"],refresh,Now());
        if(!payload){CGXCodexPairDebugLog(@"enroll local failure: challenge rejected");[c finish:nil error:CGXCodexError(@"schema_mismatch",NO)];return;}
        NSDictionary *signatureParts=CGXCodexPairSignProof(_record[@"identity"],_record[@"scalar"]?CGXCodexPairDecode64(_record[@"scalar"]):nil,payload);
        if(!signatureParts){CGXCodexPairDebugLog(@"enroll local failure: device key signature");[c finish:nil error:CGXCodexError(@"device_key_unavailable",NO)];return;}
        NSDictionary *proof=@{@"challenge_token":challenge[@"challenge_token"],@"key_id":signatureParts[@"keyId"],@"signature_der_base64":signatureParts[@"signatureDerBase64"],@"signed_payload_base64":signatureParts[@"signedPayloadBase64"],@"algorithm":signatureParts[@"algorithm"]};
        NSMutableDictionary *body=[NSMutableDictionary dictionaryWithDictionary:@{@"client_id":_record[@"clientId"],@"device_key_proof":proof}];
        if(!refresh){
            if(!CGXCodexPairStepUp(_stepUp,_snapshot[@"accountUserId"],Now())){CGXCodexPairDebugLog(@"enroll local failure: step-up token claims/age");[c finish:nil error:CGXCodexError(@"login_required",NO)];return;}
            NSDictionary *i=_record[@"identity"];
            body[@"step_up_token"]=_stepUp;body[@"device_identity"]=@{@"key_id":i[@"keyId"],@"algorithm":i[@"algorithm"],@"protection_class":i[@"protectionClass"],@"public_key_spki_der_base64":i[@"publicKeySpkiDerBase64"]};
        }
        _record[@"phase"]=refresh?@"refresh_finish_pending":@"enroll_finish_pending";NSError *failed=nil;
        if(![self save:&failed]){[c finish:nil error:failed];return;}
        [self request:refresh?@"refresh.finish":@"enroll.finish"parameters:body call:c done:^(NSDictionary *r,NSError *problem){
            [_stepUp release];_stepUp=nil;if(problem){[c finish:nil error:problem];return;}
            NSNumber *expiry=Expiry(r[@"expires_at"]);
            if(![r[@"client_id"]isEqual:_record[@"clientId"]]||![r[@"account_user_id"]isEqual:_record[@"accountUserId"]]||!CGXCodexText(r[@"remote_control_token"],16384,NO)||[r[@"remote_control_token"]rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound||!expiry||expiry.doubleValue<=Now()+15||![r[@"scopes"]isEqual:@[@"remote_control_controller_websocket"]]){CGXCodexPairDebugLog(@"enroll local failure: finish response shape");[c finish:nil error:CGXCodexError(@"schema_mismatch",YES)];return;}
            _record[@"grant"]=@{@"token":r[@"remote_control_token"],@"expiry":expiry,@"scopes":r[@"scopes"]};_record[@"phase"]=[_record[@"environments"]count]?@"paired":@"enrolled";[_record removeObjectForKey:@"issue"];
            NSError *save=nil;if(![self save:&save]){[c finish:nil error:save];return;}[c finish:[self status]error:nil];
        }];
    }];
}
- (void)claim:(NSString *)code manual:(BOOL)manual operation:(NSString *)identifier call:(CGXCodexOperation *)c {
    if([_record[@"grant"][@"expiry"]doubleValue]<=Now()+15){[c finish:nil error:CGXCodexError(@"expired",NO)];return;}
    _record[@"lastClaim"]=@{@"operationID":identifier,@"codeSHA256":CGXCodexDigest(code),@"confirmed":@NO};_record[@"phase"]=@"claim_pending";
    NSError *storage=nil;if(![self save:&storage]){[c finish:nil error:storage];return;}
    // The computer issues two different codes: pairing_code is inside its QR code,
    // manual_pairing_code (like ABCD-EFGH) is shown for typing (openai/codex
    // RemoteControlPairingStatusRequest; native CodingKeys pairingCode/manualPairingCode).
    [self request:@"pair"parameters:@{manual?@"manual_pairing_code":@"pairing_code":code,@"client_id":_record[@"clientId"]}call:c done:^(NSDictionary *r,NSError *e){
        if(e){[c finish:nil error:e];return;}
        if(![r[@"client_id"]isEqual:_record[@"clientId"]]||!CGXCodexID(r[@"server_id"])||!CGXCodexID(r[@"environment_id"])){[c finish:nil error:CGXCodexError(@"schema_mismatch",YES)];return;}
        // Keep what the environment list already told about this computer (its name,
        // the local name); a new one is named by the list refreshed after pairing.
        NSMutableDictionary *host=[NSMutableDictionary dictionaryWithDictionary:@{@"env_id":r[@"environment_id"],@"name":r[@"environment_id"]}];
        for(NSDictionary *known in _record[@"environments"])if([known[@"env_id"]isEqual:r[@"environment_id"]])[host addEntriesFromDictionary:known];
        host[@"server_id"]=r[@"server_id"];
        if([_record[@"forgotten"]containsObject:host[@"env_id"]]){NSMutableArray *forgotten=[[_record[@"forgotten"]mutableCopy]autorelease];[forgotten removeObject:host[@"env_id"]];_record[@"forgotten"]=forgotten;}
        NSMutableArray *a=[[(_record[@"environments"]?:@[])mutableCopy]autorelease];for(NSInteger index=(NSInteger)a.count-1;index>=0;index--)if([a[(NSUInteger)index][@"env_id"]isEqual:host[@"env_id"]])[a removeObjectAtIndex:(NSUInteger)index];
        if(a.count>=16)[a removeObjectAtIndex:0];[a addObject:host];_record[@"environments"]=a;
        _record[@"lastClaim"]=@{@"operationID":identifier,@"codeSHA256":CGXCodexDigest(code),@"confirmed":@YES};_record[@"phase"]=@"paired";[_record removeObjectForKey:@"issue"];
        NSError *save=nil;if(![self save:&save]){[c finish:nil error:save];return;}[c finish:@{@"environment":host,@"confirmed":@YES}error:nil];
    }];
}
- (CGXCodexAPI *)newAPIForEnvironment:(NSString *)environment error:(NSError **)error {
    BOOL known=NO;for(NSDictionary *e in _record[@"environments"])if([e[@"env_id"]isEqual:environment])known=YES;
    // An expired grant is fine: the relay refreshes it before connecting.
    if(![self current]||!known||!_record[@"grant"]||!_record[@"identity"]){if(error)*error=CGXCodexError(@"expired",NO);return nil;}
    // The grant's client is injected only by this trusted factory.
    NSMutableDictionary *grant=[[(_record[@"grant"])mutableCopy]autorelease];grant[@"clientId"]=_record[@"clientId"];grant[@"accountUserId"]=_record[@"accountUserId"]?:_snapshot[@"accountUserId"];
    CGXCodexPairRelay *transport=[[[CGXCodexPairRelay alloc]initWithSource:_source snapshot:_snapshot grant:grant identity:_record[@"identity"]scalar:CGXCodexPairDecode64(_record[@"scalar"])environment:environment roots:_roots]autorelease];
    // The block retains the pair (it owns no transport, so there is no cycle); epoch
    // and current() reject use after invalidation.
    CGXCodexPair *pair=self;NSUInteger epoch=_epoch;
    transport.refresher=^(void(^done)(NSDictionary *,NSError *)){
        if(epoch!=pair->_epoch||![pair current]){done(nil,CGXCodexError(@"stale_context",NO));return;}
        [pair perform:@"codex.pair.refresh"parameters:@{@"operationID":NSProcessInfo.processInfo.globallyUniqueString}completion:^(NSDictionary *r,NSError *e){(void)r;
            NSDictionary *g=pair->_record[@"grant"];if(e||!g){done(nil,e?:CGXCodexError(@"expired",NO));return;}
            NSMutableDictionary *fresh=[[g mutableCopy]autorelease];fresh[@"clientId"]=pair->_record[@"clientId"];fresh[@"accountUserId"]=pair->_record[@"accountUserId"]?:pair->_snapshot[@"accountUserId"];done(fresh,nil);
        }];
    };
    NSMutableDictionary *context=[[_snapshot[@"context"]mutableCopy]autorelease];context[@"connection"]=[@"codex-relay:"stringByAppendingString:environment];if([_snapshot[@"accountEmailDigest"]isKindOfClass:NSString.class])context[@"accountEmailDigest"]=_snapshot[@"accountEmailDigest"];
    return [[CGXCodexAPI alloc]initWithTransport:transport contracts:_contracts context:context privateDirectory:_directory error:error];
}
- (void)invalidate {
    _stopped=YES;_epoch++;for(CGXCodexOperation *c in [[_calls.allObjects copy]autorelease])[c cancel];[_IO invalidate];[_stepUp release];_stepUp=nil;[_authorization release];_authorization=nil;
}
- (NSString *)description {return @"<CGXCodexPair private>";}
- (void)dealloc {[self invalidate];[_source release];[_snapshot release];[_IO release];[_vault release];[_record release];[_calls release];[_roots release];[_contracts release];[_directory release];[super dealloc];}
@end
