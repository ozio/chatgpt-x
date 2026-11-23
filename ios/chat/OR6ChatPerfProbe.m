// Development performance probe (OR6_PERF_PROBE=1 builds only); see OR6ChatPerfProbe.h
// and docs/performance.md. MRC, public API only.
#import "OR6ChatPerfProbe.h"
#import "OR6ChatCoordinator.h"
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>
#include <mach/mach_time.h>

// QuartzCore is not linked (scripts/build-chat.py allows a fixed framework set):
// CADisplayLink is looked up at run time and the clock is mach_absolute_time.
static double OR6PerfNow(void) { static mach_timebase_info_data_t tb; if (!tb.denom) mach_timebase_info(&tb); return (double)mach_absolute_time() * tb.numer / tb.denom / 1e9; }

static OR6ChatCoordinator *OR6PerfCoordinator;
static NSMutableDictionary *OR6PerfMarks;
static double OR6PerfLoadWall;

static double OR6PerfWall(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }
static double OR6PerfProcessStart(void) {
    struct kinfo_proc kp; size_t len = sizeof(kp); int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0 || len == 0) return 0;
    return kp.kp_proc.p_starttime.tv_sec + kp.kp_proc.p_starttime.tv_usec / 1e6;
}
static NSUInteger OR6PerfResident(void) {
    struct task_basic_info info; mach_msg_type_number_t n = TASK_BASIC_INFO_COUNT;
    return task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&info, &n) == KERN_SUCCESS ? (NSUInteger)info.resident_size : 0;
}
static NSDictionary *OR6PerfMemory(void) {
    malloc_statistics_t s; memset(&s, 0, sizeof(s)); malloc_zone_statistics(NULL, &s);
    return @{@"residentMB": @(round(OR6PerfResident() / 10485.76) / 100), @"mallocInUseMB": @(round(s.size_in_use / 10485.76) / 100), @"mallocBlocks": @(s.blocks_in_use)};
}
static NSString *OR6PerfDirectory(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)[0] stringByAppendingPathComponent:@"x-perf"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:NULL];
    return d;
}
static NSString *OR6PerfTag(NSString *t) {
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 0; i < t.length && i < 64; i++) { unichar c = [t characterAtIndex:i]; if (isalnum(c) || c == '-' || c == '_') [s appendFormat:@"%C", c]; }
    return s.length ? s : @"result";
}
static void OR6PerfWrite(NSString *tag, NSDictionary *result) {
    NSMutableDictionary *r = [[result mutableCopy] autorelease];
    r[@"tag"] = tag; r[@"at"] = @(OR6PerfWall());
    r[@"build"] = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"";
    NSData *d = [NSJSONSerialization dataWithJSONObject:r options:NSJSONWritingPrettyPrinted error:NULL];
    NSString *path = [OR6PerfDirectory() stringByAppendingPathComponent:[OR6PerfTag(tag) stringByAppendingString:@".json"]];
    [d writeToFile:path atomically:YES];
}

__attribute__((constructor)) static void OR6PerfLoaded(void) { OR6PerfLoadWall = OR6PerfWall(); }

void OR6PerfProbeMark(NSString *name) {
    if (!OR6PerfMarks) {
        OR6PerfMarks = [NSMutableDictionary new];
        double start = OR6PerfProcessStart();
        OR6PerfMarks[@"processStart"] = @(start);
        OR6PerfMarks[@"imageLoadedMs"] = @(start ? (int)((OR6PerfLoadWall - start) * 1000) : -1);
    }
    NSString *key = [name stringByAppendingString:@"Ms"];
    if (OR6PerfMarks[key]) return;
    double start = [OR6PerfMarks[@"processStart"] doubleValue];
    OR6PerfMarks[key] = @(start ? (int)((OR6PerfWall() - start) * 1000) : -1);
    NSMutableDictionary *r = [[OR6PerfMarks mutableCopy] autorelease];
    [r addEntriesFromDictionary:OR6PerfMemory()];
    OR6PerfWrite(@"launch", r);
}

