// Development-only touch input for iOS 6 devices on USB (scripts/phone.py tap,
// swipe, longpress). Loaded only into backboardd, it keeps the IOHIDEventSystem
// client callback and replays digitizer events into it, the same path as a
// finger. No SpringBoard or UIKit injection. Requests come over a local
// CFMessagePort, must carry the per-device token compiled in, and are dispatched
// only while the requested bundle is the unlocked frontmost application.
// Coordinates are fractions of the native (portrait) framebuffer, 0 <= x, y < 1,
// so one build works on every screen size. Never shipped in the app.
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <mach/mach_time.h>
#include <math.h>
#include <signal.h>
#include <unistd.h>

#ifndef CGX_TOUCH_TOKEN
#define CGX_TOUCH_TOKEN @""
#endif

typedef CFTypeRef CGXHIDEvent;
typedef void (*CGXHIDCallback)(void *, void *, void *, CGXHIDEvent);
static CGXHIDCallback SystemCallback;
static void *SystemTarget, *SystemRefcon;
static Boolean (*OriginalOpen)(void *, CGXHIDCallback, void *, void *, void *);
// iOS 6 armv7 ABI: IOHIDFloat is float; the hand transducer is 0x23 (35).
static CGXHIDEvent (*CreateHand)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t, float, float, float, float, float, Boolean, Boolean, uint32_t);
static CGXHIDEvent (*CreateFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t, float, float, float, float, float, Boolean, Boolean, uint32_t);
static void (*Append)(CGXHIDEvent, CGXHIDEvent);
static void (*SetInteger)(CGXHIDEvent, uint32_t, int);
static CFStringRef (*Frontmost)(void);
static mach_port_t (*SpringboardPort)(void);
static void (*LockStatus)(mach_port_t, BOOL *, BOOL *);
static BOOL Busy;

@interface NSObject (CGXTouchTimer)
+ (id)sharedInstance;
- (void)userEventOccurred;
@end

static NSDictionary *Failure(NSString *code, NSString *message) { return [NSDictionary dictionaryWithObjectsAndKeys:@NO, @"ok", code, @"error", message, @"message", nil]; }
static double Now(void) { static mach_timebase_info_data_t b; if (!b.denom) mach_timebase_info(&b); return (double)mach_absolute_time() * b.numer / b.denom / 1e9; }

static void Receive(void *target, void *refcon, void *service, CGXHIDEvent event) { if (SystemCallback) SystemCallback(target, refcon, service, event); }
static Boolean Open(void *system, CGXHIDCallback callback, void *target, void *refcon, void *unused) {
    SystemCallback = callback; SystemTarget = target; SystemRefcon = refcon;
    return OriginalOpen(system, Receive, target, refcon, unused);
}

static BOOL Owned(NSString *bundle) {
    if (!Frontmost || !SpringboardPort || !LockStatus) return NO;
    BOOL locked = YES, passcode = YES; LockStatus(SpringboardPort(), &locked, &passcode);
    // "lockscreen": only the slide-to-unlock of a device WITHOUT a passcode.
    if ([bundle isEqual:@"lockscreen"]) return locked && !passcode;
    if (locked) return NO;
    CFStringRef current = Frontmost();
    BOOL same = current && [(NSString *)current isEqualToString:bundle];
    if (current) CFRelease(current);
    return same;
}

static BOOL Emit(NSArray *contacts) {
    uint64_t timestamp = mach_absolute_time();
    CGXHIDEvent hand = CreateHand(NULL, timestamp, 35, 0, 1, 0, 0, 0, 0, 0, 0, 0, false, false, 0);
    if (!hand) return NO;
    int mask = 0; BOOL anyDown = NO;
    for (NSDictionary *point in contacts) {
        NSString *phase = [point objectForKey:@"phase"];
        BOOL down = ![phase isEqual:@"up"], move = [phase isEqual:@"move"];
        uint32_t index = [[point objectForKey:@"id"] intValue];
        float x = [[point objectForKey:@"x"] floatValue], y = [[point objectForKey:@"y"] floatValue];
        CGXHIDEvent finger = CreateFinger(NULL, timestamp, index, index + 1, move ? 4 : 3, x, y, 0, 0, 0, down, down, 0);
        if (!finger) { CFRelease(hand); return NO; }
        Append(hand, finger); CFRelease(finger);
        mask |= move ? 4 : 35; if (!down) mask |= 4; anyDown |= down;
    }
    SetInteger(hand, 720903, mask); SetInteger(hand, 720904, anyDown); SetInteger(hand, 720905, anyDown);
    id timer = [NSClassFromString(@"BKUserEventTimer") sharedInstance];
    if ([timer respondsToSelector:@selector(userEventOccurred)]) [timer userEventOccurred];
    SystemCallback(SystemTarget, SystemRefcon, NULL, hand);
    CFRelease(hand);
    return YES;
}

