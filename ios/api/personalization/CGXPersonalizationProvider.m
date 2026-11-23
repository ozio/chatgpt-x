#import "CGXPersonalizationProvider.h"
#import "CGXPersonalizationPolicy.h"
#import "../CGXAPIOperations.h"
#import <dispatch/dispatch.h>
#import "../CGXAPISchema.h"

@class CGXPersonalizationCall;
@interface CGXPersonalizationProvider () {
    id<CGXAPIProvider> _next;
    id<CGXSessionRequestTransport> _HTTP;
    CGXAPIOperations *_journal;
    NSDictionary *_extension,*_operations,*_policy,*_policyContext;
    NSSet *_capabilities;
    NSMutableSet *_calls;
    NSString *_scope;
    NSUInteger _epoch,_requests,_writes;
    BOOL _mutating;
}
- (void)cancel:(CGXPersonalizationCall *)call;
@end
@interface CGXPersonalizationCall : NSObject <CGXAPITask> {
@public CGXPersonalizationProvider *owner;
    NSString *command;
    NSDictionary *parameters,*context,*plan;
    CGXAPIReply reply;
    id<CGXAPITask> child;
    NSUInteger serial,completedSteps;
    BOOL terminal,writePossible,reserved,mutation;
}
@end
@implementation CGXPersonalizationCall
- (void)cancel { if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{[self cancel];}); return; } if (!terminal) [owner cancel:self]; }
- (void)dealloc { [command release];[parameters release];[context release];[plan release];[reply release];[child release];[super dealloc]; }
@end
static NSDictionary *Receipt(CGXPersonalizationCall *c,BOOL acknowledged,BOOL verified) {
    return @{@"operationId":c->parameters[@"operationId"],@"category":c->plan[@"category"],@"serverAcknowledged":@(acknowledged),@"verified":@(verified),@"completedSteps":@(c->completedSteps)};
}
static BOOL Context(id ctx) { return [ctx isKindOfClass:NSDictionary.class] && [ctx[@"key"] isKindOfClass:NSString.class] && [ctx[@"key"] length] && [ctx[@"key"] length]<=256 && CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{}); }
@implementation CGXPersonalizationProvider
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)ext journalDirectory:(NSString *)dir capabilities:(NSSet *)caps error:(NSError **)error {
    if (!(self=[super init])) return nil;
    _extension=[CGXAPIJSONSnapshot(ext,1024*1024) retain];
    if (!next || !HTTP || ![caps isKindOfClass:NSSet.class] || ![_extension[@"operations"] isKindOfClass:NSArray.class]) { if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil; }
    NSMutableDictionary *ops=[NSMutableDictionary dictionary];
    for (NSDictionary *op in _extension[@"operations"]) { if (!CGXIsPersonalizationOperation(op[@"id"]) || ops[op[@"id"]]) { if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil; } ops[op[@"id"]]=op; }
    _operations=[ops copy];_next=[next retain];_HTTP=[HTTP retain];_capabilities=[caps copy];_calls=[NSMutableSet new];_journal=[[CGXAPIOperations alloc] initWithDirectory:dir error:error];
    if (!_journal) { [self release]; return nil; } return self;
}
- (BOOL)bindMemoryPolicy:(NSDictionary *)p context:(NSDictionary *)ctx {
    if (!NSThread.isMainThread || !Context(ctx) || !CGXAPISchemaCheck(p,@{@"type":@"object",@"properties":@{@"eligible":@{@"type":@"boolean"},@"historyEligible":@{@"type":@"boolean"}},@"required":@[@"eligible",@"historyEligible"],@"additionalProperties":@NO},@{})) return NO;
    BOOL changed=(_policy && ![_policy isEqual:p]) || (_policyContext && ![_policyContext isEqual:ctx]);
    [_policy release];_policy=[CGXAPIJSONSnapshot(p,4096) retain];[_policyContext release];_policyContext=[CGXAPIJSONSnapshot(ctx,4096) retain];
    for (CGXPersonalizationCall *c in [[_calls.allObjects copy] autorelease]) if ([c->command hasPrefix:@"memory."] && c->mutation && (changed || ![p[@"eligible"] isEqual:@YES] || ![ctx isEqual:c->context])) [self cancel:c];
    return YES;
}
- (BOOL)current:(CGXPersonalizationCall *)c { return !c->terminal && [_scope isEqual:c->context[@"key"]] && _epoch==[c->context[@"generation"] unsignedIntegerValue]; }
- (void)finish:(CGXPersonalizationCall *)c result:(NSDictionary *)r error:(NSError *)e {
    if (c->terminal) return; [c retain];c->terminal=YES;
    if (c->reserved) {
        // A later unsent step cannot make an earlier acknowledged write unsent.
        if (e && c->completedSteps) e=CGXAPIError(e.userInfo[@"code"],@"possible");
        NSString *state=e?([e.userInfo[@"dispatch"] isEqual:@"none"]?@"rejected":@"uncertain"):@"completed";
        NSDictionary *saved=r?@{@"receipt":r,@"plan":c->plan}:@{};
        if (![_journal finish:c->parameters[@"operationId"] scope:c->context[@"key"] state:state metadata:saved error:NULL]) {r=nil;e=CGXAPIError(@"storage_failure",@"possible");}
    }
    if(c->mutation)_mutating=NO;
    CGXAPIReply callback=[[c->reply copy] autorelease];[c->reply release];c->reply=nil;id<CGXAPITask> task=[[c->child retain] autorelease];[c->child release];c->child=nil;[_calls removeObject:c];if(e)[task cancel];if(callback)callback(r,e);[c release];
}
- (void)cancel:(CGXPersonalizationCall *)c { if (!c->terminal) [self finish:c result:nil error:CGXAPIError(@"cancelled",c->writePossible?@"possible":@"none")]; }
- (void)cancelCalls { for (CGXPersonalizationCall *c in [[_calls.allObjects copy] autorelease]) [self cancel:c]; }
- (void)deactivate { [self cancelCalls];[_policy release];_policy=nil;[_policyContext release];_policyContext=nil; }
- (void)request:(NSURLRequest *)request write:(BOOL)write call:(CGXPersonalizationCall *)c completion:(CGXAPIReply)completion {
    if (!request || !CGXAllowsPersonalizationRequest(request)) { [self finish:c result:nil error:CGXAPIError(@"invalid_request",@"none")];return; }
    NSUInteger serial=++c->serial;_requests++;if(write){_writes++;c->writePossible=YES;}
    __block BOOL delivered=NO;
    id<CGXAPITask> task=[_HTTP request:request context:c->context completion:^(NSDictionary *v,NSError *e) {
        if (delivered || ![self current:c] || serial!=c->serial) return;delivered=YES;
        if (e) { [self finish:c result:nil error:CGXAPIError(e.userInfo[@"code"],c->completedSteps?@"possible":e.userInfo[@"dispatch"])];return; }
        if (![v isKindOfClass:NSDictionary.class] || !CGXAPISchemaCheck(v[@"status"],@{@"type":@"integer",@"minimum":@100,@"maximum":@599},@{}) || !CGXAPIJSONSnapshot(v,4*1024*1024)) { [self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",write?@"possible":@"none")];return; }
        completion(v,nil);
    }];
    if (c->terminal || serial!=c->serial) [task cancel];
    else if (task) { [c->child release];c->child=[task retain]; }
    else [self finish:c result:nil error:CGXAPIError(@"unavailable",write?@"possible":@"none")];
}
- (void)load:(NSString *)op call:(CGXPersonalizationCall *)c completion:(CGXAPIReply)completion {
    [self request:CGXPersonalizationReadRequest(op) write:NO call:c completion:^(NSDictionary *v,NSError *unused) {
        (void)unused;NSInteger status=[v[@"status"] integerValue];if(status!=200){[self finish:c result:nil error:CGXAPIError(status==404?@"not_found":@"upstream_error",@"none")];return;}
        NSError *error=nil;id raw=v[@"json"];NSDictionary *r=[op isEqual:@"personalization.get"]?CGXReadPersonalization(raw,&error):[op isEqual:@"memory.get"]?CGXReadMemorySettings(raw,&error):CGXReadPersonalizationCatalog(raw,[op isEqual:@"traits.list"],&error);
        if (!r) [self finish:c result:nil error:error?:CGXAPIError(@"unknown_wire_shape",@"none")]; else completion(r,nil);
    }];
}
- (NSDictionary *)memoryPolicy:(CGXPersonalizationCall *)c { return [_policyContext isEqual:c->context]?_policy:nil; }
- (void)writeStep:(NSUInteger)index call:(CGXPersonalizationCall *)c {
    if (![self current:c]) return;
    NSArray *steps=c->plan[@"steps"];
    if (index==steps.count) { [self finish:c result:Receipt(c,steps.count>0,steps.count==0) error:nil];return; }
    if ([c->plan[@"category"] isEqual:@"memory"] && ![[self memoryPolicy:c][@"eligible"] isEqual:@YES]) { [self finish:c result:nil error:CGXAPIError(@"capability_unavailable",c->writePossible?@"possible":@"none")];return; }
    [self request:CGXPersonalizationWriteRequest(c->plan[@"category"],steps[index]) write:YES call:c completion:^(NSDictionary *v,NSError *unused) {
        (void)unused;NSInteger status=[v[@"status"] integerValue];id raw=v[@"json"];BOOL empty=raw==NSNull.null;
        BOOL ack=(status==204 && empty) || (status==200 && [raw isKindOfClass:NSDictionary.class] && !raw[@"error"] && ![raw[@"success"] isEqual:@NO]);
        if (ack && [c->plan[@"category"] isEqual:@"personalization"]) { NSDictionary *r=CGXReadPersonalization(raw,NULL);ack=r&&CGXPersonalizationMatchesPlan(c->plan,r); }
        if (!ack) { [self finish:c result:nil error:CGXAPIError(@"uncertain_outcome",@"possible")];return; }
        c->completedSteps++;[self writeStep:index+1 call:c];
    }];
}
- (void)prepare:(CGXPersonalizationCall *)c snapshot:(NSDictionary *)snapshot catalog:(NSDictionary *)catalog {
    NSError *error=nil;NSDictionary *plan=CGXBuildPersonalizationPlan(c->command,c->parameters,snapshot,catalog,[self memoryPolicy:c],&error);
    if (!plan) { [self finish:c result:nil error:error];return; }
    c->plan=[plan retain];
    NSDictionary *request=@{@"parameters":c->parameters,@"plan":plan};
    if (![_journal reserve:c->parameters[@"operationId"] command:c->command request:request scope:c->context[@"key"] error:&error]) { [self finish:c result:nil error:error];return; }
    c->reserved=YES;
    if (![_journal finish:c->parameters[@"operationId"] scope:c->context[@"key"] state:@"uncertain" metadata:@{} error:&error]) { [self finish:c result:nil error:error];return; }
    [self writeStep:0 call:c];
}
- (void)mutate:(CGXPersonalizationCall *)c {
    [self load:[c->command hasPrefix:@"memory."]?@"memory.get":@"personalization.get" call:c completion:^(NSDictionary *snapshot,NSError *unused) {
        (void)unused;
        if ([c->command isEqual:@"personality.update"] || [c->command isEqual:@"traits.update"]) {
            [self load:[c->command isEqual:@"traits.update"]?@"traits.list":@"personalities.list" call:c completion:^(NSDictionary *catalog,NSError *ignored) { (void)ignored;[self prepare:c snapshot:snapshot catalog:catalog]; }];
        } else [self prepare:c snapshot:snapshot catalog:nil];
    }];
}
- (void)reconcile:(CGXPersonalizationCall *)c {
    for(CGXPersonalizationCall *active in _calls)if(active!=c&&active->mutation&&[active->parameters[@"operationId"] isEqual:c->parameters[@"operationId"]]){[self finish:c result:nil error:CGXAPIError(@"conflict",@"none")];return;}
    NSError *error=nil;NSDictionary *record=[_journal record:c->parameters[@"operationId"] scope:c->context[@"key"] error:&error];
    if (!record || !CGXIsPersonalizationMutation(record[@"command"]) || [record[@"state"] isEqual:@"rejected"]) { [self finish:c result:nil error:error?:CGXAPIError(@"invalid_operation_state",@"none")];return; }
    NSDictionary *plan=record[@"request"][@"plan"]?:record[@"result"][@"plan"],*old=record[@"result"][@"receipt"];
    if (![@[@"personalization",@"memory"] containsObject:plan[@"category"]] || ![plan[@"desired"] isKindOfClass:NSDictionary.class] || ![plan[@"steps"] isKindOfClass:NSArray.class] || [plan[@"steps"] count]>3) { [self finish:c result:nil error:CGXAPIError(@"storage_failure",@"none")];return; }
    c->plan=[plan retain];c->completedSteps=[old[@"completedSteps"] unsignedIntegerValue];
    [self load:[plan[@"category"] isEqual:@"memory"]?@"memory.get":@"personalization.get" call:c completion:^(NSDictionary *snapshot,NSError *unused) {
        (void)unused;if(!CGXPersonalizationMatchesPlan(plan,snapshot)){[self finish:c result:nil error:CGXAPIError(@"uncertain_outcome",@"possible")];return;}
        NSDictionary *receipt=Receipt(c,[old[@"serverAcknowledged"] isEqual:@YES],YES);
        if(![record[@"state"] isEqual:@"completed"]&&![_journal finish:c->parameters[@"operationId"] scope:c->context[@"key"] state:@"completed" metadata:@{@"plan":plan,@"receipt":receipt} error:NULL]){[self finish:c result:nil error:CGXAPIError(@"storage_failure",@"possible")];return;}
        [self finish:c result:receipt error:nil];
    }];
}
- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    if(!CGXIsPersonalizationOperation(op)){if([op isEqual:@"auth.logout"])[self deactivate];return[_next execute:op parameters:p context:ctx event:event completion:reply];}
    if(!NSThread.isMainThread||!Context(ctx)||!CGXAPISchemaCheck(p,_operations[op][@"requestSchema"],_extension[@"types"])||(p[@"operationId"]&&(!CGXIsUUIDString(p[@"operationId"])||![p[@"operationId"] isEqual:[p[@"operationId"] lowercaseString]]))){reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
    if(![_scope isEqual:ctx[@"key"]]||_epoch!=[ctx[@"generation"] unsignedIntegerValue]){[self cancelCalls];[_scope release];_scope=[ctx[@"key"] copy];_epoch=[ctx[@"generation"] unsignedIntegerValue];if(![_policyContext isEqual:ctx]){[_policy release];_policy=nil;[_policyContext release];_policyContext=nil;}}
    if(![_capabilities containsObject:op]){reply(nil,CGXAPIError(@"capability_unverified",@"none"));return nil;}
    BOOL mutation=CGXIsPersonalizationMutation(op);
    if(_calls.count>=8||(mutation&&_mutating)){reply(nil,CGXAPIError(@"conflict",@"none"));return nil;}
    if(mutation){NSError*error=nil;NSDictionary*old=[_journal record:p[@"operationId"] scope:_scope error:&error];if(old||error){reply(nil,error?:CGXAPIError(@"duplicate_operation",@"none"));return nil;}}
    CGXPersonalizationCall*c=[[[CGXPersonalizationCall alloc]init]autorelease];c->owner=self;c->command=[op copy];c->parameters=[CGXAPIJSONSnapshot(p,512*1024)retain];c->context=[CGXAPIJSONSnapshot(ctx,4096)retain];c->reply=[reply copy];c->mutation=mutation;[_calls addObject:c];
    if(mutation){_mutating=YES;[self mutate:c];}else if([op isEqual:@"settings.reconcile"])[self reconcile:c];else[self load:op call:c completion:^(NSDictionary*r,NSError*e){[self finish:c result:r error:e];}];return c;
}
- (void)didValidate:(NSString *)op result:(NSDictionary *)r context:(NSDictionary *)ctx {if([_next respondsToSelector:_cmd])[_next didValidate:op result:r context:ctx];}
- (void)releaseCompletedDraft:(NSString *)draft context:(NSDictionary *)ctx {if([_next respondsToSelector:_cmd])[_next releaseCompletedDraft:draft context:ctx];}
- (NSDictionary *)diagnostics {return @{@"activeCount":@(_calls.count),@"requests":@(_requests),@"writeAttempts":@(_writes),@"automaticReplay":@NO,@"credentialsExposed":@NO};}
- (void)dealloc {[self deactivate];[_next release];[_HTTP release];[_journal release];[_extension release];[_operations release];[_capabilities release];[_calls release];[_scope release];[super dealloc];}
@end