void OR6PerfProbeStart(OR6ChatCoordinator *coordinator) { OR6PerfCoordinator = coordinator; OR6PerfProbeMark(@"coordinatorStarted"); }

#pragma mark - Scroll run

// Scrolls a table at a constant speed from one end to the other and back, one
// content-offset step per display refresh, like a finger-driven scroll or a
// deceleration. Records the interval between display-link callbacks (a gap of
// two refreshes is one dropped frame) and the main-thread work per frame: the
// time from the callback to the run loop going idle (layout, cell creation,
// drawing of new content, Core Animation commit).
@interface OR6PerfRun : NSObject {
@public
    UIScrollView *_view; NSString *_tag; double _speed; int _passes, _leg; BOOL _fromBottom;
    CADisplayLink *_link; CFRunLoopObserverRef _observer;
    double _phaseStart, _from, _to, _lastTick, _tickWall; BOOL _settling, _pending, _recording;
    double *_dt, *_work; NSUInteger _n, _w, _cap; NSUInteger _residentPeak; NSDictionary *_before, *_extra; double _distance;
}
@end

@implementation OR6PerfRun
static OR6PerfRun *OR6PerfActive;

static void OR6PerfObserver(CFRunLoopObserverRef o, CFRunLoopActivity a, void *info) {
    (void)o; (void)a; OR6PerfRun *r = (OR6PerfRun *)info;
    if (!r->_pending) return;
    r->_pending = NO;
    if (r->_recording && r->_w < r->_cap) r->_work[r->_w++] = OR6PerfNow() - r->_tickWall;
}

- (CGFloat)minOffset { return -_view.contentInset.top; }
- (CGFloat)maxOffset { return MAX([self minOffset], _view.contentSize.height + _view.contentInset.bottom - _view.bounds.size.height); }

- (void)startLeg:(double)now {
    BOOL down = (_leg % 2 == 0) ? !_fromBottom : _fromBottom; // first leg goes away from the start end
    _from = _view.contentOffset.y;
    _to = down ? [self maxOffset] : [self minOffset];
    _phaseStart = now;
}

- (void)tick:(CADisplayLink *)l {
    double now = l.timestamp, wall = OR6PerfNow();
    if (_pending) { _pending = NO; if (_recording && _w < _cap) _work[_w++] = wall - _tickWall; } // the previous frame's work ran into this refresh
    if (_recording && _lastTick > 0 && _n < _cap) _dt[_n++] = now - _lastTick;
    _lastTick = now; _tickWall = wall; _pending = YES;
    if (_settling) {
        if (now - _phaseStart < .8) { _lastTick = 0; return; }
        _settling = NO; _recording = YES; _lastTick = now; [self startLeg:now];
    }
    double dist = fabs(_to - _from), d = _speed * (now - _phaseStart);
    double y = d >= dist ? _to : _from + (_to > _from ? d : -d);
    [_view setContentOffset:CGPointMake(0, y) animated:NO];
    if (_n % 10 == 0) _residentPeak = MAX(_residentPeak, OR6PerfResident());
    if (d >= dist) {
        _distance += dist; _leg++;
        if (_leg >= _passes * 2) { [self finish]; return; }
        [self startLeg:now];
    }
}

static int OR6PerfCompare(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return x < y ? -1 : x > y; }
static NSDictionary *OR6PerfStats(double *v, NSUInteger n) {
    if (!n) return @{};
    double *s = malloc(n * sizeof(double)); memcpy(s, v, n * sizeof(double)); qsort(s, n, sizeof(double), OR6PerfCompare);
    double sum = 0; for (NSUInteger i = 0; i < n; i++) sum += s[i];
    NSDictionary *r = @{@"count": @(n), @"meanMs": @(round(sum / n * 1e5) / 100), @"p50Ms": @(round(s[n / 2] * 1e5) / 100), @"p90Ms": @(round(s[(NSUInteger)(n * .9)] * 1e5) / 100),
                        @"p99Ms": @(round(s[MIN(n - 1, (NSUInteger)(n * .99))] * 1e5) / 100), @"maxMs": @(round(s[n - 1] * 1e5) / 100)};
    free(s); return r;
}