static NSString *Validate(NSArray *frames) {
    if (![frames isKindOfClass:[NSArray class]] || frames.count < 2 || frames.count > 400) return @"Expected 2..400 frames";
    double previous = -1; NSMutableSet *active = [NSMutableSet set], *used = [NSMutableSet set];
    for (NSDictionary *frame in frames) {
        if (![frame isKindOfClass:[NSDictionary class]]) return @"Invalid frame";
        double t = [[frame objectForKey:@"t"] doubleValue];
        if (!isfinite(t) || t < 0 || t > 8 || t <= previous) return @"Frame times must increase in 0..8 s";
        previous = t;
        NSArray *contacts = [frame objectForKey:@"contacts"];
        if (![contacts isKindOfClass:[NSArray class]] || !contacts.count || contacts.count > 5) return @"Expected 1..5 contacts";
        NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *p in contacts) {
            if (![p isKindOfClass:[NSDictionary class]]) return @"Invalid contact";
            NSNumber *ident = [p objectForKey:@"id"]; double x = [[p objectForKey:@"x"] doubleValue], y = [[p objectForKey:@"y"] doubleValue];
            if (![ident isKindOfClass:[NSNumber class]] || ident.intValue < 1 || ident.intValue > 5 || !isfinite(x) || !isfinite(y) || x < 0 || x >= 1 || y < 0 || y >= 1 || [seen containsObject:ident]) return @"Invalid contact id or position";
            [seen addObject:ident];
            NSString *phase = [p objectForKey:@"phase"];
            if ([phase isEqual:@"down"]) { if ([active containsObject:ident] || [used containsObject:ident]) return @"Contact starts twice"; [active addObject:ident]; [used addObject:ident]; }
            else if ([phase isEqual:@"move"] || [phase isEqual:@"up"]) { if (![active containsObject:ident]) return @"Contact before down"; if ([phase isEqual:@"up"]) [active removeObject:ident]; }
            else return @"Invalid phase";
        }
        if (![active isSubsetOfSet:seen]) return @"Active contacts must appear in every frame";
    }
    return active.count ? @"Gesture must release every contact" : nil;
}

static NSDictionary *CGXTouchHandle(NSDictionary *request) {
    if (![CGX_TOUCH_TOKEN length] || ![[request objectForKey:@"auth"] isEqual:CGX_TOUCH_TOKEN]) return Failure(@"unauthorized", @"Bad token");
    NSString *op = [request objectForKey:@"op"];
    if ([op isEqual:@"ping"]) { BOOL locked = YES, passcode = YES; if (LockStatus && SpringboardPort) LockStatus(SpringboardPort(), &locked, &passcode); CFStringRef f = Frontmost ? Frontmost() : NULL; NSString *front = f ? [[(NSString *)f copy] autorelease] : @""; if (f) CFRelease(f);
        return [NSDictionary dictionaryWithObjectsAndKeys:@YES, @"ok", [NSNumber numberWithBool:locked], @"locked", [NSNumber numberWithBool:passcode], @"passcode", front, @"frontmost", [NSNumber numberWithBool:SystemCallback != NULL], @"callbackReady", @"fraction", @"coordinates", [NSNumber numberWithInt:getpid()], @"pid", nil]; }
    if (![op isEqual:@"play"]) return Failure(@"invalid-operation", @"Expected ping or play");
    if (!SystemCallback) return Failure(@"callback-unavailable", @"backboardd has not opened the HID event system since load");
    if (Busy) return Failure(@"busy", @"Another gesture is running");
    NSString *bundle = [request objectForKey:@"bundleId"];
    if (![bundle isKindOfClass:[NSString class]] || !Owned(bundle)) return Failure(@"wrong-owner", @"The target is not the unlocked frontmost app");
    NSArray *frames = [request objectForKey:@"frames"]; NSString *invalid = Validate(frames);
    if (invalid) return Failure(@"invalid-gesture", invalid);
    NSMutableDictionary *active = [NSMutableDictionary dictionary]; NSString *error = nil; NSUInteger sent = 0; double start = Now(); Busy = YES;
    @try {
        for (NSDictionary *frame in frames) {
            double deadline = start + [[frame objectForKey:@"t"] doubleValue];
            while (Now() < deadline) usleep((useconds_t)MIN(20000, MAX(1, (deadline - Now()) * 1e6)));
            if (!Owned(bundle)) { error = @"Target changed during the gesture"; break; }
            NSArray *contacts = [frame objectForKey:@"contacts"];
            if (!Emit(contacts)) { error = @"HID allocation failed"; break; }
            for (NSDictionary *p in contacts) { if ([[p objectForKey:@"phase"] isEqual:@"up"]) [active removeObjectForKey:[p objectForKey:@"id"]]; else [active setObject:p forKey:[p objectForKey:@"id"]]; }
            sent++;
        }
    } @catch (NSException *e) { error = e.name; }
    @finally {
        if (active.count) { NSMutableArray *up = [NSMutableArray array]; for (NSDictionary *p in active.allValues) { NSMutableDictionary *u = [[p mutableCopy] autorelease]; [u setObject:@"up" forKey:@"phase"]; [up addObject:u]; } Emit(up); }
        Busy = NO;
    }
    if (error) return Failure(@"gesture-interrupted", error);
    return [NSDictionary dictionaryWithObjectsAndKeys:@YES, @"ok", [NSNumber numberWithUnsignedInteger:sent], @"frames", [NSNumber numberWithDouble:Now() - start], @"elapsedSeconds", nil];
}

