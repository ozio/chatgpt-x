#import "OR6CodexOperation.h"
#import "OR6CodexAutomations.h"
#import "pair/OR6CodexPairCrypto.h"
// Projects and local automations of the paired computer (both read only).
//   codex.projects.list     project/list: the computer's Codex projects with their root
//                           folders, in the user's order; tasks belong to a project by
//                           their folder.
//   codex.automations.list  $CODEX_HOME/automations/*/automation.toml read one by one
//                           with fs/readDirectory + fs/readFile and parsed on the phone.
static void Use9(OR6CodexOperation *c, id<OR6APITask> (^start)(void)) { if (c->done) return; NSUInteger serial = ++c->serial; id<OR6APITask> t = start(); if (!c->done && serial == c->serial) { [c->task release]; c->task = [t retain]; } }
static BOOL Folder(NSString *name) { return [name isKindOfClass:NSString.class] && name.length && name.length <= 128 && ![name hasPrefix:@"."] && [name rangeOfString:@"/"].location == NSNotFound; }

@implementation OR6CodexProvider (Nine)
- (BOOL)handles9:(NSString *)op { return [@[@"codex.projects.list", @"codex.automations.list"] containsObject:op]; }

- (void)readAutomations:(NSArray *)folders base:(NSString *)base into:(NSMutableArray *)out call:(OR6CodexOperation *)call finish:(OR6APIReply)finish {
    if (call->done) return;
    if (!folders.count) {
        [out sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            BOOL x = [a[@"status"] isEqual:@"ACTIVE"], y = [b[@"status"] isEqual:@"ACTIVE"];
            if (x != y) return x ? NSOrderedAscending : NSOrderedDescending;
            return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
        }];
        finish(@{@"data": out}, nil); return;
    }
    NSString *folder = folders[0]; NSArray *rest = [folders subarrayWithRange:NSMakeRange(1, folders.count - 1)];
    NSString *path = [[base stringByAppendingPathComponent:folder] stringByAppendingPathComponent:@"automation.toml"];
    Use9(call, ^id<OR6APITask> { return [_session request:@"fs/readFile" parameters:@{@"path": path} operationID:nil completion:^(NSDictionary *r, NSError *e) {
        if (call->done) return;
        // A folder without a readable automation.toml (removed, being written) is skipped.
        NSString *b64 = e ? nil : r[@"dataBase64"];
        NSData *data = b64.length <= 90000 ? OR6CodexPairDecode64(b64) : nil;
        NSString *text = data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : nil;
        NSDictionary *record = OR6CodexAutomationRecord(OR6CodexParseTOML(text), folder);
        if (record) [out addObject:record];
        if (e && ![@[@"not_found", @"invalid_request", @"upstream_error", @"schema_mismatch"] containsObject:e.userInfo[@"code"] ?: @""]) { finish(nil, e); return; }
        [self readAutomations:rest base:base into:out call:call finish:finish];
    }]; });
}

- (id<OR6APITask>)execute9:(NSString *)op parameters:(NSDictionary *)p completion:(OR6APIReply)cb {
    OR6CodexOperation *call = [[[OR6CodexOperation alloc] init] autorelease]; [_active addObject:call];
    call->reply = [^(NSDictionary *r, NSError *e) { [_active removeObject:call]; cb(r, e); } copy];
    OR6APIReply finish = ^(NSDictionary *r, NSError *e) { [call finish:r error:e]; };
    if ([op isEqual:@"codex.projects.list"]) {
        if (!OR6CodexKeys(p, @[], @[@"cursor"]) || (p[@"cursor"] && !OR6CodexText(p[@"cursor"], 2048, NO))) { finish(nil, OR6CodexError(@"invalid_request", NO)); return call; }
        NSMutableDictionary *q = [NSMutableDictionary dictionaryWithObject:@100 forKey:@"limit"]; if (p[@"cursor"]) q[@"cursor"] = p[@"cursor"];
        Use9(call, ^id<OR6APITask> { return [_session request:@"project/list" parameters:q operationID:nil completion:^(NSDictionary *r, NSError *e) {
            if (e) { finish(nil, e); return; }
            NSMutableArray *a = [NSMutableArray array];
            for (NSDictionary *x in r[@"data"]) {
                NSMutableArray *roots = [NSMutableArray array]; for (NSDictionary *root in x[@"roots"]) if (OR6CodexPath(root[@"path"]) && roots.count < 16) [roots addObject:root[@"path"]];
                if (a.count < 200) [a addObject:@{@"id": x[@"id"], @"name": x[@"name"], @"position": x[@"position"], @"recencyAt": x[@"recencyAt"] ?: [NSNull null], @"roots": roots}];
            }
            finish(@{@"data": a, @"nextCursor": r[@"nextCursor"] ?: [NSNull null]}, nil);
        }]; });
        return call;
    }
    // codex.automations.list
    if (p.count) { finish(nil, OR6CodexError(@"invalid_request", NO)); return call; }
    NSString *home = [_session codexHome];
    if (!OR6CodexPath(home)) { finish(nil, OR6CodexError(@"unavailable", NO)); return call; }
    NSString *base = [home stringByAppendingPathComponent:@"automations"];
    Use9(call, ^id<OR6APITask> { return [_session request:@"fs/readDirectory" parameters:@{@"path": base} operationID:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) { if ([e.userInfo[@"code"] isEqual:@"not_found"]) finish(@{@"data": @[]}, nil); else finish(nil, e); return; }
        NSMutableArray *folders = [NSMutableArray array];
        for (NSDictionary *x in r[@"entries"]) if ([x[@"isDirectory"] boolValue] && Folder(x[@"fileName"]) && folders.count < 40) [folders addObject:x[@"fileName"]];
        [self readAutomations:folders base:base into:[NSMutableArray array] call:call finish:finish];
    }]; });
    return call;
}
@end
