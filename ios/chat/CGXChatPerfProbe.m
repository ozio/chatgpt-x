// Development performance probe (CGX_PERF_PROBE=1 builds only); see CGXChatPerfProbe.h
// and docs/performance.md. MRC, public API only.
#import "CGXChatPerfProbe.h"
#import "CGXChatCoordinator.h"
#import "CGXChatRecoveryStore.h"
#import <QuartzCore/QuartzCore.h>
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <sys/sysctl.h>
#include <sys/time.h>
#include <unistd.h>
#include <mach/mach_time.h>

// QuartzCore is not linked (scripts/build-chat.py allows a fixed framework set):
// CADisplayLink is looked up at run time and the clock is mach_absolute_time.
static double CGXPerfNow(void) { static mach_timebase_info_data_t tb; if (!tb.denom) mach_timebase_info(&tb); return (double)mach_absolute_time() * tb.numer / tb.denom / 1e9; }

static CGXChatCoordinator *CGXPerfCoordinator;
static NSMutableDictionary *CGXPerfMarks;
static double CGXPerfLoadWall;

static double CGXPerfWall(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }
static double CGXPerfProcessStart(void) {
    struct kinfo_proc kp; size_t len = sizeof(kp); int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    if (sysctl(mib, 4, &kp, &len, NULL, 0) != 0 || len == 0) return 0;
    return kp.kp_proc.p_starttime.tv_sec + kp.kp_proc.p_starttime.tv_usec / 1e6;
}
static NSUInteger CGXPerfResident(void) {
    struct task_basic_info info; mach_msg_type_number_t n = TASK_BASIC_INFO_COUNT;
    return task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&info, &n) == KERN_SUCCESS ? (NSUInteger)info.resident_size : 0;
}
static NSDictionary *CGXPerfMemory(void) {
    malloc_statistics_t s; memset(&s, 0, sizeof(s)); malloc_zone_statistics(NULL, &s);
    return @{@"residentMB": @(round(CGXPerfResident() / 10485.76) / 100), @"mallocInUseMB": @(round(s.size_in_use / 10485.76) / 100), @"mallocBlocks": @(s.blocks_in_use)};
}
static NSString *CGXPerfDirectory(void) {
    NSString *d = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)[0] stringByAppendingPathComponent:@"x-perf"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:NULL];
    return d;
}
static NSString *CGXPerfTag(NSString *t) {
    NSMutableString *s = [NSMutableString string];
    for (NSUInteger i = 0; i < t.length && i < 64; i++) { unichar c = [t characterAtIndex:i]; if (isalnum(c) || c == '-' || c == '_') [s appendFormat:@"%C", c]; }
    return s.length ? s : @"result";
}
static void CGXPerfWrite(NSString *tag, NSDictionary *result) {
    NSMutableDictionary *r = [[result mutableCopy] autorelease];
    r[@"tag"] = tag; r[@"at"] = @(CGXPerfWall());
    r[@"build"] = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"";
    NSData *d = [NSJSONSerialization dataWithJSONObject:r options:NSJSONWritingPrettyPrinted error:NULL];
    NSString *path = [CGXPerfDirectory() stringByAppendingPathComponent:[CGXPerfTag(tag) stringByAppendingString:@".json"]];
    [d writeToFile:path atomically:YES];
}

__attribute__((constructor)) static void CGXPerfLoaded(void) { CGXPerfLoadWall = CGXPerfWall(); }

void CGXPerfProbeMark(NSString *name) {
    if (!CGXPerfMarks) {
        CGXPerfMarks = [NSMutableDictionary new];
        double start = CGXPerfProcessStart();
        CGXPerfMarks[@"processStart"] = @(start);
        CGXPerfMarks[@"imageLoadedMs"] = @(start ? (int)((CGXPerfLoadWall - start) * 1000) : -1);
    }
    NSString *key = [name stringByAppendingString:@"Ms"];
    if (CGXPerfMarks[key]) return;
    double start = [CGXPerfMarks[@"processStart"] doubleValue];
    CGXPerfMarks[key] = @(start ? (int)((CGXPerfWall() - start) * 1000) : -1);
    NSMutableDictionary *r = [[CGXPerfMarks mutableCopy] autorelease];
    [r addEntriesFromDictionary:CGXPerfMemory()];
    CGXPerfWrite(@"launch", r);
}

