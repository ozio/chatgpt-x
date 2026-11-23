#import "CGXEngineComparison.h"
#import "CGXEngineTrace.h"
#import "../webport/CGXWebPortBootstrap.h"
#import "../ui/CGXWebFrameController.h"
#import "../ui/CGXTheme.h"
#ifdef CGX_USE_YOZORA
#import "CGXYozoraRuntime.h"
#import "vendor/YZSceneView.h"
#endif
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>

static double Clock(void) {
    static mach_timebase_info_data_t base;
    if (!base.denom) mach_timebase_info(&base);
    return (double)mach_absolute_time() * base.numer / base.denom / 1e6;
}

static size_t Resident(void) {
    struct task_basic_info info;
    mach_msg_type_number_t count = TASK_BASIC_INFO_COUNT;
    return task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&info, &count) == KERN_SUCCESS
        ? info.resident_size : 0;
}

static double ProcessAge(void) {
    struct kinfo_proc proc;
    size_t length = sizeof(proc);
    int key[] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    struct timeval now;
    if (sysctl(key, 4, &proc, &length, NULL, 0) || length != sizeof(proc) || gettimeofday(&now, NULL)) return -1;
    struct timeval start = proc.kp_proc.p_starttime;
    return (now.tv_sec - start.tv_sec) * 1000.0 + (now.tv_usec - start.tv_usec) * .001;
}

@interface CGXEngineComparisonRun : NSObject <UIWebViewDelegate, CGXWebFrameControllerDelegate>
- (id)initWithWindow:(UIWindow *)window live:(BOOL)live tag:(NSString *)tag;
@end

static UIWindow *BenchWindow;
static NSURL *PendingURL;
static CGXEngineComparisonRun *Run;
static double AppReadyMS;
static size_t AppReadyRSS;
static BOOL Dispatched;

@implementation CGXEngineComparisonRun {
    CGXWebFrameController *_frame;
    UINavigationController *_navigation;
    NSTimer *_timer;
    NSString *_tag;
    NSString *_address;
    BOOL _live, _finished, _evalPending, _didPresent;
    double _started, _sampleAfter, _matchedAt;
    size_t _peakRSS, _matchedRSS;
    NSDictionary *_last, *_matched, *_stopReason;
#ifdef CGX_USE_YOZORA
    YZSceneView *_surface;
    yozora_core *_core;
    dispatch_queue_t _engineQueue;
    CADisplayLink *_frames;
    BOOL _hasScene;
#else
    UIWebView *_web;
    NSUInteger _navigations;
#endif
}

- (id)initWithWindow:(UIWindow *)window live:(BOOL)live tag:(NSString *)tag {
    if (!(self = [super init])) return nil;
    _live = live;
    _tag = [tag copy];
    NSString *fixture = [tag hasPrefix:@"trace"] ? @"trace" : @"chooser";
    _address = [(live ? @"https://chatgpt.com/auth/login" :
        [NSString stringWithFormat:@"http://localhost:19443/%@?run=%@",fixture,tag]) copy];
#ifdef CGX_USE_YOZORA
    _surface = [[YZSceneView alloc] initWithFrame:window.bounds];
    UIView *content = _surface;
    _engineQueue = dispatch_queue_create("io.ozio.chatgptx.comparison", DISPATCH_QUEUE_SERIAL);
#else
    _web = [[UIWebView alloc] initWithFrame:window.bounds];
    _web.delegate = self;
    _web.scalesPageToFit = NO;
    UIView *content = _web;
#endif
    content.userInteractionEnabled = NO;
    self->_frame = [[CGXWebFrameController alloc] initWithContentView:content title:@"ChatGPT X"];
    _frame.delegate = self;
    _frame.host = live ? @"chatgpt.com" : @"localhost";
    _frame.secure = live;
    _frame.progress = .08;
    _navigation = [[UINavigationController alloc] initWithRootViewController:_frame];
    [CGXTheme styleNavigationBar:_navigation.navigationBar variant:CGXBarVariantJade];
    [window.rootViewController presentViewController:_navigation animated:NO completion:^{
        _didPresent = YES;
        [self load];
    }];
    return self;
}

- (void)load {
    CGXTraceBegin([NSURL URLWithString:_address]);
    _started = Clock();
    _sampleAfter = _started;
    _peakRSS = Resident();
    _timer = [[NSTimer scheduledTimerWithTimeInterval:.1 target:self
        selector:@selector(sample:) userInfo:nil repeats:YES] retain];
#ifdef CGX_USE_YOZORA
    _frames = [[CADisplayLink displayLinkWithTarget:self selector:@selector(display:)] retain];
    [_frames addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    NSString *fonts = CGXYozoraFontPath(), *roots = CGXYozoraTrustPath();
    dispatch_async(_engineQueue, ^{
        @autoreleasepool {
            char error[256] = {0};
            yozora_core *core = yozora_core_create(fonts.fileSystemRepresentation, roots.fileSystemRepresentation, error, sizeof(error));
            dispatch_async(dispatch_get_main_queue(), ^{
                if (_finished) {
                    if (core) yozora_core_destroy_async(core);
                    return;
                }
                _core = core;
                if (!_core) {
                    [self finish:@"engine_create_failed"];
                    return;
                }
                CGSize size = _surface.bounds.size;
                yozora_core_resize(_core, (unsigned)size.width, (unsigned)size.height, (unsigned)[UIScreen mainScreen].scale);
                char loadError[256] = {0};
                if (!yozora_core_load(_core, _address.UTF8String, loadError, sizeof(loadError)))
                    [self finish:@"navigation_refused"];
            });
        }
    });
#else
    [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:_address]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:25]];
