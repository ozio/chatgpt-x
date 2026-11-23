#import "../auth/CGXWebLoginController.h"
#import "../localization/CGXLocalization.h"
#import "../ui/CGXWebFrameController.h"
#import "../ui/CGXTheme.h"
#import "CGXEngineTrace.h"
#ifdef CGX_USE_YOZORA
#import "CGXYozoraRuntime.h"
#import "vendor/YZSceneView.h"
#import <QuartzCore/QuartzCore.h>
#endif

static NSString *const LoginAddress = @"https://chatgpt.com/auth/login";
static BOOL ServiceStopped;

@implementation CGXWebLoginController {
    BOOL _tracing;
    BOOL _documentFinished;
    NSTimeInterval _startedAt;
    NSTimeInterval _nextSampleAt;
#ifdef CGX_USE_YOZORA
    YZSceneView *_surface;
    yozora_core *_core;
    dispatch_queue_t _worker;
    CADisplayLink *_display;
    BOOL _sampling;
#endif
}
@synthesize delegate = _delegate;

- (id)initWithSession:(CGXWebSession *)session generation:(NSUInteger)generation {
    (void)session; (void)generation;
    if ((self = [super init])) self.title = CGXL(@"ChatGPT login");
    return self;
}

- (void)loadView {
#ifdef CGX_USE_YOZORA
    _surface = [[YZSceneView alloc] initWithFrame:CGRectZero];
    _worker = dispatch_queue_create("io.ozio.chatgptx.engine.login", DISPATCH_QUEUE_SERIAL);
    self.view = _surface;
#else
    _web = [[UIWebView alloc] initWithFrame:CGRectZero];
    _web.delegate = self;
    self.view = _web;
#endif
    self.view.backgroundColor = [CGXTheme contentBackgroundColor];
    self.view.userInteractionEnabled = NO;
    self.view.accessibilityElementsHidden = YES;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_stopped || _tracing) return;
    if (ServiceStopped) {
        [self finish:@"service_stop" reason:nil];
        return;
    }
    NSURL *url = [NSURL URLWithString:LoginAddress];
    CGXTraceBegin(url);
    _tracing = YES;
    _startedAt = NSProcessInfo.processInfo.systemUptime;
    _timer = [[NSTimer scheduledTimerWithTimeInterval:.1 target:self selector:@selector(inspect:)
                                             userInfo:nil repeats:YES] retain];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(resignActive:)
                                                 name:UIApplicationWillResignActiveNotification object:nil];
#ifdef CGX_USE_YOZORA
    _display = [[CADisplayLink displayLinkWithTarget:self selector:@selector(displayScene:)] retain];
    [_display addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    NSString *fonts = CGXYozoraFontPath(), *roots = CGXYozoraTrustPath();
    dispatch_async(_worker, ^{
        @autoreleasepool {
            char error[256] = {0};
            yozora_core *core = yozora_core_create(fonts.fileSystemRepresentation,
                                                   roots.fileSystemRepresentation, error, sizeof(error));
            dispatch_async(dispatch_get_main_queue(), ^{
                if (_stopped) {
                    if (core) yozora_core_destroy_async(core);
                    return;
                }
                _core = core;
                if (!_core) {
                    [self finish:@"engine_create_failed" reason:nil];
                    return;
                }
                CGSize size = _surface.bounds.size;
                yozora_core_resize(_core, MAX(1, size.width), MAX(1, size.height), UIScreen.mainScreen.scale);
                char loadError[256] = {0};
                if (!yozora_core_load(_core, LoginAddress.UTF8String, loadError, sizeof(loadError)))
                    [self finish:@"navigation_refused" reason:nil];
            });
        }
    });
#else
    [_web loadRequest:[NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                   timeoutInterval:25]];
#endif
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stop];
}

- (void)resignActive:(NSNotification *)notification {
    (void)notification;
    [self stop];
}

- (void)consumeSample:(NSString *)raw {
    if (_stopped || !raw.length || raw.length > 32768) return;
    id sample = [NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding]
                                                options:0 error:NULL];
    if (![sample isKindOfClass:NSDictionary.class]) return;
    CGXTracePageErrors(sample[@"jsErrors"], sample[@"documentId"], sample[@"host"]);
    NSDictionary *reason = CGXTraceHTTPStop() ?: sample[@"stopReason"];
    if ([reason isKindOfClass:NSDictionary.class]) [self finish:@"service_stop" reason:reason];
}

- (void)inspect:(NSTimer *)timer {
    (void)timer;
    NSDictionary *reason = CGXTraceHTTPStop();
    if (reason) {
        [self finish:@"service_stop" reason:reason];
        return;
    }
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now - _startedAt >= 25) {
        [self finish:(_documentFinished ? @"inspection_ended" : @"timeout") reason:nil];
        return;
    }
    if (now < _nextSampleAt) return;
    _nextSampleAt = now + .25;