void CGXPerfProbeStart(CGXChatCoordinator *coordinator) { CGXPerfCoordinator = coordinator; CGXPerfProbeMark(@"coordinatorStarted"); }

#pragma mark - Scroll run

// Scrolls a table at a constant speed from one end to the other and back, one
// content-offset step per display refresh, like a finger-driven scroll or a
// deceleration. Records the interval between display-link callbacks (a gap of
// two refreshes is one dropped frame) and the main-thread work per frame: the
// time from the callback to the run loop going idle (layout, cell creation,
// drawing of new content, Core Animation commit).
@interface CGXPerfRun : NSObject {
@public
    UIScrollView *_view; NSString *_tag; double _speed; int _passes, _leg; BOOL _fromBottom;
    CADisplayLink *_link; CFRunLoopObserverRef _observer;
    double _phaseStart, _from, _to, _lastTick, _tickWall; BOOL _settling, _pending, _recording;
    double *_dt, *_work; NSUInteger _n, _w, _cap; NSUInteger _residentPeak; NSDictionary *_before, *_extra; double _distance;
}
@end

@implementation CGXPerfRun
static CGXPerfRun *CGXPerfActive;

static void CGXPerfObserver(CFRunLoopObserverRef o, CFRunLoopActivity a, void *info) {
    (void)o; (void)a; CGXPerfRun *r = (CGXPerfRun *)info;
    if (!r->_pending) return;
    r->_pending = NO;
    if (r->_recording && r->_w < r->_cap) r->_work[r->_w++] = CGXPerfNow() - r->_tickWall;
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
    double now = l.timestamp, wall = CGXPerfNow();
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
    if (_n % 10 == 0) _residentPeak = MAX(_residentPeak, CGXPerfResident());
    if (d >= dist) {
        _distance += dist; _leg++;
        if (_leg >= _passes * 2) { [self finish]; return; }
        [self startLeg:now];
    }
}

static int CGXPerfCompare(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return x < y ? -1 : x > y; }
static NSDictionary *CGXPerfStats(double *v, NSUInteger n) {
    if (!n) return @{};
    double *s = malloc(n * sizeof(double)); memcpy(s, v, n * sizeof(double)); qsort(s, n, sizeof(double), CGXPerfCompare);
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
    r[@"interval"] = CGXPerfStats(_dt, _n); r[@"mainThreadWork"] = CGXPerfStats(_work, _w);
    r[@"speedPtPerS"] = @(_speed); r[@"distancePt"] = @((int)_distance); r[@"contentHeight"] = @((int)_view.contentSize.height);
    r[@"before"] = _before; r[@"residentPeakMB"] = @(round(_residentPeak / 10485.76) / 100);
    if (_extra) r[@"info"] = _extra;
    NSDictionary *done = [[r copy] autorelease];
    NSString *tag = [[_tag retain] autorelease];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSMutableDictionary *f = [[done mutableCopy] autorelease]; f[@"after"] = CGXPerfMemory(); CGXPerfWrite(tag, f);
    });
    if (CGXPerfActive == self) { CGXPerfActive = nil; [self autorelease]; }
}

- (void)dealloc { free(_dt); free(_work); [_view release]; [_tag release]; [_before release]; [_extra release]; [super dealloc]; }
@end

static void CGXPerfScroll(UIScrollView *view, NSString *tag, double speed, int passes, BOOL fromBottom, BOOL tracking, NSDictionary *extra) {
    if (CGXPerfActive || !view.window) { CGXPerfWrite(tag, @{@"ok": @NO, @"error": CGXPerfActive ? @"busy" : @"not_visible"}); return; }
    CGXPerfRun *r = [CGXPerfRun new]; CGXPerfActive = r;
    r->_view = [view retain]; r->_tag = [tag copy]; r->_speed = speed; r->_passes = MAX(1, passes); r->_fromBottom = fromBottom;
    r->_cap = 20000; r->_dt = calloc(r->_cap, sizeof(double)); r->_work = calloc(r->_cap, sizeof(double));
    r->_before = [CGXPerfMemory() retain]; r->_extra = [extra copy]; r->_residentPeak = CGXPerfResident();
    [view setContentOffset:CGPointMake(0, fromBottom ? [r maxOffset] : [r minOffset]) animated:NO];
    r->_settling = YES; r->_phaseStart = CGXPerfNow();
    CFRunLoopObserverContext ctx = {0, r, NULL, NULL, NULL};
    r->_observer = CFRunLoopObserverCreate(NULL, kCFRunLoopBeforeWaiting, YES, INT_MAX, CGXPerfObserver, &ctx);
    CFRunLoopAddObserver(CFRunLoopGetMain(), r->_observer, kCFRunLoopCommonModes);
    r->_link = [NSClassFromString(@"CADisplayLink") displayLinkWithTarget:r selector:@selector(tick:)];
    [r->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    // mode=tracking: run the main run loop in UITrackingRunLoopMode for the whole scroll, as UIKit does
    // while a finger drags or a list decelerates (default-mode timers wait, as they do for a real swipe).
    if (tracking) while (CGXPerfActive == r) { @autoreleasepool { [NSRunLoop.mainRunLoop runMode:UITrackingRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.1]]; } }
}

