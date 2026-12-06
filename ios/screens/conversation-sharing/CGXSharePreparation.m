#import "CGXSharePreparation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXRequestOutcome.h"
#import "../../api/CGXAPISchema.h"

@interface CGXSharePreparation () { CGXAPICore *_core; id<CGXAPITask> _task; NSUInteger _epoch, _generation, _reads, _dropped; NSString *_phase, *_conversationId, *_currentNode; NSError *_error; }
@end
@implementation CGXSharePreparation
@synthesize delegate = _delegate, phase = _phase, conversationId = _conversationId, currentNode = _currentNode, error = _error;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _phase = [@"idle" copy]; } return self; }
- (void)phase:(NSString *)p error:(NSError *)e {
    [_phase release]; _phase = [p copy]; [_error release]; _error = [e retain];
    [[self retain] autorelease]; [_delegate chatModelDidChange:self];
}
- (BOOL)retryAvailable {
    NSString *code = _error.userInfo[@"code"];
    return [_phase isEqual:@"failed"] && _conversationId && _error && ![code isEqual:@"stale_context"] && !CGXIsServiceStopSignal(code);
}
- (BOOL)prepareConversation:(NSString *)cid {
    if ([_phase isEqual:@"preparing"] || [_phase isEqual:@"cancelled"] || !_core || !CGXIsUUIDString(cid)) return NO;
    cid = [cid lowercaseString]; // UUID identity is case-insensitive; history IDs come back lowercase
    if (_conversationId && ![_conversationId isEqual:cid]) return NO; // one sheet, one conversation
    if (!_conversationId) _conversationId = [cid copy];
    [_currentNode release]; _currentNode = nil;
    NSUInteger epoch = ++_epoch, gen = CGXOperationContextGeneration(_core); _generation = gen; _reads++;
    [self phase:@"preparing" error:nil]; __block BOOL finished = NO, replied = NO;
    id<CGXAPITask> t = [_core perform:@"history.get" parameters:@{@"conversationId": cid} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES;
        if (replied || epoch != _epoch) { _dropped++; return; } // duplicate, cancelled or superseded: nothing applies
        replied = YES; [_task release]; _task = nil;
        if (gen != CGXOperationContextGeneration(_core)) { [self phase:@"failed" error:CGXAPIError(@"stale_context", @"none")]; return; } // another owner/context now
        if (e) { [self phase:@"failed" error:e]; return; }
        NSString *node = [r isKindOfClass:NSDictionary.class] ? r[@"currentNode"] : nil; NSArray *nodes = [r isKindOfClass:NSDictionary.class] ? r[@"nodes"] : nil; BOOL member = NO;
        BOOL uuid = CGXIsUUIDString(node), same = [r isKindOfClass:NSDictionary.class] && CGXIsUUIDString(r[@"id"]) && [[r[@"id"] lowercaseString] isEqual:cid];
        if (uuid && [nodes isKindOfClass:NSArray.class]) for (NSDictionary *n in nodes) if ([n isKindOfClass:NSDictionary.class] && [n[@"id"] isKindOfClass:NSString.class] && [[n[@"id"] lowercaseString] isEqual:[node lowercaseString]]) { member = YES; break; }
        if (!same || !uuid || !member) { [self phase:@"failed" error:CGXAPIError(@"invalid_response", @"none")]; return; }
        _currentNode = [node copy]; [self phase:@"ready" error:nil];
    }];
    if (!finished && epoch == _epoch) _task = [t retain];
    return YES;
}
- (BOOL)retry { return [self retryAvailable] && [self prepareConversation:_conversationId]; }
- (NSDictionary *)createParametersForConversation:(NSString *)cid {
    if (![_phase isEqual:@"ready"] || !_currentNode || !_conversationId || !CGXIsUUIDString(cid) || ![[cid lowercaseString] isEqual:_conversationId]) return nil;
    if (_generation != CGXOperationContextGeneration(_core)) { [_currentNode release]; _currentNode = nil; [self phase:@"failed" error:CGXAPIError(@"stale_context", @"none")]; return nil; } // prepared for another context
    return @{@"conversationId": _conversationId, @"currentNode": _currentNode, @"publish": @YES};
}
- (void)cancel { _epoch++; [_task cancel]; [_task release]; _task = nil; [_currentNode release]; _currentNode = nil; [_phase release]; _phase = [@"cancelled" copy]; }
- (NSDictionary *)diagnostics { return @{@"phase": _phase ?: @"", @"reads": @(_reads), @"droppedReplies": @(_dropped), @"ready": @(_currentNode != nil)}; }
- (void)dealloc { _delegate = nil; [self cancel]; [_core release]; [_phase release]; [_conversationId release]; [_currentNode release]; [_error release]; [super dealloc]; }
@end
