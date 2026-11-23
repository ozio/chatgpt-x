#import "CGXCodexOperation.h"
#import "CGXCodexAutomations.h"
#import "pair/CGXCodexPairCrypto.h"

static BOOL Folder(NSString *name) { return [name isKindOfClass:NSString.class] && name.length && name.length <= 128 && ![name hasPrefix:@"."] && [name rangeOfString:@"/"].location == NSNotFound; }

@implementation CGXCodexProvider (Automations)
- (BOOL)handlesAutomationsOperation:(NSString *)operation {
    return [@[@"codex.automations.list"] containsObject:operation];
}
- (void)readAutomations:(NSArray *)folders base:(NSString *)base into:(NSMutableArray *)out call:(CGXCodexOperation *)call finish:(CGXAPIReply)finish {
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
    CGXCodexFollowTask(call, ^id<CGXAPITask> { return [_session request:@"fs/readFile" parameters:@{@"path": path} operationID:nil completion:^(NSDictionary *r, NSError *e) {
        if (call->done) return;
        // A folder without a readable automation.toml (removed, being written) is skipped.
        NSString *b64 = e ? nil : r[@"dataBase64"];
        NSData *data = b64.length <= 90000 ? CGXCodexPairDecode64(b64) : nil;
        NSString *text = data ? [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease] : nil;
        NSDictionary *record = CGXCodexAutomationRecord(CGXCodexParseTOML(text), folder);
        if (record) [out addObject:record];
        if (e && ![@[@"not_found", @"invalid_request", @"upstream_error", @"schema_mismatch"] containsObject:e.userInfo[@"code"] ?: @""]) { finish(nil, e); return; }
        [self readAutomations:rest base:base into:out call:call finish:finish];
    }]; });
}
- (id<CGXAPITask>)executeAutomationsOperation:(NSString *)op parameters:(NSDictionary *)p completion:(CGXAPIReply)cb {
    (void)op;
    CGXCodexOperation *call = [self beginTrackedOperation:cb];
    CGXAPIReply finish = ^(NSDictionary *result, NSError *error) { [call finish:result error:error]; };
    if (p.count) { finish(nil, CGXCodexError(@"invalid_request", NO)); return call; }
    NSString *home = [_session codexHome];
    if (!CGXCodexPath(home)) { finish(nil, CGXCodexError(@"unavailable", NO)); return call; }
    NSString *base = [home stringByAppendingPathComponent:@"automations"];
    CGXCodexFollowTask(call, ^id<CGXAPITask> { return [_session request:@"fs/readDirectory" parameters:@{@"path": base} operationID:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) { if ([e.userInfo[@"code"] isEqual:@"not_found"]) finish(@{@"data": @[]}, nil); else finish(nil, e); return; }
        NSMutableArray *folders = [NSMutableArray array];
        for (NSDictionary *x in r[@"entries"]) if ([x[@"isDirectory"] boolValue] && Folder(x[@"fileName"]) && folders.count < 40) [folders addObject:x[@"fileName"]];
        [self readAutomations:folders base:base into:[NSMutableArray array] call:call finish:finish];
    }]; });
    return call;
}

@end