#pragma mark - Stream run

// Grows a local answer the way a stream does (events at a fixed rate, each adding a
// few characters) through the conversation's own coalesced render, while recording
// frame intervals and main-thread work per frame, as the scroll run does. With
// scroll=1 the reader drags the table at the same time (tracking run-loop mode).
static NSMutableDictionary *CGXPerfSamples;
void CGXPerfProbeSample(NSString *key, double seconds) {
    if (!CGXPerfSamples) return;
    NSMutableArray *a = CGXPerfSamples[key]; if (!a) { a = [NSMutableArray array]; CGXPerfSamples[key] = a; }
    if (a.count < 20000) [a addObject:@(seconds)];
}
static NSString *CGXPerfStreamText(NSUInteger chars, BOOL code) {
    NSArray *parts = @[@"## Overview\n\nA paragraph with **bold**, *italic*, `inline code` and a [link](https://example.com/a). It keeps going so that it wraps over several lines on the narrow iPhone screen, the way real answers do, and then it ends with a full stop.\n\n",
        @"- first point with enough words to wrap the line on a phone screen\n- second point, shorter\n- third point with **bold** in it and a little more text after\n\n",
        code ? @"```python\nimport csv\n\ndef load(path):\n    # read every row of the file\n    with open(path) as f:\n        return [row for row in csv.reader(f)]\n\nrows = load(\"data.csv\")\nprint(len(rows), \"rows\")\n```\n\n" : @"",
        @"| City | Time | Cost |\n|---|---|---|\n| Kazan | 2 h | 30 |\n| Moscow | 1 h | 45 |\n\n",
        @"Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore.\n\n"];
    NSMutableString *t = [NSMutableString string];
    for (NSUInteger i = 0; t.length < chars; i++) [t appendString:parts[i % parts.count]];
    return [t substringToIndex:chars];
}

