#import "CGXIncident.h"
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>
#include <sys/stat.h>

static volatile sig_atomic_t descriptor = -1, phase, warned, inBackground;
static const int fatalSignals[] = {SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE, SIGTRAP};

static void MarkFatal(int number) {
    // No allocation, locks, Objective-C, stack unwinding or network here.
    // SA_RESETHAND restores the default disposition before entry.
    unsigned char marker[] = {0, (unsigned char)number,
        (unsigned char)(inBackground ? CGXPhaseBackground : phase), (unsigned char)warned, 0xa7};
    if (descriptor >= 0) (void)write(descriptor, marker, sizeof(marker));
    signal(number, SIG_DFL);
    sigset_t mask;
    sigemptyset(&mask);
    sigaddset(&mask, number);
    sigprocmask(SIG_UNBLOCK, &mask, NULL);
    raise(number);
    _exit(128 + number);
}

void CGXIncidentSetPhase(CGXIncidentPhase value) { phase = value; }
void CGXIncidentBackground(BOOL value) { inBackground = !!value; }
void CGXIncidentMemoryWarning(void) { warned = 1; }

static NSArray *Phases(void) {
    return @[@"bootstrap",@"tls",@"webport",@"verify",@"launch",@"app",@"login",
             @"prepare",@"stream",@"history",@"background"];
}
static NSArray *Signals(void) {
    return @[@"SIGSEGV",@"SIGBUS",@"SIGABRT",@"SIGILL",@"SIGFPE",@"SIGTRAP"];
}
BOOL CGXIncidentEarlyCrash(NSDictionary *report) {
    return [report[@"code"] isEqual:@"CR01"] &&
        [Phases() indexOfObject:report[@"phase"] ?: @""] <= CGXPhaseLaunch;
}

static NSString *Choice(id value, NSArray *choices) {
    return [value isKindOfClass:NSString.class] && [choices containsObject:value] ? value : nil;
}
static NSArray *Steps(void) { return @[@"owner",@"requirements",@"send",@"none"]; }
static NSArray *Mimes(void) { return @[@"sse",@"json",@"other",@"missing"]; }
static NSArray *Reasons(void) {
    return @[@"none",@"error_event",@"error_event_non_json",@"error_envelope",@"delta_error_state",
             @"invalid_json",@"unexpected_content_type",@"invalid_frame",@"invalid_patch",
             @"unsupported_encoding",@"identity_mismatch",@"frame_limit",@"invalid_utf8",@"incomplete_stream",@"stream_limit",@"invalid_message",@"other"];
}
static NSArray *Issues(void) {
    return @[@"invalid_request",@"invalid_response",@"storage_failure",@"uncertain_outcome",
             @"not_authenticated",@"access_denied",@"rate_limited",@"network_unavailable",@"timeout",
             @"service_challenge",@"upstream_error",@"unknown_wire_shape",@"size_limit",@"conflict",
             @"capability_unavailable",@"not_found",@"duplicate_operation",@"invalid_operation_state",
             @"owner_mismatch",@"session_recovery",@"other"];
}

// Both preview and upload use this exact whitelist. Do not accept arbitrary
// exception symbols, fault addresses, body text, paths or request metadata.
NSDictionary *CGXIncidentFields(NSDictionary *report) {
    if (![report isKindOfClass:NSDictionary.class]) return nil;
    if ([report[@"code"] isEqual:@"CR01"]) {
        NSString *signalName = Choice(report[@"signal"], Signals());
        NSString *stage = Choice(report[@"phase"], Phases());
        NSString *memory = Choice(report[@"memory"], @[@"warning",@"none"]);
        if (!signalName || !stage || !memory) return nil;
        return @{@"code":@"CR01",@"signal":signalName,@"phase":stage,@"memory":memory};
    }
    if (![report[@"code"] isEqual:@"SM01"]) return nil;
    NSDictionary *allowed = @{
        @"issue":Issues(), @"stage":@[@"M1",@"M2",@"P1",@"S1",@"H1",@"unknown"],
        @"dispatch":@[@"none",@"possible",@"confirmed"],
        @"step":Steps(),
        @"mime":Mimes(),
        @"progress":@[@"none",@"events",@"text"],
        @"wire":Reasons()};
    NSMutableDictionary *fields = [NSMutableDictionary dictionaryWithObject:@"SM01" forKey:@"code"];
    for (NSString *key in allowed) {
        NSString *value = Choice(report[key], allowed[key]);
        if (!value) return nil;
        fields[key] = value;
    }
    NSString *status = report[@"http"];
    if (![status isKindOfClass:NSString.class] || (status.length != 3 && ![status isEqual:@"0"]) ||
        [status rangeOfString:@"^(0|[1-5][0-9]{2})\\z" options:NSRegularExpressionSearch].location == NSNotFound) return nil;
    fields[@"http"] = status;
    return fields;
}

