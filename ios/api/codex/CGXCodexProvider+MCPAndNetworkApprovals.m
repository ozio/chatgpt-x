#import "CGXCodexOperation.h"
#import "CGXCodexRequestPolicy.h"


@implementation CGXCodexProvider (MCPAndNetworkApprovals)
- (BOOL)handlesMCPAndNetworkApprovalsOperation:(NSString *)operation {
    return [@[@"codex.network.list", @"codex.network.respond", @"codex.mcp.servers", @"codex.mcp.resource", @"codex.mcp.requests", @"codex.mcp.respond", @"codex.mcp.calls"] containsObject:operation];
}
- (id<CGXAPITask>)executeMCPAndNetworkApprovalsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
    NSString *identifier = p[@"operationID"];
    NSString *method = nil;
    NSMutableDictionary *params = [[p mutableCopy] autorelease];
    [params removeObjectForKey:@"operationID"];
    if ([op isEqual:@"codex.mcp.calls"]) {
        [self finishCollaborationSnapshot:op parameters:p reply:finish];
        return call;
    }
 if([op isEqual:@"codex.network.list"]||[op isEqual:@"codex.mcp.requests"]){if(p.count)goto invalid;BOOL network=[op isEqual:@"codex.network.list"];NSMutableArray*a=[NSMutableArray array];for(NSDictionary*r in[_session status][@"serverRequests"]){BOOL managed=[r[@"params"][@"networkApprovalContext"]isKindOfClass:NSDictionary.class];BOOL permission=[r[@"method"]isEqual:@"item/permissions/requestApproval"];BOOL mcp=[r[@"method"]isEqual:@"mcpServer/elicitation/request"];if(network?(managed||(permission&&[r[@"params"][@"permissions"][@"network"][@"enabled"]isEqual:@YES])):(mcp||permission))[a addObject:r];}finish(@{@"data":a},nil);return call;}
 else if([op isEqual:@"codex.network.respond"]||[op isEqual:@"codex.mcp.respond"]){if(!CGXCodexKeys(p,@[@"token",@"response",@"operationID"],@[])||![p[@"response"]isKindOfClass:NSDictionary.class])goto invalid;BOOL found=NO,network=[op isEqual:@"codex.network.respond"];for(NSDictionary*r in[_session status][@"serverRequests"])if([r[@"token"]isEqual:p[@"token"]]){BOOL mcp=[r[@"method"]isEqual:@"mcpServer/elicitation/request"];BOOL permission=[r[@"method"]isEqual:@"item/permissions/requestApproval"];BOOL managed=[r[@"params"][@"networkApprovalContext"]isKindOfClass:NSDictionary.class];found=network?((permission&&[r[@"params"][@"permissions"][@"network"][@"enabled"]isEqual:@YES])||managed):(mcp||permission);if(network&&permission){NSDictionary*g=p[@"response"][@"permissions"];if(![g isKindOfClass:NSDictionary.class]||([g[@"fileSystem"]isKindOfClass:NSDictionary.class]&&[g[@"fileSystem"]count]))found=NO;}}if(!found)goto invalid;NSError*e=nil;BOOL sent=[_session answer:p[@"token"]response:p[@"response"]operationID:identifier error:&e];finish(sent?@{@"state":@"responseSent",@"confirmed":@NO}:nil,e);return call;}
 else if([op isEqual:@"codex.mcp.servers"]){if(!CGXCodexKeys(p,@[],@[@"threadId",@"serverName",@"cursor",@"limit"]))goto invalid;method=@"mcpServerStatus/list";params[@"detail"]=@"full";}
 else if([op isEqual:@"codex.mcp.resource"]){if(!CGXCodexKeys(p,@[@"server",@"uri"],@[@"threadId",@"originCallId",@"connectorId"])||![_session hasMCPServer:p[@"server"]thread:p[@"threadId"]]||!CGXCodexText(p[@"uri"],4096,NO))goto invalid;method=@"mcpServer/resource/read";}
    else goto invalid;
    if ([self dispatchCollaborationMethod:method parameters:params forOperation:op original:p call:call reply:finish])
        return call;
invalid:
    finish(nil, CGXCodexError(@"invalid_request", NO));
    return call;
}

@end
