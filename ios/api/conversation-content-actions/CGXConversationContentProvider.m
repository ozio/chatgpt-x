#import "CGXConversationContentPrivate.h"
#import <dispatch/dispatch.h>

NSDictionary *CGXContentDictionary(id x){return[x isKindOfClass:NSDictionary.class]?x:nil;}
// A dependency may call back off-main, twice, or reuse a mutable DTO. Freeze
// at its callback boundary; only the first main-queue delivery can consume it.
static CGXAPIReply FrozenContentReply(CGXAPIReply consume){
 __block BOOL delivered=NO;
 return [[^(NSDictionary*raw,NSError*error){
  NSDictionary*safe=CGXContentDictionary(CGXAPIJSONSnapshot(raw,2*1024*1024));
  NSString*code=[error.userInfo[@"code"]isKindOfClass:NSString.class]?[[error.userInfo[@"code"]copy]autorelease]:@"invalid_response";
  NSString*dispatch=[error.userInfo[@"dispatch"]isKindOfClass:NSString.class]?[[error.userInfo[@"dispatch"]copy]autorelease]:@"none";
  NSError*problem=error?CGXAPIError(code,dispatch):safe?nil:CGXAPIError(@"invalid_response",@"none");
  void(^deliver)(void)=^{if(delivered)return;delivered=YES;consume(safe,problem);};
  if(NSThread.isMainThread)deliver();else dispatch_async(dispatch_get_main_queue(),deliver);
 }copy]autorelease];
}
NSString *CGXNewContentIdentifier(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}

