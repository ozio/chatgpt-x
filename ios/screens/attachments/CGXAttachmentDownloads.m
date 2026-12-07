#import "../common/CGXChatModelDelegate.h"
#import "CGXAttachmentDownloads.h"
#import "../../chat/CGXChatUIState.h"
#import "../common/CGXModelValidation.h"
#import "../common/CGXRequestOutcome.h"
#import "CGXFilePresentation.h"

@interface CGXAttachmentDownloads () { CGXAPICore *_core; NSMutableDictionary *_states, *_tasks, *_signatures; NSUInteger _epoch; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXAttachmentDownloads
@synthesize delegate = _delegate;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _states = [NSMutableDictionary new]; _tasks = [NSMutableDictionary new]; _signatures = [NSMutableDictionary new]; } return self; }
- (void)dealloc { _delegate = nil; [self cancelAll]; [_core release]; [_states release]; [_tasks release]; [_signatures release]; [super dealloc]; }
- (NSString *)keyFor:(NSString *)file message:(NSString *)message { return [NSString stringWithFormat:@"%@|%@", message ?: @"", file ?: @""]; }
- (NSDictionary *)stateForFile:(NSString *)fileId message:(NSString *)messageId { return _states[[self keyFor:fileId message:messageId]] ?: @{@"state": @"ready", @"progress": @0}; }
- (BOOL)download:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId {
    NSString *key = [self keyFor:fileId message:messageId], *signature = CGXRequestSignature(@"download", @[conversationId ?: @"", key]);
    NSString *sandbox = [fileId isKindOfClass:NSString.class] && [fileId hasPrefix:@"sandbox:/mnt/data/"] && [fileId length] <= 520 ? [fileId substringFromIndex:8] : nil; // a Code Interpreter file the answer links
    if ((!sandbox && !CGXIsMessageFileID(fileId)) || !CGXModelStringWithinLimit(messageId, 128) || !CGXModelStringWithinLimit(conversationId, 128) || CGXToolRequestsHalted()) return NO;
    // Only ready or a proven no-dispatch failure may start; unknown outcomes and stop signals never repeat.
    NSString *state = _states[key][@"state"];
    if ((state && ![@[@"ready", @"failed"] containsObject:state]) || CGXRequestIsUnresolved(signature)) return NO;
    NSString *op = CGXChatUUID();
    _states[key] = @{@"state": @"downloading", @"progress": @0, @"operationId": op};
    NSUInteger epoch = _epoch; __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:@"assets.download" parameters:@{@"operationId": op, @"conversationId": conversationId, @"messageId": messageId, (sandbox ? @"sandboxPath" : @"fileId"): sandbox ?: fileId} event:^(NSDictionary *event) {
        NSDictionary *p = event[@"payload"];
        if (epoch != _epoch || finished || ![p[@"operationId"] isEqual:op]) return;
        // Each change re-renders the chat: report progress in 2 % steps, not on every chunk.
        double progress = floor(MIN(1.0, [p[@"completedBytes"] doubleValue] / MAX(1.0, [p[@"totalBytes"] doubleValue])) * 50) / 50;
        if ([_states[key][@"progress"] doubleValue] == progress && [_states[key][@"state"] isEqual:@"downloading"]) return;
        _states[key] = @{@"state": @"downloading", @"progress": @(progress), @"operationId": op};
        [_delegate chatModelDidChange:self];
    } completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return; [_tasks removeObjectForKey:key]; [_signatures removeObjectForKey:key];
        if (e || !CGXModelStringWithinLimit(r[@"assetId"], 128)) {
            NSString *code = e ? CGXRequestIssueCode(e) : @"invalid_response";
            NSString *outcome = [code isEqual:@"not_found"] || [code isEqual:@"expired"] ? @"unavailable" : CGXIsServiceStopSignal(code) ? @"blocked" : (!e || CGXRequestMayHaveDispatched(e)) ? @"uncertain" : @"failed";
            if ([outcome isEqual:@"uncertain"]) CGXMarkRequestUnresolved(signature);
            if ([outcome isEqual:@"blocked"]) CGXHaltToolRequests();
            _states[key] = @{@"state": outcome, @"progress": @0, @"issue": code};
        } else _states[key] = @{@"state": @"saved", @"progress": @1, @"assetId": r[@"assetId"], @"bytes": r[@"bytes"] ?: @0, @"name": r[@"name"] ?: @""};
        [_delegate chatModelDidChange:self];
    }];
    if (!finished && epoch == _epoch) { _tasks[key] = t; [_signatures setObject:signature forKey:key]; }
    [_delegate chatModelDidChange:self];
    return YES;
}
- (void)cancelAll {
    // A cancelled download may already have reached the service: unknown, not repeated.
    _epoch++;
    for (NSString *key in _tasks.allKeys) { [(id<CGXAPITask>)_tasks[key] cancel]; CGXMarkRequestUnresolved(_signatures[key]); _states[key] = @{@"state": @"uncertain", @"progress": @0, @"issue": @"cancelled"}; }
    [_tasks removeAllObjects]; [_signatures removeAllObjects];
}
@end