@interface CGXPerfStream : NSObject {
@public
    CGXChatRootController *_root; NSString *_tag, *_text; NSUInteger _at, _chunk, _events; double _rate, _doneAt;
    NSTimer *_feed; CADisplayLink *_link; CFRunLoopObserverRef _observer; double _lastTick, _tickWall; BOOL _pending, _finished;
    UIScrollView *_scroll; double _scrollSpeed, _scrollStart, _scrollFrom; BOOL _tracking;
    double *_dt, *_work; NSUInteger _n, _w, _cap, _residentPeak; NSDictionary *_before;
}
@end
@implementation CGXPerfStream
static CGXPerfStream *CGXPerfStreaming;
static void CGXPerfStreamObserver(CFRunLoopObserverRef o, CFRunLoopActivity a, void *info) {
    (void)o; (void)a; CGXPerfStream *r = (CGXPerfStream *)info;
    if (!r->_pending) return;
    r->_pending = NO; if (r->_w < r->_cap) r->_work[r->_w++] = CGXPerfNow() - r->_tickWall;
}
- (void)feed:(NSTimer *)t {
    (void)t;
    if (_at >= _text.length) {
        [_feed invalidate]; _feed = nil;
        [_root perfStreamText:_text phase:2]; _doneAt = CGXPerfNow();
        return;
    }
    _at = MIN(_text.length, _at + _chunk); _events++;
    [_root perfStreamText:[_text substringToIndex:_at] phase:1];
}
- (void)tick:(CADisplayLink *)l {
    double now = l.timestamp, wall = CGXPerfNow();
    if (_pending) { _pending = NO; if (_w < _cap) _work[_w++] = wall - _tickWall; }
    if (_lastTick > 0 && _n < _cap) _dt[_n++] = now - _lastTick;
    _lastTick = now; _tickWall = wall; _pending = YES;
    if (_scroll) { // the reader drags a little way up and down while the answer grows
        double d = fmod(_scrollSpeed * (now - _scrollStart), 600); double y = _scrollFrom - (d < 300 ? d : 600 - d);
        [_scroll setContentOffset:CGPointMake(0, MAX(-_scroll.contentInset.top, y)) animated:NO];
    }
    if (_n % 10 == 0) _residentPeak = MAX(_residentPeak, CGXPerfResident());
    if (_doneAt > 0 && wall - _doneAt > 1.0) [self finish];
}
- (void)finish {
    if (_finished) return; _finished = YES;
    [_link invalidate]; _link = nil; [_feed invalidate]; _feed = nil;
    CFRunLoopRemoveObserver(CFRunLoopGetMain(), _observer, kCFRunLoopCommonModes); CFRelease(_observer); _observer = NULL;
    double frame = 1.0 / 60, total = 0; NSUInteger dropped = 0, janky = 0, over = 0;
    for (NSUInteger i = 0; i < _n; i++) { total += _dt[i]; long k = lround(_dt[i] / frame); if (k > 1) dropped += (NSUInteger)(k - 1); if (_dt[i] > 2.5 * frame) janky++; }
    for (NSUInteger i = 0; i < _w; i++) if (_work[i] > frame) over++;
    NSMutableDictionary *r = [NSMutableDictionary dictionary];
    r[@"frames"] = @(_n); r[@"seconds"] = @(round(total * 100) / 100); r[@"fps"] = @(total > 0 ? round(_n / total * 10) / 10 : 0);
    r[@"droppedFrames"] = @(dropped); r[@"droppedPercent"] = @(_n + dropped ? round(dropped * 1000.0 / (_n + dropped)) / 10 : 0);
    r[@"longFrames"] = @(janky); r[@"workOverBudget"] = @(over);
    r[@"interval"] = CGXPerfStats(_dt, _n); r[@"mainThreadWork"] = CGXPerfStats(_work, _w);
    r[@"events"] = @(_events); r[@"chars"] = @(_text.length); r[@"chunk"] = @(_chunk); r[@"rate"] = @(_rate); r[@"scroll"] = @(_scroll != nil);
    NSMutableDictionary *samples = [NSMutableDictionary dictionary];
    for (NSString *k in CGXPerfSamples) { NSArray *a = CGXPerfSamples[k]; double *v = malloc(MAX(1, a.count) * sizeof(double)); for (NSUInteger i = 0; i < a.count; i++) v[i] = [a[i] doubleValue]; samples[k] = CGXPerfStats(v, a.count); free(v); }
    r[@"samples"] = samples; [CGXPerfSamples release]; CGXPerfSamples = nil;
    r[@"before"] = _before; r[@"residentPeakMB"] = @(round(_residentPeak / 10485.76) / 100); r[@"info"] = [_root perfInfo];
    NSDictionary *done = [[r copy] autorelease]; NSString *tag = [[_tag retain] autorelease];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSMutableDictionary *f = [[done mutableCopy] autorelease]; f[@"after"] = CGXPerfMemory(); CGXPerfWrite(tag, f);
    });
    if (CGXPerfStreaming == self) { CGXPerfStreaming = nil; [self autorelease]; }
}
- (void)dealloc { free(_dt); free(_work); [_root release]; [_tag release]; [_text release]; [_scroll release]; [_before release]; [super dealloc]; }
@end