- (void)finish {
    [_link invalidate]; _link = nil;
    CFRunLoopRemoveObserver(CFRunLoopGetMain(), _observer, kCFRunLoopCommonModes); CFRelease(_observer); _observer = NULL;
    double frame = 1.0 / 60, total = 0; NSUInteger dropped = 0, janky = 0, over = 0;
    for (NSUInteger i = 0; i < _n; i++) { total += _dt[i]; long k = lround(_dt[i] / frame); if (k > 1) dropped += (NSUInteger)(k - 1); if (_dt[i] > 2.5 * frame) janky++; }
    for (NSUInteger i = 0; i < _w; i++) if (_work[i] > frame) over++;
    NSMutableDictionary *r = [NSMutableDictionary dictionary];
    r[@"frames"] = @(_n); r[@"seconds"] = @(round(total * 100) / 100);
    r[@"fps"] = @(total > 0 ? round(_n / total * 10) / 10 : 0);
    r[@"droppedFrames"] = @(dropped); r[@"droppedPercent"] = @(_n + dropped ? round(dropped * 1000.0 / (_n + dropped)) / 10 : 0);
    r[@"longFrames"] = @(janky); r[@"workOverBudget"] = @(over);
    r[@"interval"] = OR6PerfStats(_dt, _n); r[@"mainThreadWork"] = OR6PerfStats(_work, _w);
    r[@"speedPtPerS"] = @(_speed); r[@"distancePt"] = @((int)_distance); r[@"contentHeight"] = @((int)_view.contentSize.height);
    r[@"before"] = _before; r[@"residentPeakMB"] = @(round(_residentPeak / 10485.76) / 100);
    if (_extra) r[@"info"] = _extra;
    NSDictionary *done = [[r copy] autorelease];
    NSString *tag = [[_tag retain] autorelease];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSMutableDictionary *f = [[done mutableCopy] autorelease]; f[@"after"] = OR6PerfMemory(); OR6PerfWrite(tag, f);
    });
    if (OR6PerfActive == self) { OR6PerfActive = nil; [self autorelease]; }
}

- (void)dealloc { free(_dt); free(_work); [_view release]; [_tag release]; [_before release]; [_extra release]; [super dealloc]; }
@end

static void OR6PerfScroll(UIScrollView *view, NSString *tag, double speed, int passes, BOOL fromBottom, BOOL tracking, NSDictionary *extra) {
    if (OR6PerfActive || !view.window) { OR6PerfWrite(tag, @{@"ok": @NO, @"error": OR6PerfActive ? @"busy" : @"not_visible"}); return; }
    OR6PerfRun *r = [OR6PerfRun new]; OR6PerfActive = r;
    r->_view = [view retain]; r->_tag = [tag copy]; r->_speed = speed; r->_passes = MAX(1, passes); r->_fromBottom = fromBottom;
    r->_cap = 20000; r->_dt = calloc(r->_cap, sizeof(double)); r->_work = calloc(r->_cap, sizeof(double));
    r->_before = [OR6PerfMemory() retain]; r->_extra = [extra copy]; r->_residentPeak = OR6PerfResident();
    [view setContentOffset:CGPointMake(0, fromBottom ? [r maxOffset] : [r minOffset]) animated:NO];
    r->_settling = YES; r->_phaseStart = OR6PerfNow();
    CFRunLoopObserverContext ctx = {0, r, NULL, NULL, NULL};
    r->_observer = CFRunLoopObserverCreate(NULL, kCFRunLoopBeforeWaiting, YES, INT_MAX, OR6PerfObserver, &ctx);
    CFRunLoopAddObserver(CFRunLoopGetMain(), r->_observer, kCFRunLoopCommonModes);
    r->_link = [NSClassFromString(@"CADisplayLink") displayLinkWithTarget:r selector:@selector(tick:)];
    [r->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    // mode=tracking: run the main run loop in UITrackingRunLoopMode for the whole scroll, as UIKit does
    // while a finger drags or a list decelerates (default-mode timers wait, as they do for a real swipe).
    if (tracking) while (OR6PerfActive == r) { @autoreleasepool { [NSRunLoop.mainRunLoop runMode:UITrackingRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.1]]; } }
}

