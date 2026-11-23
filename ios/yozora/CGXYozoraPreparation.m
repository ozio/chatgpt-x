#import "CGXYozoraPreparation.h"
#import "../chat/CGXChatNativePolicy.h"
#import "CGXYozoraRuntime.h"
#import "yozora_core.h"
#include <mach/mach_time.h>
#include <unistd.h>

static NSString *const DocumentURL = @"https://chatgpt.com/robots.txt";

static double Monotonic(void) {
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    return (double)mach_absolute_time() * base.numer / base.denom / 1e9;
}

static NSString *JSArgument(id value) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:@[value] options:0 error:NULL];
    NSString *array = [[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] autorelease];
    return [NSString stringWithFormat:@"(%@)[0]", array];
}

static NSString *Evaluate(yozora_core *core, NSString *script) {
    char *result = yozora_core_run_script(core, script.UTF8String);
    NSString *string = result ? [NSString stringWithUTF8String:result] : nil;
    free(result);
    return string;
}

@implementation CGXYozoraPreparation {
    dispatch_queue_t _worker;
    yozora_core *_core; // Accessed only on _worker.
    CGXChatPreparationState *_state;
    NSString *_roots, *_fonts, *_source, *_bridge, *_issue, *_reserved, *_attempt;
    NSDictionary *_pendingResult;
    NSUInteger _epoch, _pageLoads;
    BOOL _loading, _ready, _evaluating;
}

- (id)initWithRoots:(NSString *)roots {
    if ((self = [super init])) {
        _roots = [(CGXYozoraTrustPath() ?: roots) copy];
        _fonts = [CGXYozoraFontPath() copy];
        NSBundle *bundle = [NSBundle mainBundle];
        _source = [[NSString alloc] initWithContentsOfFile:[bundle pathForResource:@"MinimalSentinelCore" ofType:@"js"]
                                                    encoding:NSUTF8StringEncoding error:NULL];
        _bridge = [[NSString alloc] initWithContentsOfFile:[bundle pathForResource:@"sentinel-bridge" ofType:@"js"]
                                                    encoding:NSUTF8StringEncoding error:NULL];
        _worker = dispatch_queue_create("io.ozio.chatgptx.yozoraprobe", DISPATCH_QUEUE_SERIAL);
        _state = [CGXChatPreparationState new];
    }
    return self;
}

- (void)fail:(NSString *)issue {
    [_issue release];
    _issue = [issue copy];
    [_state cancel];
}

- (void)prepareForContext:(NSDictionary *)context {
    if (![_state matchesContext:context]) {
        [self deactivate];
        if (![_state bindContext:context]) return;
    }
    if (_loading || _ready || _issue) return;
    _loading = YES;
    ++_pageLoads;
    NSUInteger epoch = _epoch;
    dispatch_async(_worker, ^{
        @autoreleasepool {
            char detail[256] = {0};
            _core = yozora_core_create(_fonts.fileSystemRepresentation, _roots.fileSystemRepresentation, detail, sizeof(detail));
            NSString *issue = @"engine_create_failed";
            if (_core) {
                yozora_core_resize(_core, 320, 480, 1);
                if (yozora_core_load(_core, DocumentURL.UTF8String, detail, sizeof(detail))) {
                    issue = @"document_timeout";
                    for (unsigned wait = 0; wait < 200; ++wait) {
                        yozora_load_state state = yozora_core_state(_core);
                        if (state == YOZORA_LOAD_FAILED) {
                            issue = yozora_core_page_error(_core) == YOZORA_PAGE_ERROR_TLS
                                ? @"tls_rejected" : @"document_failed";
                            break;
                        }
                        if (state == YOZORA_LOAD_COMPLETE) {
                            NSString *address = [NSString stringWithUTF8String:yozora_core_url(_core) ?: ""];
                            issue = @"unexpected_document";
                            if ([address isEqual:DocumentURL] && yozora_core_is_secure(_core)) {
                                NSString *guard = Evaluate(_core, @"String(window===window.top && location.href==='https://chatgpt.com/robots.txt' && document.contentType==='text/plain' && !!document.body && document.body.textContent.indexOf('User-agent') >= 0)");
                                NSString *status = nil;
                                if (_source.length && _bridge.length && [guard isEqual:@"true"]) {
                                    Evaluate(_core, _source);
                                    status = Evaluate(_core, _bridge);
                                }
                                issue = [status isEqual:@"installed"] ? nil : (status ?: @"bridge_no_result");
                            }
                            break;
                        }
                        usleep(50000);
                    }
                } else {
                    issue = @"navigation_refused";
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (epoch != _epoch) return;
                _loading = NO;
                _ready = !issue;
                if (issue) [self fail:issue];
            });
        }
    });
}

- (BOOL)isReadyForContext:(NSDictionary *)context {
    return _ready && !_issue && [_state matchesContext:context];
}

- (NSString *)userAgentForContext:(NSDictionary *)context {
    return [self isReadyForContext:context] ? [NSString stringWithUTF8String:yozora_user_agent()] : nil;
}

