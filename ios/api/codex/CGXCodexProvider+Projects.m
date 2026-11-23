#import "CGXCodexOperation.h"


@implementation CGXCodexProvider (Projects)
- (BOOL)handlesProjectsOperation:(NSString *)operation {
    return [@[@"codex.projects.list"] containsObject:operation];
}
- (id<CGXAPITask>)executeProjectsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    (void)op;
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
    if (!CGXCodexKeys(p, @[], @[@"cursor"]) || (p[@"cursor"] && !CGXCodexText(p[@"cursor"], 2048, NO))) { finish(nil, CGXCodexError(@"invalid_request", NO)); return call; }
    NSMutableDictionary *q = [NSMutableDictionary dictionaryWithObject:@100 forKey:@"limit"]; if (p[@"cursor"]) q[@"cursor"] = p[@"cursor"];
    CGXCodexFollowTask(call, ^id<CGXAPITask> { return [_session request:@"project/list" parameters:q operationID:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) { finish(nil, e); return; }
        NSMutableArray *a = [NSMutableArray array];
        for (NSDictionary *x in r[@"data"]) {
            NSMutableArray *roots = [NSMutableArray array]; for (NSDictionary *root in x[@"roots"]) if (CGXCodexPath(root[@"path"]) && roots.count < 16) [roots addObject:root[@"path"]];
            if (a.count < 200) [a addObject:@{@"id": x[@"id"], @"name": x[@"name"], @"position": x[@"position"], @"recencyAt": x[@"recencyAt"] ?: [NSNull null], @"roots": roots}];
        }
        finish(@{@"data": a, @"nextCursor": r[@"nextCursor"] ?: [NSNull null]}, nil);
    }]; });
    return call;
}

@end