#ifdef CGX_USE_YOZORA
    if (!_core) return;
    yozora_load_state state = yozora_core_state(_core);
    if (state == YOZORA_LOAD_FAILED) {
        [self finish:@"load_failed" reason:nil];
        return;
    }
    if (!_documentFinished && state == YOZORA_LOAD_COMPLETE) {
        _documentFinished = YES;
        NSString *address = [NSString stringWithUTF8String:yozora_core_url(_core)];
        [_delegate loginController:self didNavigateToURL:[NSURL URLWithString:address] loading:NO];
    }
    if (_sampling) return;
    _sampling = YES;
    yozora_core *core = _core;
    dispatch_async(_worker, ^{
        @autoreleasepool {
            char *text = yozora_core_run_script(core, CGXTraceSampleScript.UTF8String);
            NSString *raw = text ? [NSString stringWithUTF8String:text] : nil;
            free(text);
            dispatch_async(dispatch_get_main_queue(), ^{
                _sampling = NO;
                [self consumeSample:raw];
            });
        }
    });
#else
    [self consumeSample:[_web stringByEvaluatingJavaScriptFromString:CGXTraceSampleScript]];
#endif
}

#ifdef CGX_USE_YOZORA
- (void)displayScene:(CADisplayLink *)display {
    (void)display;
    if (!_core || _stopped) return;
    yozora_scene *scene = yozora_core_take_scene(_core);
    if (!scene) return;
    if (!*yozora_scene_error(scene)) [_surface showScene:scene];
    yozora_scene_release(scene);
}
#else
- (BOOL)webView:(UIWebView *)web shouldStartLoadWithRequest:(NSURLRequest *)request
 navigationType:(UIWebViewNavigationType)type {
    (void)web; (void)type;
    NSURL *url = request.URL;
    BOOL main = !request.mainDocumentURL || [url isEqual:request.mainDocumentURL];
    BOOL allowed = !_stopped && (!main || ([url.scheme isEqual:@"https"] &&
        [@[@"chatgpt.com", @"auth.openai.com"] containsObject:url.host]));
    CGXTraceNavigation(url, main, allowed);
    if (allowed && main) {
        _documentFinished = NO;
        [_delegate loginController:self didNavigateToURL:url loading:YES];
    }
    return allowed;
}

- (void)webViewDidFinishLoad:(UIWebView *)web {
    if (_stopped || web.loading) return;
    _documentFinished = YES;
    [_delegate loginController:self didNavigateToURL:web.request.URL loading:NO];
}

- (void)webView:(UIWebView *)web didFailLoadWithError:(NSError *)error {
    if (_stopped || error.code == NSURLErrorCancelled) return;
    CGXTraceLoadError(web.request.URL, error, @"webport_delegate");
    NSDictionary *reason = CGXTraceHTTPStop();
    [self finish:(reason ? @"service_stop" : @"load_failed") reason:reason];
}
#endif

- (void)finish:(NSString *)result reason:(NSDictionary *)reason {
    if (_stopped) return;
    _stopped = YES;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_timer invalidate];
#ifdef CGX_USE_YOZORA
    [_display invalidate];
    if (_core) yozora_core_stop(_core);
#else
    _web.delegate = nil;
    [_web stopLoading];
#endif
    if (_tracing) {
        NSDictionary *receipt = @{@"result":result, @"stopReason":reason ?: [NSNull null], @"trace":CGXTraceEnd()};
        NSArray *directories = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSData *bytes = [NSJSONSerialization dataWithJSONObject:receipt options:0 error:NULL];
        [bytes writeToFile:[directories[0] stringByAppendingPathComponent:@"ManualLoginTrace.json"] atomically:YES];
        _tracing = NO;
    }
    CGXWebFrameController *frame = (id)self.parentViewController;
    if (![frame isKindOfClass:CGXWebFrameController.class]) return;
    [frame setProgress:1 animated:NO];
    if ([result isEqual:@"service_stop"]) {
        ServiceStopped = YES;
        [frame showErrorText:CGXL(@"The service has temporarily restricted access. Do not send again now.") actionTitle:nil];
    } else if (![result isEqual:@"cancelled"] && ![result isEqual:@"inspection_ended"]) {
        [frame showErrorText:CGXL(@"The login page could not load. Check your connection and try again.") actionTitle:nil];
    }
}

- (void)stop {
    if (_stopped) return;
    NSDictionary *reason = _tracing ? CGXTraceHTTPStop() : nil;
    [self finish:(reason ? @"service_stop" : @"cancelled") reason:reason];
}
- (void)sessionChanged {}
- (NSDictionary *)diagnostics { return @{@"mode":@"manual_inspection", @"webCredentialSubmitted":@NO}; }

- (void)dealloc {
    [self stop];
    [_timer release];
#ifdef CGX_USE_YOZORA
    [_display release];
    if (_core) yozora_core_destroy_async(_core);
    if (_worker) dispatch_release(_worker);
    [_surface release];
#else
    [_web release];
#endif
    [super dealloc];
}
@end