#pragma mark - Commands

static NSDictionary *OR6PerfQuery(NSURL *url) {
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    for (NSString *pair in [url.query componentsSeparatedByString:@"&"]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2) q[kv[0]] = [kv[1] stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: @"";
    }
    return q;
}

static void OR6PerfRunCommand(NSString *command, NSDictionary *q) {
    OR6ChatRootController *root = OR6PerfCoordinator.root;
    NSString *tag = q[@"tag"] ?: command;
    if (!root) { OR6PerfWrite(tag, @{@"ok": @NO, @"error": @"no_root"}); return; }
    if ([command isEqual:@"scroll"]) {
        BOOL drawer = [q[@"target"] isEqual:@"drawer"];
        UIScrollView *v = drawer ? [root perfDrawerTable] : [root perfConversationTable];
        double speed = [q[@"speed"] doubleValue] > 0 ? [q[@"speed"] doubleValue] : 1600;
        NSMutableDictionary *info = [[[root perfInfo] mutableCopy] autorelease]; BOOL tracking = [q[@"mode"] isEqual:@"tracking"]; info[@"runLoopMode"] = tracking ? @"tracking" : @"default";
        OR6PerfScroll(v, tag, speed, MAX(1, [q[@"passes"] intValue]), !drawer, tracking, info);
    } else if ([command isEqual:@"mem"]) {
        NSMutableDictionary *r = [[OR6PerfMemory() mutableCopy] autorelease];
        r[@"info"] = [root perfInfo];
        if ([q[@"warn"] isEqual:@"1"]) {
            [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:UIApplication.sharedApplication];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                NSMutableDictionary *f = [[r mutableCopy] autorelease]; f[@"afterWarning"] = OR6PerfMemory(); f[@"infoAfterWarning"] = [root perfInfo]; OR6PerfWrite(tag, f);
            });
            return;
        }
        OR6PerfWrite(tag, r);
    } else if ([command isEqual:@"launch"]) {
        NSMutableDictionary *r = [[(OR6PerfMarks ?: @{}) mutableCopy] autorelease]; [r addEntriesFromDictionary:OR6PerfMemory()]; OR6PerfWrite(tag, r);
    } else if ([command isEqual:@"synth"]) {
        NSDictionary *before = OR6PerfMemory();
        NSUInteger count = [q[@"count"] intValue] > 0 ? (NSUInteger)[q[@"count"] intValue] : 200;
        double t0 = OR6PerfNow();
        NSDictionary *open = [root perfOpenSynthetic:count];
        double opened = OR6PerfNow() - t0;
        // Until the main thread is idle again: the open's layout and first commit are done.
        dispatch_async(dispatch_get_main_queue(), ^{
            double shown = OR6PerfNow() - t0;
            NSMutableDictionary *r = [[open mutableCopy] autorelease];
            r[@"openMs"] = @((int)(opened * 1000)); r[@"untilIdleMs"] = @((int)(shown * 1000)); r[@"before"] = before; r[@"after"] = OR6PerfMemory(); r[@"info"] = [root perfInfo];
            OR6PerfWrite(tag, r);
        });
    } else if ([command isEqual:@"history"]) {
        [root perfSetSyntheticHistory:(NSUInteger)MAX(0, [q[@"count"] intValue])];
        OR6PerfWrite(tag, @{@"ok": @YES, @"info": [root perfInfo]});
    } else if ([command isEqual:@"drawer"]) {
        BOOL open = ![q[@"open"] isEqual:@"0"];
        double t0 = OR6PerfNow();
        [root perfSetDrawerOpen:open];
        [[root perfDrawerTable] layoutIfNeeded];
        double ms = (OR6PerfNow() - t0) * 1000;
        double render = open ? [root perfRenderDrawerMs] : 0;
        OR6PerfWrite(tag, @{@"ok": @YES, @"open": @(open), @"toggleMs": @((int)ms), @"renderDrawerMs": @(round(render * 100) / 100), @"memory": OR6PerfMemory(), @"info": [root perfInfo]});
    } else if ([command isEqual:@"earlier"]) {
        double t0 = OR6PerfNow();
        [root perfShowAllEarlier];
        OR6PerfWrite(tag, @{@"ok": @YES, @"ms": @((int)((OR6PerfNow() - t0) * 1000)), @"memory": OR6PerfMemory(), @"info": [root perfInfo]});
    } else if ([command isEqual:@"receipt"]) {
        // Cost of one ChatUIState receipt pass (gathering every module's diagnostics on the main thread).
        int n = MAX(1, MIN(50, [q[@"count"] intValue] ?: 10)); double worst = 0, total = 0;
        for (int k = 0; k < n; k++) { double t0 = OR6PerfNow(); @autoreleasepool { [OR6PerfCoordinator writeReceipt]; } double dt = OR6PerfNow() - t0; total += dt; worst = MAX(worst, dt); }
        OR6PerfWrite(tag, @{@"ok": @YES, @"count": @(n), @"meanMs": @(round(total / n * 1e5) / 100), @"maxMs": @(round(worst * 1e5) / 100)});
    } else if ([command isEqual:@"receiptparts"]) {
        // Which module's diagnostics make the receipt expensive (development only: ivars read through KVC).
        NSMutableDictionary *r = [NSMutableDictionary dictionary];
        for (NSString *k in @[@"_session", @"_core", @"_priority9", @"_api7", @"_api6", @"_api5", @"_rev5Host", @"_rev5Family", @"_rev5ASR", @"_rev5Local", @"_rev5Content", @"_rev5System", @"_selected20", @"_voice8", @"_rev67Local", @"_rev67Content", @"_rev67Account", @"_rev67Personal", @"_codex", @"_root", @"_web"]) {
            id o = nil; @try { o = [OR6PerfCoordinator valueForKey:k]; } @catch (id e) { (void)e; }
            if (![o respondsToSelector:@selector(diagnostics)]) continue;
            double t0 = OR6PerfNow(); id d = nil; for (int i = 0; i < 5; i++) @autoreleasepool { d = [[o diagnostics] retain]; [d release]; }
            r[k] = @(round((OR6PerfNow() - t0) / 5 * 1e5) / 100);
        }
        for (NSString *sel in @[@"summary", @"api6RuntimeDiagnostics"]) if ([OR6PerfCoordinator respondsToSelector:NSSelectorFromString(sel)]) {
            double t0 = OR6PerfNow(); for (int i = 0; i < 5; i++) @autoreleasepool { [OR6PerfCoordinator performSelector:NSSelectorFromString(sel)]; }
            r[sel] = @(round((OR6PerfNow() - t0) / 5 * 1e5) / 100);
        }
        OR6PerfWrite(tag, @{@"ok": @YES, @"ms": r});
    } else if ([command isEqual:@"info"]) {
        NSMutableDictionary *r = [[OR6PerfMemory() mutableCopy] autorelease]; r[@"info"] = [root perfInfo]; OR6PerfWrite(tag, r);
    } else OR6PerfWrite(tag, @{@"ok": @NO, @"error": @"unknown_command"});
}

BOOL OR6PerfProbeHandleURL(NSURL *url) {
    if (![url.host isEqual:@"x-perf"]) return NO;
    NSString *command = [url.path hasPrefix:@"/"] ? [url.path substringFromIndex:1] : url.path;
    NSDictionary *q = OR6PerfQuery(url);
    double delay = q[@"delay"] ? [q[@"delay"] doubleValue] : .8; // let the open-URL activation settle first
    [command retain]; [q retain];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @autoreleasepool { OR6PerfRunCommand(command, q); }
        [command release]; [q release];
    });
    return YES;
}