#endif
}

- (void)finish:(NSString *)result {
    if (_finished) return;
    _finished = YES;
    [_timer invalidate];
    [_timer release]; _timer = nil;
#ifdef CGX_USE_YOZORA
    [_frames invalidate];
    [_frames release]; _frames = nil;
    if (_core) yozora_core_stop(_core);
#else
    _web.delegate = nil;
    [_web stopLoading];
#endif
    NSDictionary *engine = CGXWebPortDiagnostics();
    NSString *source = engine[@"source"] ?: @"unknown";
    NSDictionary *receipt = @{
        @"tag": _tag, @"mode": _live ? @"live" : @"fixture", @"pid": @(getpid()), @"result": result,
        @"engine": source, @"injectedWebPort": engine[@"injectedWebPort"] ?: @NO,
        @"appReadyMs": @(AppReadyMS), @"appReadyRSS": @(AppReadyRSS),
        @"chooserMs": @(_matched ? _matchedAt - _started : -1),
        @"chooserRSS": @(_matchedRSS), @"peakRSS": @(MAX(_peakRSS, Resident())),
        @"endRSS": @(Resident()), @"elapsedMs": @(Clock() - _started),
        @"sample": _matched ?: _last ?: @{},
        @"stopReason": _stopReason ?: [NSNull null],
        @"trace": CGXTraceEnd(),
    };
    NSString *directory = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES)[0];
    NSString *path = [directory stringByAppendingPathComponent:@"BrowserComparison.json"];
    NSData *bytes = [NSJSONSerialization dataWithJSONObject:receipt options:0 error:NULL];
    [bytes writeToFile:path atomically:YES];
}

- (void)consume:(NSString *)raw {
    _evalPending = NO;
    if (_finished || raw.length == 0 || raw.length > 32768) return;
    NSDictionary *sample = [NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding]
        options:0 error:NULL];
    if (![sample isKindOfClass:[NSDictionary class]]) return;
    CGXTracePageErrors(sample[@"jsErrors"],sample[@"documentId"],sample[@"host"]);
    NSMutableDictionary *safeSample = [NSMutableDictionary dictionaryWithDictionary:sample];
    [safeSample removeObjectsForKeys:@[@"documentId",@"jsErrors"]];
    [_last release]; _last = [safeSample copy];
    if ([sample[@"stop"] boolValue] && [sample[@"stopReason"] isKindOfClass:[NSDictionary class]]) {
        _stopReason = [sample[@"stopReason"] copy];
        [self finish:@"service_stop"];
        return;
    }
    NSString *host = sample[@"host"];
    BOOL accepted = _live ? [sample[@"https"] boolValue] &&
        [@[@"chatgpt.com", @"auth.openai.com"] containsObject:host] : [host isEqual:@"localhost"];
    if (!accepted) return;
    BOOL sceneReady = _didPresent;
#ifdef CGX_USE_YOZORA
    sceneReady = sceneReady && _hasScene && !yozora_core_painting(_core);
#endif
    if (sceneReady && !_matched && [sample[@"choices"] count] >= 2 && (_live || [sample[@"fixture"] boolValue])) {
        _matched = [_last retain];
        _matchedAt = Clock();
        _matchedRSS = Resident();
        [_frame setProgress:1 animated:NO];
    }
}

- (void)sample:(NSTimer *)timer {
    (void)timer;
    double now = Clock();
    _peakRSS = MAX(_peakRSS, Resident());
    NSDictionary *httpStop = CGXTraceHTTPStop();
    if (httpStop) {
        _stopReason = [httpStop copy];
        [self finish:@"service_stop"];
        return;
    }
    if (_matched && now - _matchedAt >= (_live ? 100 : 600)) {
        [self finish:@"rendered"];
        return;
    }
    if (now - _started >= (_live ? 23000 : 12000)) {
        [self finish:@"timeout"];
        return;
    }
    if (_evalPending || _matched || now < _sampleAfter) return;
    _sampleAfter = now + 200;
#ifdef CGX_USE_YOZORA
    if (!_core) return;
    if (yozora_core_state(_core) == YOZORA_LOAD_FAILED) {
        yozora_page_error error = yozora_core_page_error(_core);
        [self finish:[NSString stringWithFormat:@"navigation_failed_%d", error]];
        return;
    }
    if (!_hasScene) return;
    _evalPending = YES;
    yozora_core *core = _core;
    dispatch_async(_engineQueue, ^{
        @autoreleasepool {
            char *text = yozora_core_run_script(core, CGXTraceSampleScript.UTF8String);
            NSString *response = text ? [NSString stringWithUTF8String:text] : nil;
            free(text);
            dispatch_async(dispatch_get_main_queue(), ^{ [self consume:response]; });
        }
    });
#else
    [self consume:[_web stringByEvaluatingJavaScriptFromString:CGXTraceSampleScript]];
#endif
}