static void CGXPerfStreamRun(CGXChatRootController *root, NSString *tag, NSDictionary *q) {
    if (CGXPerfStreaming || CGXPerfActive) { CGXPerfWrite(tag, @{@"ok": @NO, @"error": @"busy"}); return; }
    NSUInteger chars = [q[@"chars"] intValue] > 0 ? (NSUInteger)[q[@"chars"] intValue] : 6000;
    CGXPerfStream *r = [CGXPerfStream new];
    r->_root = [root retain]; r->_tag = [tag copy]; r->_text = [CGXPerfStreamText(MIN((NSUInteger)60000, chars), ![q[@"code"] isEqual:@"0"]) copy];
    r->_chunk = [q[@"chunk"] intValue] > 0 ? (NSUInteger)[q[@"chunk"] intValue] : 24; r->_rate = [q[@"rate"] doubleValue] > 0 ? [q[@"rate"] doubleValue] : 25;
    if (![root perfStreamText:@"" phase:([q[@"scroll"] isEqual:@"1"] ? 4 : 0)]) { CGXPerfWrite(tag, @{@"ok": @NO, @"error": @"no_conversation"}); [r release]; return; }
    CGXPerfStreaming = r; CGXPerfSamples = [NSMutableDictionary new];
    r->_cap = 40000; r->_dt = calloc(r->_cap, sizeof(double)); r->_work = calloc(r->_cap, sizeof(double));
    r->_before = [CGXPerfMemory() retain]; r->_residentPeak = CGXPerfResident();
    CFRunLoopObserverContext ctx = {0, r, NULL, NULL, NULL};
    r->_observer = CFRunLoopObserverCreate(NULL, kCFRunLoopBeforeWaiting, YES, INT_MAX, CGXPerfStreamObserver, &ctx);
    CFRunLoopAddObserver(CFRunLoopGetMain(), r->_observer, kCFRunLoopCommonModes);
    r->_link = [NSClassFromString(@"CADisplayLink") displayLinkWithTarget:r selector:@selector(tick:)];
    [r->_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    // Network events reach the main thread through GCD, which runs in every run-loop mode.
    r->_feed = [NSTimer timerWithTimeInterval:1.0 / r->_rate target:r selector:@selector(feed:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:r->_feed forMode:NSRunLoopCommonModes];
    if ([q[@"scroll"] isEqual:@"1"]) {
        UIScrollView *v = [root perfConversationTable]; [v layoutIfNeeded];
        r->_scroll = [v retain]; r->_scrollSpeed = 400; r->_scrollStart = CGXPerfNow(); r->_scrollFrom = v.contentOffset.y; r->_tracking = YES;
        while (CGXPerfStreaming == r) { @autoreleasepool { [NSRunLoop.mainRunLoop runMode:UITrackingRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.1]]; } }
    }
}

#pragma mark - Recovery snapshot cost

// Time of one CGXChatRecoveryStore save (what a stream event pays when the snapshot is
// written) in a scratch directory, with `files` earlier exchanges already stored.
static NSString *CGXPerfUUID(void) { CFUUIDRef u = CFUUIDCreate(NULL); NSString *s = [(NSString *)CFUUIDCreateString(NULL, u) autorelease]; CFRelease(u); return s.lowercaseString; }
static NSDictionary *CGXPerfRecovery(NSDictionary *q) {
    NSString *dir = [CGXPerfDirectory() stringByAppendingPathComponent:@"recovery-bench"];
    [NSFileManager.defaultManager removeItemAtPath:dir error:NULL];
    CGXChatRecoveryStore *store = [[[CGXChatRecoveryStore alloc] initWithDirectory:dir] autorelease];
    if (!store) return @{@"ok": @NO, @"error": @"store"};
    NSUInteger files = (NSUInteger)MAX(0, MIN(40, [q[@"files"] intValue])), count = (NSUInteger)MAX(1, MIN(200, [q[@"count"] intValue] ?: 20)), kb = (NSUInteger)MAX(1, MIN(200, [q[@"kb"] intValue] ?: 8));
    NSDictionary *(^snapshot)(NSString *, NSString *, BOOL) = ^NSDictionary *(NSString *op, NSString *text, BOOL completed) {
        NSString *cid = CGXPerfUUID();
        return @{@"schema": @1, @"scope": @"perf-scope", @"operationId": op, @"conversationId": cid, @"userMessageId": CGXPerfUUID(), @"assistantMessageId": CGXPerfUUID(), @"text": text,
                 @"finished": @(completed), @"completed": @(completed), @"autoResume": @NO, @"updatedAt": @([[NSDate date] timeIntervalSince1970]),
                 @"request": @{@"operationId": op, @"draftId": CGXPerfUUID(), @"parentMessageId": CGXPerfUUID(), @"modelId": @"web-current", @"text": @"question", @"temporary": @NO, @"attachments": @[], @"conversationId": cid}};
    };
    for (NSUInteger i = 0; i < files; i++) [store save:snapshot(CGXPerfUUID(), @"An earlier answer.", YES)];
    NSString *full = CGXPerfStreamText(kb * 1024, YES), *op = CGXPerfUUID();
    double *v = calloc(count, sizeof(double)); BOOL ok = YES;
    for (NSUInteger i = 0; i < count; i++) {
        NSString *text = [full substringToIndex:full.length * (i + 1) / count];
        NSDictionary *s = snapshot(op, text, NO);
        double t0 = CGXPerfNow(); @autoreleasepool { ok = [store save:s] && ok; } v[i] = CGXPerfNow() - t0;
    }
    NSDictionary *stats = CGXPerfStats(v, count); free(v);
    [NSFileManager.defaultManager removeItemAtPath:dir error:NULL];
    return @{@"ok": @(ok), @"files": @(files), @"saves": @(count), @"finalKB": @(kb), @"save": stats};
}

#pragma mark - Commands

static NSDictionary *CGXPerfQuery(NSURL *url) {
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    for (NSString *pair in [url.query componentsSeparatedByString:@"&"]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count == 2) q[kv[0]] = [kv[1] stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding] ?: @"";
    }
    return q;
}

