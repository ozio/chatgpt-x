#import "CGXJournaledMutation.h"
#import "CGXOperationAccess.h"
#import "CGXRequestOutcome.h"
#import "CGXUnresolvedIntents.h"
#import "../../api/CGXAPISchema.h"

@interface CGXJournaledMutation () { CGXAPICore *_core; NSString *_reconcile, *_phase, *_operationId, *_operation, *_intent; NSDictionary *_receipt; NSError *_error; id<CGXAPITask> _task; NSUInteger _epoch; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXJournaledMutation
@synthesize delegate = _delegate, phase = _phase, operationId = _operationId, operation = _operation, intent = _intent, receipt = _receipt, error = _error;
- (id)initWithCore:(CGXAPICore *)core reconcile:(NSString *)reconcile {
    if ((self = [super init])) { _core = [core retain]; _reconcile = [reconcile copy]; _phase = [@"idle" copy]; }
    return self;
}
// verified: read-back proof — receipt.verified, a confirmed delete, or a mutation receipt
// {state:"completed", confirmed:true} (those contracts name their read-back "confirmed").
// Some account receipts also use state:"verified" (with verified:true); an acknowledged/local receipt is not proof.
- (BOOL)verified { return [_receipt[@"verified"] isEqual:@YES] || [_receipt[@"deleted"] isEqual:@YES] || ([_receipt[@"confirmed"] isEqual:@YES] && [_receipt[@"state"] isEqual:@"completed"]) || ([_receipt[@"state"] isEqual:@"verified"] && ![_receipt[@"verified"] isEqual:@NO]); }
- (void)phase:(NSString *)p { [_phase release]; _phase = [p copy]; [[self retain] autorelease]; [_delegate chatModelDidChange:self]; }
- (void)finish:(NSDictionary *)r error:(NSError *)e epoch:(NSUInteger)epoch {
    if (epoch != _epoch) return;
    [_task release]; _task = nil; [_error release]; _error = [e retain];
    if (r) { [_receipt release]; _receipt = [r copy]; }
    NSString *code = e.userInfo[@"code"];
    if (!e) { if ([self verified]) CGXForgetUnresolvedIntent(_intent); [self phase:@"done"]; return; }
    if (CGXIsServiceStopSignal(code)) { [self phase:@"blocked"]; return; }
    BOOL none = [e.userInfo[@"dispatch"] isEqual:@"none"] && ![code isEqual:@"cancelled"] && ![code isEqual:@"uncertain_outcome"];
    if (none && ![_phase isEqual:@"reconciling"]) { [self phase:@"failed"]; return; }
    CGXMarkIntentUnresolved(_intent);
    [self phase:@"uncertain"];
}
- (BOOL)perform:(NSString *)op parameters:(NSDictionary *)p intent:(NSString *)intent { return [self perform:op parameters:p intent:intent operationId:nil]; }
- (BOOL)perform:(NSString *)op parameters:(NSDictionary *)p intent:(NSString *)intent operationId:(NSString *)given {
    if ([_phase isEqual:@"running"] || [_phase isEqual:@"reconciling"] || [_phase isEqual:@"uncertain"] || [_phase isEqual:@"blocked"]) return NO;
    if (!CGXCanPerformOperation(_core, op) || CGXIntentIsUnresolved(intent) || ![p isKindOfClass:NSDictionary.class]) return NO;
    if (given && (!CGXIsUUIDString(given) || ![given isEqual:given.lowercaseString])) return NO; // the host bound exactly this canonical value: never altered
    NSMutableDictionary *q = [[p mutableCopy] autorelease];
    [_operationId release]; _operationId = [(given ?: CGXNewOperationID()) copy]; q[@"operationId"] = _operationId; // immutable for this intent
    [_operation release]; _operation = [op copy]; [_intent release]; _intent = [intent copy]; [_receipt release]; _receipt = nil;
    NSUInteger epoch = ++_epoch; __block BOOL finished = NO;
    [self phase:@"running"];
    id<CGXAPITask> t = [_core perform:op parameters:q event:nil completion:^(NSDictionary *r, NSError *e) { finished = YES; [self finish:r error:e epoch:epoch]; }];
    if (!finished && epoch == _epoch) _task = [t retain];
    return YES;
}
- (BOOL)reconcile {
    BOOL open = [_phase isEqual:@"uncertain"] || ([_phase isEqual:@"done"] && ![self verified]);
    if (!open || !_operationId || !_reconcile || !CGXCanPerformOperation(_core, _reconcile)) return NO;
    NSUInteger epoch = ++_epoch; __block BOOL finished = NO;
    [self phase:@"reconciling"];
    id<CGXAPITask> t = [_core perform:_reconcile parameters:@{@"operationId": _operationId} event:nil completion:^(NSDictionary *r, NSError *e) { finished = YES; [self finish:r error:e epoch:epoch]; }];
    if (!finished && epoch == _epoch) _task = [t retain];
    return YES;
}
- (void)cancel {
    if (!_task) return;
    BOOL running = [_phase isEqual:@"running"];
    _epoch++; [_task cancel]; [_task release]; _task = nil;
    if (running) CGXMarkIntentUnresolved(_intent);
    [self phase:@"uncertain"]; // reconciling also returns to uncertain: the write stays unknown
}
- (void)dealloc { if ([_phase isEqual:@"running"]) CGXMarkIntentUnresolved(_intent); _epoch++; [_task cancel]; [_task release]; [_core release]; [_reconcile release]; [_phase release]; [_operationId release]; [_operation release]; [_intent release]; [_receipt release]; [_error release]; [super dealloc]; }
@end
