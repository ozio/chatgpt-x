#import "CGXIncident.h"
#import "CGXChatNativeProvider.h"
#import "CGXInstalledState.h"
#import "CGXChatWebPreparation.h"
#import "CGXChatNativePolicy.h"
#import "CGXChatNativeHTTP.h"
#import "CGXChatUIState.h"
#import "CGXChatRecoveryStore.h"
#import "../api/CGXAPIWebAdapter.h"
#import "../api/CGXAPIOperations.h"
#import "../api/CGXAPIWire.h"
#import "../auth/CGXAuthEngine.h"
#import <dispatch/dispatch.h>
#include <mach/mach_time.h>
static double Clock(void){mach_timebase_info_data_t t;mach_timebase_info(&t);return(double)mach_absolute_time()*t.numer/t.denom/1e9;}
static NSArray*PlanFileIDs(NSDictionary*plan){
 if(!plan)return @[];NSDictionary*last=[plan[@"body"][@"messages"]lastObject];NSMutableSet*expected=[NSMutableSet set];for(NSDictionary*f in last[@"metadata"][@"attachments"])if([f[@"id"]isKindOfClass:NSString.class])[expected addObject:f[@"id"]];
 for(id p in last[@"content"][@"parts"]){if(![p isKindOfClass:NSDictionary.class])continue;NSString*pointer=p[@"asset_pointer"];for(NSString*prefix in @[@"sediment://",@"file-service://"])if([pointer hasPrefix:prefix])[expected addObject:[pointer substringFromIndex:prefix.length]];}return[expected.allObjects sortedArrayUsingSelector:@selector(compare:)];
}
static BOOL PlanFilesMatch(NSArray*identifiers,NSDictionary*conversation,NSString*uid){
 if(!identifiers)return YES;if(![identifiers isKindOfClass:NSArray.class]||identifiers.count>8)return NO;for(id f in identifiers)if(![f isKindOfClass:NSString.class]||![f length]||[f length]>128)return NO;NSSet*expected=[NSSet setWithArray:identifiers];if(!expected.count)return YES;
 NSMutableSet*found=[NSMutableSet set];for(NSDictionary*m in conversation[@"messages"]){if(!CGXCNSameUUID(m[@"id"],uid)||![m[@"role"]isEqual:@"user"])continue;
  for(NSDictionary*p in m[@"parts"]){NSDictionary*d=p[@"data"];if([p[@"kind"]isEqual:@"asset"]&&[d[@"id"]isKindOfClass:NSString.class])[found addObject:d[@"id"]];NSString*pointer=d[@"asset_pointer"];for(NSString*prefix in @[@"sediment://",@"file-service://"])if([pointer hasPrefix:prefix])[found addObject:[pointer substringFromIndex:prefix.length]];}}
 return[expected isSubsetOfSet:found];
}
@class CGXChatNativeTask;
@interface CGXChatNativeProvider(){
 CGXAPIWebAdapter*_adapter;id<CGXChatPreparation>_preparation;NSString*_roots;CGXAPIOperations*_journal;CGXChatRecoveryStore*_recovery;NSDictionary*_snapshot;
 NSTimer*_timer;NSString*_pageKey,*_UA,*_model,*_blocked,*_phase,*_issue;
 NSUInteger _credentialGeneration,_generation,_workers,_reuses,_prepares,_sends,_readbacks,_requests,_sequence;
 BOOL _reconcilingOnly,_journalCompleted,_modelLoading,_ownerChecked,_preparing,_dispatched,_terminal,_finishedAssistantText;
 NSString*_readbackIssue,*_assistantText,*_conversationTitle;NSArray*_messageParts;
 BOOL _recoveringPartial,_readInFlight,_awaitingTool;NSUInteger _toolReads;double _toolDeadline;NSUInteger _recoveryAttempts;double _recoveryDeadline,_nextReadbackAt;
 double _recoverySavedAt;BOOL _recoveryDirty;NSTimer*_recoveryFlush;
 double _began;NSMutableDictionary*_timings;
 NSDictionary*_parameters,*_context,*_plan,*_nextPlan,*_planMessage;NSDictionary*(^_readContextSource)(void);NSString*_nonce,*_cid,*_uid,*_aid,*_persistedIdentity;
 CGXAPIReply _reply;CGXAPIEvent _event;CGXChatNativeTask*_task,*_networkTask;id<CGXAPITask>_readTask,_modelTask;
}
- (void)cancelGeneration:(NSUInteger)generation;
- (void)stopRecoveryForGeneration:(NSUInteger)generation;
@end
@interface CGXChatNativeTask:NSObject<CGXAPITask>{@public CGXChatNativeProvider*owner;NSUInteger generation;BOOL stopped;}
- (BOOL)cancelled;
- (void)cancelForUserStop;
- (void)prepareForUserStop;
@end
@implementation CGXChatNativeTask
- (void)cancel{@synchronized(self){stopped=YES;}if(owner)[owner cancelGeneration:generation];}
- (BOOL)cancelled{@synchronized(self){return stopped;}}
- (void)prepareForUserStop{[owner stopRecoveryForGeneration:generation];}
- (void)cancelForUserStop{[self prepareForUserStop];[self cancel];}
@end
@implementation CGXChatNativeProvider
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter hostView:(UIView*)host roots:(NSString*)roots{
 NSString*dir=[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0]stringByAppendingPathComponent:CGXChatRecoveryDirectory];return[self initWithAdapter:adapter hostView:host roots:roots recoveryDirectory:dir];
}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter hostView:(UIView*)host roots:(NSString*)roots recoveryDirectory:(NSString*)directory{
 return[self initWithAdapter:adapter preparation:[[[CGXChatWebPreparation alloc]initWithHostView:host]autorelease]roots:roots recoveryDirectory:directory];
}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter preparation:(id<CGXChatPreparation>)preparation roots:(NSString*)roots recoveryDirectory:(NSString*)directory{
 if((self=[super init])){_adapter=[adapter retain];_preparation=[preparation retain];_roots=[roots copy];NSString*dir=[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0]stringByAppendingPathComponent:@"ChatGPTXWebOps-v1"];_journal=[[CGXAPIOperations alloc]initWithDirectory:dir error:NULL];_recovery=[[CGXChatRecoveryStore alloc]initWithDirectory:directory];if(!adapter||!preparation||!_journal||!_recovery){[self release];return nil;}[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(memoryWarning:)name:UIApplicationDidReceiveMemoryWarningNotification object:nil];[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(flushRecoveryNow:)name:UIApplicationDidEnterBackgroundNotification object:nil];[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(flushRecoveryNow:)name:UIApplicationWillTerminateNotification object:nil];}return self;
}
// The answer as it grows: written at most once a second and off the main thread (a write with two
// fsyncs used to cost ~23 ms of main thread per stream event on an iPhone 5). A crash loses at most
// the last second of text; identity, the dispatch, the finish and backgrounding still write at once.
- (BOOL)saveRecoveryGrowing{
 if(_plan||!_snapshot)return YES;if([_recovery takeLaterFailure])return NO;
 if(Clock()-_recoverySavedAt<1.0){_recoveryDirty=YES;if(!_recoveryFlush)_recoveryFlush=[[NSTimer scheduledTimerWithTimeInterval:1.0 target:self selector:@selector(flushRecovery:)userInfo:nil repeats:NO]retain];return YES;}
 _recoveryDirty=NO;_recoverySavedAt=Clock();NSDictionary*s=[self recoverySnapshotCompleted:NO];[_recovery saveLater:s];[_snapshot release];_snapshot=[s copy];return YES;
}
- (void)flushRecovery:(NSTimer*)t{(void)t;[_recoveryFlush release];_recoveryFlush=nil;if(_recoveryDirty&&_snapshot&&!_terminal){_recoveryDirty=NO;_recoverySavedAt=Clock();[_recovery saveLater:[self recoverySnapshotCompleted:NO]];}}
- (void)flushRecoveryNow:(NSNotification*)n{(void)n;if(_recoveryDirty&&_snapshot&&!_terminal)[self saveRecoveryCompleted:NO];}
- (NSDictionary*)recoverySnapshotCompleted:(BOOL)completed{NSMutableDictionary*s=[[_snapshot mutableCopy]autorelease];s[@"conversationId"]=_cid?:(id)NSNull.null;s[@"userMessageId"]=_uid;s[@"assistantMessageId"]=_aid?:(id)NSNull.null;s[@"text"]=_assistantText?:@"";s[@"finished"]=@(_finishedAssistantText);s[@"completed"]=@(completed);s[@"updatedAt"]=@([[NSDate date]timeIntervalSince1970]);if(completed)s[@"autoResume"]=@NO;return s;}
- (BOOL)saveRecoveryCompleted:(BOOL)completed{
 [_recoveryFlush invalidate];[_recoveryFlush release];_recoveryFlush=nil;_recoveryDirty=NO;_recoverySavedAt=Clock();
 if(_plan||!_snapshot)return YES;if([_recovery takeLaterFailure])return NO;NSMutableDictionary*s=[[_snapshot mutableCopy]autorelease];s[@"conversationId"]=_cid?:(id)NSNull.null;s[@"userMessageId"]=_uid;s[@"assistantMessageId"]=_aid?:(id)NSNull.null;s[@"text"]=_assistantText?:@"";s[@"finished"]=@(_finishedAssistantText);s[@"completed"]=@(completed);s[@"updatedAt"]=@([[NSDate date]timeIntervalSince1970]);if(completed)s[@"autoResume"]=@NO;
 if(![_recovery save:s])return NO;[_snapshot release];_snapshot=[s copy];return YES;
}
- (NSDictionary*)recoverySnapshotForConversation:(NSString*)identifier{
 NSString*scope=_adapter.contextKey;NSDictionary*s=[_recovery latestForScope:scope conversation:identifier];if(!s)return nil;NSDictionary*r=[_journal record:s[@"operationId"]scope:scope error:NULL];if(!r||[r[@"state"]isEqual:@"rejected"])return nil;
 NSString*hash=r[@"request"][@"textSHA256"];if(hash&&![hash isEqual:CGXCNHash(s[@"request"][@"text"])])return nil;
 NSDictionary*m=r[@"result"]?:r[@"metadata"];for(NSString*k in @[@"conversationId",@"userMessageId",@"assistantMessageId"])if(CGXNativeUUIDIsValid(m[k])&&!CGXCNSameUUID(m[k],s[k]))return nil;return s;
}
- (void)clearRecoveryForCurrentAccount{[self deactivate];[_recovery clearScope:_adapter.contextKey];}
- (void)stopRecoveryForGeneration:(NSUInteger)generation{
 if(generation!=_generation||!_snapshot)return;NSMutableDictionary*s=[[_snapshot mutableCopy]autorelease];s[@"autoResume"]=@NO;[_snapshot release];_snapshot=[s copy];[self saveRecoveryCompleted:NO];
}
- (BOOL)contextCurrent{return _pageKey.length&&[_pageKey isEqual:_adapter.contextKey]&&_credentialGeneration==_adapter.credentialGeneration;}
- (BOOL)current{return _reply&&!_terminal&&[self contextCurrent]&&[_context[@"key"]isEqual:_pageKey];}
- (void)phase:(NSString*)p{[_phase release];_phase=[p copy];}
- (void)mark:(NSString*)name{if(_timings&&!_timings[name])_timings[name]=@((Clock()-_began)*1000);}
- (NSDictionary*)receipt:(NSString*)state persisted:(BOOL)saved{return @{@"operationId":_parameters[@"operationId"],@"state":state,@"conversationId":_cid?:(id)NSNull.null,@"userMessageId":_uid?:(id)NSNull.null,@"assistantMessageId":_aid?:(id)NSNull.null,@"persisted":@(saved)};}
- (void)emit:(NSString*)state{if(_event&&[self current]){CGXAPIEvent event=[[_event copy]autorelease];event(@{@"name":@"state",@"payload":[self receipt:state persisted:NO]});}}
- (BOOL)persistUncertain{
 if(_journalCompleted)return YES;
 NSString*identity=[NSString stringWithFormat:@"%@|%@|%@",_cid?:@"",_uid?:@"",_aid?:@""];if([identity isEqual:_persistedIdentity])return YES;
 if(![_journal finish:_parameters[@"operationId"]scope:_context[@"key"]state:@"uncertain"metadata:[self receipt:@"uncertain"persisted:NO]error:NULL])return NO;[_persistedIdentity release];_persistedIdentity=[identity copy];return YES;
}
- (void)stopTimer{[_timer invalidate];[_timer release];_timer=nil;}
- (NSDictionary*)preparationContext{return _pageKey?@{@"key":_pageKey,@"generation":@(_credentialGeneration)}:nil;}
- (void)releasePage{[self stopTimer];[_preparation deactivate];[_UA release];_UA=nil;}
- (void)park{[self stopTimer];[_preparation endAttempt:_nonce context:[self preparationContext]reuseDocument:YES];}
- (void)memoryWarning:(NSNotification*)n{(void)n;if(!_reply)[self releasePage];}
- (void)blockIssue:(NSString*)code{if(CGXCNBlocksGeneration(code)){[_blocked release];_blocked=[code copy];}}
- (void)finish:(NSDictionary*)result error:(NSError*)error{
 if(!_reply||_terminal)return;_terminal=YES;[self blockIssue:error.userInfo[@"code"]];
 if(error&&!error.userInfo[@"stage"])error=CGXAPIErrorWithStage(error,
   _reconcilingOnly||_readInFlight||[_phase isEqual:@"reconciling"]?@"H1":_dispatched?@"S1":@"P1");
 if(_snapshot){NSString*code=error.userInfo[@"code"];if([@[@"not_authenticated",@"access_denied",@"service_challenge",@"rate_limited",@"owner_mismatch",@"stale_context",@"invalid_response"]containsObject:code]){NSMutableDictionary*s=[[_snapshot mutableCopy]autorelease];s[@"autoResume"]=@NO;[_snapshot release];_snapshot=[s copy];}
  if(![self saveRecoveryCompleted:!error&&[result[@"state"]isEqual:@"completed"]]){error=CGXAPIError(@"storage_failure",_dispatched?@"possible":@"none");result=nil;}}
 if(error){if(_dispatched)[self persistUncertain];else[_journal finish:_parameters[@"operationId"]scope:_context[@"key"]state:@"rejected"metadata:@{}error:NULL];}
 NSDictionary*planResult=_plan&&result?@{@"receipt":result,@"streamComplete":_timings[@"streamComplete"]?:@NO,@"assistant":_planMessage?:@{}}:nil;CGXAPIReply reply=[[_reply copy]autorelease];[_reply release];_reply=nil;[_event release];_event=nil;_task->owner=nil;[_task release];_task=nil;[_networkTask cancel];[_networkTask release];_networkTask=nil;[_readTask cancel];[_readTask release];_readTask=nil;
 [self mark:@"finishedMs"];[self phase:error?@"failed":result[@"state"]?:@"uncertain"];[_issue release];_issue=[(error.userInfo[@"code"]?:@"")copy];if(!error&&[result[@"state"]isEqual:@"completed"])[self park];else[self releasePage];
 [_snapshot release];_snapshot=nil;[_readbackIssue release];_readbackIssue=nil;[_assistantText release];_assistantText=nil;[_conversationTitle release];_conversationTitle=nil;[_messageParts release];_messageParts=nil;_recoveringPartial=_readInFlight=_awaitingTool=NO;_toolReads=0;_nextReadbackAt=-1;[_plan release];_plan=nil;[_planMessage release];_planMessage=nil;[_parameters release];_parameters=nil;[_context release];_context=nil;[_nonce release];_nonce=nil;[_cid release];_cid=nil;[_uid release];_uid=nil;[_aid release];_aid=nil;[_persistedIdentity release];_persistedIdentity=nil;_preparing=NO;
 reply(planResult?:result,error);[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatTransportChanged"object:self];
}
- (void)cancelGeneration:(NSUInteger)generation{if(generation==_generation&&_reply)[self finish:nil error:CGXAPIError(@"cancelled",_dispatched?@"possible":@"none")];}
- (void)deactivate{
 if(_reply)[self finish:nil error:CGXAPIError(@"cancelled",_dispatched?@"possible":@"none")];[self releasePage];[_modelTask cancel];[_modelTask release];_modelTask=nil;_modelLoading=NO;[_model release];_model=nil;[_pageKey release];_pageKey=nil;
}
- (void)loadModel{
 if(_model||_modelLoading||_blocked||![self contextCurrent])return;
 NSDictionary*ctx=_context?:(_readContextSource?_readContextSource():[self preparationContext]);
 if(![ctx isKindOfClass:NSDictionary.class]||![ctx[@"key"]isEqual:_pageKey]||![ctx[@"generation"]isKindOfClass:NSNumber.class]||![ctx[@"generation"]unsignedIntegerValue])return;
 ctx=[[ctx copy]autorelease];_modelLoading=YES;NSString*key=[[_pageKey copy]autorelease];NSUInteger generation=_credentialGeneration;__block BOOL finished=NO;
 id<CGXAPITask>task=[_adapter execute:@"models.list"parameters:@{}context:ctx event:nil completion:^(NSDictionary*r,NSError*e){
  finished=YES;if(![self contextCurrent]||![key isEqual:_pageKey]||generation!=_credentialGeneration)return;_modelLoading=NO;[_modelTask release];_modelTask=nil;
  NSString *issue=e.userInfo[@"code"];
  [self blockIssue:issue];
  NSString *choice=nil;
  if(!e)for(NSDictionary *m in r[@"items"])if([m[@"id"]isEqual:r[@"selectedModelId"]]){choice=m[@"id"];break;}
  if(choice.length){[_model release];_model=[choice copy];}
  // A late prefetch must neither cancel nor restart an independent plan.
  if(!_reply||_reconcilingOnly||!CGXCNModelLoadRequired(_plan,issue))return;
  if(e||!choice.length){
   NSError *problem=CGXAPIError(issue?:@"unknown_wire_shape",_dispatched?@"possible":@"none");
   [self finish:nil error:CGXAPIErrorWithStage(problem,e||![r[@"items"]count]?@"M1":@"M2")];
   return;
  }
  [self advance];
 }];if(!finished)_modelTask=[task retain];
}
- (void)setReadContextSource:(NSDictionary*(^)(void))source{[_readContextSource release];_readContextSource=[source copy];}
- (void)prepareConversation:(NSString*)identifier{
 (void)identifier;if(!NSThread.isMainThread||_reply)return;NSString*key=_adapter.contextKey;if(!key.length)return;
 BOOL same=[self contextCurrent];if(!same){[self deactivate];_pageKey=[key copy];_credentialGeneration=_adapter.credentialGeneration;[_blocked release];_blocked=nil;}
 _prepares++;if(_blocked)return;[self loadModel];[_preparation prepareForContext:[self preparationContext]];
}
- (void)request:(NSString*)path body:(NSDictionary*)body headers:(NSDictionary*)headers stream:(BOOL)stream completion:(void(^)(NSDictionary*))completion{
 if(![self current]||_networkTask){[self finish:nil error:CGXAPIError(@"stale_context",_dispatched?@"possible":@"none")];return;}
 NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://chatgpt.com"stringByAppendingString:path]]];r.HTTPMethod=body?@"POST":@"GET";r.HTTPBody=body?[NSJSONSerialization dataWithJSONObject:body options:0 error:NULL]:nil;
 [r setValue:_UA forHTTPHeaderField:@"User-Agent"];[r setValue:stream?@"text/event-stream":@"application/json"forHTTPHeaderField:@"Accept"];[r setValue:@"identity"forHTTPHeaderField:@"Accept-Encoding"];
 if(body){[r setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];[r setValue:@"https://chatgpt.com"forHTTPHeaderField:@"Origin"];[r setValue:@"https://chatgpt.com/robots.txt"forHTTPHeaderField:@"Referer"];}for(NSString*k in headers)[r setValue:headers[k]forHTTPHeaderField:k];
 NSURLRequest*authorized=[_adapter authorizeChatRequest:r expectedKey:_context[@"key"]];if(!authorized){[self finish:nil error:CGXAPIError(@"not_authenticated",_dispatched?@"possible":@"none")];return;}
 NSString*step=stream?@"send":[path isEqual:@"/backend-api/me"]?@"owner":@"requirements";double dispatched=(Clock()-_began)*1000;
 CGXIncidentTransport(_parameters[@"operationId"],nil,step);
 CGXChatNativeTask*task=[[[CGXChatNativeTask alloc]init]autorelease];_networkTask=[task retain];NSUInteger generation=_generation;double operationBegan=_began;_workers++;_requests++;
 dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{NSAutoreleasePool*pool=[NSAutoreleasePool new];NSMutableArray*consumerRows=[NSMutableArray array];__block BOOL consumerTruncated=NO;NSDictionary*raw=CGXChatNativeHTTP(authorized,_roots,stream,^BOOL{return task.cancelled;},^BOOL(NSArray*events){
  double queued=Clock();__block double entered=0,left=0;__block BOOL accepted=NO;dispatch_sync(dispatch_get_main_queue(),^{entered=Clock();if(generation==_generation&&[self current]&&!task.cancelled){[self wireEvents:events];accepted=[self current]&&!task.cancelled;}left=Clock();});double returned=Clock();
  if(consumerRows.count<128)[consumerRows addObject:@[@((queued-operationBegan)*1000),@((entered-operationBegan)*1000),@((left-operationBegan)*1000),@((returned-operationBegan)*1000),@(events.count)]];else consumerTruncated=YES;return accepted;
 });
 NSMutableDictionary*result=[[raw mutableCopy]autorelease];if(stream){NSMutableDictionary*metrics=[NSMutableDictionary dictionaryWithDictionary:raw[@"metrics"]?:@{}];metrics[@"consumerTiming"]=@{@"originMonotonic":@(operationBegan),@"rows":consumerRows,@"truncated":@(consumerTruncated)};result[@"metrics"]=metrics;}
 dispatch_async(dispatch_get_main_queue(),^{_workers--;if(generation!=_generation||!_reply||_terminal)return;[_networkTask release];_networkTask=nil;
  if(![self current]){[self finish:nil error:CGXAPIError(@"stale_context",_dispatched?@"possible":@"none")];return;}
  NSMutableDictionary*metrics=[NSMutableDictionary dictionaryWithDictionary:result[@"metrics"]?:@{}];metrics[@"dispatchedMs"]=@(dispatched);metrics[@"mainReturnedMs"]=@((Clock()-_began)*1000);if(!_timings[@"requests"])_timings[@"requests"]=[NSMutableDictionary dictionary];_timings[@"requests"][step]=metrics;
  CGXIncidentTransport(_parameters[@"operationId"],metrics,step);
  if(![_adapter acceptChatCookies:result[@"setCookies"]expectedKey:_pageKey generation:_credentialGeneration]){[self finish:nil error:CGXAPIError(@"storage_failure",_dispatched?@"possible":@"none")];return;}
  metrics[@"cookiesCommittedMs"]=@((Clock()-_began)*1000);
  if(!stream&&result[@"issue"]){[self finish:nil error:CGXAPIError(result[@"issue"],@"none")];return;}completion(result);
 });[pool drain];});
}
- (void)advance{
 if(_reconcilingOnly||![self current])return;NSDictionary*pc=[self preparationContext];if(![_preparation isReadyForContext:pc]){[_preparation prepareForContext:pc];NSString*issue=[_preparation diagnostics][@"issue"];if(issue.length)[self finish:nil error:CGXAPIError(issue,@"none")];return;}
 NSString*agent=[_preparation userAgentForContext:pc];if(![agent isEqual:_UA]){[_UA release];_UA=[agent copy];}
 if(!_ownerChecked){
  if(_networkTask)return;NSTimeInterval age=[_adapter recentChatOwnerValidationAgeForKey:_pageKey generation:_credentialGeneration];_timings[@"ownerValidationTTLms"]=@60000;_timings[@"ownerValidationReused"]=@(age>=0);
  if(age>=0){_timings[@"ownerValidationAgeMs"]=@(age*1000);_ownerChecked=YES;[self mark:@"ownerReadyMs"];}
  else{[self phase:@"authorizing"];[self request:@"/backend-api/me"body:nil headers:nil stream:NO completion:^(NSDictionary*r){if(![_adapter recordChatOwnerValidation:r[@"json"][@"id"]expectedKey:_pageKey generation:_credentialGeneration]){[self finish:nil error:CGXAPIError(@"owner_mismatch",@"none")];return;}_ownerChecked=YES;[self mark:@"ownerReadyMs"];[self advance];}];return;}
 }
 if(!_model&&CGXCNModelLoadRequired(_plan,nil)){[self loadModel];return;}if(_preparing)return;_preparing=YES;[self mark:@"sentinelBeginMs"];_timings[@"documentLoadMs"]=[_preparation diagnostics][@"pageLoadMs"]?:@0;[self mark:@"contextReadyMs"];
 if(![_preparation beginAttempt:_nonce context:pc]){[self finish:nil error:CGXAPIError(@"capability_unavailable",@"none")];return;}[self phase:@"preparing_sentinel"];
}
- (void)tick:(NSTimer*)t{
 (void)t;if(![self current]){if(_reply)[self finish:nil error:CGXAPIError(@"stale_context",_dispatched?@"possible":@"none")];return;}if(_awaitingTool){if(!_readInFlight&&_nextReadbackAt>=0&&Clock()>=_nextReadbackAt){_nextReadbackAt=-1;[self readback];}return;}if(!_recoveringPartial&&Clock()-_began>240){[self finish:nil error:CGXAPIError(@"timeout",_dispatched?@"possible":@"none")];return;} // recovery has its own deadline
 if(_recoveringPartial){if(Clock()>=_recoveryDeadline){_timings[@"recoveryDeadlineExpired"]=@YES;[self finish:nil error:CGXAPIError(_readbackIssue,@"possible")];return;}if(!_readInFlight&&_nextReadbackAt>=0&&Clock()>=_nextReadbackAt){_nextReadbackAt=-1;[self readback];}return;}
 if(!_preparing&&!_dispatched&&!_networkTask)[self advance];if(![self current]||!_preparing||_networkTask)return;
 NSDictionary*s=[_preparation pollAttempt:_nonce context:[self preparationContext]];
 if(![s isKindOfClass:NSDictionary.class]){[self finish:nil error:CGXAPIError(@"invalid_response",@"none")];return;}
 for(NSString*k in @[@"resourceCount",@"chatBootstrapResources",@"computeMs",@"proofRequired",@"vmRequired",@"prepareKeyMs",@"requirementsWaitMs",@"readyWaitMs"])if([s[k]isKindOfClass:NSNumber.class])_timings[k]=s[k];
 if([s[@"phase"]isEqual:@"failed"]){[self finish:nil error:CGXAPIError(s[@"issue"]?:@"invalid_response",@"none")];return;}
 if([s[@"phase"]isEqual:@"requirements"]){[self mark:@"prepareKeyObservedMs"];id p=s[@"p"];if(![p isKindOfClass:NSString.class]||![p length]||[p length]>32768){[self finish:nil error:CGXAPIError(@"invalid_response",@"none")];return;}
  [self request:@"/backend-api/sentinel/chat-requirements/prepare"body:@{@"p":p}headers:nil stream:NO completion:^(NSDictionary*r){[self mark:@"requirementsReadyMs"];if(![_preparation supplyRequirements:r[@"json"]attempt:_nonce context:[self preparationContext]])[self finish:nil error:CGXAPIError(@"service_challenge",@"none")];else[self mark:@"requirementsSuppliedMs"];}];
 }else if([s[@"phase"]isEqual:@"ready"]){NSDictionary*h=CGXCNHeaders(s[@"headers"]);_preparing=NO;if(!h){[self finish:nil error:CGXAPIError(@"invalid_response",@"none")];return;}[self mark:@"integrityReadyMs"];[self send:h];}
}
- (void)emitMessage {
 if(!_event||!_aid||!_cid)return;
 NSMutableDictionary *p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":_parameters[@"operationId"],@"conversationId":_cid,@"messageId":_aid,@"text":_assistantText?:@"",@"finished":@(_finishedAssistantText)}];
 if(_messageParts)p[@"parts"]=_messageParts;if(_conversationTitle)p[@"conversationTitle"]=_conversationTitle;
 p[@"sequence"]=@(++_sequence);
 CGXAPIEvent cb=[[_event copy]autorelease];cb(@{@"name":@"message",@"payload":p});
}
- (void)wireEvents:(NSArray*)events{
 for(NSDictionary*e in events){if(![self current])return;NSString*t=e[@"type"];
  if([t isEqual:@"identity"]){if(!CGXNativeUUIDIsValid(e[@"conversationId"])||(_cid&&!CGXCNSameUUID(_cid,e[@"conversationId"]))){[self finish:nil error:CGXAPIError(@"invalid_response",@"possible")];return;}if(!_cid)_cid=[e[@"conversationId"]copy];if(![self persistUncertain]||![self saveRecoveryCompleted:NO]){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}[self emit:@"streaming"];}
  else if([t isEqual:@"title"]){if(!CGXNativeUUIDIsValid(e[@"conversationId"])||(_cid&&!CGXCNSameUUID(_cid,e[@"conversationId"]))){[self finish:nil error:CGXAPIError(@"invalid_response",@"possible")];return;}if(!_cid)_cid=[e[@"conversationId"]copy];[_conversationTitle release];_conversationTitle=[e[@"title"]copy];[self emitMessage];}
  else if([t isEqual:@"messageSnapshot"]&&[e[@"message"][@"role"]isEqual:@"assistant"]){
   NSDictionary *m=e[@"message"];
   BOOL allowReplacement=_plan&&![_plan[@"temporary"]boolValue];
   if(!CGXNativeUUIDIsValid(_cid)||!CGXCNApplyAssistantSnapshot(m,allowReplacement,&_aid,&_assistantText,&_finishedAssistantText)){
    [self finish:nil error:CGXAPIError(@"invalid_response",@"possible")];return;
   }
   if(_plan){[_planMessage release];_planMessage=[m copy];}
   if(_assistantText.length)[self mark:@"firstAssistantTextMs"];
   if(![self persistUncertain]||![self saveRecoveryGrowing]){
    [self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;
   }
   if(m[@"parts"]){[_messageParts release];_messageParts=[m[@"parts"]copy];}
   [self emitMessage];
  }
  else if([t isEqual:@"status"]&&[e[@"status"]isEqual:@"in_progress"]&&_event){CGXAPIEvent cb=[[_event copy]autorelease];NSMutableDictionary*payload=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":_parameters[@"operationId"],@"phase":e[@"phase"]?:(_assistantText.length?@"writing":@"thinking"),@"label":e[@"label"]?:@"",@"sequence":@(++_sequence)}];if([e[@"runs"]isKindOfClass:NSArray.class])payload[@"runs"]=e[@"runs"]; // the turn's visible code runs, shown while it streams
   cb(@{@"name":@"status",@"payload":payload});}
  if([self current]&&![self persistUncertain]){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}
 }
}
- (void)send:(NSDictionary*)headers{
 if(_dispatched||![self current])return;NSDictionary*body=_plan?_plan[@"body"]:CGXCNBody(_parameters[@"text"],_uid,_parameters[@"parentMessageId"],_cid,_model);if(!body){[self finish:nil error:CGXAPIError(@"invalid_request",@"none")];return;}
 if(!_plan){_snapshot=[@{@"schema":@1,@"scope":_context[@"key"],@"operationId":_parameters[@"operationId"],@"request":_parameters,@"conversationId":_cid?:(id)NSNull.null,@"userMessageId":_uid,@"assistantMessageId":NSNull.null,@"text":@"",@"finished":@NO,@"completed":@NO,@"autoResume":@YES,@"updatedAt":@([[NSDate date]timeIntervalSince1970])}copy];}
 if(![self persistUncertain]||![self saveRecoveryCompleted:NO]){[self finish:nil error:CGXAPIError(@"storage_failure",@"none")];return;}_dispatched=YES;_sends++;[self mark:@"nativeDispatchMs"];[self phase:@"streaming"];[self emit:@"dispatching"];if(![self current])return;
 [self request:@"/backend-api/f/conversation"body:body headers:headers stream:YES completion:^(NSDictionary*r){
  NSDictionary*m=r[@"metrics"];double origin=([m[@"startedMonotonic"]doubleValue]-_began)*1000;_timings[@"nativeTransportStartMs"]=@(origin);if(m[@"headersMs"])_timings[@"sseHeadersMs"]=@(origin+[m[@"headersMs"]doubleValue]);_timings[@"transport"]=m;_timings[@"streamComplete"]=r[@"streamComplete"]?:@NO;
  if(r[@"issue"]){
   // Recover only by reading history, never by another generation. Finished
   // text keeps its one-read policy; partial text has a bounded serial budget.
   NSUInteger reads=CGXCNInterruptedReads(r[@"issue"],_plan!=nil,_cid,_aid,_assistantText.length,_finishedAssistantText);
   if(reads){
    [_readbackIssue release];_readbackIssue=[r[@"issue"]copy];_recoveringPartial=reads>1;_recoveryAttempts=0;_recoveryDeadline=Clock()+90;_nextReadbackAt=-1;_timings[@"recoveryIssue"]=_readbackIssue;_timings[@"recoveryPartial"]=@(_recoveringPartial);_timings[@"recoveryInitialCharacters"]=@(_assistantText.length);_timings[@"recoveryMaxReads"]=@(reads);_timings[@"recoveryWindowMs"]=@(_recoveringPartial?90000:0);_timings[@"recoveryReadbackConfirmed"]=@NO;NSUInteger generation=_generation;[self phase:@"reconciling"];[self emit:@"reconciling"];if(generation==_generation&&[self current])[self readback];return;
   }[self finish:nil error:CGXAPIError(r[@"issue"],@"possible")];return;
  }
  if(![r[@"streamComplete"]boolValue]||!CGXNativeUUIDIsValid(_cid)||(!CGXNativeUUIDIsValid(_aid)&&[_plan[@"temporary"]boolValue])){[self finish:nil error:CGXAPIError(@"uncertain_outcome",@"possible")];return;}
  // A tool turn (an image being made) streams no visible assistant message: its answer is
  // written to history when the tool ends. Read history until it is there, within a deadline.
  if(!CGXNativeUUIDIsValid(_aid)){[self mark:@"streamCompleteMs"];_awaitingTool=YES;_toolReads=0;_toolDeadline=Clock()+240;_nextReadbackAt=-1;_timings[@"awaitingToolAnswer"]=@YES;[self phase:@"reconciling"];[self emit:@"reconciling"];if(_event&&[self current]){CGXAPIEvent event=[[_event copy]autorelease];event(@{@"name":@"status",@"payload":@{@"operationId":_parameters[@"operationId"],@"phase":@"making_image",@"label":@"",@"sequence":@(++_sequence)}});}if([self current])[self readback];return;}
  [self mark:@"streamCompleteMs"];if([_plan[@"temporary"]boolValue]){NSDictionary*receipt=[self receipt:@"completed"persisted:NO];if(![_journal finish:_parameters[@"operationId"]scope:_context[@"key"]state:@"completed"metadata:receipt error:NULL]){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}[self finish:receipt error:nil];return;}[self phase:@"reconciling"];[self emit:@"reconciling"];if([self current])[self readback];
 }];
}
- (NSTimeInterval)recoveryRetryDelay:(NSUInteger)attempt{return CGXCNRecoveryDelay(attempt);}
- (BOOL)waitForRecovery{
 if(!_recoveringPartial||_readInFlight)return NO;NSTimeInterval delay=[self recoveryRetryDelay:_recoveryAttempts];
 if(_recoveryAttempts>=6||delay<0||Clock()+delay>=_recoveryDeadline){_timings[@"recoveryBudgetExhausted"]=@YES;return NO;}
 _nextReadbackAt=Clock()+delay;_timings[@"recoveryNextDelayMs"]=@(delay*1000);NSUInteger generation=_generation;[self phase:@"reconciling"];[self emit:@"reconciling"];if(generation==_generation&&_reply&&!_terminal&&![self current])[self finish:nil error:CGXAPIError(@"stale_context",@"possible")];return YES;
}
- (void)readback{
 if(_readInFlight)return;if(!CGXNativeUUIDIsValid(_cid)){[self finish:[self receipt:@"uncertain"persisted:NO]error:nil];return;}
 if(_recoveringPartial&&(_recoveryAttempts>=6||Clock()>=_recoveryDeadline)){_timings[@"recoveryBudgetExhausted"]=@YES;[self finish:nil error:CGXAPIError(_readbackIssue,@"possible")];return;}
 CGXIncidentHistory(_parameters[@"operationId"]);
 _readbacks++;_readInFlight=YES;if(_readbackIssue)_timings[@"recoveryReadbackAttempts"]=@(++_recoveryAttempts);NSUInteger generation=_generation;__block BOOL finished=NO;
 id<CGXAPITask>task=[_adapter execute:@"history.get"parameters:@{@"conversationId":_cid}context:_context event:nil completion:^(NSDictionary*c,NSError*e){
  finished=YES;if(generation!=_generation||!_reply||_terminal)return;_readInFlight=NO;[_readTask release];_readTask=nil;if(![self current]){[self finish:nil error:CGXAPIError(@"stale_context",@"possible")];return;}
  if(e){NSString*code=CGXAPIError(e.userInfo[@"code"],@"possible").userInfo[@"code"];if(_readbackIssue){_timings[@"recoveryReadbackIssue"]=code;if(_recoveringPartial&&[@[@"network_unavailable",@"timeout",@"upstream_error",@"not_found"]containsObject:code]&&[self waitForRecovery])return;if(![@[@"rate_limited",@"not_authenticated",@"access_denied",@"service_challenge",@"stale_context",@"owner_mismatch",@"cancelled"]containsObject:code])code=_readbackIssue;}[self finish:nil error:CGXAPIError(code,@"possible")];return;}
  if(_recoveringPartial){NSError*storage=nil;NSDictionary*record=[_journal record:_parameters[@"operationId"]scope:_context[@"key"]error:&storage];if(!record||storage){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}NSDictionary*m=record?CGXCNRecoveryMessage(c,_cid,_uid,_aid,(record[@"request"][@"textSHA256"]?:CGXCNHash(_snapshot[@"request"][@"text"]))):nil;NSString*next=m[@"text"];
   // A finished, identity-bound history snapshot is canonical. The server may
   // escape Markdown differently from SSE; only unfinished progress needs a prefix.
   BOOL extends=m&&((next.length&&([m[@"finished"]isEqual:@YES]||[next hasPrefix:_assistantText?:@""]))||(!next.length&&[m[@"finished"]isEqual:@YES]&&[m[@"parts"]count]>0)); // a finished answer that is only a picture is whole
   if(extends&&([m[@"finished"]isEqual:@YES]||next.length>_assistantText.length)){_timings[@"recoveryRecoveredCharacters"]=@(next.length);[self wireEvents:@[@{@"type":@"messageSnapshot",@"message":m}]];if(generation!=_generation||!_reply||_terminal)return;if(![self current]){[self finish:nil error:CGXAPIError(@"stale_context",@"possible")];return;}}
   if(!extends||![m[@"finished"]isEqual:@YES]){if([self waitForRecovery])return;[self finish:nil error:CGXAPIError(_readbackIssue,@"possible")];return;}
  }
  NSError*storage=nil;NSDictionary*record=[_journal record:_parameters[@"operationId"]scope:_context[@"key"]error:&storage];NSDictionary*request=record[@"request"];NSString*hash=request[@"textSHA256"]?:CGXCNHash(_snapshot[@"request"][@"text"]);BOOL canonical=_awaitingTool||(_plan&&![_plan[@"temporary"]boolValue])||(_reconcilingOnly&&([request[@"planReadback"]isEqual:@YES]||(!request[@"planReadback"]&&[request[@"expectedFiles"]count]>0)));NSString*aid=record?(canonical?CGXCNPlanReadback(c,_cid,_uid,hash):CGXCNReadback(c,_cid,_uid,_aid,hash)):nil;if(aid&&!PlanFilesMatch(record[@"request"][@"expectedFiles"],c,_uid))aid=nil;if(!aid&&_awaitingTool&&record&&!storage){NSTimeInterval delay=CGXCNToolAnswerDelay(_toolReads++);_timings[@"toolAnswerReads"]=@(_toolReads);if(Clock()+delay<_toolDeadline){_nextReadbackAt=Clock()+delay;return;}_timings[@"toolAnswerDeadlineExpired"]=@YES;}if(!aid){if(_readbackIssue)[self finish:nil error:CGXAPIError(_readbackIssue,@"possible")];else[self finish:[self receipt:@"uncertain"persisted:NO]error:nil];return;}
  if([c[@"title"]isKindOfClass:NSString.class]&&[c[@"title"]length]<=2000)[self wireEvents:@[@{@"type":@"title",@"conversationId":c[@"id"],@"title":c[@"title"]}]];if(![self current])return;
  NSDictionary*final=nil;for(NSDictionary*m in c[@"messages"])if(CGXCNSameUUID(m[@"id"],aid)&&[m[@"role"]isEqual:@"assistant"])final=m;
  if(canonical||(final[@"parts"]&&![final[@"parts"]isEqual:_messageParts])){if(!final){[self finish:[self receipt:@"uncertain"persisted:NO]error:nil];return;}[_aid release];_aid=[aid copy];[self wireEvents:@[@{@"type":@"messageSnapshot",@"message":final}]];if(generation!=_generation||!_reply||_terminal||![self current])return;}
  if(_readbackIssue&&!_recoveringPartial){NSDictionary*confirmed=nil;for(NSDictionary*m in c[@"messages"])if(CGXCNSameUUID(m[@"id"],aid)&&[m[@"role"]isEqual:@"assistant"]&&[m[@"finished"]isEqual:@YES]&&[m[@"text"]isKindOfClass:NSString.class]&&[m[@"text"]length]>0&&[m[@"text"]length]<=262144){confirmed=m;break;}if(!confirmed){[self finish:nil error:CGXAPIError(_readbackIssue,@"possible")];return;}[self wireEvents:@[@{@"type":@"messageSnapshot",@"message":confirmed}]];if(generation!=_generation||!_reply||_terminal)return;if(![self current]){[self finish:nil error:CGXAPIError(@"stale_context",@"possible")];return;}}
  if(!_aid)_aid=[aid copy];NSDictionary*r=[self receipt:@"completed"persisted:YES];if(!_journalCompleted&&![_journal finish:_parameters[@"operationId"]scope:_context[@"key"]state:@"completed"metadata:r error:&storage]){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}if(_readbackIssue)_timings[@"recoveryReadbackConfirmed"]=@YES;[self finish:r error:nil];
 }];if(!finished&&generation==_generation&&_reply&&!_terminal)_readTask=[task retain];
}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)plan context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 NSDictionary*safe=CGXAPIJSONSnapshot(plan,512*1024);NSDictionary*p=safe[@"parameters"],*body=safe[@"body"];
 if(!NSThread.isMainThread||_nextPlan||_reply||![safe[@"schema"]isEqual:@1]||![p isKindOfClass:NSDictionary.class]||![body isKindOfClass:NSDictionary.class]||!CGXNativeUUIDIsValid(safe[@"userMessageId"])||!CGXNativeUUIDIsValid(body[@"parent_message_id"])||![@[@"next",@"variant",@"continue"]containsObject:body[@"action"]]||![body[@"messages"]isKindOfClass:NSArray.class]||([body[@"action"]isEqual:@"continue"]&&(!CGXNativeUUIDIsValid(body[@"conversation_id"])||[body[@"messages"]count]!=0))||[body[@"messages"]count]>2||![body[@"model"]isKindOfClass:NSString.class]||![body[@"model"]length]||[body[@"model"]length]>128||![p[@"text"]isKindOfClass:NSString.class]||[p[@"text"]length]>200000){reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 _nextPlan=[safe retain];id<CGXAPITask>task=[self execute:@"messages.send"parameters:p context:ctx event:event completion:reply];[_nextPlan release];_nextPlan=nil;return task;
}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(![op isEqual:@"messages.send"]&&![op isEqual:@"messages.reconcile"])return[_adapter execute:op parameters:p context:ctx event:event completion:reply];
 CGXChatNativeTask*task=[[[CGXChatNativeTask alloc]init]autorelease];if(!NSThread.isMainThread||_reply||(_workers&&[op isEqual:@"messages.send"])){reply(nil,CGXAPIError(@"conflict",@"none"));return task;}
 NSString*key=_adapter.contextKey;if(!key.length||![key isEqual:ctx[@"key"]]){reply(nil,CGXAPIError(@"not_authenticated",@"none"));return task;}
 BOOL send=[op isEqual:@"messages.send"];if(send&&!_nextPlan&&((p[@"thinkingEffort"]&&p[@"thinkingEffort"]!=NSNull.null)||![p[@"modelId"]isEqual:@"web-current"]||[p[@"temporary"]boolValue]||[p[@"attachments"]count]||!CGXNativeUUIDIsValid(p[@"parentMessageId"])||(p[@"conversationId"]&&!CGXNativeUUIDIsValid(p[@"conversationId"]))||![p[@"text"]length]||[p[@"text"]length]>16000)){reply(nil,CGXAPIError(@"capability_unavailable",@"none"));return task;}
 if(![self contextCurrent]){[self deactivate];_pageKey=[key copy];_credentialGeneration=_adapter.credentialGeneration;[_blocked release];_blocked=nil;}
 if(send&&_blocked){reply(nil,CGXAPIError(_blocked,@"none"));return task;}
 NSError*error=nil;NSDictionary*record=nil;
 if(send){NSMutableDictionary*request=[NSMutableDictionary dictionaryWithDictionary:@{@"textSHA256":CGXCNHash(p[@"text"]),@"expectedFiles":PlanFileIDs(_nextPlan)}];if(_nextPlan)request[@"planReadback"]=@(![_nextPlan[@"temporary"]boolValue]);if(![_journal reserve:p[@"operationId"]command:@"native.send.v1"request:request scope:key error:&error]){reply(nil,error);return task;}}
 else{record=[_journal record:p[@"operationId"]scope:key error:&error];if(error||!record){reply(nil,error?:CGXAPIError(@"not_found",@"none"));return task;}NSDictionary*saved=[_recovery snapshotForOperation:p[@"operationId"]scope:key];if([record[@"state"]isEqual:@"completed"]&&(!saved||[saved[@"completed"]boolValue])){if(event&&[saved[@"text"]length]&&CGXCNSameUUID(saved[@"conversationId"],record[@"result"][@"conversationId"])&&CGXCNSameUUID(saved[@"assistantMessageId"],record[@"result"][@"assistantMessageId"]))event(@{@"name":@"message",@"payload":@{@"operationId":p[@"operationId"],@"sequence":@1,@"conversationId":saved[@"conversationId"],@"messageId":saved[@"assistantMessageId"],@"text":saved[@"text"],@"finished":@YES}});reply(record[@"result"],nil);return task;}if([record[@"state"]isEqual:@"rejected"]){reply(@{@"operationId":p[@"operationId"],@"state":@"rejected",@"conversationId":NSNull.null,@"userMessageId":NSNull.null,@"assistantMessageId":NSNull.null,@"persisted":@NO},nil);return task;}}
 _reconcilingOnly=!send;_journalCompleted=[record[@"state"]isEqual:@"completed"];_generation++;task->generation=_generation;task->owner=self;_task=[task retain];_reply=[reply copy];_event=[event copy];_parameters=[p copy];_plan=[_nextPlan copy];_context=[ctx copy];_terminal=NO;_finishedAssistantText=NO;_recoveringPartial=_readInFlight=_awaitingTool=NO;_toolReads=0;_recoveryAttempts=0;_nextReadbackAt=-1;[_assistantText release];_assistantText=nil;[_conversationTitle release];_conversationTitle=nil;[_messageParts release];_messageParts=nil;[_readbackIssue release];_readbackIssue=nil;_ownerChecked=_preparing=NO;_dispatched=!send;_sequence=0;[_issue release];_issue=nil;[_timings release];_timings=[NSMutableDictionary new];_began=Clock();[self phase:send?@"preparing":@"reconciling"];
 if(!send){[self releasePage];[_modelTask cancel];[_modelTask release];_modelTask=nil;_modelLoading=NO;_snapshot=[[_recovery snapshotForOperation:p[@"operationId"]scope:key]retain];if(_snapshot&&record[@"request"][@"textSHA256"]&&![record[@"request"][@"textSHA256"]isEqual:CGXCNHash(_snapshot[@"request"][@"text"])]){[self finish:nil error:CGXAPIError(@"storage_failure",@"possible")];return task;}NSDictionary*m=record[@"result"]?:record[@"metadata"];if(CGXNativeUUIDIsValid(m[@"conversationId"]))_cid=[m[@"conversationId"]copy];if(CGXNativeUUIDIsValid(m[@"userMessageId"]))_uid=[m[@"userMessageId"]copy];if(CGXNativeUUIDIsValid(m[@"assistantMessageId"]))_aid=[m[@"assistantMessageId"]copy];
  if(_snapshot){_assistantText=[_snapshot[@"text"]copy];_finishedAssistantText=[_snapshot[@"finished"]boolValue];_readbackIssue=[@"uncertain_outcome"copy];_recoveringPartial=CGXNativeUUIDIsValid(_aid);_recoveryDeadline=Clock()+90;_timings[@"restoredRecovery"]=@YES;_timings[@"recoveryInitialCharacters"]=@(_assistantText.length);_timings[@"recoveryMaxReads"]=@(_recoveringPartial?6:1);_timer=[[NSTimer scheduledTimerWithTimeInterval:.15 target:self selector:@selector(tick:)userInfo:nil repeats:YES]retain];[self emit:@"reconciling"];}
  if([self current])[self readback];return task;}
 _uid=[(_plan[@"userMessageId"]?:CGXChatUUID().lowercaseString)copy];_nonce=[CGXChatUUID().lowercaseString copy];if(p[@"conversationId"])_cid=[p[@"conversationId"]lowercaseString].copy;BOOL prepared=[_preparation isReadyForContext:[self preparationContext]];_timings[@"preparedBeforeSend"]=@(prepared);_timings[@"documentLoadedAtSend"]=@(prepared);if(prepared)_reuses++;
 if(![_preparation reserveAttempt:_nonce context:[self preparationContext]]){[self finish:nil error:CGXAPIError(@"capability_unavailable",@"none")];return task;}
 _timer=[[NSTimer scheduledTimerWithTimeInterval:.15 target:self selector:@selector(tick:)userInfo:nil repeats:YES]retain];[self advance];return task;
}
- (NSDictionary*)diagnostics{NSDictionary*d=[_preparation diagnostics];return @{@"preparation":d,@"bootstrap":d[@"bootstrap"]?:@{},@"transport":@"minimal-sentinel-native-sse",@"active":@(_reply!=nil),@"webViewPresent":d[@"webViewPresent"]?:@NO,@"pageLoaded":d[@"pageLoaded"]?:@NO,@"pageLoads":d[@"pageLoads"]?:@0,@"pageReuses":@(_reuses),@"prepares":@(_prepares),@"modelPreloaded":@(_model!=nil),@"pageLoadMs":d[@"pageLoadMs"]?:@0,@"nativeRequests":@(_requests),@"sendsAttempted":@(_sends),@"readbacks":@(_readbacks),@"workers":@(_workers),@"phase":_phase?:@"idle",@"issue":_issue?:@"",@"timings":_timings?:@{},@"requiresMacBridge":@NO,@"credentialsExposed":@NO};}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];[_recoveryFlush invalidate];[_recoveryFlush release];[self deactivate];[_readContextSource release];[_adapter release];[_roots release];[_journal release];[_recovery release];[_blocked release];[_phase release];[_issue release];[_timings release];[_preparation release];[super dealloc];}
@end
