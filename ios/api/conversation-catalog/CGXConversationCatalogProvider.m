#import "CGXConversationCatalogProvider.h"
#import "CGXConversationCatalogPolicy.h"
#import "../CGXAPIOperations.h"
#import "../CGXAPIWire.h"
#import <dispatch/dispatch.h>
#import "../CGXAPISchema.h"

@class CGXConversationCatalogCall;
@interface CGXConversationCatalogProvider () {
    id<CGXAPIProvider> _next;
    id<CGXSessionRequestTransport> _HTTP;
    CGXAPIOperations *_journal;
    NSDictionary *_extension, *_operations;
    NSSet *_capabilities;
    NSMutableSet *_calls;
    NSString *_scope;
    NSUInteger _epoch, _requests;
}
- (void)cancel:(CGXConversationCatalogCall *)call;
@end
@interface CGXConversationCatalogCall : NSObject <CGXAPITask> {
@public
    CGXConversationCatalogProvider *owner;
    NSString *command;
    NSDictionary *parameters, *context;
    CGXAPIReply reply;
    id<CGXAPITask> child;
    BOOL terminal, dispatched, reserved;
}
@end
@implementation CGXConversationCatalogCall
- (void)cancel {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self cancel]; }); return; }
    if (!terminal) [owner cancel:self];
}
- (void)dealloc { [command release]; [parameters release]; [context release]; [reply release]; [child release]; [super dealloc]; }
@end

