#import "CGXScopedOperation.h"
#import "CGXOperationAccess.h"
#import "../../api/CGXAPISchema.h"
#import "../../localization/CGXLocalization.h"

@interface CGXScopedOperation () { CGXAPICore *_core; id<CGXAPITask> _task; NSUInteger _epoch; NSString *_operation; NSDictionary *_result, *_lastEvent; NSError *_error; NSUInteger _events; BOOL _busy; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXScopedOperation
@synthesize delegate = _delegate, busy = _busy, operation = _operation, result = _result, lastEvent = _lastEvent, error = _error, events = _events;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) _core = [core retain]; return self; }
- (void)changed { [[self retain] autorelease]; [_delegate chatModelDidChange:self]; }
- (BOOL)perform:(NSString *)op parameters:(NSDictionary *)p {
    if (!CGXCanPerformOperation(_core, op) || ![p isKindOfClass:NSDictionary.class]) return NO;
    [self cancel];
    NSUInteger epoch = ++_epoch; _busy = YES; [_operation release]; _operation = [op copy];
    [_result release]; _result = nil; [_error release]; _error = nil; [_lastEvent release]; _lastEvent = nil; _events = 0;
    __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:op parameters:p event:^(NSDictionary *ev) {
        if (epoch != _epoch) return; _events++; [_lastEvent release]; _lastEvent = [ev copy]; [self changed];
    } completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return;
        _busy = NO; [_task release]; _task = nil; [_result release]; _result = [r copy]; [_error release]; _error = [e retain];
        [self changed];
    }];
    if (!finished && epoch == _epoch) _task = [t retain];
    if (!finished) [self changed];
    return YES;
}
- (void)cancel { _epoch++; [_task cancel]; [_task release]; _task = nil; _busy = NO; }
- (void)reset { [self cancel]; [_result release]; _result = nil; [_error release]; _error = nil; [_operation release]; _operation = nil; [_lastEvent release]; _lastEvent = nil; _events = 0; }
- (void)dealloc { [self cancel]; [_core release]; [_operation release]; [_result release]; [_error release]; [_lastEvent release]; [super dealloc]; }
@end
