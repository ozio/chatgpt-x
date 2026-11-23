#import <UIKit/UIKit.h>
#import "CGXYozoraPreparation.h"
#import "../ios/localization/CGXLocalization.h"
#import "../ios/ui/CGXFormViewController.h"
#import "../ios/ui/CGXTheme.h"
#import "yozora_core.h"
#include <mach-o/dyld.h>
#include <unistd.h>

static BOOL WebPortLoaded(void) {
    for (uint32_t index = 0; index < _dyld_image_count(); ++index) {
        const char *name = _dyld_get_image_name(index);
        if (name && (strstr(name, "/var/wkd/") || strstr(name, "/WK26.dylib") ||
                     strstr(name, "/STBridge.dylib"))) return YES;
    }
    return NO;
}

typedef enum {
    ProbeTLS, ProbeLoad, ProbeRequirements, ProbeResult, ProbeFinished
} ProbePhase;

@interface ProbeApp : UIResponder <UIApplicationDelegate>
@end

@implementation ProbeApp {
    UIWindow *_window;
    CGXFormViewController *_form;
    CGXYozoraPreparation *_engine;
    id<CGXChatPreparation> _preparation;
    NSDictionary *_context;
    NSTimer *_tick;
    NSString *_nonce;
    NSMutableArray *_passed;
    ProbePhase _phase;
    NSUInteger _cycle;
    NSTimeInterval _deadline;
}

- (void)displayStatus:(NSString *)status {
    CGXFormRow *result = [CGXFormRow rowWithKind:CGXFormRowNote title:status];
    _form.sections = @[[CGXFormSection sectionWithTitle:CGXL(@"Local HTTPS and JavaScript") rows:@[result]]];
}

- (void)startWithURL:(NSString *)url {
    [_preparation deactivate];
    [_engine release];
    NSBundle *bundle = [NSBundle mainBundle];
    _engine = [[CGXYozoraPreparation alloc] initWithFixtureURL:url
        roots:[bundle pathForResource:@"fixture-ca" ofType:@"pem"]
        fonts:[bundle.bundlePath stringByAppendingPathComponent:@"fonts"]];
    _preparation = _engine;
    [_preparation prepareForContext:_context];
}

- (NSString *)receiptPath {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0];
    return [documents stringByAppendingPathComponent:@"YozoraProbe.json"];
}

- (void)run {
    if (_tick) return;
    [[NSFileManager defaultManager] removeItemAtPath:[self receiptPath] error:NULL];
    [_passed release];
    _passed = [NSMutableArray new];
    [_context release];
    _context = [@{@"key": @"local-fixture", @"generation": @1} retain];
    _cycle = 0;
    _phase = ProbeTLS;
    _deadline = [NSProcessInfo processInfo].systemUptime + 35;
    [self displayStatus:CGXL(@"Running fixture…")];
    [self startWithURL:@"https://127.0.0.1:19443/fixture"];
    _tick = [[NSTimer scheduledTimerWithTimeInterval:0.05 target:self
        selector:@selector(tick:) userInfo:nil repeats:YES] retain];
}

- (void)finish:(NSString *)issue {
    _phase = ProbeFinished;
    [_tick invalidate];
    [_tick release]; _tick = nil;
    NSDictionary *diag = [_preparation diagnostics];
    [_preparation deactivate];
    yozora_jit_info jit = {0};
    yozora_jit_info_read(&jit);
    NSDictionary *receipt = @{
        @"schema": @1, @"bundle": [[NSBundle mainBundle] bundleIdentifier], @"pid": @(getpid()),
        @"result": issue ? @"failed" : @"passed", @"issue": issue ?: @"",
        @"checks": _passed, @"diagnostics": diag ?: @{}, @"jitActive": @(jit.active),
        @"webPortLoaded": @(WebPortLoaded()),
    };
    NSData *bytes = [NSJSONSerialization dataWithJSONObject:receipt options:NSJSONWritingPrettyPrinted error:NULL];
    BOOL written = [bytes writeToFile:[self receiptPath] atomically:YES];
    NSString *status = !written ? CGXL(@"Could not write result.") : issue
        ? [NSString stringWithFormat:CGXL(@"Failed (%@)"), issue]
        : CGXL(@"Passed. HTTPS and JavaScript worked. Reuse, cancellation and reopening verified.");
    [self displayStatus:status];
}

- (BOOL)beginCycle {
    [_nonce release];
    _nonce = [[[NSUUID UUID] UUIDString] copy];
    if (![_preparation reserveAttempt:_nonce context:_context] ||
        ![_preparation beginAttempt:_nonce context:_context]) return NO;
    _phase = ProbeRequirements;
    return YES;
}

