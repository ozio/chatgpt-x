#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#import "../../ios/api/conversation-access/CGXConversationAccessProvider.h"
#import "../../ios/api/conversation-access/CGXConversationAccessPolicy.h"
#import "../../ios/api/conversation-access/CGXConversationAccessCore.h"
#import "../../ios/api/conversation-access/CGXConversationAccessClient.h"
#import "../../ios/api/CGXAPIOperations.h"
static NSUInteger checks;
#define Check(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"6A fixture failed line%d\n",__LINE__);exit(1);}}while(0)
static NSString*ID(void){CFUUIDRef v=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,v)autorelease];CFRelease(v);return s.lowercaseString;}
static NSString*C=@"11111111-1111-4111-8111-111111111111",*M=@"22222222-2222-4222-8222-222222222222",*B=@"33333333-3333-4333-8333-333333333333",*P=@"g-p-fixturelocked";
@interface ATask:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation ATask
- (void)cancel{cancelled=YES;}
@end
@interface ANext:NSObject<CGXAPIProvider>{@public NSUInteger executed,validated,released;}@end
@implementation ANext
- (id<CGXAPITask>)execute:(NSString*)o parameters:(NSDictionary*)p context:(NSDictionary*)c event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)c;(void)e;executed++;if([o isEqual:@"models.list"])r(@{@"items":@[],@"selectedModelId":NSNull.null},nil);else if([o isEqual:@"history.list"])r(@{@"items":@[],@"total":@0,@"offset":@0,@"limit":p[@"limit"],@"nextToken":NSNull.null},nil);else r(@{@"ok":@YES},nil);return[[[ATask alloc]init]autorelease];}
- (void)didValidate:(NSString*)o result:(NSDictionary*)r context:(NSDictionary*)c{(void)o;(void)r;(void)c;validated++;}
- (void)releaseCompletedDraft:(NSString*)d context:(NSDictionary*)c{(void)d;(void)c;released++;}
@end
static NSDictionary*RawStatus(BOOL hasPIN,NSString*reset,NSUInteger retry){return@{@"has_pin":@(hasPIN),@"project_id":hasPIN?P:(id)NSNull.null,@"pin_reset_status":reset?:(id)NSNull.null,@"pin_lockout_retry_after_seconds":@(retry),@"private_canary":@"DO_NOT_PUBLISH_RAW"};}
@interface AHTTP:NSObject<CGXSessionRequestTransport>{@public BOOL hasPIN,locked,hold,malformed,uncertain,background,backgroundError;dispatch_semaphore_t callbackSemaphore;NSUInteger writes,reads,retry,status;NSString*reset,*wire,*operationId,*scope;NSMutableArray*requests;CGXAPIReply pending;NSDictionary*pendingValue;ATask*task;CGXAPIOperations*journal;}
- (void)resolve;
@end
@implementation AHTTP
- (id)init{if((self=[super init])){status=200;requests=[NSMutableArray new];}return self;}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 Check(CGXConversationAccessAllowsRequest(r));Check(![r valueForHTTPHeaderField:@"Authorization"]&&![r valueForHTTPHeaderField:@"Cookie"]);Check([ctx[@"key"]length]);[requests addObject:r];BOOL write=[r.HTTPMethod isEqual:@"POST"];if(write)writes++;else reads++;[task release];task=[ATask new];if(write&&operationId)Check([[[journal record:operationId scope:scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);
 if(uncertain&&write){reply(nil,CGXAPIError(@"network_unavailable",@"possible"));return task;}
 NSString*path=r.URL.path;id json=nil;if([path isEqual:@"/backend-api/locked_chats/status"])json=RawStatus(hasPIN,reset,retry);
 else if([path isEqual:@"/backend-api/locked_chats/unlock"]){if(status==200)hasPIN=YES;json=RawStatus(hasPIN,reset,retry);}
 else if([path isEqual:@"/backend-api/locked_chats/pin/change"])json=RawStatus(hasPIN,reset,retry);
 else if([path isEqual:@"/backend-api/locked_chats/pin/reset/challenge"])json=@{@"reauth_challenge":@"PRIVATE_RESET_CHALLENGE_CANARY"};
 else if([path isEqual:@"/backend-api/locked_chats/pin/reset"]){reset=@"in_progress";json=RawStatus(YES,reset,0);}
 else if([path isEqual:@"/backend-api/conversation/new_branch"])json=@{@"conversation":@{@"conversation_id":B,@"title":@"PRIVATE_BRANCH_TITLE",@"current_node":M,@"mapping":@{},@"private_canary":@"DO_NOT_PUBLISH_RAW"}};
 else if([path isEqual:@"/backend-api/report_flow/reasons/conversation"])json=@{@"reasons":@[@{@"id":@"parent",@"cta":@"Safety",@"sub_reasons":@[@{@"id":@"unsafe",@"cta":@"Unsafe content",@"has_details":@YES},@{@"id":@"external",@"cta":@"External form",@"link_attachment":@"https://openai.com/form"}]}]};
 else if([path isEqual:@"/backend-api/report_flow/report"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];if(![b[@"product_area"]isEqual:@"1p"]){fprintf(stderr,"REPORT_PRODUCT_NEGATIVE_CONTROL_CAUGHT\n");exit(3);}Check([b[@"entity_type"]isEqual:@"conversation"]&&[b[@"reason"][@"id"]isEqual:@"unsafe"]);json=@{};}
 else if([path hasSuffix:@"/lock"]){locked=YES;json=@{};}
 else if([path hasSuffix:@"/unlock_permanently"]){locked=NO;json=@{};}
 else if([path hasSuffix:@"/conversations"]){Check([[r valueForHTTPHeaderField:@"x-openai-locked-chats-pin"]isEqual:@"7391"]);json=@{@"items":@[@{@"id":C,@"title":@"Protected title"}],@"cursor":[r.URL.query rangeOfString:@"cursor="].location==NSNotFound?@"next/+/":(id)NSNull.null};}
 else if([path hasPrefix:@"/backend-api/gizmos/"])json=@{@"gizmo":@{@"id":P,@"gizmo_snorlax_type":@"locked_chats"}};
 else if([path isEqual:[@"/backend-api/conversation/"stringByAppendingString:C]])json=@{@"conversation_id":C,@"gizmo_id":locked?P:(id)NSNull.null,@"title":@"Private protected title",@"current_node":M,@"mapping":@{M:@{@"id":M,@"parent":NSNull.null,@"children":@[],@"message":@{@"id":M,@"author":@{@"role":@"assistant"},@"content":@{@"content_type":@"text",@"parts":@[@"Private protected message"]},@"status":@"finished_successfully"}}}};
 if(wire&&write)json=@{@"detail":@{@"error_code":wire}};if(malformed)json=@[@"wrong"];
 NSDictionary*v=@{@"status":@([path isEqual:@"/backend-api/locked_chats/status"]?200:status),@"json":json?:(id)NSNull.null};if(background){
  NSMutableDictionary*packet=[[v mutableCopy]autorelease],*body=[json isKindOfClass:NSDictionary.class]?[[json mutableCopy]autorelease]:nil;if(body)packet[@"json"]=body;NSMutableString*code=[NSMutableString stringWithString:@"network_unavailable"],*sent=[NSMutableString stringWithString:@"possible"];NSError*failure=[NSError errorWithDomain:@"fixture"code:1 userInfo:@{@"code":code,@"dispatch":sent}];BOOL fail=backgroundError;dispatch_semaphore_t semaphore=callbackSemaphore;
  dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{NSAutoreleasePool*pool=[NSAutoreleasePool new];reply(fail?nil:packet,fail?failure:nil);packet[@"status"]=@500;[body removeAllObjects];[code setString:@"poisoned_error"];[sent setString:@"none"];reply(fail?nil:packet,fail?failure:nil);if(semaphore)dispatch_semaphore_signal(semaphore);[pool drain];});
 }else if(hold){[pending release];pending=[reply copy];[pendingValue release];pendingValue=[v retain];}else reply(v,nil);return task;
}
- (void)resolve{CGXAPIReply cb=[[pending copy]autorelease];NSDictionary*v=[[pendingValue retain]autorelease];[pending release];pending=nil;[pendingValue release];pendingValue=nil;if(cb){cb(v,nil);cb(v,nil);}}
- (void)dealloc{[requests release];[pending release];[pendingValue release];[task release];[super dealloc];}
@end
static void RunMainUntil(BOOL(^condition)(void)){NSDate*limit=[NSDate dateWithTimeIntervalSinceNow:3];while(!condition()){Check(limit.timeIntervalSinceNow>0);[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];}}
static void DrainMain(void){__block BOOL done=NO;dispatch_async(dispatch_get_main_queue(),^{done=YES;});RunMainUntil(^BOOL{return done;});}
static void WaitCallbacks(AHTTP*http,dispatch_semaphore_t semaphore){Check(dispatch_semaphore_wait(semaphore,dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC))==0);http->callbackSemaphore=NULL;dispatch_release(semaphore);}
// The production network's private JWT checks are covered by network.m.
@interface AReauth:NSObject @end
@implementation AReauth
- (BOOL)validatePasswordReauthenticationForAccount:(NSString*)a user:(NSString*)u context:(NSDictionary*)c issuedAt:(NSTimeInterval)t{Check([a isEqual:@"fixture-account"]&&[u isEqual:@"fixture-user"]&&[c[@"key"]length]>0&&t>0);return YES;}
@end
static NSDictionary*Ctx(CGXAPICore*c){return@{@"key":@"fixture-scope",@"generation":[c diagnostics][@"generation"]};}
static void Bind(CGXConversationAccessProvider*p,CGXAPICore*c){Check([p bindIdentity:@{@"accountId":@"fixture-account",@"userId":@"fixture-user"}context:Ctx(c)]);}
static NSDictionary*Invoke(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*code){__block NSDictionary*r=nil;__block NSUInteger n=0;[c perform:op parameters:p event:nil completion:^(NSDictionary*v,NSError*e){n++;Check(NSThread.isMainThread);if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"op%s expected%s got%s\n",op.UTF8String,code.UTF8String,[e.userInfo[@"code"]UTF8String]);Check([e.userInfo[@"code"]isEqual:code]);}else{if(e)fprintf(stderr,"op%s error%s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String]);Check(!e);}r=[v retain];}];Check(n==1);return[r autorelease];}
static NSDictionary*Secret(CGXConversationAccessProvider*p,CGXAPICore*c,NSString*op){NSString*i=ID();NSDictionary*s=[op isEqual:@"locked.pin.create"]?@{@"pin":@"7391",@"pin_confirmation":@"7391"}:[op isEqual:@"locked.pin.change"]?@{@"current_pin":@"7391",@"new_pin":@"8246"}:@{@"pin":@"7391"};Check([p bindPINSecrets:s operationId:i context:Ctx(c)error:NULL]);return@{@"operationId":i};}
static NSUInteger contextRequests,contextWrites;
static void ForwardedContext(NSDictionary*reg,NSDictionary*ext,NSSet*caps,NSString*dir){
 NSError*error=nil;ANext*next=[[[ANext alloc]init]autorelease];AHTTP*http=[[[AHTTP alloc]init]autorelease];http->hasPIN=YES;
 CGXConversationAccessProvider*p=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:[dir stringByAppendingPathComponent:@"context-leaf"]capabilities:caps error:&error]autorelease];Check(p&&!error);
 CGXConversationAccessCore*c=[[[CGXConversationAccessCore alloc]initWithRegistry:reg provider:p journalDirectory:[dir stringByAppendingPathComponent:@"context-core"]error:&error]autorelease];Check(c&&!error);[c setContextKey:@"fixture-scope"];
 NSDictionary*identity=@{@"accountId":@"fixture-account",@"userId":@"fixture-user"};NSDictionary*ctx=Ctx(c);Check([p bindIdentity:identity context:ctx]);
 // A matching trusted identity and one-use secret bound before the very first
 // execute must survive initial scope observation.
 NSString*first=ID();Check([p bindPINSecrets:@{@"pin":@"7391"}operationId:first context:ctx error:NULL]);Check([Invoke(c,@"locked.pin.verify",@{@"operationId":first},nil)[@"accessGranted"]isEqual:@YES]);
 for(NSUInteger pass=0;pass<2;pass++){
  NSString*pendingID=ID();Check([p bindPINSecrets:@{@"pin":@"7391"}operationId:pendingID context:ctx error:NULL]);
  NSDictionary*catalog=Invoke(c,@"conversations.reportReasons",@{},nil),*challenge=Invoke(c,@"locked.pin.resetChallenge",@{@"operationId":ID()},nil);NSString*authorization=challenge[@"authorizationId"],*state=[challenge[@"returnURL"]componentsSeparatedByString:@"="].lastObject;Check([p acceptResetReturn:state authorizationId:authorization context:ctx network:(id)[[[AReauth alloc]init]autorelease]]);
  Invoke(c,@"locked.conversations.list",@{@"projectId":P,@"limit":@20,@"cursor":NSNull.null},nil);Check([[p diagnostics][@"accessGranted"]isEqual:@YES]);
  // Keep a provider task alive independently of Core's cancelAll, so context
  // observation itself must cancel it before forwarding the new Core request.
  http->hold=YES;__block NSUInteger cancelled=0;id<CGXAPITask>old=[p execute:@"locked.status"parameters:@{}context:ctx event:nil completion:^(NSDictionary*v,NSError*e){(void)v;cancelled++;Check([e.userInfo[@"code"]isEqual:@"cancelled"]);[p deactivate];Check(![p bindIdentity:identity context:ctx]);Check(![p bindPINSecrets:@{@"pin":@"7391"}operationId:ID()context:ctx error:NULL]);}];
  // Pass0 changes the scope key; pass1 changes only its Core generation.
  [c setContextKey:@"forwarded-scope"];NSDictionary*fresh=@{@"key":@"forwarded-scope",@"generation":[c diagnostics][@"generation"]};NSUInteger forwarded=next->executed,requests=http->requests.count;
  Invoke(c,pass?@"history.list":@"models.list",pass?@{@"pageToken":NSNull.null,@"limit":@20}:@{},nil);Check(next->executed==forwarded+1&&http->requests.count==requests);
  if([[p diagnostics][@"accessGranted"]boolValue]){fprintf(stderr,"FORWARDED_CONTEXT_NEGATIVE_CONTROL_CAUGHT\n");exit(4);}
  Check([[p diagnostics][@"activeCount"]unsignedIntegerValue]==0&&cancelled==1&&http->task->cancelled);
  Check([p valueForKey:@"identity"]==nil&&[[p valueForKey:@"secrets"]count]==0&&[[p valueForKey:@"authorizations"]count]==0&&[[p valueForKey:@"reasons"]count]==0&&[[p valueForKey:@"cursors"]count]==0);
  Check(![p bindPINSecrets:@{@"pin":@"7391"}operationId:ID()context:ctx error:NULL]);Check(![p acceptResetReturn:state authorizationId:authorization context:ctx network:(id)[[[AReauth alloc]init]autorelease]]);
  [http resolve];[old cancel];Check(cancelled==1);http->hold=NO;
  Check([p bindIdentity:identity context:fresh]);Invoke(c,@"locked.pin.verify",@{@"operationId":pendingID},@"invalid_request");Invoke(c,@"locked.pin.reset",@{@"operationId":ID(),@"authorizationId":authorization,@"confirmDeleteLockedChats":@YES},@"login_required");Invoke(c,@"conversations.report",@{@"operationId":ID(),@"conversationId":C,@"catalogId":catalog[@"catalogId"],@"reasonId":@"unsafe",@"details":@"",@"additionalFields":@[],@"consentToSendConversation":@YES},@"invalid_request");Check(http->requests.count==requests);
  NSString*freshID=ID();Check([p bindPINSecrets:@{@"pin":@"7391"}operationId:freshID context:fresh error:NULL]);Check([Invoke(c,@"locked.pin.verify",@{@"operationId":freshID},nil)[@"accessGranted"]isEqual:@YES]);ctx=fresh;
 }
 contextRequests=http->requests.count;contextWrites=http->writes;
}
// Deliberately hostile injected transport: background callbacks, mutable result
// and mutable NSError fields are poisoned before the main queue can consume.
static NSUInteger asyncRequests,asyncWrites;
static void CallbackBoundary(NSDictionary*reg,NSDictionary*ext,NSSet*caps,NSString*dir){
 NSError*error=nil;ANext*next=[[[ANext alloc]init]autorelease];AHTTP*http=[[[AHTTP alloc]init]autorelease];http->hasPIN=YES;
 CGXConversationAccessProvider*p=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:[dir stringByAppendingPathComponent:@"callback-leaf"]capabilities:caps error:&error]autorelease];Check(p&&!error);
 CGXConversationAccessCore*c=[[[CGXConversationAccessCore alloc]initWithRegistry:reg provider:p journalDirectory:[dir stringByAppendingPathComponent:@"callback-core"]error:&error]autorelease];Check(c&&!error);[c setContextKey:@"fixture-scope"];Bind(p,c);
 http->background=YES;dispatch_semaphore_t semaphore=dispatch_semaphore_create(0);http->callbackSemaphore=semaphore;__block NSUInteger done=0;
 [c perform:@"conversations.branch"parameters:@{@"operationId":ID(),@"conversationId":C,@"messageId":M}event:nil completion:^(NSDictionary*v,NSError*e){if(!NSThread.isMainThread){fprintf(stderr,"HTTP_CALLBACK_QUEUE_NEGATIVE_CONTROL_CAUGHT\n");exit(6);}done++;if(e||![v[@"conversation"][@"id"]isEqual:B]){fprintf(stderr,"HTTP_RESULT_SNAPSHOT_NEGATIVE_CONTROL_CAUGHT\n");exit(7);}}];
 WaitCallbacks(http,semaphore);RunMainUntil(^BOOL{return done>0;});DrainMain();Check(done==1&&[[p diagnostics][@"activeCount"]unsignedIntegerValue]==0);
 semaphore=dispatch_semaphore_create(0);http->callbackSemaphore=semaphore;done=0;
 [c perform:@"locked.status"parameters:@{}event:nil completion:^(NSDictionary*v,NSError*e){done++;Check(NSThread.isMainThread&&!e&&[v[@"hasPIN"]isEqual:@YES]);}];WaitCallbacks(http,semaphore);RunMainUntil(^BOOL{return done>0;});DrainMain();Check(done==1);
 http->backgroundError=YES;semaphore=dispatch_semaphore_create(0);http->callbackSemaphore=semaphore;done=0;
 [c perform:@"conversations.branch"parameters:@{@"operationId":ID(),@"conversationId":C,@"messageId":M}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;done++;Check(NSThread.isMainThread&&[e.userInfo[@"code"]isEqual:@"network_unavailable"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);}];WaitCallbacks(http,semaphore);RunMainUntil(^BOOL{return done>0;});DrainMain();Check(done==1);http->backgroundError=NO;
 // Cancellation and context replacement can win after callback snapshotting.
 for(NSUInteger transition=0;transition<2;transition++){
  semaphore=dispatch_semaphore_create(0);http->callbackSemaphore=semaphore;done=0;id<CGXAPITask>old=[c perform:@"locked.status"parameters:@{}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;done++;Check(NSThread.isMainThread&&[e.userInfo[@"code"]isEqual:transition?@"stale_context":@"cancelled"]);}];WaitCallbacks(http,semaphore);if(transition)[c setContextKey:@"replacement-scope"];else[old cancel];DrainMain();[old cancel];Check(done==1&&[[p diagnostics][@"activeCount"]unsignedIntegerValue]==0);
 }
 http->background=NO;
 // Invalid off-main entry never forwards, touches identity, or starts HTTP.
 for(NSUInteger layer=0;layer<3;layer++){__block BOOL rejected=NO;NSUInteger before=http->requests.count,forwarded=next->executed;NSDictionary*ctx=Ctx(c);dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{NSAutoreleasePool*pool=[NSAutoreleasePool new];CGXAPIReply reply=^(NSDictionary*v,NSError*e){(void)v;Check(NSThread.isMainThread&&[e.userInfo[@"code"]isEqual:@"invalid_request"]&&[e.userInfo[@"dispatch"]isEqual:@"none"]);rejected=YES;};if(layer==1)[c perform:@"locked.status"parameters:@{}event:nil completion:reply];else[p execute:layer==2?@"models.list":@"locked.status"parameters:@{}context:ctx event:nil completion:reply];[pool drain];});RunMainUntil(^BOOL{return rejected;});Check(http->requests.count==before&&next->executed==forwarded);}
 asyncRequests=http->requests.count;asyncWrites=http->writes;
}
int main(int argc,char**argv){@autoreleasepool{
 Check(argc==4);NSDictionary*base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL],*ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[2])]options:0 error:NULL];NSString*dir=@(argv[3]);NSError*error=nil;NSDictionary*reg=CGXConversationAccessRegistry(base,ext,&error);Check(reg&&!error);Check(!CGXConversationAccessRegistry(reg,ext,NULL));ANext*next=[[[ANext alloc]init]autorelease];AHTTP*http=[[[AHTTP alloc]init]autorelease];NSMutableSet*caps=[NSMutableSet set];for(NSDictionary*o in ext[@"operations"])[caps addObject:o[@"id"]];NSString*jd=[dir stringByAppendingPathComponent:@"leaf"];
 __block NSTimeInterval mono=100;CGXConversationAccessProvider*p=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:jd capabilities:caps clock:^{return mono;}error:&error]autorelease];Check(p&&!error);CGXConversationAccessCore*c=[[[CGXConversationAccessCore alloc]initWithRegistry:reg provider:p journalDirectory:[dir stringByAppendingPathComponent:@"core"]error:&error]autorelease];Check(c&&!error);[c setContextKey:@"fixture-scope"];Bind(p,c);http->journal=[[[CGXAPIOperations alloc]initWithDirectory:jd error:&error]autorelease];http->scope=@"fixture-scope";
 NSDictionary*r=Invoke(c,@"locked.status",@{},nil);Check([r[@"hasPIN"]isEqual:@NO]&&[[r description]rangeOfString:@"DO_NOT_PUBLISH_RAW"].location==NSNotFound);Check(!CGXDecodeLockedConversationStatus(@{@"has_pin":@1},NULL));Check(!CGXDecodeLockedConversationStatus(@{@"has_pin":@YES,@"pin_lockout_retry_after_seconds":@-1},NULL));
 // Live shape 2026-11-11 (keys/types only): no lockout is pin_lockout_retry_after_seconds:null → 0.
 {NSDictionary*live=CGXDecodeLockedConversationStatus(@{@"has_pin":@NO,@"pin_lockout_retry_after_seconds":NSNull.null,@"pin_reset_status":NSNull.null,@"project_id":NSNull.null},NULL);Check([live[@"hasPIN"]isEqual:@NO]&&[live[@"retryAfterSeconds"]isEqual:@0]&&live[@"projectId"]==NSNull.null&&live[@"resetStatus"]==NSNull.null);}Check(!CGXIsLockedConversationPIN(@"１２３４")&&!CGXIsLockedConversationPIN(@"12345")&&CGXIsLockedConversationPIN(@"0000"));
 NSDictionary*params=Secret(p,c,@"locked.pin.create");http->operationId=params[@"operationId"];r=Invoke(c,@"locked.pin.create",params,nil);Check([r[@"accessGranted"]isEqual:@YES]);NSUInteger before=http->writes;Invoke(c,@"locked.pin.create",params,@"duplicate_operation");Check(http->writes==before);http->operationId=nil;
 r=Invoke(c,@"locked.conversations.list",@{@"projectId":P,@"limit":@20,@"cursor":NSNull.null},nil);Check([r[@"items"]count]==1);Invoke(c,@"locked.conversations.list",@{@"projectId":P,@"limit":@20,@"cursor":@"forged"},@"invalid_request");Invoke(c,@"locked.conversations.list",@{@"projectId":P,@"limit":@20,@"cursor":r[@"nextCursor"]},nil);
 params=@{@"operationId":ID(),@"projectId":P,@"conversationId":C};http->operationId=params[@"operationId"];r=Invoke(c,@"locked.conversations.lock",params,nil);Check([r[@"serverAcknowledged"]isEqual:@YES]&&http->locked);http->operationId=nil;r=Invoke(c,@"locked.reconcile",@{@"operationId":params[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]);r=Invoke(c,@"locked.conversations.get",@{@"projectId":P,@"conversationId":C},nil);Check([r[@"messages"]count]==1&&[r[@"messages"][0][@"text"]isEqual:@"Private protected message"]);r=Invoke(c,@"locked.memory",@{@"projectId":P,@"conversationId":C},nil);Check([r[@"newMessagesContributeToMemory"]isEqual:@NO]);
 params=@{@"operationId":ID(),@"projectId":P,@"conversationId":C};Invoke(c,@"locked.conversations.unlock",params,nil);Check(!http->locked);Invoke(c,@"locked.memory",@{@"projectId":P,@"conversationId":C},@"access_denied");Invoke(c,@"locked.reconcile",@{@"operationId":params[@"operationId"]},nil);
 params=@{@"operationId":ID(),@"conversationId":C,@"messageId":M};r=Invoke(c,@"conversations.branch",params,nil);Check([r[@"conversation"][@"id"]isEqual:B]);NSDictionary*jr=[http->journal record:params[@"operationId"]scope:http->scope error:NULL];Check([[jr description]rangeOfString:@"PRIVATE_BRANCH_TITLE"].location==NSNotFound);
 r=Invoke(c,@"conversations.reportReasons",@{},nil);Check([r[@"items"]count]==3);NSDictionary*report=@{@"operationId":ID(),@"conversationId":C,@"catalogId":r[@"catalogId"],@"reasonId":@"unsafe",@"details":@"PRIVATE_REPORT_DETAILS",@"additionalFields":@[],@"consentToSendConversation":@YES};Invoke(c,@"conversations.report",report,nil);jr=[http->journal record:report[@"operationId"]scope:http->scope error:NULL];Check([[jr description]rangeOfString:@"PRIVATE_REPORT_DETAILS"].location==NSNotFound);NSMutableDictionary*bad=[[report mutableCopy]autorelease];bad[@"operationId"]=ID();bad[@"reasonId"]=@"external";Invoke(c,@"conversations.report",bad,@"invalid_request");bad[@"reasonId"]=@"unsafe";bad[@"consentToSendConversation"]=@NO;Invoke(c,@"conversations.report",bad,@"invalid_request");
 params=Secret(p,c,@"locked.pin.change");r=Invoke(c,@"locked.pin.change",params,nil);Check([r[@"accessGranted"]isEqual:@NO]);Invoke(c,@"locked.conversations.list",@{@"projectId":P,@"limit":@20,@"cursor":NSNull.null},@"access_denied");
 http->retry=45;before=http->writes;Invoke(c,@"locked.pin.verify",Secret(p,c,@"locked.pin.verify"),@"rate_limited");Check(http->writes==before);r=Invoke(c,@"locked.pin.resetChallenge",@{@"operationId":ID()},nil);Check([r[@"browserRequired"]isEqual:@YES]);before=http->writes;http->retry=0;http->status=423;http->wire=@"pin_locked";Invoke(c,@"locked.pin.verify",Secret(p,c,@"locked.pin.verify"),@"rate_limited");Check(http->writes==before+1);http->status=400;http->wire=@"invalid_pin";Invoke(c,@"locked.pin.verify",Secret(p,c,@"locked.pin.verify"),@"access_denied");http->status=200;http->wire=nil;
 Invoke(c,@"locked.pin.verify",Secret(p,c,@"locked.pin.verify"),nil);Check([[p diagnostics][@"accessGranted"]isEqual:@YES]);Invoke(c,@"locked.access.clear",@{},nil);Check([[p diagnostics][@"accessGranted"]isEqual:@NO]);
 params=@{@"operationId":ID()};r=Invoke(c,@"locked.pin.resetChallenge",params,nil);Check([r[@"completed"]isEqual:@NO]&&[[r description]rangeOfString:@"PRIVATE_RESET_CHALLENGE_CANARY"].location==NSNotFound);NSString*authorization=r[@"authorizationId"],*state=[r[@"returnURL"]componentsSeparatedByString:@"="].lastObject;params=@{@"operationId":ID(),@"authorizationId":authorization,@"confirmDeleteLockedChats":@YES};Invoke(c,@"locked.pin.reset",params,@"login_required");Check(![p acceptResetReturn:@"wrong"authorizationId:authorization context:Ctx(c)network:(id)[[[AReauth alloc]init]autorelease]]);Check([p acceptResetReturn:state authorizationId:authorization context:Ctx(c)network:(id)[[[AReauth alloc]init]autorelease]]);r=Invoke(c,@"locked.pin.reset",params,nil);Check([r[@"resetStatus"]isEqual:@"in_progress"]);Invoke(c,@"locked.reconcile",@{@"operationId":params[@"operationId"]},@"uncertain_outcome");http->hasPIN=NO;http->reset=nil;r=Invoke(c,@"locked.reconcile",@{@"operationId":params[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]);
 http->uncertain=YES;params=@{@"operationId":ID(),@"conversationId":C,@"messageId":M};before=http->writes;Invoke(c,@"conversations.branch",params,@"network_unavailable");Invoke(c,@"conversations.branch",params,@"duplicate_operation");Check(http->writes==before+1);Check([[[http->journal record:params[@"operationId"]scope:http->scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);http->uncertain=NO;
 http->hold=YES;__block NSUInteger delivered=0;id<CGXAPITask>task=[c perform:@"conversations.branch"parameters:@{@"operationId":ID(),@"conversationId":C,@"messageId":M}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;delivered++;Check([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);}];[task cancel];[http resolve];Check(delivered==1);http->hold=NO;
 http->hold=YES;delivered=0;task=[c perform:@"locked.status"parameters:@{}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;delivered++;Check([e.userInfo[@"code"]isEqual:@"stale_context"]);}];[c setContextKey:@"other"];[http resolve];Check(delivered==1);[task cancel];http->hold=NO;[c setContextKey:@"fixture-scope"];Bind(p,c);
 http->malformed=YES;Invoke(c,@"locked.status",@{},@"unknown_wire_shape");http->malformed=NO;
 // A callback can start B; cancelling old A after completion cannot touch B.
 __block id<CGXAPITask>second=nil;__block NSUInteger finished=0;id<CGXAPITask>first=[p execute:@"locked.status"parameters:@{}context:Ctx(c)event:nil completion:^(NSDictionary*v,NSError*e){Check(v&&!e);http->hold=YES;second=[[p execute:@"locked.status"parameters:@{}context:Ctx(c)event:nil completion:^(NSDictionary*w,NSError*f){Check(w&&!f);finished++;}]retain];}];[first cancel];Check([[p diagnostics][@"activeCount"]integerValue]==1);[http resolve];Check(finished==1);[second cancel];[second release];http->hold=NO;
 // Background expiry aborts in-flight protected I/O and old replies cannot revive access.
 http->hasPIN=YES;Invoke(c,@"locked.pin.verify",Secret(p,c,@"locked.pin.verify"),nil);http->hold=YES;__block NSUInteger backgroundDone=0;[c perform:@"locked.conversations.list"parameters:@{@"projectId":P,@"limit":@20,@"cursor":NSNull.null}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;backgroundDone++;Check([e.userInfo[@"code"]isEqual:@"cancelled"]);}];[p setForeground:NO];mono+=61;[p setForeground:YES];[http resolve];Check(backgroundDone==1&&[[p diagnostics][@"accessGranted"]isEqual:@NO]);http->hold=NO;
 // One-use private secret and reset authorizations expire without sending a PIN.
 params=Secret(p,c,@"locked.pin.verify");mono+=301;before=http->writes;Invoke(c,@"locked.pin.verify",params,@"invalid_request");Check(http->writes==before);
 r=Invoke(c,@"locked.pin.resetChallenge",@{@"operationId":ID()},nil);authorization=r[@"authorizationId"];state=[r[@"returnURL"]componentsSeparatedByString:@"="].lastObject;mono+=601;Check(![p acceptResetReturn:state authorizationId:authorization context:Ctx(c)network:(id)[[[AReauth alloc]init]autorelease]]);
 // An expiring private binding cannot dispatch after an asynchronous status preflight.
 params=Secret(p,c,@"locked.pin.verify");http->hold=YES;before=http->writes;__block NSUInteger expired=0;[c perform:@"locked.pin.verify"parameters:params event:nil completion:^(NSDictionary*v,NSError*e){(void)v;expired++;Check([e.userInfo[@"code"]isEqual:@"expired"]&&[e.userInfo[@"dispatch"]isEqual:@"none"]);}];mono+=301;[http resolve];Check(expired==1&&http->writes==before);http->hold=NO;
 // A malformed reply after a write remains uncertain, never an unsent rejection.
 http->malformed=YES;params=@{@"operationId":ID(),@"conversationId":C,@"messageId":M};Invoke(c,@"conversations.branch",params,@"unknown_wire_shape");Check([[[http->journal record:params[@"operationId"]scope:http->scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);http->malformed=NO;
 CGXConversationAccessProvider*disabled=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:[dir stringByAppendingPathComponent:@"disabled"]capabilities:nil error:&error]autorelease];Check(disabled);before=http->requests.count;__block BOOL denied=NO;[disabled execute:@"locked.status"parameters:@{}context:Ctx(c)event:nil completion:^(NSDictionary*v,NSError*e){(void)v;denied=[e.userInfo[@"code"]isEqual:@"capability_unverified"];}];Check(denied&&http->requests.count==before);
 [p execute:@"fixture.unknown"parameters:@{}context:Ctx(c)event:nil completion:^(NSDictionary*v,NSError*e){Check(v&&!e);}];[p didValidate:@"fixture"result:@{}context:Ctx(c)];[p releaseCompletedDraft:@"x"context:Ctx(c)];Check(next->executed&&next->validated&&next->released);
 for(NSDictionary*o in ext[@"operations"]){NSMutableDictionary*q=[[o[@"requestSchema"][@"properties"]mutableCopy]autorelease];(void)q;Check(CGXIsConversationAccessOperation(o[@"id"]));}
 NSMutableURLRequest*badRequest=[[CGXConversationAccessRequest(@"locked.status",@{},@{})mutableCopy]autorelease];badRequest.URL=[NSURL URLWithString:@"https://evil.invalid/backend-api/locked_chats/status"];Check(!CGXConversationAccessAllowsRequest(badRequest));badRequest.URL=[NSURL URLWithString:@"https://chatgpt.com/backend-api/locked_chats/status?extra=true"];Check(!CGXConversationAccessAllowsRequest(badRequest));
 // Closed transport rejects malformed JSON, query, headers, off-origin and wrong-body routes.
 Check([CGXConversationAccessWireError(@{@"detail":@{@"code":@"pin_locked"}})isEqual:@"pin_locked"]);Check([CGXConversationAccessWireError(@{@"error":@{@"error":@{@"error_code":@"invalid_pin"}}})isEqual:@"invalid_pin"]);Check(!CGXConversationAccessWireError(@[@"wrong"]));Check(!CGXDecodeConversationAccess(@"locked.conversations.get",NSNull.null,@{@"conversationId":C},NULL));Check(!CGXDecodeConversationAccess(@"conversations.reportReasons",@{@"reasons":@[@{@"id":@"x",@"cta":@"X"},@{@"id":@"x",@"cta":@"Duplicate"}]},@{},NULL));
 badRequest=[[CGXConversationAccessRequest(@"conversations.branch",@{@"conversationId":C,@"messageId":M},@{})mutableCopy]autorelease];badRequest.HTTPBody=[@"[]"dataUsingEncoding:NSUTF8StringEncoding];Check(!CGXConversationAccessAllowsRequest(badRequest));badRequest.HTTPBody=[@"null"dataUsingEncoding:NSUTF8StringEncoding];Check(!CGXConversationAccessAllowsRequest(badRequest));
 Check(!CGXConversationAccessRequest(@"conversations.report",@{@"conversationId":C,@"reasonId":@"unsafe",@"details":@"",@"additionalFields":@[@"wrong"],@"consentToSendConversation":@YES},@{}));
 // Restarted provider still rejects a previously uncertain UUID without HTTP.
 CGXConversationAccessProvider*restart=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:jd capabilities:caps error:&error]autorelease];Check(restart);Bind(restart,c);before=http->requests.count;__block BOOL duplicate=NO;[restart execute:@"conversations.report"parameters:report context:Ctx(c)event:nil completion:^(NSDictionary*v,NSError*e){(void)v;duplicate=[e.userInfo[@"code"]isEqual:@"duplicate_operation"];}];Check(duplicate&&http->requests.count==before);
 CallbackBoundary(reg,ext,caps,dir);
 ForwardedContext(reg,ext,caps,dir);
 printf("LOCKED_CONVERSATIONS_REPLAY_OK checks=%lu requests=%lu writes=%lu\n",(unsigned long)checks,(unsigned long)(http->requests.count+contextRequests+asyncRequests),(unsigned long)(http->writes+contextWrites+asyncWrites));return 0;
}}
