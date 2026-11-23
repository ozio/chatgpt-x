#import "CGXChatOperationControlsPrivate.h"
#import "CGXStopGenerationRequest.h"
#import <dispatch/dispatch.h>
#import "../CGXAPISchema.h"
@implementation CGXChatControlCall
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}[owner cancel:self];}
- (void)dealloc{[command release];[control release];[capture release];[retryDraft release];[parameters release];[context release];[reply release];[event release];[child release];[super dealloc];}
@end
static BOOL Text(id v){return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=256&&[v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
static NSString*DraftKey(NSDictionary*c,NSString*op){return[NSString stringWithFormat:@"%@:%@",c[@"key"],op];}
@interface NSObject(CGXUserStop)
- (void)cancelForUserStop;
- (void)prepareForUserStop;
@end
@implementation CGXChatOperationControls
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXChatControlHTTP>)HTTP recorder:(id<CGXDictationRecorder>)recorder coreJournalDirectory:(NSString*)directory controlJournalDirectory:(NSString*)controls capabilities:(NSSet*)capabilities error:(NSError**)error{
 if((self=[super init])){NSSet*allowed=[NSSet setWithArray:@[@"stop",@"transcribe"]];if(!next||![capabilities isKindOfClass:NSSet.class]||![capabilities isSubsetOfSet:allowed]||(capabilities.count&&!HTTP)){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
  _next=[next retain];_HTTP=[HTTP retain];_recorder=[recorder retain];_capabilities=[capabilities copy];_coreJournal=[[CGXAPIOperations alloc]initWithDirectory:directory error:error];_controls=[[CGXAPIOperations alloc]initWithDirectory:controls error:error];_calls=[NSMutableSet new];_generations=[NSMutableDictionary new];_drafts=[NSMutableDictionary new];if(!_coreJournal||!_controls){[self release];return nil;}
 }return self;
}
- (BOOL)current:(CGXChatControlCall*)c{return!c->terminal&&[c->context[@"key"]isEqual:_scope]&&[c->context[@"generation"]unsignedIntegerValue]==_epoch;}
- (void)complete:(CGXChatControlCall*)c result:(NSDictionary*)result error:(NSError*)error{
 if(c->terminal)return;[c retain];c->terminal=YES;
 if(![c->context[@"key"]isEqual:_scope]||[c->context[@"generation"]unsignedIntegerValue]!=_epoch){result=nil;error=CGXAPIError(@"stale_context",c->dispatched?@"possible":@"none");}
 if(c->control){NSString*state=error?([error.userInfo[@"dispatch"]isEqual:@"none"]?@"rejected":@"uncertain"):([c->command isEqual:@"messages.retry"]&&![result[@"state"]isEqual:@"completed"]?@"uncertain":@"completed");NSError*storage=nil;if(![_controls finish:c->control scope:c->context[@"key"]state:state metadata:result?:@{}error:&storage]){result=nil;error=CGXAPIError(@"storage_failure",c->dispatched?@"possible":@"none");}}
 if(c->capture){NSString*state=error?([error.userInfo[@"dispatch"]isEqual:@"none"]?@"rejected":@"uncertain"):@"completed";if(![_controls finish:c->capture scope:c->context[@"key"]state:state metadata:result?:@{}error:NULL]){result=nil;error=CGXAPIError(@"storage_failure",c->dispatched?@"possible":@"none");}}
 if(c->ownsCore){NSString*state=error?([error.userInfo[@"dispatch"]isEqual:@"none"]?@"rejected":@"uncertain"):@"completed";if(![_coreJournal finish:c->parameters[@"operationId"]scope:c->context[@"key"]state:state metadata:result?:@{}error:NULL]){result=nil;error=CGXAPIError(@"storage_failure",c->dispatched?@"possible":@"none");}}
 if([@[@"messages.send",@"messages.retry",@"messages.edit",@"messages.regenerate",@"messages.reconcile"]containsObject:c->command])[_generations removeObjectForKey:c->parameters[@"operationId"]];
 if(error)[c->child cancel];[c->child release];c->child=nil;c->owner=nil;[_calls removeObject:c];CGXAPIReply completion=[[c->reply copy]autorelease];[c->reply release];c->reply=nil;[c->event release];c->event=nil;
 NSString*k=DraftKey(c->context,c->parameters[@"operationId"]?:@"");if(c->retryDraft&&!error&&[result[@"state"]isEqual:@"completed"])_drafts[k]=c->retryDraft;
 if(completion)completion(result,error);[_drafts removeObjectForKey:k];[c release];
}
- (void)cancel:(CGXChatControlCall*)c{if(!c->terminal)[self complete:c result:nil error:CGXAPIError(@"cancelled",c->dispatched?@"possible":@"none")];}
- (void)adopt:(id<CGXAPITask>)task call:(CGXChatControlCall*)c{if(c->terminal)[task cancel];else if(task)c->child=[task retain];else[self complete:c result:nil error:CGXAPIError(@"unavailable",@"none")];}
- (void)deactivate{for(CGXChatControlCall*c in [[_calls.allObjects copy]autorelease])[self cancel:c];[_recorder suspend];[_generations removeAllObjects];}
- (void)context:(NSDictionary*)ctx{
 BOOL same=[_scope isEqual:ctx[@"key"]];if(same&&_epoch==[ctx[@"generation"]unsignedIntegerValue])return;[self deactivate];[self updateRecordingForScopeChange:(!same&&_scope!=nil)];
 [_scope release];_scope=[ctx[@"key"]copy];_epoch=[ctx[@"generation"]unsignedIntegerValue];
 [self restoreRecordingForCurrentScope];
}
- (void)didValidate:(NSString*)op result:(NSDictionary*)r context:(NSDictionary*)ctx{
 NSString*k=DraftKey(ctx,r[@"operationId"]?:@"");NSString*d=_drafts[k];
 if([op isEqual:@"messages.reconcile"]&&[r[@"state"]isEqual:@"completed"]){NSString*cursor=r[@"operationId"];NSMutableSet*seen=[NSMutableSet set];for(NSUInteger n=0;n<32&&cursor;n++){if([seen containsObject:cursor])break;[seen addObject:cursor];NSDictionary*old=[_coreJournal record:cursor scope:ctx[@"key"]error:NULL];if([old[@"command"]isEqual:@"messages.send"]){d=old[@"request"][@"draftId"];break;}if(![old[@"command"]isEqual:@"messages.retry"])break;cursor=old[@"request"][@"previousOperationId"];}if(d&&[_next respondsToSelector:@selector(releaseCompletedDraft:context:)])[_next releaseCompletedDraft:d context:ctx];}
if([op isEqual:@"messages.retry"]&&d&&[r[@"state"]isEqual:@"completed"]&&[_next respondsToSelector:@selector(releaseCompletedDraft:context:)])[_next releaseCompletedDraft:d context:ctx];
 if([_next respondsToSelector:@selector(didValidate:result:context:)])[_next didValidate:op result:r context:ctx];
}
- (void)releaseCompletedDraft:(NSString*)draft context:(NSDictionary*)ctx{if([_next respondsToSelector:@selector(releaseCompletedDraft:context:)])[_next releaseCompletedDraft:draft context:ctx];}
- (BOOL)bindConduitToken:(NSString*)token operation:(NSString*)op context:(NSDictionary*)ctx{
 if(!NSThread.isMainThread||![token isKindOfClass:NSString.class]||![token length]||[token length]>32768||[token rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;NSMutableDictionary*g=_generations[op];CGXChatControlCall*c=g[@"call"];if(!c||![self current:c]||![ctx isEqual:c->context])return NO;g[@"conduit"]=token;return YES;
}
- (void)receive:(NSDictionary*)e call:(CGXChatControlCall*)c{
 if(![self current:c])return;NSDictionary*p=e[@"payload"];if([p[@"operationId"]isEqual:c->parameters[@"operationId"]]){
  NSMutableDictionary*g=_generations[c->parameters[@"operationId"]];id cid=p[@"conversationId"],aid=p[@"messageId"]?:p[@"assistantMessageId"];if(CGXIsUUIDString(cid)){if(g[@"conversationId"]&&[g[@"conversationId"]caseInsensitiveCompare:cid]!=NSOrderedSame){[self complete:c result:nil error:CGXAPIError(@"invalid_response",@"possible")];return;}g[@"conversationId"]=[cid lowercaseString];}if(CGXIsUUIDString(aid))g[@"assistantId"]=[aid lowercaseString];
  if([e[@"name"]isEqual:@"state"]&&[@[@"dispatching",@"streaming",@"reconciling"]containsObject:p[@"state"]])c->dispatched=YES;if([e[@"name"]isEqual:@"message"]){c->dispatched=YES;g[@"serverObserved"]=@YES;}if([e[@"name"]isEqual:@"state"]&&[@[@"streaming",@"reconciling"]containsObject:p[@"state"]]&&CGXIsUUIDString(cid))g[@"serverObserved"]=@YES;
 }if(c->event){CGXAPIEvent callback=[[c->event copy]autorelease];callback(e);}
}
- (void)delegate:(NSString*)op parameters:(NSDictionary*)p call:(CGXChatControlCall*)c{
 if([@[@"messages.send",@"messages.edit",@"messages.regenerate",@"messages.reconcile"]containsObject:op]){c->dispatched=YES;if(_generations[p[@"operationId"]]){[self complete:c result:nil error:CGXAPIError(@"duplicate_operation",@"none")];return;}_generations[p[@"operationId"]]=[NSMutableDictionary dictionaryWithObject:c forKey:@"call"];}
 id<CGXAPITask>task=[_next execute:op parameters:p context:c->context event:^(NSDictionary*e){[self receive:e call:c];}completion:^(NSDictionary*r,NSError*e){[self complete:c result:r error:e];}];[self adopt:task call:c];
}
- (NSDictionary*)retryRequest:(NSString*)prior newID:(NSString*)identifier scope:(NSString*)scope root:(NSString**)root error:(NSError**)error{
 NSMutableSet*seen=[NSMutableSet setWithObject:identifier];NSString*cursor=prior;
 for(NSUInteger depth=0;depth<32;depth++){
  if(!Text(cursor)||[seen containsObject:cursor])break;[seen addObject:cursor];NSDictionary*r=[_coreJournal record:cursor scope:scope error:error];if(!r||![r[@"state"]isEqual:@"rejected"]||![r[@"request"]isKindOfClass:NSDictionary.class]||![r[@"request"][@"operationId"]isEqual:cursor])break;
  NSDictionary*p=r[@"request"];if([r[@"command"]isEqual:@"messages.retry"]){cursor=p[@"previousOperationId"];continue;}if(![r[@"command"]isEqual:@"messages.send"]||![p[@"text"]isKindOfClass:NSString.class]||![p[@"text"]length]||[p[@"text"]length]>16000||!Text(p[@"draftId"])||!CGXIsUUIDString(p[@"parentMessageId"]))break;
  NSMutableDictionary*out=[[p mutableCopy]autorelease];out[@"operationId"]=identifier;if(root)*root=cursor;return CGXAPIJSONSnapshot(out,512*1024);
 }if(error&&!*error)*error=CGXAPIError(@"invalid_operation_state",@"none");return nil;
}
- (BOOL)reserveRetry:(CGXChatControlCall*)c root:(NSString*)root error:(NSError**)error{
 for(NSUInteger n=0;n<32;n++){NSString*k=[NSString stringWithFormat:@"retry:%@:%lu",root,(unsigned long)n];NSDictionary*r=[_controls record:k scope:_scope error:error];if(error&&*error)return NO;
  if(r){if(![r[@"command"]isEqual:@"messages.retry"]){if(error)*error=CGXAPIError(@"storage_failure",@"none");return NO;}if([r[@"state"]isEqual:@"rejected"])continue;if(error)*error=CGXAPIError(@"invalid_operation_state",@"none");return NO;}
  if(![_controls reserve:k command:@"messages.retry"request:@{@"operationId":c->parameters[@"operationId"],@"rootOperationId":root}scope:_scope error:error])return NO;c->control=[k copy];return[_controls finish:k scope:_scope state:@"uncertain"metadata:@{}error:error];
 }if(error)*error=CGXAPIError(@"unavailable",@"none");return NO;
}
- (void)stop:(CGXChatControlCall*)c{
 if(![_capabilities containsObject:@"stop"]){[self complete:c result:nil error:CGXAPIError(@"capability_unverified",@"none")];return;}
 NSString*op=c->parameters[@"operationId"];NSMutableDictionary*g=_generations[op];CGXChatControlCall*send=g[@"call"];if(!send||![self current:send]||(!CGXIsUUIDString(g[@"conversationId"])||![g[@"serverObserved"]boolValue])){[self complete:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}
 if([send->child respondsToSelector:@selector(prepareForUserStop)])[(id)send->child prepareForUserStop];
 NSError*error=nil;NSURLRequest*r=CGXStopGenerationRequest(g[@"conversationId"],g[@"conduit"],&error);NSString*control=[@"stop:"stringByAppendingString:op];
 if(!r||![_controls reserve:control command:@"messages.stop"request:@{@"operationId":op,@"conversationId":g[@"conversationId"]}scope:_scope error:&error]){[self complete:c result:nil error:error];return;}c->control=[control copy];if(![_controls finish:control scope:_scope state:@"uncertain"metadata:@{}error:&error]){[self complete:c result:nil error:error];return;}
 _stopRequests++;c->dispatched=YES;id<CGXAPITask>task=[_HTTP performRequest:r context:c->context completion:^(NSDictionary*v,NSError*e){
  if(![self current:c])return;if(e){[self complete:c result:nil error:e];return;}NSInteger status=[v[@"status"]integerValue];id json=v[@"json"];if(json==NSNull.null)json=nil;if(json&&(![json isKindOfClass:NSDictionary.class]||json[@"error"]||[json[@"success"]isEqual:@NO])){[self complete:c result:nil error:CGXAPIError(@"invalid_response",@"possible")];return;}
  if(status!=200&&status!=204){[self complete:c result:nil error:CGXAPIError(@"upstream_error",@"possible")];return;}BOOL confirmed=YES;BOOL local=NO;if(confirmed&&_generations[op]==g&&[self current:send]){local=YES;if([send->child respondsToSelector:@selector(cancelForUserStop)])[(id)send->child cancelForUserStop];[send cancel];}
  NSDictionary*receipt=@{@"operationId":op,@"requested":@YES,@"localConsumptionStopped":@(local),@"serverStopConfirmed":@(confirmed),@"persisted":@NO};[self complete:c result:receipt error:nil];
 }];[self adopt:task call:c];
}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(!NSThread.isMainThread||!Text(ctx[@"key"])||![ctx[@"generation"]isKindOfClass:NSNumber.class]||![ctx[@"generation"]unsignedIntegerValue]||!CGXAPIJSONSnapshot(p,512*1024)){reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}[self context:ctx];if(_calls.count>=8){reply(nil,CGXAPIError(@"unavailable",@"none"));return nil;}
 CGXChatControlCall*c=[[[CGXChatControlCall alloc]init]autorelease];c->owner=self;c->command=[op copy];c->parameters=[p copy];c->context=[ctx copy];c->reply=[reply copy];c->event=[event copy];[_calls addObject:c];
 if([op isEqual:@"messages.retry"]){NSError*error=nil;NSString*root=nil;NSDictionary*request=[self retryRequest:p[@"previousOperationId"]newID:p[@"operationId"]scope:_scope root:&root error:&error];if(!request||![self reserveRetry:c root:root error:&error])[self complete:c result:nil error:error];else{c->retryDraft=[request[@"draftId"]copy];_retries++;[self delegate:@"messages.send"parameters:request call:c];}}
 else if([op isEqual:@"messages.stop"])[self stop:c];
 else if([@[@"dictation.transcribe",@"dictation.retry",@"dictation.start",@"dictation.stop",@"dictation.cancel"]containsObject:op])[self performDictation:c];
 else{if([op isEqual:@"auth.logout"]){for(CGXChatControlCall*other in [[_calls.allObjects copy]autorelease])if(other!=c)[self cancel:other];[_recorder cancel];[self clearRecording];}[self delegate:op parameters:p call:c];}return c;
}
- (NSDictionary*)diagnostics{return @{@"schema":@1,@"activeCount":@(_calls.count),@"activeGenerations":@(_generations.count),@"retryDispatches":@(_retries),@"stopDispatches":@(_stopRequests),@"transcribeDispatches":@(_transcriptions),@"hasOwnedRecording":@(_recordingID!=nil),@"credentialsExposed":@NO,@"automaticResend":@NO};}
- (void)dealloc{[self deactivate];[_next release];[_HTTP release];[_recorder release];[_coreJournal release];[_controls release];[_capabilities release];[_calls release];[_generations release];[_drafts release];[_scope release];[_recordingKey release];[_recordingID release];[super dealloc];}
@end