static CFDataRef Request(CFMessagePortRef port, SInt32 message, CFDataRef bytes, void *info) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init]; NSDictionary *result;
    @try {
        id request = CFDataGetLength(bytes) <= 200000 ? [NSJSONSerialization JSONObjectWithData:(NSData *)bytes options:0 error:NULL] : nil;
        result = [request isKindOfClass:[NSDictionary class]] ? CGXTouchHandle(request) : Failure(@"invalid-request", @"Expected a JSON object");
    } @catch (NSException *e) { result = Failure(@"exception", e.name); }
    NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
    CFDataRef reply = CFDataCreate(NULL, json.bytes, json.length);
    [pool drain];
    return reply;
}

__attribute__((constructor)) static void Start(void) {
    if (![CGX_TOUCH_TOKEN length]) return;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSDictionary *version = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"];
    if (![[[NSProcessInfo processInfo] processName] isEqual:@"backboardd"] || ![[version objectForKey:@"ProductVersion"] hasPrefix:@"6."]) { [pool drain]; return; }
    void *io = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    void *substrate = dlopen("/Library/Frameworks/CydiaSubstrate.framework/CydiaSubstrate", RTLD_NOW);
    if (!substrate) substrate = dlopen("/usr/lib/libsubstrate.dylib", RTLD_NOW);
    void (*hook)(void *, void *, void **) = dlsym(substrate, "MSHookFunction");
    void *open = dlsym(io, "IOHIDEventSystemOpen");
    CreateHand = dlsym(io, "IOHIDEventCreateDigitizerEvent"); CreateFinger = dlsym(io, "IOHIDEventCreateDigitizerFingerEvent");
    Append = dlsym(io, "IOHIDEventAppendEvent"); SetInteger = dlsym(io, "IOHIDEventSetIntegerValue");
    void *sbs = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_NOW);
    Frontmost = dlsym(sbs, "SBSCopyFrontmostApplicationDisplayIdentifier"); SpringboardPort = dlsym(sbs, "SBSSpringBoardServerPort"); LockStatus = dlsym(sbs, "SBGetScreenLockStatus");
    if (hook && open && CreateHand && CreateFinger && Append && SetInteger && Frontmost && SpringboardPort && LockStatus) {
        hook(open, (void *)Open, (void **)&OriginalOpen);
        CFMessagePortRef local = CFMessagePortCreateLocal(NULL, CFSTR("io.ozio.chatgptx.touch"), Request, NULL, NULL);
        if (local) { CFRunLoopSourceRef source = CFMessagePortCreateRunLoopSource(NULL, local, 0); CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes); CFRelease(source); CFRelease(local); }
        NSLog(@"CHATGPTX_TOUCH_LOADED");
    } else NSLog(@"CHATGPTX_TOUCH_UNAVAILABLE");
    [pool drain];
}