- (void)tick:(NSTimer *)timer {
    (void)timer;
    if ([NSProcessInfo processInfo].systemUptime >= _deadline) {
        [self finish:[NSString stringWithFormat:@"timeout_phase_%d_cycle_%u", _phase, (unsigned)_cycle]];
        return;
    }
    NSDictionary *diag = [_preparation diagnostics];
    NSString *issue = diag[@"issue"];
    if (_phase == ProbeTLS) {
        if ([issue isEqual:@"tls_rejected"]) {
            [_passed addObject:@"tls_hostname_rejected"];
            [self startWithURL:@"https://localhost:19443/fixture"];
            _phase = ProbeLoad;
        } else if (issue.length || [diag[@"pageLoaded"] boolValue]) {
            [self finish:@"tls_negative_control_failed"];
        }
        return;
    }
    if (issue.length) {
        [self finish:issue];
        return;
    }
    if (_phase == ProbeLoad) {
        if (![_preparation isReadyForContext:_context]) return;
        if (![_preparation userAgentForContext:_context].length || ![self beginCycle]) {
            [self finish:@"begin_cycle_failed"];
            return;
        }
        [_passed addObject:_cycle == 0 ? @"https_document_js" : @"fresh_document"];
        return;
    }

    NSDictionary *value = [_preparation pollAttempt:_nonce context:_context];
    NSString *phase = value[@"phase"];
    if ([phase isEqual:@"failed"]) {
        [self finish:value[@"issue"] ?: @"poll_failed"];
        return;
    }
    if (_phase == ProbeRequirements && [phase isEqual:@"requirements"]) {
        if (![value[@"p"] isEqual:[@"fixture-key-" stringByAppendingString:_nonce]]) {
            [self finish:@"wrong_fixture_key"];
            return;
        }
        if (_cycle == 1) {
            [_preparation endAttempt:_nonce context:_context reuseDocument:YES];
            NSDictionary *stale = [_preparation pollAttempt:_nonce context:_context];
            if (![stale[@"issue"] isEqual:@"stale_context"] || ![_preparation isReadyForContext:_context]) {
                [self finish:@"cancel_not_isolated"];
                return;
            }
            [_passed addObject:@"cancel_rejects_stale_attempt"];
            ++_cycle;
            if (![self beginCycle]) [self finish:@"reuse_after_cancel_failed"];
            return;
        }
        NSDictionary *requirements = @{@"token": [@"fixture-response-" stringByAppendingString:_nonce],
            @"proofofwork": @{@"required": @NO}, @"turnstile": @{@"required": @NO}};
        if (![_preparation supplyRequirements:requirements attempt:_nonce context:_context]) {
            [self finish:@"requirements_refused"];
            return;
        }
        _phase = ProbeResult;
    }
    if (_phase == ProbeResult && [phase isEqual:@"ready"]) {
        NSString *header = value[@"headers"][@"OpenAI-Sentinel-Chat-Requirements-Token"];
        NSUInteger expectedLoads = _cycle == 3 ? 2 : 1;
        if (![header isEqual:[@"fixture-header-" stringByAppendingString:_nonce]] ||
            [diag[@"pageLoads"] unsignedIntegerValue] != expectedLoads) {
            [self finish:@"result_or_page_count_wrong"];
            return;
        }
        BOOL reuse = _cycle == 0;
        [_preparation endAttempt:_nonce context:_context reuseDocument:reuse];
        if (_cycle == 3) {
            [_passed addObject:@"reopened_result"];
            [self finish:nil];
            return;
        }
        [_passed addObject:_cycle == 0 ? @"preparation_result" : @"reuse_after_cancel"];
        ++_cycle;
        if (reuse) {
            if (![self beginCycle]) [self finish:@"reuse_failed"];
        } else {
            if ([_preparation isReadyForContext:_context]) {
                [self finish:@"document_still_ready_after_close"];
                return;
            }
            [_context release];
            _context = [@{@"key": @"local-fixture", @"generation": @2} retain];
            [_preparation prepareForContext:_context];
            _phase = ProbeLoad;
        }
    }
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)application; (void)options;
    [CGXTheme applyAppearance];
    _window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    _form = [CGXFormViewController new];
    _form.title = @"Yozora Probe";
    UINavigationController *navigation = [[[UINavigationController alloc] initWithRootViewController:_form] autorelease];
    _window.rootViewController = navigation;
    [_window makeKeyAndVisible];
    [self run];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url
  sourceApplication:(NSString *)source annotation:(id)annotation {
    (void)application; (void)source; (void)annotation;
    if (![url.absoluteString isEqual:@"chatgptx-yozora-probe://run"]) return NO;
    [self run];
    return YES;
}

- (void)dealloc {
    [_tick invalidate]; [_tick release];
    [_preparation deactivate];
    [_engine release]; [_context release]; [_nonce release]; [_passed release];
    [_form release]; [_window release];
    [super dealloc];
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        yozora_set_jit_requested(0);
        yozora_initialize_javascript();
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([ProbeApp class]));
    }
}