- (BOOL)reserveAttempt:(NSString *)nonce context:(NSDictionary *)context {
    if (!CGXNativeUUIDIsValid(nonce)) return NO;
    [self prepareForContext:context];
    if (_issue || ![_state matchesContext:context] || (_reserved && ![_reserved isEqual:nonce])) return NO;
    if (!_reserved) _reserved = [nonce copy];
    return YES;
}

- (void)evaluate:(NSString *)script nonce:(NSString *)nonce completion:(void (^)(NSString *))completion {
    NSUInteger epoch = _epoch;
    _evaluating = YES;
    dispatch_async(_worker, ^{
        @autoreleasepool {
            NSString *result = Evaluate(_core, script);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (epoch != _epoch || ![_attempt isEqual:nonce]) return;
                _evaluating = NO;
                completion(result);
            });
        }
    });
}

- (BOOL)beginAttempt:(NSString *)nonce context:(NSDictionary *)context {
    if (![self isReadyForContext:context] || ![_reserved isEqual:nonce] || _attempt ||
        ![_state beginAttempt:nonce context:context now:Monotonic()]) return NO;
    _attempt = [nonce copy];
    [self evaluate:[NSString stringWithFormat:@"window.__CGXMinimalSentinel.begin(%@)", JSArgument(nonce)]
              nonce:nonce completion:^(NSString *result) {
        if (![result isEqual:@"started"]) [self fail:@"begin_failed"];
    }];
    return YES;
}

- (NSDictionary *)pollAttempt:(NSString *)nonce context:(NSDictionary *)context {
    if (_issue) return @{@"phase": @"failed", @"issue": _issue};
    if (![_attempt isEqual:nonce] || ![self isReadyForContext:context])
        return @{@"phase": @"failed", @"issue": @"stale_context"};
    if (_pendingResult) {
        NSDictionary *result = [[_pendingResult retain] autorelease];
        [_pendingResult release];
        _pendingResult = nil;
        return result;
    }
    if (!_evaluating) {
        [self evaluate:[NSString stringWithFormat:@"window.__CGXMinimalSentinel.take(%@)", JSArgument(nonce)]
                  nonce:nonce completion:^(NSString *result) {
            NSData *bytes = result.length < 200000 ? [result dataUsingEncoding:NSUTF8StringEncoding] : nil;
            id json = bytes.length ? [NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL] : nil;
            _pendingResult = [[_state consume:json attempt:nonce context:context now:Monotonic()] retain];
        }];
    }
    // The current caller accepts these transitional phases while an evaluation is in flight.
    return @{@"phase": @"starting"};
}

- (BOOL)supplyRequirements:(NSDictionary *)requirements attempt:(NSString *)nonce context:(NSDictionary *)context {
    if (_evaluating || ![_attempt isEqual:nonce] ||
        ![_state maySupply:requirements attempt:nonce context:context now:Monotonic()]) return NO;
    [_state didSupply];
    NSString *script = [NSString stringWithFormat:@"window.__CGXMinimalSentinel.supply(%@,%@)",
                        JSArgument(nonce), JSArgument(requirements)];
    [self evaluate:script nonce:nonce completion:^(NSString *result) {
        if (![result isEqual:@"accepted"]) [self fail:@"supply_failed"];
    }];
    return YES;
}

- (void)endAttempt:(NSString *)nonce context:(NSDictionary *)context reuseDocument:(BOOL)reuse {
    if (![_state matchesContext:context] || ![_reserved isEqual:nonce]) return;
    if (!reuse || !_ready || _issue) {
        [self deactivate];
        return;
    }
    NSString *script = [NSString stringWithFormat:@"window.__CGXMinimalSentinel.cancel(%@)", JSArgument(nonce)];
    dispatch_async(_worker, ^{ @autoreleasepool { Evaluate(_core, script); } });
    [_state cancel];
    [_attempt release]; _attempt = nil;
    [_reserved release]; _reserved = nil;
    [_pendingResult release]; _pendingResult = nil;
    _evaluating = NO;
}

- (void)deactivate {
    ++_epoch;
    _ready = _loading = _evaluating = NO;
    [_state cancel];
    [_issue release]; _issue = nil;
    [_attempt release]; _attempt = nil;
    [_reserved release]; _reserved = nil;
    [_pendingResult release]; _pendingResult = nil;
    if (_worker) dispatch_async(_worker, ^{
        if (_core) yozora_core_destroy_async(_core);
        _core = NULL;
    });
}

- (NSDictionary *)diagnostics {
    return @{@"implementation": @"yozora-document", @"pageLoaded": @(_ready),
             @"pageLoads": @(_pageLoads), @"issue": _issue ?: @""};
}

- (void)dealloc {
    if (_core) yozora_core_destroy_async(_core);
    if (_worker) dispatch_release(_worker);
    [_state release]; [_roots release]; [_fonts release]; [_source release]; [_bridge release];
    [_issue release]; [_reserved release]; [_attempt release]; [_pendingResult release];
    [super dealloc];
}
@end
