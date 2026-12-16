#import "CGXIncident.h"
#include <fcntl.h>
#include <string.h>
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

// One fixed-size header followed by device JSON. pwrite leaves the descriptor
// at EOF for the signal handler. A torn header cannot imply a fatal signal.
static NSTimeInterval started;
static BOOL foreground;
static unsigned char Checksum(const unsigned char *header) {
    unsigned char value = 0x53;
    for (int i=0; i<9; i++) value ^= header[i];
    return value;
}
void CGXIncidentCheckpoint(void) {
    if (descriptor < 0) return;
    unsigned seconds = (unsigned)MIN(65535., MAX(0., NSProcessInfo.processInfo.systemUptime - started));
    unsigned char header[10] = {'C','G','X',2,foreground && !inBackground,
        (unsigned char)phase,(unsigned char)warned,seconds >> 8,seconds & 255,0};
    header[9] = Checksum(header);
    if (pwrite(descriptor,header,sizeof(header),0) != sizeof(header)) {
        // A failed disarm must not turn a normal background exit into CR03.
        int failed = descriptor;
        descriptor = -1;
        (void)ftruncate(failed,0);
        close(failed);
    }
}
void CGXIncidentForeground(BOOL active) { foreground = active; CGXIncidentCheckpoint(); }
void CGXIncidentSetPhase(CGXIncidentPhase value) {
    if (phase != (sig_atomic_t)value) { phase = value; CGXIncidentCheckpoint(); }
}
void CGXIncidentBackground(BOOL value) { inBackground = !!value; if (value) CGXIncidentForeground(NO); }
void CGXIncidentMemoryWarning(void) { warned = 1; CGXIncidentCheckpoint(); }

static NSArray *Phases(void) {
    return @[@"bootstrap",@"tls",@"webport",@"verify",@"launch",@"app",@"login",
             @"prepare",@"stream",@"history",@"background"];
}
static NSArray *Signals(void) {
    return @[@"SIGSEGV",@"SIGBUS",@"SIGABRT",@"SIGILL",@"SIGFPE",@"SIGTRAP"];
}
BOOL CGXIncidentEarlyCrash(NSDictionary *report) {
    return ([report[@"code"] isEqual:@"CR01"] || [report[@"code"] isEqual:@"CR02"]) &&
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
    BOOL confirmed = [report[@"code"] isEqual:@"CR01"];
    BOOL launch = [report[@"code"] isEqual:@"CR02"];
    if (confirmed || launch || [report[@"code"] isEqual:@"CR03"]) {
        NSString *signalName = Choice(report[@"signal"], Signals());
        NSString *stage = Choice(report[@"phase"], Phases());
        NSString *memory = Choice(report[@"memory"], @[@"warning",@"none"]);
        if (!stage || !memory) return nil;
        NSMutableDictionary *fields = [NSMutableDictionary dictionaryWithDictionary:
            @{@"code":report[@"code"],@"phase":stage,@"memory":memory}];
        if (confirmed) {
            if (!signalName) return nil;
            fields[@"signal"] = signalName;
        } else if (report[@"signal"] || [stage isEqual:@"background"] ||
                   launch != ([Phases() indexOfObject:stage] <= CGXPhaseLaunch)) return nil;
        NSString *seconds = report[@"elapsed"];
        if (seconds || !confirmed) {
            if (![seconds isKindOfClass:NSString.class] || seconds.length > 5 ||
                ![[NSString stringWithFormat:@"%d", seconds.intValue] isEqual:seconds] ||
                seconds.intValue < 0 || seconds.intValue > 65535) return nil;
            fields[@"elapsed"] = seconds;
        }
        return fields;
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
    const unsigned char *bytes = data.bytes;
    BOOL modern = data.length >= 12 && !memcmp(bytes,"CGX\002",4);
    NSUInteger offset = modern ? 10 : 0;
    if (modern && (Checksum(bytes) != bytes[9] || bytes[4] > 1 ||
                   bytes[5] >= CGXPhaseBackground || bytes[6] > 1)) return nil;
    const unsigned char *end = bytes + data.length - 5;
    BOOL fatal = !end[0] && end[4] == 0xa7;
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    if (fatal) {
        if (data.length <= offset+5 || end[2] >= Phases().count || end[3] > 1) return nil;
        NSUInteger index = 0;
        while (index < Signals().count && fatalSignals[index] != end[1]) index++;
        if (index == Signals().count) return nil;
        result[@"code"] = @"CR01";
        result[@"signal"] = Signals()[index];
        result[@"phase"] = Phases()[end[2]];
        result[@"memory"] = end[3] ? @"warning" : @"none";
    } else {
        if (!modern || !bytes[4]) return nil;
        result[@"code"] = bytes[5] <= CGXPhaseLaunch ? @"CR02" : @"CR03";
        result[@"phase"] = Phases()[bytes[5]];
        result[@"memory"] = bytes[6] ? @"warning" : @"none";
    }
    if (modern) result[@"elapsed"] = [NSString stringWithFormat:@"%d",bytes[7]*256+bytes[8]];
    NSData *json = [data subdataWithRange:NSMakeRange(offset,data.length-offset-(fatal?5:0))];
    id info = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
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
    unlink(name);
    device = CGXReportDevice(device);
    if (!device) return previous;
    NSData *data = [NSJSONSerialization dataWithJSONObject:device options:0 error:NULL];
    if (!data.length || data.length > 497) return previous;
    int fd = open(name,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
    if (fd < 0) return previous;
    if (lseek(fd,10,SEEK_SET) != 10 || write(fd,data.bytes,data.length) != (ssize_t)data.length) { close(fd); return previous; }
    fcntl(fd,F_SETFD,FD_CLOEXEC);
    started = NSProcessInfo.processInfo.systemUptime;
    descriptor = fd;
    CGXIncidentForeground(YES);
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
