#import "CGXCodexOperation.h"
#import "CGXCodexRequestPolicy.h"

NSString *CGXCodexPlanToken(NSDictionary*s,NSString*turn){BOOL complete=NO;for(NSDictionary*t in s[@"turns"])if([t[@"id"]isEqual:turn]&&[t[@"status"]isEqual:@"completed"])complete=YES;if(!complete)return nil;for(NSDictionary*r in s[@"items"])if([r[@"turnId"]isEqual:turn]&&[r[@"item"][@"type"]isEqual:@"plan"])return CGXCodexDigest([turn stringByAppendingFormat:@"\n%@",r[@"item"][@"text"]]);return nil;}

@implementation CGXCodexProvider (CollaborationRequests)
- (BOOL)dispatchCollaborationMethod:(NSString *)method parameters:(NSMutableDictionary *)params
                      forOperation:(NSString *)op original:(NSDictionary *)p
                              call:(CGXCodexOperation *)call reply:(CGXAPIReply)finish {
    NSString *identifier = p[@"operationID"];
 for(NSString*k in @[@"threadId",@"model",@"serverName",@"originCallId",@"connectorId"])if(params[k]&&!CGXCodexID(params[k]))return NO;
 if(params[@"cursor"]&&!CGXCodexText(params[@"cursor"],4096,YES)&&params[@"cursor"]!=NSNull.null)return NO;
 if(params[@"limit"]&&!CGXAPISchemaCheck(params[@"limit"],@{@"type":@"integer",@"minimum":@1,@"maximum":@100},@{}))return NO;
 if([@[@"model/list",@"mcpServerStatus/list"]containsObject:method]&&!params[@"limit"])params[@"limit"]=@50;
 CGXCodexFollowTask(call,^id<CGXAPITask>{return[_session request:method parameters:params operationID:identifier completion:^(NSDictionary*r,NSError*e){if(e){finish(nil,e);return;}if([op isEqual:@"codex.model.set"]){NSDictionary*s=[_session settings:p[@"threadId"]];BOOL matched=[s[@"model"]isEqual:p[@"model"]]&&[s[@"effort"]isEqual:p[@"effort"]]&&(!p[@"serviceTier"]||[s[@"serviceTier"]isEqual:p[@"serviceTier"]]);finish(@{@"state":matched?@"confirmed":@"accepted",@"confirmed":@(matched)},nil);}else finish(r,nil);}];});return YES;
}
- (void)finishCollaborationSnapshot:(NSString *)op parameters:(NSDictionary *)p
                              reply:(CGXAPIReply)finish {
 if(!CGXCodexKeys(p,@[@"threadId"],@[])||!CGXCodexID(p[@"threadId"])){ finish(nil, CGXCodexError(@"invalid_request", NO)); return; }NSDictionary*s=[_session transcript:p[@"threadId"]];NSMutableArray*a=[NSMutableArray array];for(NSDictionary*r in s[@"items"]){NSString*t=r[@"item"][@"type"];if(([op isEqual:@"codex.plan.snapshot"]&&[t isEqual:@"plan"])||([op isEqual:@"codex.mcp.calls"]&&[t isEqual:@"mcpToolCall"])||([op isEqual:@"codex.review.snapshot"]&&[@[@"enteredReviewMode",@"exitedReviewMode"]containsObject:t])){NSMutableDictionary*row=[[r mutableCopy]autorelease];if([t isEqual:@"plan"]){NSString*token=CGXCodexPlanToken(s,r[@"turnId"]);if(token)row[@"planToken"]=token;}[a addObject:row];}}finish(@{@"data":a,@"plans":s[@"plans"]?:@[],@"needsReadback":s[@"needsReadback"]},nil);
}
@end