@implementation CGXConversationContentCall
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(terminal)return;[child cancel];[owner finish:self result:nil error:CGXAPIError(@"cancelled",possible?@"possible":@"none")];}
- (void)dealloc{[owner release];[op release];[p release];[ctx release];[reply release];[event release];[child release];[super dealloc];}
@end
@implementation CGXConversationContentProvider
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary*)registry media:(CGXAttachmentProvider*)media generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault inboxDirectory:(NSString*)inbox journalDirectory:(NSString*)journal error:(NSError**)error{if((self=[super init])){if(!next||!HTTP||!vault||!inbox.length||![registry[@"operations"]isKindOfClass:NSArray.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}_journal=[[CGXAPIOperations alloc]initWithDirectory:journal error:error];if(!_journal){[self release];return nil;}_next=[next retain];_HTTP=[HTTP retain];_media=[media retain];_generation=[generation retain];_vault=[vault retain];_inbox=[inbox copy];_registry=[registry retain];NSMutableDictionary*ops=[NSMutableDictionary dictionary];for(NSDictionary*o in registry[@"operations"])ops[o[@"id"]]=o;_ops=[ops copy];_calls=[NSMutableSet new];_documents=[NSMutableDictionary new];_flows=[NSMutableDictionary new];_appBlocks=[NSMutableDictionary new];}return self;}
- (void)setMailPresenter:(id)presenter{[self setMailPlatform:presenter?[[[CGXMailComposer alloc]initWithPresenter:presenter]autorelease]:nil];}
- (void)setMailPlatform:(id<CGXMailCompositionPlatform>)platform{[_mail release];_mail=[platform retain];}
- (void)setImagePreviewResolver:(NSData*(^)(NSString*))resolver{[_preview release];_preview=[resolver copy];}
- (BOOL)bindIdentity:(NSDictionary*)identity context:(NSDictionary*)context{NSDictionary*i=CGXAPIJSONSnapshot(identity,4096),*c=CGXAPIJSONSnapshot(context,4096);if(!NSThread.isMainThread||![i[@"userId"]isKindOfClass:NSString.class]||![i[@"userId"]length]||![i[@"accountId"]isKindOfClass:NSString.class]||![i[@"accountId"]length]||![c[@"key"]isKindOfClass:NSString.class]||![c[@"key"]length]||!CGXAPISchemaCheck(c[@"generation"],@{@"type":@"integer",@"minimum":@1},@{}))return NO;if(![_identity isEqual:i]||![_context isEqual:c]){[self deactivate];_identity=[i retain];_context=[c retain];}return YES;}
- (void)deactivate{_transitioning=YES;for(CGXConversationContentCall*c in [[_calls.allObjects copy]autorelease])[c cancel];[_identity release];_identity=nil;[_context release];_context=nil;[_summary release];_summary=nil;[_documents removeAllObjects];[_flows removeAllObjects];[_appBlocks removeAllObjects];_transitioning=NO;}
- (BOOL)current:(CGXConversationContentCall*)c{if(c->terminal)return NO;if(!_identity||![_context isEqual:c->ctx]){[self finish:c result:nil error:CGXAPIError(@"stale_context",c->possible?@"possible":@"none")];return NO;}return YES;}
- (void)finish:(CGXConversationContentCall*)c result:(NSDictionary*)result error:(NSError*)error{if(c->terminal)return;[c retain];c->terminal=YES;if(error&&c->possible&&[error.userInfo[@"dispatch"]isEqual:@"none"])error=CGXAPIError(error.userInfo[@"code"]?:@"uncertain_outcome",@"possible");if(!error&&(!result||!CGXAPISchemaCheck(result,_ops[c->op][@"responseSchema"],_registry[@"types"]))){result=nil;error=CGXAPIError(@"invalid_response",c->possible?@"possible":@"none");}if(c->reserved){NSString*state=error?(c->possible?@"uncertain":@"rejected"):@"completed";if(![_journal finish:c->p[@"operationId"]scope:c->ctx[@"key"]state:state metadata:result?@{@"receipt":result}:@{}error:NULL]){result=nil;error=CGXAPIError(@"storage_failure",c->possible?@"possible":@"none");}}CGXAPIReply cb=[[c->reply copy]autorelease];[c->reply release];c->reply=nil;[c->event release];c->event=nil;[_calls removeObject:c];if(cb)cb(result,error);[c release];}
- (BOOL)reserve:(CGXConversationContentCall*)c{if(c->reserved)return YES;NSError*e=nil;if(!CGXNativeUUIDIsValid(c->p[@"operationId"])||![_journal reserve:c->p[@"operationId"]command:c->op request:@{@"identity":_identity,@"parameters":c->p}scope:c->ctx[@"key"]error:&e]){[self finish:c result:nil error:e?:CGXAPIError(@"invalid_request",@"none")];return NO;}c->reserved=YES;if(![_journal finish:c->p[@"operationId"]scope:c->ctx[@"key"]state:@"uncertain"metadata:@{}error:&e]){[self finish:c result:nil error:e];return NO;}return YES;}
- (void)adopt:(id<CGXAPITask>)task call:(CGXConversationContentCall*)c{if(c->terminal)[task cancel];else if(task){[c->child release];c->child=[task retain];}}
- (void)request:(NSString*)action values:(NSDictionary*)values call:(CGXConversationContentCall*)c consume:(void(^)(id))consume{
 if(![self current:c])return;
 NSError*e=nil;NSURLRequest*r=CGXConversationContentRequest(action,values,_identity,&e);
 if(!r){[self finish:c result:nil error:e];return;}
 BOOL mutation=![r.HTTPMethod isEqual:@"GET"];
 if(mutation&&![self reserve:c])return;if(mutation)c->possible=YES;
 NSMutableDictionary*network=[[c->ctx mutableCopy]autorelease];network[@"userId"]=_identity[@"userId"];network[@"accountId"]=_identity[@"accountId"];
 NSUInteger epoch=++c->epoch;
 CGXAPIReply completion=FrozenContentReply(^(NSDictionary*response,NSError*error){
  if(epoch!=c->epoch||![self current:c])return;
  if(error){[self finish:c result:nil error:error];return;}
  if([response[@"status"]integerValue]<200||[response[@"status"]integerValue]>299){[self finish:c result:nil error:CGXAPIError(@"upstream_error",c->possible?@"possible":@"none")];return;}
  id raw=response[@"json"];
  if(![action isEqual:@"appRPC"]&&CGXContentDictionary(raw)&&(raw[@"error"]||raw[@"error_code"]||[raw[@"success"]isEqual:@NO])){[self finish:c result:nil error:CGXAPIError(@"upstream_error",c->possible?@"possible":@"none")];return;}
  consume(raw);
 });
 id<CGXAPITask>task=[_HTTP request:r context:CGXAPIJSONSnapshot(network,4096)completion:completion];
 if(epoch==c->epoch)[self adopt:task call:c];
}
- (void)next:(NSString*)op parameters:(NSDictionary*)parameters call:(CGXConversationContentCall*)c consume:(void(^)(NSDictionary*))consume{
 if(![self current:c])return;
 NSUInteger epoch=++c->epoch;
 CGXAPIReply completion=FrozenContentReply(^(NSDictionary*r,NSError*e){
  if(epoch!=c->epoch||![self current:c])return;
  if(e)[self finish:c result:nil error:e];else consume(r);
 });
 id<CGXAPITask>task=[_next execute:op parameters:CGXAPIJSONSnapshot(parameters,512*1024)context:c->ctx event:nil completion:completion];
 if(epoch==c->epoch)[self adopt:task call:c];
}

- (id<CGXAPITask>)execute:(NSString*)operation parameters:(NSDictionary*)parameters context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}if(![operation isKindOfClass:NSString.class]){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}if(!CGXConversationContentTiers()[operation]){if([operation isEqual:@"auth.logout"])[self deactivate];return[_next execute:operation parameters:parameters context:context event:event completion:reply];}NSDictionary*p=CGXAPIJSONSnapshot(parameters,512*1024),*ctx=CGXAPIJSONSnapshot(context,4096);if(!p||!CGXAPISchemaCheck(p,_ops[operation][@"requestSchema"],_registry[@"types"])){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}if(!_identity||![_context isEqual:ctx]||_transitioning){if(reply)reply(nil,CGXAPIError(@"stale_context",@"none"));return nil;}if(_calls.count){if(reply)reply(nil,CGXAPIError(@"conflict",@"none"));return nil;}if(CGXConversationContentMutation(operation)){NSError*e=nil;if(!CGXNativeUUIDIsValid(p[@"operationId"])){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}NSDictionary*old=[_journal record:p[@"operationId"]scope:ctx[@"key"]error:&e];if(e||old){if(reply)reply(nil,e?:CGXAPIError(@"duplicate_operation",@"none"));return nil;}}CGXConversationContentCall*c=[[[CGXConversationContentCall alloc]init]autorelease];c->owner=[self retain];c->op=[operation copy];c->p=[p retain];c->ctx=[ctx retain];c->reply=[reply copy];c->event=[event copy];[_calls addObject:c];if([operation hasPrefix:@"canvas."])[self canvas:c];else if([operation hasPrefix:@"appBlocks."])[self appBlock:c];else if([operation hasPrefix:@"connectors."])[self connector:c];else if([operation isEqual:@"email.compose"]){if(!_mail)[self finish:c result:nil error:CGXAPIError(@"capability_unavailable",@"none")];else if([self reserve:c]){id<CGXAPITask>task=[_mail compose:p completion:^(NSDictionary*r,NSError*e){if([self current:c])[self finish:c result:r error:e];}];if(task&&!c->terminal)c->possible=YES;[self adopt:task call:c];}}else if([operation hasPrefix:@"writing."])[self writing:c];else if([operation hasPrefix:@"images.edit."])[self imageEdit:c];else if([operation hasPrefix:@"images."])[self render:c];else if([operation hasPrefix:@"preferences."])[self visual:c];else if([operation isEqual:@"memory.experience.get"])[self settings:c consume:^(NSDictionary*s){[self finish:c result:s error:nil];}];else[self memory:c];return c;}
- (void)didValidate:(NSString*)op result:(NSDictionary*)r context:(NSDictionary*)ctx{if([_next respondsToSelector:_cmd])[_next didValidate:op result:r context:ctx];}
- (void)releaseCompletedDraft:(NSString*)draft context:(NSDictionary*)ctx{if([_next respondsToSelector:_cmd])[_next releaseCompletedDraft:draft context:ctx];}
- (NSDictionary*)diagnostics{return@{@"activeCount":@(_calls.count),@"documentCount":@(_documents.count),@"automaticRetry":@NO};}
- (void)dealloc{[_mail release];[_next release];[_HTTP release];[_media release];[_generation release];[_vault release];[_journal release];[_inbox release];[_registry release];[_ops release];[_identity release];[_context release];[_summary release];[_calls release];[_documents release];[_flows release];[_appBlocks release];[_appAuthority release];[_preview release];[super dealloc];}
@end
