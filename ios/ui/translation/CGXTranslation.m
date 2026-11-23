#import "../common/CGXChatModelDelegate.h"
#import "CGXTranslation.h"
#import "../../chat/CGXChatUIState.h"
#import "../common/CGXModelValidation.h"
#import "../common/CGXRequestOutcome.h"

@interface CGXTranslation () { CGXAPICore *_core; id<CGXAPITask> _task; NSUInteger _epoch; NSString *_result, *_issue, *_op, *_signature, *_refusal; BOOL _busy, _uncertain; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXTranslation
@synthesize delegate = _delegate, busy = _busy, uncertain = _uncertain, result = _result, issue = _issue, operationId = _op, refusal = _refusal;
- (BOOL)refuse:(NSString *)why { [_refusal release]; _refusal = [why copy]; return NO; }
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) _core = [core retain]; return self; }
- (void)dealloc { _delegate = nil; [self cancel]; [_core release]; [_result release]; [_issue release]; [_op release]; [_signature release]; [_refusal release]; [super dealloc]; }
- (BOOL)translate:(NSString *)text from:(NSString *)source to:(NSString *)target {
    if (_busy) return [self refuse:@"busy"];
    if (![text isKindOfClass:[NSString class]] || ![text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length || text.length > 16000 || !CGXModelStringWithinLimit(target, 64)) return [self refuse:@"invalid"];
    if (CGXToolRequestsHalted()) return [self refuse:@"restricted"];
    NSString *signature = CGXRequestSignature(@"translate", @[text, CGXModelStringWithinLimit(source, 64) ? source : @"", target]);
    if (CGXRequestIsUnresolved(signature)) return [self refuse:@"not_repeated"]; // the same request may already have run
    [_refusal release]; _refusal = nil; [_signature release]; _signature = [signature copy];
    NSString *op = CGXChatUUID();
    [_op release]; _op = [op copy]; [_result release]; _result = nil; [_issue release]; _issue = nil; _uncertain = NO; _busy = YES;
    NSUInteger epoch = ++_epoch; __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:@"translation.translate" parameters:@{@"operationId": op, @"text": text, @"sourceLanguage": CGXModelStringWithinLimit(source, 64) ? source : (id)[NSNull null], @"targetLanguage": target} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return;
        [_task release]; _task = nil; _busy = NO;
        if (e || ![r[@"text"] isKindOfClass:[NSString class]]) {
            _issue = [(e ? CGXRequestIssueCode(e) : @"invalid_response") copy]; _uncertain = !e || CGXRequestMayHaveDispatched(e);
            if (_uncertain) CGXMarkRequestUnresolved(signature);
            if (CGXIsServiceStopSignal(_issue)) CGXHaltToolRequests();
        }
        else _result = [r[@"text"] copy];
        [_delegate chatModelDidChange:self];
    }];
    if (!finished && epoch == _epoch) _task = [t retain];
    [_delegate chatModelDidChange:self];
    return YES;
}
- (void)cancel {
    if (!_busy) return;
    // The request may already run on the service: it is not repeated, its result is not shown.
    _epoch++; [_task cancel]; [_task release]; _task = nil; _busy = NO; _uncertain = YES; CGXMarkRequestUnresolved(_signature);
    [_issue release]; _issue = [@"cancelled" copy];
}
@end