NSDictionary *CGXReportDevice(NSDictionary *info) {
    if (![info isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *patterns = @{
        @"version":@"(?:[0-9]{1,4}(?:\\.[0-9]{1,4}){2}|\\?) \\((?:[1-9][0-9]{0,8}|\\?)\\)",
        @"system":@"[0-9]{1,2}(?:\\.[0-9]{1,2}){1,2}|\\?",
        @"model":@"(?:iPhone|iPad|iPod)[0-9]{1,2},[0-9]{1,2}",
    };
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSString *key in patterns) {
        id value = info[key];
        if (!value && [key isEqual:@"model"]) continue;
        if (![value isKindOfClass:NSString.class] || ![value length] || [value length] > 32 ||
            [value rangeOfString:patterns[key] options:NSRegularExpressionSearch].length != [value length]) return nil;
        result[key] = value;
    }
    return result;
}

NSDictionary *CGXIncidentRead(NSData *data) {
    if (data.length < 7 || data.length > 512) return nil;
    const unsigned char *end = (const unsigned char *)data.bytes + data.length - 5;
    if (end[0] || end[4] != 0xa7 || end[2] >= Phases().count || end[3] > 1) return nil;
    NSUInteger index = 0;
    while (index < Signals().count && fatalSignals[index] != end[1]) index++;
    if (index == Signals().count) return nil;
    id info = [NSJSONSerialization JSONObjectWithData:[data subdataWithRange:NSMakeRange(0,data.length-5)] options:0 error:NULL];
    if (![info isKindOfClass:NSDictionary.class]) return nil;
    NSMutableDictionary *result = [NSMutableDictionary dictionaryWithDictionary:@{
        @"code":@"CR01",@"signal":Signals()[index],@"phase":Phases()[end[2]],@"memory":end[3]?@"warning":@"none"}];
    NSDictionary *device = CGXReportDevice(info);
    if (!device) return nil;
    [result addEntriesFromDictionary:device];
    return result;
}

NSDictionary *CGXBeginCrashCapture(NSString *directory, NSDictionary *device) {
    if (descriptor >= 0 || !directory.length) return nil;
    NSString *path = [directory stringByAppendingPathComponent:@"CGXLastRun-v1"];
    const char *name = path.fileSystemRepresentation;
    struct stat st;
    NSDictionary *previous = nil;
    if (!lstat(name,&st) && S_ISREG(st.st_mode) && st.st_size <= 512)
        previous = CGXIncidentRead([NSData dataWithContentsOfFile:path]);
    device = CGXReportDevice(device);
    if (!device) return previous;
    NSData *data = [NSJSONSerialization dataWithJSONObject:device options:0 error:NULL];
    if (!data.length || data.length > 507) return previous;
    unlink(name);
    int fd = open(name,O_WRONLY|O_CREAT|O_EXCL|O_APPEND|O_NOFOLLOW,0600);
    if (fd < 0) return previous;
    if (write(fd,data.bytes,data.length) != (ssize_t)data.length) { close(fd); return previous; }
    fcntl(fd,F_SETFD,FD_CLOEXEC);
    descriptor = fd;
    struct sigaction action = {0}, prior;
    action.sa_handler = MarkFatal;
    sigemptyset(&action.sa_mask);
    action.sa_flags = SA_RESETHAND;
    for (unsigned i=0; i<sizeof(fatalSignals)/sizeof(int); i++) {
        int number = fatalSignals[i];
        if (sigaction(number,NULL,&prior) == 0 && prior.sa_handler == SIG_DFL)
            sigaction(number,&action,NULL);
    }
    return previous;
}

// Keep the transport snapshot separate from the journal and the transcript.
// A late HTTP completion cannot contribute facts to a different operation.
static NSMutableDictionary *pending;
void CGXIncidentBeginSend(NSString *operation) {
    if (!operation.length) return;
    if (!pending) pending = [NSMutableDictionary new];
    pending[operation] = @{};
    CGXIncidentTransport(operation, nil, @"none");
}

void CGXIncidentTransport(NSString *operation, NSDictionary *metrics, NSString *step) {
    if (!operation || !pending[operation]) return;
    step = Choice(step,Steps()) ?: @"none";
    CGXIncidentSetPhase([step isEqual:@"send"] ? CGXPhaseStream : CGXPhasePrepare);
    NSInteger status = [metrics[@"status"] integerValue];
    NSString *reason = metrics[@"protocolFailure"][@"reason"];
    if (!reason && status == 200 && [metrics[@"mimeClass"] isEqual:@"sse"])
        reason = metrics[@"streamWork"][@"decoder"][@"failure"][@"reason"];
    pending[operation] = @{@"step":step, @"http":@(status >= 100 && status <= 599 ? status : 0).stringValue,
        @"mime":Choice(metrics[@"mimeClass"],Mimes()) ?: @"missing",
        @"wire":reason ? (Choice(reason,Reasons()) ?: @"other") : @"none",
        @"progress":metrics[@"firstTextMs"] ? @"text" : [metrics[@"events"] integerValue] ? @"events" : @"none"};
}

void CGXIncidentHistory(NSString *operation) {
    if (operation && pending[operation]) CGXIncidentSetPhase(CGXPhaseHistory);
}

NSDictionary *CGXIncidentEndSend(NSString *operation, NSError *error, BOOL uncertain) {
    if (!operation || !pending[operation]) return nil;
    NSMutableDictionary *fields = [NSMutableDictionary dictionaryWithDictionary:pending[operation]];
    [pending removeObjectForKey:operation];
    if (!pending.count) CGXIncidentSetPhase(CGXPhaseApp);
    NSString *code = error.userInfo[@"code"];
    if ((!error && !uncertain) || [code isEqual:@"cancelled"] || [code isEqual:@"stale_context"]) return nil;
    fields[@"code"] = @"SM01";
    fields[@"issue"] = error ? (Choice(code,Issues()) ?: @"other") : @"uncertain_outcome";
    fields[@"stage"] = Choice(error.userInfo[@"stage"],@[@"M1",@"M2",@"P1",@"S1",@"H1"]) ?: @"unknown";
    fields[@"dispatch"] = Choice(error.userInfo[@"dispatch"],@[@"none",@"possible",@"confirmed"]) ?:
        (uncertain ? @"possible" : @"none");
    return CGXIncidentFields(fields);
}
