#import "CGXCodexOperation.h"

static BOOL IsChildTask(NSDictionary*t,NSString*parent){id source=t[@"source"];if(![source isKindOfClass:NSDictionary.class])return NO;id agent=source[@"subAgent"];return[agent isKindOfClass:NSDictionary.class]&&[agent[@"thread_spawn"]isKindOfClass:NSDictionary.class]&&[agent[@"thread_spawn"][@"parent_thread_id"]isEqual:parent]&&![t[@"id"]isEqual:parent];}

@implementation CGXCodexProvider (Subagents)
- (BOOL)handlesSubagentsOperation:(NSString *)operation {
    return [@[@"codex.subagents.list", @"codex.subagents.history"] containsObject:operation];
}
- (id<CGXAPITask>)executeSubagentsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    CGXCodexOperation *call = [self beginWorkspaceOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
 if([op isEqual:@"codex.subagents.list"]){if(!CGXCodexKeys(p,@[@"parentThreadId"],@[@"cursor",@"limit"])||!CGXCodexID(p[@"parentThreadId"])||(p[@"limit"]&&!CGXCodexIntegerInRange(p[@"limit"],1,100))||(p[@"cursor"]&&!CGXCodexText(p[@"cursor"],4096,NO)))goto invalid;NSMutableDictionary*q=[[p mutableCopy]autorelease];if(!q[@"limit"])q[@"limit"]=@50;CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/list"parameters:q operationID:nil completion:^(NSDictionary*r,NSError*e){if(e){finish(nil,e);return;}for(NSDictionary*t in r[@"data"])if(!IsChildTask(t,p[@"parentThreadId"])){finish(nil,CGXCodexError(@"invalid_response",NO));return;}finish(r,nil);}];});return call;}
 if([op isEqual:@"codex.subagents.history"]){if(!CGXCodexKeys(p,@[@"parentThreadId",@"threadId"],@[@"cursor",@"limit"])||!CGXCodexID(p[@"parentThreadId"])||!CGXCodexID(p[@"threadId"])||(p[@"limit"]&&!CGXCodexIntegerInRange(p[@"limit"],1,100))||(p[@"cursor"]&&!CGXCodexText(p[@"cursor"],4096,NO)))goto invalid;CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/read"parameters:@{@"threadId":p[@"threadId"],@"includeTurns":@NO}operationID:nil completion:^(NSDictionary*r,NSError*e){if(e){finish(nil,e);return;}if(!IsChildTask(r[@"thread"],p[@"parentThreadId"])){finish(nil,CGXCodexError(@"stale_context",NO));return;}NSMutableDictionary*q=[[p mutableCopy]autorelease];[q removeObjectForKey:@"parentThreadId"];if(!q[@"limit"])q[@"limit"]=@50;CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:@"thread/items/list"parameters:q operationID:nil completion:finish];});}];});return call;}
invalid:
    finish(nil, CGXCodexError(@"invalid_request", NO));
    return call;
}

@end