#ifdef CGX_USE_YOZORA
- (void)display:(CADisplayLink *)link {
    (void)link;
    if (!_core || _finished) return;
    yozora_scene *scene = yozora_core_take_scene(_core);
    if (!scene) return;
    if (!*yozora_scene_error(scene)) {
        [_surface showScene:scene];
        _hasScene = YES;
    }
    yozora_scene_release(scene);
}
#else
- (BOOL)webView:(UIWebView *)web shouldStartLoadWithRequest:(NSURLRequest *)request
 navigationType:(UIWebViewNavigationType)type {
    (void)web; (void)type;
    NSURL *url = request.URL;
    BOOL main = !request.mainDocumentURL || [url isEqual:request.mainDocumentURL];
    BOOL allowed = !main;
    if (main) {
        ++_navigations;
        if (_navigations == 1 && [url.absoluteString isEqual:_address]) allowed = YES;
        else if (_live) allowed = [url.scheme isEqual:@"https"] &&
            [@[@"chatgpt.com", @"auth.openai.com"] containsObject:url.host] && _navigations <= 3;
        else allowed = [url.scheme isEqual:@"http"] && [url.host isEqual:@"localhost"] &&
            [url.port integerValue] == 19443 && [@[@"/trace-middle",@"/chooser"] containsObject:url.path] &&
            [url.query isEqual:[@"run=" stringByAppendingString:_tag]] && _navigations <= 3;
    }
    CGXTraceNavigation(url,main,allowed);
    return allowed;
}

- (void)webView:(UIWebView *)web didFailLoadWithError:(NSError *)error {
    CGXTraceLoadError(web.request.URL,error,@"webport_delegate");
    if (error.code != NSURLErrorCancelled && !_last && !CGXTraceHTTPStop())
        [self finish:[NSString stringWithFormat:@"navigation_failed_%ld", (long)error.code]];
}
#endif

- (void)webFrameDidCancel:(CGXWebFrameController *)frame {
    (void)frame;
    [self finish:@"cancelled"];
    [_navigation dismissViewControllerAnimated:NO completion:nil];
}

- (void)dealloc {
    [_timer invalidate]; [_timer release];
#ifdef CGX_USE_YOZORA
    [_frames invalidate]; [_frames release];
    if (_core) yozora_core_destroy_async(_core);
    if (_engineQueue) dispatch_release(_engineQueue);
    [_surface release];
#else
    _web.delegate = nil;
    [_web stopLoading]; [_web release];
#endif
    [_navigation release]; [_frame release]; [_tag release]; [_address release];
    [_last release]; [_matched release]; [_stopReason release];
    [super dealloc];
}
@end

BOOL CGXEngineComparisonURL(NSURL *url) {
    NSString *expected = [NSBundle.mainBundle.bundleIdentifier hasSuffix:@".yozora"] ? @"cgx-yozora" : @"cgx-webport";
    if (![url.scheme isEqual:expected]) return NO;
    if (Dispatched) return YES;
    NSString *tag = [url.path hasPrefix:@"/"] ? [url.path substringFromIndex:1] : @"";
    if (![@[@"fixture", @"live"] containsObject:url.host] || url.query || url.fragment ||
        !tag.length || tag.length > 24 || [tag rangeOfCharacterFromSet:
         [[NSCharacterSet alphanumericCharacterSet] invertedSet]].location != NSNotFound) return YES;
    if (!BenchWindow) {
        [PendingURL release];
        PendingURL = [url copy];
        return YES;
    }
    Dispatched = YES;
    BOOL live = [url.host isEqual:@"live"];
    Run = [[CGXEngineComparisonRun alloc] initWithWindow:BenchWindow live:live tag:tag];
    return YES;
}

void CGXEngineComparisonAppReady(UIWindow *window) {
    BenchWindow = window;
    AppReadyMS = ProcessAge();
    AppReadyRSS = Resident();
    if (PendingURL) {
        NSURL *url = [PendingURL autorelease];
        PendingURL = nil;
        CGXEngineComparisonURL(url);
    }
}

void CGXEngineComparisonPreviewLogin(void) {
    NSString *scheme = [NSBundle.mainBundle.bundleIdentifier hasSuffix:@".yozora"] ? @"cgx-yozora" : @"cgx-webport";
    CGXEngineComparisonURL([NSURL URLWithString:[NSString stringWithFormat:@"%@://live/manual", scheme]]);
}
