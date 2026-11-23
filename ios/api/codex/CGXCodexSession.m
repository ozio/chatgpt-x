#import "CGXCodexSession.h"
#import "pair/CGXCodexPairDebug.h"
#import "CGXCodexRequestPolicy.h"
#import <mach/mach_time.h>
#import <dispatch/dispatch.h>
static double Clock(void){mach_timebase_info_data_t t;mach_timebase_info(&t);return(double)mach_absolute_time()*t.numer/t.denom/1e9;}
static NSString*WireKey(id v){if(CGXCodexID(v))return[@"s:"stringByAppendingString:v];if(CGXAPISchemaCheck(v,@{@"type":@"integer",@"minimum":@(-9007199254740991LL),@"maximum":@9007199254740991LL},@{}))return[@"n:"stringByAppendingString:[v description]];return nil;}
static BOOL Mutates(NSString*m){return![@[@"initialize",@"thread/goal/get",@"configRequirements/read",@"model/list",@"collaborationMode/list",@"mcpServerStatus/list",@"mcpServer/resource/read",@"account/read",@"thread/list",@"thread/read",@"thread/turns/list",@"thread/items/list",@"thread/backgroundTerminals/list",@"fs/readDirectory",@"fs/getMetadata",@"fs/readFile",@"project/list"]containsObject:m];}
@class CGXCodexCall;
@interface CGXCodexSession()
- (void)finish:(CGXCodexCall*)call result:(NSDictionary*)result error:(NSError*)error;
- (void)receive:(NSDictionary*)message epoch:(NSUInteger)epoch;
- (void)lost:(NSError*)error;
- (id<CGXAPITask>)send:(NSString*)method params:(NSDictionary*)params operationID:(NSString*)identifier completion:(CGXAPIReply)reply;
@end
@interface CGXCodexCall:NSObject<CGXAPITask>{@public CGXCodexSession*owner;NSString*wire,*method,*operation;NSDictionary*params;CGXAPIReply reply;BOOL done,mutating;NSUInteger transcriptRevision;NSTimer*timer;}
@end
@implementation CGXCodexCall
- (void)expire:(NSTimer*)unused{(void)unused;if(owner&&!done)[owner finish:self result:nil error:CGXCodexError(@"timeout",mutating)];}
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(owner&&!done)[owner finish:self result:nil error:CGXCodexError(@"cancelled",mutating)];}
- (void)dealloc{[owner release];[wire release];[method release];[operation release];[params release];[reply release];[timer invalidate];[timer release];[super dealloc];}
@end
@implementation CGXCodexSession
+ (Class)protocolClass{return CGXCodexProtocol.class;}
- (BOOL)contextIsCurrent{return YES;}
- (void)verifyAdmission:(CGXAPIReply)completion{
 [self send:@"account/read"params:@{@"refreshToken":@NO}operationID:nil completion:^(NSDictionary*account,NSError*admission){
  BOOL match;
  if([_context[@"accountEmailDigest"]isKindOfClass:NSString.class]){
   // Relay: the computer's app-server must be signed in to this ChatGPT account
   // (email digest), and to this workspace when it reports routing (null is allowed).
   id routing=account[@"workspaceRouting"];BOOL chatgpt=[account[@"account"]isKindOfClass:NSDictionary.class]&&[account[@"account"][@"type"]isEqual:@"chatgpt"]&&CGXCodexText(account[@"account"][@"email"],256,NO);
   BOOL email=chatgpt&&[CGXCodexDigest([account[@"account"][@"email"]lowercaseString])isEqual:_context[@"accountEmailDigest"]];
   BOOL workspace=!routing||routing==NSNull.null||([routing isKindOfClass:NSDictionary.class]&&(!routing[@"chatgptAccountId"]||[routing[@"chatgptAccountId"]isEqual:_context[@"workspace"]]));
   match=email&&workspace;
   if(!admission)CGXCodexPairDebugLog([NSString stringWithFormat:@"admission: account %@, email %@, workspace %@",chatgpt?@"chatgpt":[account[@"account"]isKindOfClass:NSDictionary.class]?[NSString stringWithFormat:@"type=%@",account[@"account"][@"type"]]:@"none",email?@"matches":@"differs",workspace?(routing&&routing!=NSNull.null?@"matches":@"not reported"):@"differs"]);
  }else match=[account[@"account"]isKindOfClass:NSDictionary.class]&&[account[@"workspaceRouting"]isKindOfClass:NSDictionary.class]&&[account[@"account"][@"type"]isEqual:@"chatgpt"]&&CGXCodexText(account[@"account"][@"email"],256,NO)&&[[account[@"account"][@"email"]lowercaseString]isEqual:[_context[@"owner"]lowercaseString]]&&[account[@"workspaceRouting"][@"chatgptAccountId"]isEqual:_context[@"workspace"]];
  completion(match?account:nil,admission?:match?nil:CGXCodexError(@"owner_mismatch",NO));
 }];
}
- (id)initWithTransport:(id<CGXCodexTransport>)transport contracts:(NSDictionary*)contracts context:(NSDictionary*)ctx directory:(NSString*)directory error:(NSError**)error{
 if((self=[super init])){_protocol=[[[[self class]protocolClass]alloc]initWithContracts:contracts error:error];NSMutableDictionary*stored=[[ctx mutableCopy]autorelease];[stored removeObjectForKey:@"accountEmailDigest"];_store=[[CGXCodexStore alloc]initWithDirectory:directory context:stored error:error];if(!_protocol||!_store||!transport){[self release];return nil;}_transport=[transport retain];_context=[CGXAPIJSONSnapshot(ctx,8192)retain];_transcript=[CGXCodexTranscript new];_pending=[NSMutableDictionary new];_server=[NSMutableDictionary new];_seen=[NSMutableSet new];_models=[NSMutableDictionary new];_settings=[NSMutableDictionary new];_modes=[NSMutableSet new];_mcpServers=[NSMutableDictionary new];_state=[@"disconnected"copy];}return self;
}
- (void)state:(NSString*)s{[_state release];_state=[s copy];}
- (void)setEventHandler:(CGXAPIEvent)e{if(!NSThread.isMainThread)return;[_event release];_event=[e copy];}
- (void)emit:(NSDictionary*)e{CGXAPIEvent cb=[[_event copy]autorelease];if(cb)cb(e);}
- (void)connect:(CGXAPIReply)cb{
 if(!NSThread.isMainThread||_deactivated||_closing||![_state isEqual:@"disconnected"]){if(cb)cb(nil,CGXCodexError(@"conflict",NO));return;}[self state:@"connecting"];NSUInteger epoch=++_epoch;[_seen removeAllObjects];[_server removeAllObjects];[_transcript invalidate];
 [_transport open:^(NSDictionary*m){if(epoch==_epoch)[self receive:m epoch:epoch];}closed:^(NSError*e){if(epoch==_epoch)[self lost:e?:CGXCodexError(@"network_unavailable",YES)];}ready:^(NSError*e){if(epoch!=_epoch){if(cb)cb(nil,CGXCodexError(@"stale_context",NO));return;}if(e){[self lost:e];if(cb)cb(nil,e);return;}[self send:@"initialize"params:@{@"clientInfo":@{@"name":@"legacy_ios6",@"title":@"iOS 6 client",@"version":@"1"},@"capabilities":@{@"experimentalApi":@YES,@"requestAttestation":@NO}}operationID:nil completion:^(NSDictionary*r,NSError*problem){if(problem){[self lost:problem];if(cb)cb(nil,problem);return;}[_codexHome release];_codexHome=[CGXCodexPath(r[@"codexHome"])?r[@"codexHome"]:nil copy];NSError*failure=nil;if(![_transport send:@{@"method":@"initialized"}error:&failure]){[self lost:failure];if(cb)cb(nil,CGXCodexError(@"network_unavailable",YES));return;}[self state:@"verifying"];
 [self verifyAdmission:^(NSDictionary*account,NSError*admission){
  (void)account;if(admission||![self contextIsCurrent]){NSError*denied=admission?:CGXCodexError(@"stale_context",NO);[self lost:denied];if(cb)cb(nil,denied);return;}
  [self state:@"ready"];if(cb)cb(r,nil);
 }];}];}];
}
- (void)finish:(CGXCodexCall*)c result:(NSDictionary*)r error:(NSError*)e{
 if(c->done)return;[self retain];[c retain];c->done=YES;[c->timer invalidate];[c->timer release];c->timer=nil;
 if(c->operation){NSMutableDictionary*v=[[[_store record:c->operation]mutableCopy]autorelease];v[@"state"]=e?([e.userInfo[@"dispatch"]isEqual:@"none"]?@"rejected":@"uncertain"):@"confirmed";if([r[@"thread"]isKindOfClass:NSDictionary.class]&&CGXCodexID(r[@"thread"][@"id"]))v[@"threadId"]=r[@"thread"][@"id"];if([r[@"turn"]isKindOfClass:NSDictionary.class]&&CGXCodexID(r[@"turn"][@"id"]))v[@"turnId"]=r[@"turn"][@"id"];NSError*storage=nil;if(![_store record:c->operation value:v error:&storage]){e=CGXCodexError(@"storage_failure",YES);r=nil;}}
 CGXAPIReply cb=[[c->reply copy]autorelease];[c->reply release];c->reply=nil;[_pending removeObjectForKey:c->wire];[_seen addObject:c->wire];[c->owner release];c->owner=nil;if(cb)cb(e?nil:r,e);[c release];[self release];
}
- (id<CGXAPITask>)send:(NSString*)m params:(NSDictionary*)p operationID:(NSString*)identifier completion:(CGXAPIReply)cb{
 BOOL mutating=Mutates(m);p=CGXAPIJSONSnapshot(p,[@[@"turn/start",@"turn/steer"]containsObject:m]?262144:24576);if(!cb)return nil;
 if(!p||![_protocol validate:[m isEqual:@"configRequirements/read"]?(id)NSNull.null:p group:@"client"method:m direction:@"params"]||_pending.count>=16||_seen.count>=256||(mutating&&!CGXCodexID(identifier))){cb(nil,CGXCodexError(@"invalid_request",NO));return nil;}
 if(mutating&&[_store record:identifier]){cb(nil,CGXCodexError(@"duplicate_operation",NO));return nil;}
 if(mutating){NSMutableDictionary*v=[NSMutableDictionary dictionaryWithDictionary:@{@"method":m,@"state":@"possible"}];for(NSString*k in @[@"threadId",@"expectedTurnId",@"clientUserMessageId",@"path"])if(p[k])v[k]=p[k];NSError*e=nil;if(![_store record:identifier value:v error:&e]){cb(nil,e);return nil;}}
 CGXCodexCall*c=[[[CGXCodexCall alloc]init]autorelease];c->owner=[self retain];c->wire=[[NSString stringWithFormat:@"rc-%lu-%lu",(unsigned long)_epoch,(unsigned long)++_counter]copy];c->method=[m copy];c->params=[p retain];c->operation=mutating?[identifier copy]:nil;c->mutating=mutating;c->reply=[cb copy];c->transcriptRevision=[_transcript revision];_pending[c->wire]=c;
 c->timer=[[NSTimer scheduledTimerWithTimeInterval:60 target:c selector:@selector(expire:)userInfo:nil repeats:NO]retain];NSError*e=nil;NSMutableDictionary*message=[NSMutableDictionary dictionaryWithDictionary:@{@"id":c->wire,@"method":m,@"params":p}];if([m isEqual:@"configRequirements/read"])[message removeObjectForKey:@"params"];if(![_transport send:message error:&e]){[self finish:c result:nil error:CGXCodexError(@"network_unavailable",mutating)];return c;}
 return c;
}
- (id<CGXAPITask>)request:(NSString*)m parameters:(NSDictionary*)p operationID:(NSString*)i completion:(CGXAPIReply)cb{
 if(NSThread.isMainThread&&![self contextIsCurrent]){[self lost:CGXCodexError(@"stale_context",YES)];if(cb)cb(nil,CGXCodexError(@"stale_context",NO));return nil;}
 if(!NSThread.isMainThread||_deactivated||_closing||![_state isEqual:@"ready"]||[m isEqual:@"initialize"]){if(cb)cb(nil,CGXCodexError(@"unavailable",NO));return nil;}return[self send:m params:p operationID:i completion:cb];
}
- (void)receive:(NSDictionary*)raw epoch:(NSUInteger)epoch{
 if(epoch!=_epoch||_closing)return;if(![self contextIsCurrent]){[self lost:CGXCodexError(@"stale_context",YES)];return;}NSDictionary*m=CGXAPIJSONSnapshot(raw,4194304);if(![m isKindOfClass:NSDictionary.class]){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}
 NSString*method=m[@"method"];id wire=m[@"id"];
 if(!method){CGXCodexCall*c=[wire isKindOfClass:NSString.class]?_pending[wire]:nil;if(!c){if([_seen containsObject:wire?:@""])return;[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}if(!CGXCodexKeys(m,@[@"id"],@[@"result",@"error"])||((m[@"result"]!=nil)==(m[@"error"]!=nil))){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}if(m[@"error"]){if(!CGXCodexKeys(m[@"error"],@[@"code",@"message"],@[@"data"])||!CGXAPISchemaCheck(m[@"error"][@"code"],@{@"type":@"integer"},@{})||!CGXCodexText(m[@"error"][@"message"],4096,YES)){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}NSString*code=[m[@"error"][@"code"]isEqual:@(-32001)]?@"rate_limited":@"upstream_error";[self finish:c result:nil error:CGXCodexError(code,YES)];if([code isEqual:@"rate_limited"])[self lost:CGXCodexError(code,YES)];return;}
 if(![_protocol validate:m[@"result"]group:@"client"method:c->method direction:@"result"]){[self finish:c result:nil error:CGXCodexError(@"schema_mismatch",c->mutating)];return;}
 NSDictionary*r=m[@"result"];if([c->method isEqual:@"review/start"]&&![r[@"reviewThreadId"]isEqual:c->params[@"threadId"]]){[self finish:c result:nil error:CGXCodexError(@"schema_mismatch",YES)];return;}if(([r[@"thread"]isKindOfClass:NSDictionary.class]&&!CGXCodexID(r[@"thread"][@"id"]))||([r[@"turn"]isKindOfClass:NSDictionary.class]&&!CGXCodexID(r[@"turn"][@"id"]))){[self finish:c result:nil error:CGXCodexError(@"schema_mismatch",c->mutating)];return;}if([r[@"data"]isKindOfClass:NSArray.class]&&c->params[@"limit"]&&[r[@"data"]count]>[c->params[@"limit"]unsignedIntegerValue]){[self finish:c result:nil error:CGXCodexError(@"size_limit",c->mutating)];return;}if(c->params[@"threadId"]&&r[@"thread"]&&![c->params[@"threadId"]isEqual:r[@"thread"][@"id"]]){[self lost:CGXCodexError(@"schema_mismatch",YES)];return;}if([c->method isEqual:@"model/list"]){for(NSDictionary*model in r[@"data"]){if(!CGXCodexID(model[@"model"])||(_models.count>=256&&!_models[model[@"model"]])){[self finish:c result:nil error:CGXCodexError(@"size_limit",NO)];return;}_models[model[@"model"]]=model;}}
 if([c->method isEqual:@"collaborationMode/list"]){[_modes removeAllObjects];for(NSDictionary*mode in r[@"data"])if([mode[@"mode"]isKindOfClass:NSString.class])[_modes addObject:mode[@"mode"]];}
 if([c->method isEqual:@"mcpServerStatus/list"]){NSString*thread=c->params[@"threadId"]?:@"*";if(!_mcpServers[thread]){if(_mcpServers.count>=64)[_mcpServers removeObjectForKey:_mcpServers.allKeys[0]];_mcpServers[thread]=[NSMutableSet set];}NSMutableSet*names=_mcpServers[thread];for(NSDictionary*server in r[@"data"]){if(!CGXCodexID(server[@"name"])||(names.count>=128&&![names containsObject:server[@"name"]])){[self finish:c result:nil error:CGXCodexError(@"size_limit",NO)];return;}[names addObject:server[@"name"]];}}

 BOOL okay=YES;if([c->method isEqual:@"thread/items/list"])okay=[_transcript mergeItems:r[@"data"]thread:c->params[@"threadId"]beforeRevision:c->transcriptRevision];if([c->method isEqual:@"thread/turns/list"])okay=[_transcript mergeTurns:r[@"data"]thread:c->params[@"threadId"]beforeRevision:c->transcriptRevision];[self finish:c result:okay?r:nil error:okay?nil:CGXCodexError(@"size_limit",NO)];return;}
 // Notifications this client does not know (newer app-servers add some, e.g.
 // configWarning) are skipped whatever their shape; known ones stay strict.
 if(!wire&&CGXCodexText(method,128,NO)&&![method hasPrefix:@"account/"]&&![_protocol supports:@"notifications"method:method])return;
 if(!CGXCodexText(method,128,NO)||!CGXCodexKeys(m,@[@"method",@"params"],wire?@[@"id",@"emittedAtMs"]:@[@"emittedAtMs"])){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}
 NSDictionary*p=m[@"params"];if(![p isKindOfClass:NSDictionary.class]){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}
 if(!wire&&[method isEqual:@"account/rateLimits/updated"])return; // usage meter, not an account change
 // The app-server announces its account (account/updated) at start and on change:
 // read it again and keep the session only while it is still this account.
 if([method hasPrefix:@"account/"]){if(wire){[self lost:CGXCodexError(@"service_challenge",YES)];return;}NSUInteger at=_epoch;[self verifyAdmission:^(NSDictionary*account,NSError*problem){(void)account;if(problem&&at==_epoch&&!_closing)[self lost:[problem.userInfo[@"code"]isEqual:@"owner_mismatch"]?problem:CGXCodexError(@"stale_context",YES)];}];return;}
 if(wire){NSString*k=WireKey(wire);if(!k){[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}if([method isEqual:@"attestation/generate"]||[method hasPrefix:@"account/"]){[self lost:CGXCodexError(@"service_challenge",YES)];return;}
 if(![_protocol validate:p group:@"server"method:method direction:@"params"]){if([_protocol supports:@"server"method:method]){[self lost:CGXCodexError(@"schema_mismatch",YES)];return;}NSError*e=nil;[_transport send:@{@"id":wire,@"error":@{@"code":@(-32601),@"message":@"Unsupported client request"}}error:&e];return;}
 if([_seen containsObject:[@"server:"stringByAppendingString:k]])return;
 if(_server[k]){if(![_server[k][@"method"]isEqual:method]||![_server[k][@"params"]isEqual:p])[self lost:CGXCodexError(@"unknown_wire_shape",YES)];return;}
 if(_server.count>=32){[self lost:CGXCodexError(@"size_limit",YES)];return;}if([method isEqual:@"item/tool/requestUserInput"]){NSArray*q=p[@"questions"];NSMutableSet*ids=[NSMutableSet set];if(!q.count||q.count>8){[self lost:CGXCodexError(@"size_limit",YES)];return;}for(NSDictionary*x in q){if(!CGXCodexID(x[@"id"])||[ids containsObject:x[@"id"]]||!CGXCodexText(x[@"question"],4096,NO)){[self lost:CGXCodexError(@"schema_mismatch",YES)];return;}[ids addObject:x[@"id"]];}}
 NSString*token=NSProcessInfo.processInfo.globallyUniqueString;_server[k]=@{@"id":wire,@"method":method,@"params":p,@"token":token,@"deadline":@(Clock()+900),@"state":@"pending"};[self emit:@{@"kind":@"serverRequest",@"request":_server[k]}];return;}
 if(![_protocol validate:p group:@"notifications"method:method direction:nil]){if([_protocol supports:@"notifications"method:method])[self lost:CGXCodexError(@"schema_mismatch",YES)];return;}
 // warning (e.g. on thread/resume) and error (a turn failed, maybe willRetry) are the
 // app-server's ordinary messages: they go to the history, the session stays.
 if([method isEqual:@"serverRequest/resolved"]){NSString*k=WireKey(p[@"requestId"]);NSDictionary*r=k?_server[k]:nil;if(r&&[r[@"params"][@"threadId"]isEqual:p[@"threadId"]]){if(r[@"operationID"]){NSMutableDictionary*v=[[[_store record:r[@"operationID"]]mutableCopy]autorelease];v[@"state"]=@"confirmed";if(![_store record:r[@"operationID"]value:v error:NULL]){[self lost:CGXCodexError(@"storage_failure",YES)];return;}}[_seen addObject:[@"server:"stringByAppendingString:k]];[_server removeObjectForKey:k];}}
 if([method isEqual:@"turn/completed"]||[method isEqual:@"thread/closed"]||[method isEqual:@"thread/deleted"]){for(NSString*k in [[_server.allKeys copy]autorelease]){NSDictionary*r=_server[k];if([r[@"params"][@"threadId"]isEqual:p[@"threadId"]]&&(!p[@"turn"]||[r[@"params"][@"turnId"]isEqual:p[@"turn"][@"id"]])){[_seen addObject:[@"server:"stringByAppendingString:k]];[_server removeObjectForKey:k];}}}
 if([method isEqual:@"thread/settings/updated"]){if(_settings.count>=64&&!_settings[p[@"threadId"]])[_settings removeObjectForKey:_settings.allKeys[0]];_settings[p[@"threadId"]]=p[@"threadSettings"];}
 if(![_transcript consume:method parameters:p]){[self lost:CGXCodexError(@"size_limit",YES)];return;}[self emit:@{@"kind":@"notification",@"method":method,@"params":p}];
}
- (BOOL)answer:(NSString*)token response:(NSDictionary*)response operationID:(NSString*)identifier error:(NSError**)error{
 if(!NSThread.isMainThread||![_state isEqual:@"ready"]||!CGXCodexID(token)||!CGXCodexID(identifier))goto invalid;
 {NSString*key=nil;NSDictionary*r=nil;for(NSString*k in _server)if([_server[k][@"token"]isEqual:token]){key=k;r=_server[k];break;}
 if(!r||![r[@"state"]isEqual:@"pending"]||Clock()>[r[@"deadline"]doubleValue]){if(error)*error=CGXCodexError(@"expired",NO);return NO;}
 response=CGXAPIJSONSnapshot(response,24576);if(!response||![_protocol validate:response group:@"server"method:r[@"method"]direction:@"result"])goto invalid;
 if([r[@"method"]isEqual:@"item/tool/requestUserInput"]){NSDictionary*answers=response[@"answers"];NSArray*questions=r[@"params"][@"questions"];if(answers.count!=questions.count)goto invalid;for(NSDictionary*q in questions){id a=answers[q[@"id"]][@"answers"];if(![a isKindOfClass:NSArray.class]||![a count]||[a count]>16)goto invalid;for(id text in a)if(!CGXCodexText(text,4096,NO))goto invalid;}}
 else if([r[@"method"]isEqual:@"mcpServer/elicitation/request"]){if(!CGXCodexElicitationResponse(r[@"params"],response))goto invalid;}
 else if([r[@"method"]isEqual:@"item/permissions/requestApproval"]){if(!CGXCodexPermissionSubset(r[@"params"][@"permissions"],response))goto invalid;}
 else {id decision=response[@"decision"];NSArray*allowed=r[@"params"][@"availableDecisions"];if(allowed&&allowed!=(id)NSNull.null){if(![allowed containsObject:decision])goto invalid;}else if(![@[@"accept",@"acceptForSession",@"decline",@"cancel"]containsObject:decision])goto invalid;}
 if([_store record:identifier]){if(error)*error=CGXCodexError(@"duplicate_operation",NO);return NO;}
 NSDictionary*v=@{@"method":r[@"method"],@"state":@"possible",@"threadId":r[@"params"][@"threadId"],@"turnId":r[@"params"][@"turnId"]?:NSNull.null};if(![_store record:identifier value:v error:error])return NO;
 NSMutableDictionary*next=[[r mutableCopy]autorelease];next[@"state"]=@"responseSent";next[@"operationID"]=identifier;_server[key]=next;
 if(![_transport send:@{@"id":r[@"id"],@"result":response}error:error]){[self lost:CGXCodexError(@"uncertain_outcome",YES)];return NO;}return YES;}
invalid:if(error)*error=CGXCodexError(@"invalid_request",NO);return NO;
}
- (void)lost:(NSError*)e{if(_closing)return;if([_context[@"connection"]hasPrefix:@"codex-relay:"])CGXCodexPairDebugLog([NSString stringWithFormat:@"session lost: %@",e.userInfo[@"code"]?:e.domain]);[self retain];_closing=YES;_epoch++;[self state:@"disconnected"];[_transport close];[_transcript invalidate];[_models removeAllObjects];[_modes removeAllObjects];[_settings removeAllObjects];[_mcpServers removeAllObjects];[_server removeAllObjects];NSArray*calls=[[_pending.allValues copy]autorelease];for(CGXCodexCall*c in calls)[self finish:c result:nil error:CGXCodexError(e.userInfo[@"code"]?:@"network_unavailable",c->mutating)];[self emit:@{@"kind":@"disconnected",@"code":e.userInfo[@"code"]?:@"network_unavailable"}];_closing=NO;[self release];}
- (void)disconnect{if(NSThread.isMainThread)[self lost:CGXCodexError(@"cancelled",YES)];}
- (void)deactivate{_deactivated=YES;[self disconnect];[_store close];[self setEventHandler:nil];[_transcript reset];}
- (BOOL)matchesContext:(NSDictionary*)c{return[_context isEqual:c];}
- (NSDictionary*)status{return@{@"state":_state,@"epoch":@(_epoch),@"workspaceFeatures":[_protocol workspaceFeatures],@"protocolVersion":@"0.163.0",@"pendingRequests":@(_pending.count),@"serverRequests":_server.allValues,@"secureSetup":@{@"route":@"app-server",@"mobileEnrollmentRequired":@NO,@"mobileEnrollmentSupported":@NO,@"hardwareSecureEnclave":@NO,@"osProtectedNonextractableVerified":@NO},@"features":[_protocol features],@"collaborationFeatures":[_protocol collaborationFeatures]};}
- (NSDictionary*)model:(NSString*)m{return CGXAPIJSONSnapshot(_models[m],65536);}
- (BOOL)hasMode:(NSString*)m{return[_modes containsObject:m];}
- (BOOL)hasMCPServer:(NSString*)s thread:(NSString*)t{return[_mcpServers[t?:@"*"]containsObject:s];}
- (NSDictionary*)settings:(NSString*)t{return CGXAPIJSONSnapshot(_settings[t],16384);}
- (NSDictionary*)journal{return[_store records];}
- (NSDictionary*)transcript:(NSString*)t{return[_transcript snapshot:t];}
- (NSString*)codexHome{return _codexHome;}
- (void)dealloc{[_transport release];[_protocol release];[_store release];[_transcript release];[_context release];[_pending release];[_server release];[_seen release];[_event release];[_state release];[_models release];[_settings release];[_modes release];[_mcpServers release];[_codexHome release];[super dealloc];}
@end