static id JSON(NSDictionary *v) { return v[@"json"]==NSNull.null ? nil : v[@"json"]; }
static BOOL Success(NSDictionary *v) {
    id raw=JSON(v); NSInteger status=[v[@"status"] integerValue];
    if (status==204) return !raw;
    return status==200 && [raw isKindOfClass:NSDictionary.class] && !raw[@"error"] &&
        CGXAPISchemaCheck(raw[@"success"],@{@"type":@"boolean",@"enum":@[@YES]},@{});
}
static NSDictionary *Receipt(NSString *op, NSDictionary *p, BOOL acknowledged, BOOL verified, NSDictionary *share) {
    NSString *action=[op isEqual:@"shares.create"]?@"share":[op componentsSeparatedByString:@"."].lastObject;
    return @{@"operationId":p[@"operationId"], @"conversationId":p[@"conversationId"], @"action":action,
        @"serverAcknowledged":@(acknowledged), @"verified":@(verified), @"title":p[@"title"]?:(id)NSNull.null,
        @"archived":[op isEqual:@"conversations.archive"]?@YES:[op isEqual:@"conversations.unarchive"]?@NO:(id)NSNull.null,
        @"pinned":p[@"pinned"]?:(id)NSNull.null, @"deleteRequested":@([op isEqual:@"conversations.delete"]), @"share":share?:(id)NSNull.null};
}
static NSDictionary *Summary(id raw, BOOL archiveRequired) {
    if (![raw isKindOfClass:NSDictionary.class] || !CGXIsUUIDString(raw[@"id"]) ||
        ![raw[@"title"] isKindOfClass:NSString.class] || [raw[@"title"] length]>2000 ||
        !CGXAPISchemaCheck(raw[@"is_archived"],@{@"type":@"boolean"},@{}) ||
        (archiveRequired && ![raw[@"is_archived"] isEqual:@YES]) ||
        (raw[@"is_starred"] && !CGXAPISchemaCheck(raw[@"is_starred"],@{@"type":@"boolean"},@{}))) return nil;
    return @{@"id":[raw[@"id"] lowercaseString], @"title":raw[@"title"], @"archived":raw[@"is_archived"], @"pinned":raw[@"is_starred"]?:@NO};
}
@implementation CGXConversationCatalogProvider
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary *)ext journalDirectory:(NSString *)directory capabilities:(NSSet *)caps error:(NSError **)error {
    if (!(self=[super init])) return nil;
    if (!next || !HTTP || ![caps isKindOfClass:NSSet.class] || ![ext[@"operations"] isKindOfClass:NSArray.class]) {
        if (error) *error=CGXAPIError(@"invalid_request",@"none"); [self release]; return nil;
    }
    _extension=[CGXAPIJSONSnapshot(ext,1024*1024) retain];
    if (!_extension) { if (error) *error=CGXAPIError(@"invalid_request",@"none"); [self release]; return nil; }
    NSMutableDictionary *ops=[NSMutableDictionary dictionary];
    for (NSDictionary *op in _extension[@"operations"]) { if (!CGXIsConversationCatalogOperation(op[@"id"]) || ops[op[@"id"]]) { if (error) *error=CGXAPIError(@"invalid_request",@"none"); [self release]; return nil; } ops[op[@"id"]]=op; }
    _next=[next retain]; _HTTP=[HTTP retain]; _operations=[ops copy];
    _capabilities=[caps copy]; _calls=[NSMutableSet new]; _journal=[[CGXAPIOperations alloc] initWithDirectory:directory error:error];
    if (!_extension || !_journal) { [self release]; return nil; } return self;
}
- (BOOL)current:(CGXConversationCatalogCall *)c { return !c->terminal && [c->context[@"key"] isEqual:_scope] && [c->context[@"generation"] unsignedIntegerValue]==_epoch; }
- (void)finish:(CGXConversationCatalogCall *)c result:(NSDictionary *)result error:(NSError *)error {
    if (c->terminal) return;
    [c retain]; c->terminal=YES;
    if (c->reserved) {
        NSString *state=error?([error.userInfo[@"dispatch"] isEqual:@"none"]?@"rejected":@"uncertain"):@"completed";
        if (![_journal finish:c->parameters[@"operationId"] scope:c->context[@"key"] state:state metadata:result?:@{} error:NULL]) { result=nil; error=CGXAPIError(@"storage_failure",@"possible"); }
    }
    CGXAPIReply callback=[[c->reply copy] autorelease]; [c->reply release]; c->reply=nil;
    id<CGXAPITask> task=[[c->child retain] autorelease]; [c->child release]; c->child=nil;
    [_calls removeObject:c]; if (error) [task cancel]; if (callback) callback(result,error); [c release];
}
- (void)cancel:(CGXConversationCatalogCall *)c { if (!c->terminal) [self finish:c result:nil error:CGXAPIError(@"cancelled",c->dispatched?@"possible":@"none")]; }
- (void)deactivate { for (CGXConversationCatalogCall *c in [[_calls.allObjects copy] autorelease]) [self cancel:c]; }
- (void)send:(NSURLRequest *)request call:(CGXConversationCatalogCall *)c completion:(CGXAPIReply)completion {
    if (!request) { [self finish:c result:nil error:CGXAPIError(@"invalid_request",@"none")]; return; }
    _requests++; c->dispatched=YES;
    id<CGXAPITask> task=[_HTTP request:request context:c->context completion:^(NSDictionary *r,NSError *e) {
        if (![self current:c]) return;
        if (e) [self finish:c result:nil error:CGXAPIError(e.userInfo[@"code"],e.userInfo[@"dispatch"])];
        else if (![r isKindOfClass:NSDictionary.class] || !CGXAPISchemaCheck(r[@"status"],@{@"type":@"integer",@"minimum":@100,@"maximum":@599},@{}) || !CGXAPIJSONSnapshot(r,4*1024*1024)) [self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",@"possible")];
        else completion(r,nil);
    }];
    if (c->terminal) [task cancel];
    else if (task) { [c->child release]; c->child=[task retain]; }
    else [self finish:c result:nil error:CGXAPIError(@"uncertain_outcome",@"possible")];
}
- (void)read:(CGXConversationCatalogCall *)c {
    [self send:CGXConversationCatalogRequest(c->command,c->parameters,NULL) call:c completion:^(NSDictionary *v,NSError *unused) {
        (void)unused; id raw=JSON(v); NSDictionary *result=nil; NSError *error=nil;
        if ([v[@"status"] integerValue]==404) error=CGXAPIError(@"not_found",@"none");
        else if ([v[@"status"] integerValue]!=200) error=CGXAPIError(@"upstream_error",@"none");
        else if ([c->command isEqual:@"shares.get"]) {
            if (![raw isKindOfClass:NSDictionary.class] || !CGXIsUUIDString(raw[@"conversation_id"]) || (raw[@"share_id"] && ![raw[@"share_id"] isEqual:c->parameters[@"shareId"]])) error=CGXAPIError(@"unknown_wire_shape",@"none");
            else {
                NSDictionary *conversation=CGXReadSharedConversation(raw,c->parameters[@"shareId"],&error);
                if (conversation) result=@{@"shareId":c->parameters[@"shareId"],@"conversation":conversation,@"readOnly":@YES};
            }
        } else {
            BOOL archive=[c->command isEqual:@"archives.list"]; id rows=archive?([raw isKindOfClass:NSDictionary.class]?raw[@"items"]:nil):raw;
            NSUInteger max=archive?[c->parameters[@"limit"] unsignedIntegerValue]:100;
            if (![rows isKindOfClass:NSArray.class] || [rows count]>max) error=CGXAPIError(@"unknown_wire_shape",@"none");
            else {
                NSMutableArray *items=[NSMutableArray array]; NSMutableSet *seen=[NSMutableSet set];
                for (id row in rows) {
                    if (!archive && (![row isKindOfClass:NSDictionary.class] || ![row[@"item_type"] isEqual:@"conversation"])) { error=CGXAPIError(@"unknown_wire_shape",@"none"); break; }
                    NSDictionary *item=Summary(archive?row:row[@"item"],archive);
                    if (!item || [seen containsObject:item[@"id"]]) { error=CGXAPIError(@"unknown_wire_shape",@"none"); break; }
                    [seen addObject:item[@"id"]]; if (!archive) { NSMutableDictionary *p=[[item mutableCopy] autorelease]; p[@"pinned"]=@YES; item=p; } [items addObject:item];
                }
                if (!error && archive) {
                    NSUInteger offset=[c->parameters[@"offset"] unsignedIntegerValue], next=offset+items.count;
                    BOOL valid=CGXAPISchemaCheck(raw[@"total"],@{@"type":@"integer",@"minimum":@0,@"maximum":@1000000},@{}) &&
                        [raw[@"offset"] isEqual:c->parameters[@"offset"]] && [raw[@"limit"] isEqual:c->parameters[@"limit"]] &&
                        (!items.count || [raw[@"total"] unsignedIntegerValue]>=next) &&
                        (items.count || [raw[@"total"] unsignedIntegerValue]<=offset) && (next<=10000 || next>=[raw[@"total"] unsignedIntegerValue]);
                    if (!valid) error=CGXAPIError(@"unknown_wire_shape",@"none");
                    else result=@{@"items":items,@"nextOffset":next<[raw[@"total"] unsignedIntegerValue]?@(next):(id)NSNull.null};
                } else if (!error) result=@{@"items":items};
            }
        }
        [self finish:c result:result error:error?:result?nil:CGXAPIError(@"unknown_wire_shape",@"none")];
    }];
}
- (void)reconcile:(CGXConversationCatalogCall *)c {
    NSError *error=nil; NSDictionary *record=[_journal record:c->parameters[@"operationId"] scope:_scope error:&error];
    NSString *op=record[@"command"]; NSDictionary *p=record[@"request"], *old=record[@"result"];
    if (!record || !CGXIsConversationCatalogMutation(op) || [record[@"state"] isEqual:@"rejected"]) { [self finish:c result:nil error:error?:CGXAPIError(@"invalid_operation_state",@"none")]; return; }
    BOOL share=[op isEqual:@"shares.create"]; NSString *sid=old[@"share"]==NSNull.null?nil:old[@"share"][@"id"];
    if (share && !sid) { [self finish:c result:nil error:CGXAPIError(@"uncertain_outcome",@"possible")]; return; }
    NSString *cid=p[@"conversationId"]?:old[@"conversationId"];
    NSURLRequest *request=CGXConversationCatalogRequest(share?@"shares.get":@"conversations.readback", share?@{@"shareId":sid}:@{@"conversationId":cid},NULL);
    [self send:request call:c completion:^(NSDictionary *v,NSError *unused) {
        (void)unused; id raw=JSON(v); BOOL verified=NO;
        NSString *action=old[@"action"]?:[op componentsSeparatedByString:@"."].lastObject;
        if (share) verified=[v[@"status"] integerValue]==200 && [raw isKindOfClass:NSDictionary.class] &&
            [raw[@"current_node"] isEqual:old[@"share"][@"currentNode"]] && [raw[@"share_id"] isEqual:sid];
        else if ([action isEqual:@"delete"]) {
            // A generic 404 can hide lack of access. Only an explicit deletion
            // response qualifies; absence from a history page never does.
            verified=[v[@"status"] integerValue]==404 && [raw isKindOfClass:NSDictionary.class] && [raw[@"error_code"] isEqual:@"conversation_deleted"];
        } else if ([v[@"status"] integerValue]==200 && [raw isKindOfClass:NSDictionary.class] && [raw[@"conversation_id"] isEqual:cid]) {
            if ([action isEqual:@"rename"]) verified=[raw[@"title"] isEqual:p[@"title"]?:old[@"title"]];
            else if ([action isEqual:@"pin"]) verified=CGXAPISchemaCheck(raw[@"is_starred"],@{@"type":@"boolean"},@{}) && [raw[@"is_starred"] isEqual:p[@"pinned"]?:old[@"pinned"]];
            else verified=CGXAPISchemaCheck(raw[@"is_archived"],@{@"type":@"boolean"},@{}) && [raw[@"is_archived"] isEqual:old?old[@"archived"]:@([action isEqual:@"archive"])];
        }
        if (!verified) { [self finish:c result:nil error:CGXAPIError(@"uncertain_outcome",@"possible")]; return; }
        NSMutableDictionary *receipt=[[old?:Receipt(op,p,NO,YES,nil) mutableCopy] autorelease]; receipt[@"verified"]=@YES;
        if (![record[@"state"] isEqual:@"completed"] && ![_journal finish:c->parameters[@"operationId"] scope:c->context[@"key"] state:@"completed" metadata:receipt error:NULL]) { [self finish:c result:nil error:CGXAPIError(@"storage_failure",@"possible")]; return; }
        [self finish:c result:receipt error:nil];
    }];
}
- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    if (!CGXIsConversationCatalogOperation(op)) { if ([op isEqual:@"auth.logout"]) [self deactivate]; return [_next execute:op parameters:p context:ctx event:event completion:reply]; }
    if (!NSThread.isMainThread || ![ctx[@"key"] isKindOfClass:NSString.class] || ![ctx[@"key"] length] || [ctx[@"key"] length]>256 ||
        !CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{}) ||
        !CGXAPISchemaCheck(p,_operations[op][@"requestSchema"],_extension[@"types"])) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return nil; }
    if (![_scope isEqual:ctx[@"key"]] || _epoch!=[ctx[@"generation"] unsignedIntegerValue]) { [self deactivate]; [_scope release]; _scope=[ctx[@"key"] copy]; _epoch=[ctx[@"generation"] unsignedIntegerValue]; }
    if (_calls.count>=8) { reply(nil,CGXAPIError(@"unavailable",@"none")); return nil; }
    NSMutableDictionary *canonical=[[CGXAPIJSONSnapshot(p,512*1024) mutableCopy] autorelease];
    for (NSString *k in @[@"operationId",@"conversationId",@"shareId",@"currentNode"]) if (canonical[k]) {
        if (!CGXIsUUIDString(canonical[k])) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return nil; }
        canonical[k]=[canonical[k] lowercaseString];
    }
    // Keep operation identity exact: Core also validates it in the response.
    if (p[@"operationId"] && ![p[@"operationId"] isEqual:canonical[@"operationId"]]) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return nil; }
    p=canonical;
    CGXConversationCatalogCall *c=[[[CGXConversationCatalogCall alloc] init] autorelease]; c->owner=self; c->command=[op copy]; c->parameters=[p retain]; c->context=[ctx copy]; c->reply=[reply copy]; [_calls addObject:c];
    if ([op isEqual:@"content.copyCode"]) { NSError *error=nil; NSDictionary *v=CGXCodeCopyPayload(p,&error); [self finish:c result:v error:error]; return c; }
    if (![_capabilities containsObject:op]) { [self finish:c result:nil error:CGXAPIError(@"capability_unverified",@"none")]; return c; }
    if ([op isEqual:@"conversations.reconcile"]) { [self reconcile:c]; return c; }
    if (!CGXIsConversationCatalogMutation(op)) { [self read:c]; return c; }
    NSError *error=nil; NSURLRequest *request=CGXConversationCatalogRequest(op,p,&error);
    if (!request || ![_journal reserve:p[@"operationId"] command:op request:p scope:_scope error:&error]) { [self finish:c result:nil error:error]; return c; }
    c->reserved=YES;
    if (![_journal finish:p[@"operationId"] scope:_scope state:@"uncertain" metadata:@{} error:&error]) { [self finish:c result:nil error:error]; return c; }
    [self send:request call:c completion:^(NSDictionary *v,NSError *unused) {
        (void)unused; NSDictionary *share=nil;
        if ([op isEqual:@"shares.create"]) {
            NSError *e=nil; share=[v[@"status"] integerValue]==200?CGXReadShareLink(JSON(v),nil,&e):nil;
            if (!share || ![share[@"currentNode"] isEqual:[p[@"currentNode"] lowercaseString]]) { [self finish:c result:nil error:CGXAPIError(e.userInfo[@"code"]?:@"unknown_wire_shape",@"possible")]; return; }
        } else if (!([op isEqual:@"conversations.delete"] && [v[@"status"]integerValue]>=200 && [v[@"status"]integerValue]<=299 && !JSON(v)) && !Success(v)) { [self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",@"possible")]; return; }
        [self finish:c result:Receipt(op,p,YES,NO,share) error:nil];
    }];
    return c;
}
- (void)didValidate:(NSString *)op result:(NSDictionary *)r context:(NSDictionary *)ctx { if ([_next respondsToSelector:_cmd]) [_next didValidate:op result:r context:ctx]; }
- (void)releaseCompletedDraft:(NSString *)draft context:(NSDictionary *)ctx { if ([_next respondsToSelector:_cmd]) [_next releaseCompletedDraft:draft context:ctx]; }
- (NSDictionary *)diagnostics { return @{@"activeCount":@(_calls.count), @"requests":@(_requests), @"automaticReplay":@NO, @"credentialsExposed":@NO}; }
- (void)dealloc { [self deactivate]; [_next release]; [_HTTP release]; [_journal release]; [_extension release]; [_operations release]; [_capabilities release]; [_calls release]; [_scope release]; [super dealloc]; }
@end
