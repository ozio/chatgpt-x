#import "CGXCodexOperation.h"
#import "CGXCodexRequestPolicy.h"

static BOOL Selection(CGXCodexSession*s,NSDictionary*p){if(!CGXCodexID(p[@"model"])||!CGXCodexID(p[@"effort"]))return NO;NSDictionary*m=[s model:p[@"model"]];if(!m)return NO;BOOL effort=NO;for(NSDictionary*r in m[@"supportedReasoningEfforts"])if([r[@"reasoningEffort"]isEqual:p[@"effort"]])effort=YES;if(!effort)return NO;if(p[@"serviceTier"]&&p[@"serviceTier"]!=NSNull.null){BOOL tier=NO;for(NSDictionary*t in m[@"serviceTiers"])if([t[@"id"]isEqual:p[@"serviceTier"]])tier=YES;if(!tier)return NO;}return YES;}
static NSDictionary*Mode(NSString*mode,NSDictionary*p){return@{@"mode":mode,@"settings":@{@"model":p[@"model"],@"reasoning_effort":p[@"effort"],@"developer_instructions":NSNull.null}};}

@implementation CGXCodexProvider (Planning)
- (BOOL)handlesPlanningOperation:(NSString *)operation {
    return [@[@"codex.models.list", @"codex.model.set", @"codex.settings.get", @"codex.plan.modes", @"codex.plan.start", @"codex.plan.execute", @"codex.plan.snapshot"] containsObject:operation];
}
- (id<CGXAPITask>)executePlanningOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
    NSString *identifier = p[@"operationID"];
    NSString *method = nil;
    NSMutableDictionary *params = [[p mutableCopy] autorelease];
    [params removeObjectForKey:@"operationID"];
    if ([op isEqual:@"codex.plan.snapshot"]) {
        [self finishCollaborationSnapshot:op parameters:p reply:finish];
        return call;
    }
 if([op isEqual:@"codex.models.list"]){if(!CGXCodexKeys(p,@[],@[@"cursor",@"limit",@"includeHidden"]))goto invalid;method=@"model/list";}
 else if([op isEqual:@"codex.plan.modes"]){if(p.count)goto invalid;method=@"collaborationMode/list";}
 else if([op isEqual:@"codex.settings.get"]){if(!CGXCodexKeys(p,@[@"threadId"],@[])||!CGXCodexID(p[@"threadId"]))goto invalid;NSDictionary*s=[_session settings:p[@"threadId"]];finish(s?@{@"settings":s,@"source":@"thread/settings/updated",@"confirmed":@YES}:@{@"confirmed":@NO},nil);return call;}
 else if([op isEqual:@"codex.model.set"]){if(!CGXCodexKeys(p,@[@"threadId",@"model",@"effort",@"operationID"],@[@"serviceTier"])||!Selection(_session,p))goto invalid;method=@"thread/settings/update";}
 else if([op isEqual:@"codex.plan.start"]||[op isEqual:@"codex.plan.execute"]){BOOL execute=[op isEqual:@"codex.plan.execute"];if(!CGXCodexKeys(p,execute?@[@"threadId",@"turnId",@"planToken",@"text",@"model",@"effort",@"operationID"]:@[@"threadId",@"text",@"model",@"effort",@"operationID"],@[@"serviceTier"])||!CGXCodexText(p[@"text"],16000,NO)||!Selection(_session,p)||![_session hasMode:execute?@"default":@"plan"])goto invalid;
  if(execute){NSString*token=CGXCodexPlanToken([_session transcript:p[@"threadId"]],p[@"turnId"]);if(!token||![token isEqual:p[@"planToken"]]){finish(nil,CGXCodexError(@"stale_context",NO));return call;}[params removeObjectForKey:@"turnId"];[params removeObjectForKey:@"planToken"];}
  method=@"turn/start";params[@"input"]=@[@{@"type":@"text",@"text":p[@"text"],@"text_elements":@[]}];params[@"clientUserMessageId"]=identifier?:@"";params[@"collaborationMode"]=Mode(execute?@"default":@"plan",p);[params removeObjectForKey:@"text"];
 }
    else goto invalid;
    if ([self dispatchCollaborationMethod:method parameters:params forOperation:op original:p call:call reply:finish])
        return call;
invalid:
    finish(nil, CGXCodexError(@"invalid_request", NO));
    return call;
}

@end
