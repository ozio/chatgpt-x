#import "CGXCodexProvider.h"
@interface CGXCodexOperation:NSObject<CGXAPITask>{@public id<CGXAPITask> task;CGXAPIReply reply;void(^cancelAction)(void);BOOL done;NSUInteger serial;NSString *scopeKey;}
- (void)finish:(NSDictionary*)result error:(NSError*)error;
@end

void CGXCodexFollowTask(CGXCodexOperation *operation, id<CGXAPITask> (^start)(void));
BOOL CGXCodexIntegerInRange(id value, long long minimum, long long maximum);
NSString *CGXCodexPlanToken(NSDictionary *snapshot, NSString *turn);

@interface CGXCodexProvider (TrackedOperations)
- (CGXCodexOperation *)beginTrackedOperation:(CGXAPIReply)completion;
- (CGXCodexOperation *)beginWorkspaceOperation:(CGXAPIReply)completion;
@end

@interface CGXCodexProvider (CollaborationRequests)
- (BOOL)dispatchCollaborationMethod:(NSString *)method parameters:(NSMutableDictionary *)parameters
                      forOperation:(NSString *)operation original:(NSDictionary *)original
                              call:(CGXCodexOperation *)call reply:(CGXAPIReply)finish;
- (void)finishCollaborationSnapshot:(NSString *)operation parameters:(NSDictionary *)parameters
                              reply:(CGXAPIReply)finish;
@end

@interface CGXCodexProvider (TaskControls)
- (BOOL)handlesTaskControlsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeTaskControlsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (WorkspaceFiles)
- (BOOL)handlesWorkspaceFilesOperation:(NSString *)operation;
- (id<CGXAPITask>)executeWorkspaceFilesOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Attachments)
- (BOOL)handlesAttachmentsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeAttachmentsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Subagents)
- (BOOL)handlesSubagentsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeSubagentsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Planning)
- (BOOL)handlesPlanningOperation:(NSString *)operation;
- (id<CGXAPITask>)executePlanningOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (MCPAndNetworkApprovals)
- (BOOL)handlesMCPAndNetworkApprovalsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeMCPAndNetworkApprovalsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Review)
- (BOOL)handlesReviewOperation:(NSString *)operation;
- (id<CGXAPITask>)executeReviewOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (ConnectionCapabilities)
- (BOOL)handlesConnectionCapabilitiesOperation:(NSString *)operation;
- (id<CGXAPITask>)executeConnectionCapabilitiesOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Projects)
- (BOOL)handlesProjectsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeProjectsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end

@interface CGXCodexProvider (Automations)
- (BOOL)handlesAutomationsOperation:(NSString *)operation;
- (id<CGXAPITask>)executeAutomationsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb;
@end
