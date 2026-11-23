#import "CGXCodexProvider.h"
#import <dispatch/dispatch.h>
#import "CGXCodexOperation.h"
@implementation CGXCodexOperation
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(done)return;void(^action)(void)=[[cancelAction copy]autorelease];if(action)action();[task cancel];if(!done)[self finish:nil error:CGXCodexError(@"cancelled",YES)];}
- (void)finish:(NSDictionary*)r error:(NSError*)e{if(done)return;done=YES;[self retain];[cancelAction release];cancelAction=nil;CGXAPIReply cb=[[reply copy]autorelease];[reply release];reply=nil;[task release];task=nil;if(cb)cb(r,e);[self release];}
- (void)dealloc{[task release];[reply release];[cancelAction release];[scopeKey release];[super dealloc];}
@end
// A transport may reply synchronously (including immediate validation errors).
// A later step must not be overwritten by the task returned by an earlier step.
void CGXCodexFollowTask(CGXCodexOperation*c,id<CGXAPITask>(^start)(void)){
 if(c->done)return;NSUInteger serial=++c->serial;id<CGXAPITask>task=start();
 if(!c->done&&serial==c->serial){[c->task release];c->task=[task retain];}
}
BOOL CGXCodexIntegerInRange(id value, long long minimum, long long maximum) {
    NSDictionary *schema = @{@"type": @"integer", @"minimum": @(minimum), @"maximum": @(maximum)};
    return CGXAPISchemaCheck(value, schema, @{});
}
static NSDictionary*Input(NSString*text){return@{@"type":@"text",@"text":text,@"text_elements":@[]};}
@implementation CGXCodexProvider
- (id)initWithSession:(CGXCodexSession*)s context:(NSDictionary*)c{if((self=[super init])){if(!s||!CGXAPIJSONSnapshot(c,8192)||![s matchesContext:c]){[self release];return nil;}_session=[s retain];_context=[CGXAPIJSONSnapshot(c,8192)retain];_active=[NSMutableSet new];}return self;}
- (CGXCodexOperation *)beginTrackedOperation:(CGXAPIReply)completion {
    CGXCodexOperation *operation = [[[CGXCodexOperation alloc] init] autorelease];
    [_active addObject:operation];
    operation->reply = [^(NSDictionary *result, NSError *error) {
        [_active removeObject:operation];
        completion(result, error);
    } copy];
    return operation;
}
- (CGXCodexOperation *)beginWorkspaceOperation:(CGXAPIReply)completion {
    if (!_interactionState) _interactionState = [NSMutableDictionary new];
    CGXCodexOperation *operation = [[[CGXCodexOperation alloc] init] autorelease];
    [_active addObject:operation];
    operation->reply = [^(NSDictionary *result, NSError *error) {
        if (operation->scopeKey) [_interactionState removeObjectForKey:operation->scopeKey];
        [_active removeObject:operation];
        completion(result, error);
    } copy];
    return operation;
}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)raw context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)cb{
 if(!cb)return nil;if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{cb(nil,CGXCodexError(@"invalid_request",NO));});return nil;}
 NSDictionary*p=CGXAPIJSONSnapshot(raw,[op isEqual:@"codex.attachments.prepare"]?2*1024*1024:65536);if(_deactivated||![ctx isEqual:_context]){cb(nil,CGXCodexError(@"stale_context",NO));return nil;}if(!p||!CGXCodexText(op,128,NO)){cb(nil,CGXCodexError(@"invalid_request",NO));return nil;}
 if ([self handlesTaskControlsOperation:op]) return [self executeTaskControlsOperation:op parameters:p completion:cb];
 if ([self handlesWorkspaceFilesOperation:op]) return [self executeWorkspaceFilesOperation:op parameters:p completion:cb];
 if ([self handlesAttachmentsOperation:op]) return [self executeAttachmentsOperation:op parameters:p completion:cb];
 if ([self handlesSubagentsOperation:op]) return [self executeSubagentsOperation:op parameters:p completion:cb];
 if ([self handlesPlanningOperation:op]) return [self executePlanningOperation:op parameters:p completion:cb];
 if ([self handlesMCPAndNetworkApprovalsOperation:op]) return [self executeMCPAndNetworkApprovalsOperation:op parameters:p completion:cb];
 if ([self handlesReviewOperation:op]) return [self executeReviewOperation:op parameters:p completion:cb];
 if ([self handlesConnectionCapabilitiesOperation:op]) return [self executeConnectionCapabilitiesOperation:op parameters:p completion:cb];
 if ([self handlesProjectsOperation:op]) return [self executeProjectsOperation:op parameters:p completion:cb];
 if ([self handlesAutomationsOperation:op]) return [self executeAutomationsOperation:op parameters:p completion:cb];
 CGXCodexOperation*call=[self beginTrackedOperation:cb];CGXAPIReply finish=^(NSDictionary*r,NSError*e){[call finish:r error:e];};
 NSString*method=nil;NSMutableDictionary*params=[[p mutableCopy]autorelease];NSString*identifier=p[@"operationID"];[params removeObjectForKey:@"operationID"];
 if([op isEqual:@"codex.home.get"]||[op isEqual:@"codex.secure-setup.status"]){if(p.count)goto invalid;finish([_session status],nil);return call;}
 if([op isEqual:@"codex.session.connect"]){if(p.count)goto invalid;call->cancelAction=[^{[_session disconnect];}copy];[_session setEventHandler:event];[_session connect:finish];return call;}
 if([op isEqual:@"codex.session.disconnect"]){if(p.count)goto invalid;[_session disconnect];finish(@{},nil);return call;}
 if([op isEqual:@"codex.recovery.journal"]){if(p.count)goto invalid;finish(@{@"records":[_session journal]},nil);return call;}
 if([op isEqual:@"codex.approvals.list"]||[op isEqual:@"codex.collaboration.list"]){if(p.count)goto invalid;BOOL input=[op hasPrefix:@"codex.collaboration"];NSMutableArray*a=[NSMutableArray array];for(NSDictionary*r in[_session status][@"serverRequests"])if(input?[r[@"method"]isEqual:@"item/tool/requestUserInput"]:[@[@"item/commandExecution/requestApproval",@"item/fileChange/requestApproval"]containsObject:r[@"method"]])[a addObject:r];finish(@{@"data":a},nil);return call;}
 if([op isEqual:@"codex.approvals.respond"]||[op isEqual:@"codex.collaboration.respond"]){if(!CGXCodexKeys(p,@[@"token",@"response",@"operationID"],@[]))goto invalid;BOOL input=[op hasPrefix:@"codex.collaboration"],found=NO;for(NSDictionary*r in[_session status][@"serverRequests"])if([r[@"token"]isEqual:p[@"token"]]&&(input?[r[@"method"]isEqual:@"item/tool/requestUserInput"]:[@[@"item/commandExecution/requestApproval",@"item/fileChange/requestApproval"]containsObject:r[@"method"]]))found=YES;if(!found)goto invalid;NSError*e=nil;BOOL sent=[_session answer:p[@"token"]response:p[@"response"]operationID:identifier error:&e];finish(sent?@{@"state":@"responseSent",@"confirmed":@NO}:nil,e);return call;}
 if([op isEqual:@"codex.transcript.snapshot"]||[op isEqual:@"codex.file-changes.list"]||[op isEqual:@"codex.commands.snapshot"]){if(!CGXCodexKeys(p,@[@"threadId"],@[])||!CGXCodexID(p[@"threadId"]))goto invalid;NSDictionary*s=[_session transcript:p[@"threadId"]];if([op isEqual:@"codex.transcript.snapshot"])finish(s,nil);else{NSMutableArray*a=[NSMutableArray array];NSString*kind=[op isEqual:@"codex.file-changes.list"]?@"fileChange":@"commandExecution";for(NSDictionary*r in s[@"items"])if([r[@"item"][@"type"]isEqual:kind])[a addObject:r];finish(@{@"data":a,@"needsReadback":s[@"needsReadback"]},nil);}return call;}
 if([op isEqual:@"codex.diff.turn"]){if(!CGXCodexKeys(p,@[@"threadId",@"turnId"],@[])||!CGXCodexID(p[@"threadId"])||!CGXCodexID(p[@"turnId"]))goto invalid;for(NSDictionary*d in[_session transcript:p[@"threadId"]][@"diffs"])if([d[@"turnId"]isEqual:p[@"turnId"]]){NSError*e=nil;NSDictionary*diff=CGXCodexParseDiff(d[@"diff"],&e);finish(diff,e);return call;}finish(nil,CGXCodexError(@"not_found",NO));return call;}
 if([op isEqual:@"codex.diff.parse"]){if(!CGXCodexKeys(p,@[@"patch"],@[]))goto invalid;NSError*e=nil;NSDictionary*r=CGXCodexParseDiff(p[@"patch"],&e);finish(r,e);return call;}
 if([op isEqual:@"codex.diff.compare"]){if(!CGXCodexKeys(p,@[@"cwd",@"mode",@"operationID"],@[@"base"])||!CGXCodexPath(p[@"cwd"]))goto invalid;NSArray*command=CGXCodexDiffCommand(p[@"mode"],p[@"base"]);if(!command)goto invalid;CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"command/exec"parameters:@{@"command":command,@"cwd":p[@"cwd"],@"timeoutMs":@15000,@"outputBytesCap":@131073,@"sandboxPolicy":@{@"type":@"readOnly",@"networkAccess":@NO},@"env":@{@"GIT_OPTIONAL_LOCKS":@"0",@"GIT_EXTERNAL_DIFF":(id)NSNull.null,@"GIT_DIFF_OPTS":(id)NSNull.null}}operationID:identifier completion:^(NSDictionary*r,NSError*e){if(e){finish(nil,e);return;}if(![r[@"exitCode"]isEqual:@0]){finish(nil,CGXCodexError(@"upstream_error",YES));return;}NSError*problem=nil;NSDictionary*diff=CGXCodexParseDiff(r[@"stdout"],&problem);finish(diff,problem);}];});return call;}
 if([op isEqual:@"codex.tasks.create"]){if(!CGXCodexKeys(p,@[@"cwd",@"text",@"operationID"],@[])||!CGXCodexPath(p[@"cwd"])||!CGXCodexText(p[@"text"],16000,NO)||!CGXCodexID(identifier)||identifier.length>200)goto invalid;
  CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"fs/getMetadata"parameters:@{@"path":p[@"cwd"]}operationID:nil completion:^(NSDictionary*r,NSError*e){if(e||![r[@"isDirectory"]isEqual:@YES]){finish(nil,e?:CGXCodexError(@"invalid_request",NO));return;}CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/start"parameters:@{@"cwd":p[@"cwd"],@"historyMode":@"paginated"}operationID:[identifier stringByAppendingString:@".thread"]completion:^(NSDictionary*created,NSError*problem){if(problem){finish(nil,problem);return;}NSString*t=created[@"thread"][@"id"];CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"turn/start"parameters:@{@"threadId":t,@"input":@[Input(p[@"text"])],@"clientUserMessageId":identifier}operationID:[identifier stringByAppendingString:@".turn"]completion:^(NSDictionary*turn,NSError*failure){if(failure){finish(nil,failure);return;}finish(@{@"thread":created[@"thread"],@"turn":turn[@"turn"]},nil);}];});}];});}];});return call;}
 if([op isEqual:@"codex.transcript.recover"]){
 if(!CGXCodexKeys(p,@[@"threadId",@"operationID"],@[])||!CGXCodexID(p[@"threadId"]))goto invalid;
 CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/resume"parameters:@{@"threadId":p[@"threadId"],@"excludeTurns":@YES}operationID:identifier completion:^(NSDictionary*resumed,NSError*e){if(e){finish(nil,e);return;}CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/turns/list"parameters:@{@"threadId":p[@"threadId"],@"itemsView":@"summary",@"limit":@50,@"sortDirection":@"desc"}operationID:nil completion:^(NSDictionary*turns,NSError*failure){if(failure){finish(nil,failure);return;}CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/items/list"parameters:@{@"threadId":p[@"threadId"],@"limit":@50,@"sortDirection":@"desc"}operationID:nil completion:^(NSDictionary*items,NSError*problem){if(problem){finish(nil,problem);return;}finish(@{@"thread":resumed[@"thread"],@"turnsPage":turns,@"itemsPage":items,@"snapshot":[_session transcript:p[@"threadId"]]},nil);}];});}];});}];});return call;
 }
 if([op isEqual:@"codex.workspace.create"]){if(!CGXCodexKeys(p,@[@"path",@"operationID"],@[])||!CGXCodexPath(p[@"path"]))goto invalid;CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"fs/createDirectory"parameters:@{@"path":p[@"path"],@"recursive":@NO}operationID:identifier completion:^(NSDictionary*r,NSError*e){(void)r;if(e){finish(nil,e);return;}CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"fs/getMetadata"parameters:@{@"path":p[@"path"]}operationID:nil completion:^(NSDictionary*metadata,NSError*problem){if(problem||![metadata[@"isDirectory"]isEqual:@YES])finish(nil,problem?:CGXCodexError(@"invalid_response",YES));else finish(@{@"path":p[@"path"],@"metadata":metadata,@"verified":@YES},nil);}];});}];});return call;}
 if([op isEqual:@"codex.tasks.list"]){if(!CGXCodexKeys(p,@[],@[@"cursor",@"limit",@"cwd",@"projectId",@"searchTerm",@"sortKey",@"sortDirection",@"archived"]))goto invalid;method=@"thread/list";if(p[@"cwd"]&&!CGXCodexPath(p[@"cwd"]))goto invalid;}
 else if([op isEqual:@"codex.tasks.read"]){if(!CGXCodexKeys(p,@[@"threadId"],@[]))goto invalid;method=@"thread/read";params[@"includeTurns"]=@NO;}
 else if([op isEqual:@"codex.transcript.resume"]){if(!CGXCodexKeys(p,@[@"threadId",@"operationID"],@[]))goto invalid;method=@"thread/resume";params[@"excludeTurns"]=@YES;}
 else if([op isEqual:@"codex.transcript.turns"]){if(!CGXCodexKeys(p,@[@"threadId"],@[@"cursor",@"limit",@"sortDirection"]))goto invalid;method=@"thread/turns/list";params[@"itemsView"]=@"summary";}
 else if([op isEqual:@"codex.transcript.items"]){if(!CGXCodexKeys(p,@[@"threadId"],@[@"turnId",@"cursor",@"limit",@"sortDirection"]))goto invalid;method=@"thread/items/list";}
 else if([op isEqual:@"codex.turn.start"]||[op isEqual:@"codex.turn.steer"]){BOOL steer=[op isEqual:@"codex.turn.steer"];if(!CGXCodexKeys(p,steer?@[@"threadId",@"expectedTurnId",@"text",@"operationID"]:@[@"threadId",@"text",@"operationID"],@[])||!CGXCodexText(p[@"text"],16000,NO))goto invalid;method=steer?@"turn/steer":@"turn/start";[params removeObjectForKey:@"text"];params[@"input"]=@[Input(p[@"text"])];params[@"clientUserMessageId"]=identifier?:@"";}
 else if([op isEqual:@"codex.turn.stop"]){if(!CGXCodexKeys(p,@[@"threadId",@"turnId",@"operationID"],@[]))goto invalid;method=@"turn/interrupt";}
 else if([op isEqual:@"codex.commands.list"]){if(!CGXCodexKeys(p,@[@"threadId"],@[@"cursor",@"limit"]))goto invalid;method=@"thread/backgroundTerminals/list";}
 else if([op isEqual:@"codex.commands.stop"]){if(!CGXCodexKeys(p,@[@"threadId",@"processId",@"operationID"],@[]))goto invalid;method=@"thread/backgroundTerminals/terminate";}
 else if([op isEqual:@"codex.workspace.list"]||[op isEqual:@"codex.workspace.validate"]){if(!CGXCodexKeys(p,@[@"path"],@[])||!CGXCodexPath(p[@"path"]))goto invalid;method=[op isEqual:@"codex.workspace.list"]?@"fs/readDirectory":@"fs/getMetadata";}
 else goto invalid;
 for(NSString*k in @[@"threadId",@"turnId",@"expectedTurnId",@"processId"])if(params[k]&&!CGXCodexID(params[k]))goto invalid;
 if(params[@"cursor"]&&!CGXCodexText(params[@"cursor"],4096,YES)&&params[@"cursor"]!=NSNull.null)goto invalid;
 if(params[@"limit"]&&!CGXAPISchemaCheck(params[@"limit"],@{@"type":@"integer",@"minimum":@1,@"maximum":@100},@{}))goto invalid;
 if([@[@"thread/list",@"thread/items/list",@"thread/turns/list",@"thread/backgroundTerminals/list"]containsObject:method]&&!params[@"limit"])params[@"limit"]=@50;
 CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:method parameters:params operationID:identifier completion:^(NSDictionary*r,NSError*e){if([op isEqual:@"codex.workspace.validate"]&&!e){if(![r[@"isDirectory"]isEqual:@YES])finish(nil,CGXCodexError(@"invalid_request",NO));else finish(@{@"path":p[@"path"],@"metadata":r,@"verified":@YES},nil);}else finish(r,e);}];});return call;
invalid:finish(nil,CGXCodexError(@"invalid_request",NO));return call;
}
- (NSDictionary*)diagnostics{return@{@"active":@(_active.count),@"UIConnected":@NO,@"deactivated":@(_deactivated)};}
- (void)deactivate{if(!NSThread.isMainThread)return;_deactivated=YES;[_interactionState removeAllObjects];for(id<CGXAPITask>t in [[_active.allObjects copy]autorelease])[t cancel];[_session deactivate];}
- (void)dealloc{[_session release];[_context release];[_active release];[_interactionState release];[super dealloc];}
@end