static void CGXPerfRunCommand(NSString *command, NSDictionary *q) {
    CGXChatRootController *root = CGXPerfCoordinator.root;
    NSString *tag = q[@"tag"] ?: command;
    if (!root) { CGXPerfWrite(tag, @{@"ok": @NO, @"error": @"no_root"}); return; }
    if ([command isEqual:@"scroll"]) {
        BOOL drawer = [q[@"target"] isEqual:@"drawer"];
        UIScrollView *v = drawer ? [root perfDrawerTable] : [root perfConversationTable];
        double speed = [q[@"speed"] doubleValue] > 0 ? [q[@"speed"] doubleValue] : 1600;
        NSMutableDictionary *info = [[[root perfInfo] mutableCopy] autorelease]; BOOL tracking = [q[@"mode"] isEqual:@"tracking"]; info[@"runLoopMode"] = tracking ? @"tracking" : @"default";
        CGXPerfScroll(v, tag, speed, MAX(1, [q[@"passes"] intValue]), !drawer, tracking, info);
    } else if ([command isEqual:@"mem"]) {
        NSMutableDictionary *r = [[CGXPerfMemory() mutableCopy] autorelease];
        r[@"info"] = [root perfInfo];
        if ([q[@"warn"] isEqual:@"1"]) {
            [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:UIApplication.sharedApplication];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                NSMutableDictionary *f = [[r mutableCopy] autorelease]; f[@"afterWarning"] = CGXPerfMemory(); f[@"infoAfterWarning"] = [root perfInfo]; CGXPerfWrite(tag, f);
            });
            return;
        }
        CGXPerfWrite(tag, r);
    } else if ([command isEqual:@"launch"]) {
        NSMutableDictionary *r = [[(CGXPerfMarks ?: @{}) mutableCopy] autorelease]; [r addEntriesFromDictionary:CGXPerfMemory()]; CGXPerfWrite(tag, r);
    } else if ([command isEqual:@"synth"]) {
        NSDictionary *before = CGXPerfMemory();
        NSUInteger count = [q[@"count"] intValue] > 0 ? (NSUInteger)[q[@"count"] intValue] : 200;
        double t0 = CGXPerfNow();
        NSDictionary *open = [root perfOpenSynthetic:count];
        double opened = CGXPerfNow() - t0;
        // Until the main thread is idle again: the open's layout and first commit are done.
        dispatch_async(dispatch_get_main_queue(), ^{
            double shown = CGXPerfNow() - t0;
            NSMutableDictionary *r = [[open mutableCopy] autorelease];
            r[@"openMs"] = @((int)(opened * 1000)); r[@"untilIdleMs"] = @((int)(shown * 1000)); r[@"before"] = before; r[@"after"] = CGXPerfMemory(); r[@"info"] = [root perfInfo];
            CGXPerfWrite(tag, r);
        });
    } else if ([command isEqual:@"history"]) {
        [root perfSetSyntheticHistory:(NSUInteger)MAX(0, [q[@"count"] intValue])];
        CGXPerfWrite(tag, @{@"ok": @YES, @"info": [root perfInfo]});
    } else if ([command isEqual:@"drawer"]) {
        BOOL open = ![q[@"open"] isEqual:@"0"];
        double t0 = CGXPerfNow();
        [root perfSetDrawerOpen:open];
        [[root perfDrawerTable] layoutIfNeeded];
        double ms = (CGXPerfNow() - t0) * 1000;
        double render = open ? [root perfRenderDrawerMs] : 0;
        CGXPerfWrite(tag, @{@"ok": @YES, @"open": @(open), @"toggleMs": @((int)ms), @"renderDrawerMs": @(round(render * 100) / 100), @"memory": CGXPerfMemory(), @"info": [root perfInfo]});
    } else if ([command isEqual:@"earlier"]) {
        double t0 = CGXPerfNow();
        [root perfShowAllEarlier];
        CGXPerfWrite(tag, @{@"ok": @YES, @"ms": @((int)((CGXPerfNow() - t0) * 1000)), @"memory": CGXPerfMemory(), @"info": [root perfInfo]});
    } else if ([command isEqual:@"receipt"]) {
        // Cost of one ChatUIState receipt pass (gathering every module's diagnostics on the main thread).
        int n = MAX(1, MIN(50, [q[@"count"] intValue] ?: 10)); double worst = 0, total = 0;
        for (int k = 0; k < n; k++) { double t0 = CGXPerfNow(); @autoreleasepool { [CGXPerfCoordinator writeReceipt]; } double dt = CGXPerfNow() - t0; total += dt; worst = MAX(worst, dt); }
        CGXPerfWrite(tag, @{@"ok": @YES, @"count": @(n), @"meanMs": @(round(total / n * 1e5) / 100), @"maxMs": @(round(worst * 1e5) / 100)});
    } else if ([command isEqual:@"receiptparts"]) {
        // Which module's diagnostics make the receipt expensive (development only: ivars read through KVC).
        NSMutableDictionary *r = [NSMutableDictionary dictionary];
        for (NSString *k in @[@"_session", @"_core", @"_operationControls", @"_conversationServices", @"_accountFeatures", @"_extendedFeatures", @"_workspaceContext", @"_familyAccessPolicy", @"_offlineTranscription", @"_deviceIntegrations", @"_contentTools", @"_passkeyManagement", @"_chatFeatureExtensions", @"_realtimeVoice", @"_deviceConversationMedia", @"_conversationContent", @"_accountSubscription", @"_personalPreferencesPolicy", @"_codex", @"_root", @"_web"]) {
            id o = nil; @try { o = [CGXPerfCoordinator valueForKey:k]; } @catch (id e) { (void)e; }
            if (![o respondsToSelector:@selector(diagnostics)]) continue;
            double t0 = CGXPerfNow(); id d = nil; for (int i = 0; i < 5; i++) @autoreleasepool { d = [[o diagnostics] retain]; [d release]; }
            r[k] = @(round((CGXPerfNow() - t0) / 5 * 1e5) / 100);
        }
        for (NSString *sel in @[@"summary", @"accountFeatureRuntimeDiagnostics"]) if ([CGXPerfCoordinator respondsToSelector:NSSelectorFromString(sel)]) {
            double t0 = CGXPerfNow(); for (int i = 0; i < 5; i++) @autoreleasepool { [CGXPerfCoordinator performSelector:NSSelectorFromString(sel)]; }
            r[sel] = @(round((CGXPerfNow() - t0) / 5 * 1e5) / 100);
        }
        CGXPerfWrite(tag, @{@"ok": @YES, @"ms": r});
    } else if ([command isEqual:@"stream"]) {
        CGXPerfStreamRun(root, tag, q);
    } else if ([command isEqual:@"recovery"]) {
        CGXPerfWrite(tag, CGXPerfRecovery(q));
    } else if ([command isEqual:@"info"]) {
        NSMutableDictionary *r = [[CGXPerfMemory() mutableCopy] autorelease]; r[@"info"] = [root perfInfo]; CGXPerfWrite(tag, r);
    } else CGXPerfWrite(tag, @{@"ok": @NO, @"error": @"unknown_command"});
}

BOOL CGXPerfProbeHandleURL(NSURL *url) {
    if (![url.host isEqual:@"x-perf"]) return NO;
    NSString *command = [url.path hasPrefix:@"/"] ? [url.path substringFromIndex:1] : url.path;
    NSDictionary *q = CGXPerfQuery(url);
    double delay = q[@"delay"] ? [q[@"delay"] doubleValue] : .8; // let the open-URL activation settle first
    [command retain]; [q retain];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @autoreleasepool { CGXPerfRunCommand(command, q); }
        [command release]; [q release];
    });
    return YES;
}
