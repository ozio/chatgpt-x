#include <signal.h>
#import "../../ios/app/CGXLaunchPolicy.h"
#import "CGXIncident.h"
#import "CGXAppRelease.h"
#import "CGXStartupUpload.h"
#import "CGXAPIHTTP.h"
#include <assert.h>

void ReplayUpdatePrompts(NSInteger *feedBuild);
static NSInteger feedBuild = 401;
static NSDictionary *Feed(void) {
    return @{@"schema":@1, @"bundle":@"io.ozio.chatgptx", @"minimumOS":@"6.0", @"build":@(feedBuild).stringValue,
             @"version":(feedBuild == 399 ? @"1.9.8" : @"1.10.0"), @"bytes":@99000000,
             @"sha256":@"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"};
}
static NSData *Body(id object) {
    return [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
}
static NSMutableDictionary *Response(void) {
    return [NSMutableDictionary dictionaryWithDictionary:@{@"status":@200, @"certificateVerified":@YES,
        @"headers":@{@"Content-Type":@"application/json; charset=utf-8"}, @"data":Body(Feed())}];
}
static BOOL Newer(NSDictionary *release, NSString *version, NSString *build) {
    return CGXAppReleaseIsNewer(release, @{@"CFBundleVersion":build, @"CFBundleShortVersionString":version});
}

static int calls;
static NSDictionary *uploadResponse;
static NSDictionary *expectedFields;
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *request, NSString *ca, NSSet *hosts, NSDictionary *options,
        BOOL (^cancelled)(void), CGXAPIHTTPHeaders onHeaders, CGXAPIHTTPBytes onBytes, NSError **error) {
    (void)cancelled; (void)onHeaders; (void)onBytes; (void)error;
    calls++;
    if (uploadResponse) {
        assert([request.URL.absoluteString isEqual:@"https://revivr.sh/chatgpt-x/reports"]);
        assert([request.HTTPMethod isEqual:@"POST"] && !request.HTTPShouldHandleCookies);
        assert(request.allHTTPHeaderFields.count == 3);
        assert([[request valueForHTTPHeaderField:@"User-Agent"] isEqual:@"ChatGPTX-Reports/1.0"]);
        assert([[request valueForHTTPHeaderField:@"Content-Type"] isEqual:@"application/json"]);
        assert([[request valueForHTTPHeaderField:@"Accept"] isEqual:@"application/json"]);
        assert([ca isEqual:@"fixture.pem"] && [hosts isEqual:[NSSet setWithObject:@"revivr.sh"]]);
        assert([options[@"maxDecodedBytes"] intValue] == 1024 && [options[@"overallTimeout"] intValue] == 12);
        assert([[NSJSONSerialization JSONObjectWithData:request.HTTPBody options:0 error:NULL] isEqual:expectedFields]);
        return uploadResponse;
    }
    assert([request.URL.absoluteString isEqual:@"https://revivr.sh/chatgpt-x/latest.json"]);
    assert([request.HTTPMethod isEqual:@"GET"] && !request.HTTPShouldHandleCookies && !request.HTTPBody);
    assert([request.allHTTPHeaderFields count] == 3);
    assert([[request valueForHTTPHeaderField:@"Cache-Control"] isEqual:@"no-cache"]);
    assert([[request valueForHTTPHeaderField:@"User-Agent"] isEqual:@"ChatGPTX-Updates/1.0"]);
    assert([[request valueForHTTPHeaderField:@"Accept"] isEqual:@"application/json"]);
    assert(([ca isEqual:@"fixture.pem"] || [ca.lastPathComponent isEqual:@"roots.pem"]) && [hosts isEqual:[NSSet setWithObject:@"revivr.sh"]]);
    assert([options[@"maxDecodedBytes"] intValue] == 4096 && [options[@"overallTimeout"] intValue] == 15);
    return feedBuild ? Response() : nil;
}

int main(void) {
    assert(CGXDeferChatLaunch("iPhone2,1"));
    assert(CGXDeferChatLaunch("iPhone3,3"));
    assert(CGXDeferChatLaunch("iPod4,1"));
    assert(!CGXDeferChatLaunch("iPhone4,1"));
    assert(!CGXDeferChatLaunch(NULL));
    assert(!CGXDeferWebCoreBridge(6) && !CGXDeferWebCoreBridge(8));
    assert(CGXDeferWebCoreBridge(9) && CGXDeferWebCoreBridge(10));
    @autoreleasepool {
        assert(!CGXFetchAppRelease(nil) && !calls);
        NSDictionary *release = CGXFetchAppRelease(@"fixture.pem");
        assert(calls == 1 && Newer(release, @"1.9.9", @"400"));
        assert(Newer(release, @"1.10.0", @"400"));
        assert(!Newer(release, @"1.10.0", @"401"));
        assert(!Newer(release, @"1.10.1", @"399"));
        assert(!Newer(release, @"1.9.0", @"402"));
        assert(!Newer(release, @"1.9", @"1"));
        assert(Newer(@{@"version":@"1.1.9", @"build":@"411"}, @"1.1.8", @"401"));
        assert(Newer(@{@"version":@"1.1.10", @"build":@"413"}, @"1.1.9", @"411"));
        assert(CGXCompareAppRelease(release, @{}) == CGXReleaseUnknown);
        assert(CGXCompareAppRelease(release, @{@"CFBundleShortVersionString":@"1.10.0",
            @"CFBundleVersion":@"401"}) == CGXReleaseNotNewer);
        assert(!CGXAppInstallURL(@{@"version":@"1.2.3&url=https://bad.example"}));
        assert([CGXAppInstallURL(release).absoluteString isEqual:
            @"itms-services://?action=download-manifest&url=https://revivr.sh/chatgpt-x/1.10.0/manifest.plist"]);
        for (NSDictionary *fields in @[@{@"schema":@2}, @{@"schema":@YES}, @{@"bytes":@YES}, @{@"bundle":@"other"}, @{@"minimumOS":@"7.0"},
              @{@"version":@"1.2.3-beta"}, @{@"version":@"01.1.0"}, @{@"version":@"1.2.3\n"},
              @{@"version":NSNull.null}, @{@"build":@401}, @{@"build":@"-2"}, @{@"build":@"0"},
              @{@"sha256":@"abcd"}, @{@"bytes":@0}, @{@"bytes":@250000001}]) {
            NSMutableDictionary *feed = [[Feed() mutableCopy] autorelease];
            [feed addEntriesFromDictionary:fields];
            NSMutableDictionary *r = Response();
            r[@"data"] = Body(feed);
            assert(!CGXAppReleaseFromResponse(r));
        }
        for (NSDictionary *fields in @[@{@"status":@302}, @{@"certificateVerified":@NO},
                @{@"headers":@{@"Content-Type":@"text/html"}}, @{@"headers":@{}},
                @{@"data":Body(@[])}, @{@"data":[NSMutableData dataWithLength:4097]}]) {
            NSMutableDictionary *r = Response();
            [r addEntriesFromDictionary:fields];
            assert(!CGXAppReleaseFromResponse(r));
        }
        assert(CGXAppUpdateShouldOffer(@"1.1.2", nil, nil, NO));
        assert(!CGXAppUpdateShouldOffer(@"1.1.2", nil, @"1.1.2", NO));
        assert(!CGXAppUpdateShouldOffer(@"1.1.2", @"1.1.2", nil, NO));
        assert(CGXAppUpdateShouldOffer(@"1.1.2", @"1.1.2", @"1.1.2", YES));
        assert(CGXAppUpdateShouldOffer(@"1.1.3", @"1.1.2", @"1.1.2", NO));
        NSDate *now = [NSDate date];
        assert(CGXAppUpdateDue(nil, now, NO) && CGXAppUpdateDue([now dateByAddingTimeInterval:-86400], now, NO));
        assert(!CGXAppUpdateDue([now dateByAddingTimeInterval:-86399], now, NO));
        assert(CGXAppUpdateDue([now dateByAddingTimeInterval:600], now, NO));
        assert(!CGXAppUpdateDue([now dateByAddingTimeInterval:-899], now, YES));
        assert(CGXAppUpdateDue([now dateByAddingTimeInterval:-900], now, YES));
        NSDictionary *saved = @{@"status":@201, @"certificateVerified":@YES,
            @"headers":@{@"Content-Type":@"application/json; charset=utf-8"}, @"data":Body(@{@"id":@"K7XT-2345"})};
        expectedFields = @{@"code":@"WP16", @"version":@"1.1.7 (396)", @"system":@"6.1.4",
                           @"engine":@"bundled", @"model":@"iPhone5,2", @"loader":@"image not found"};
        NSMutableDictionary *report = [[expectedFields mutableCopy] autorelease];
        [report addEntriesFromDictionary:@{@"message":@"local", @"action":@"private", @"path":@"/private/fixture"}];
        uploadResponse = saved;
        assert(!CGXUploadStartupReport(report, nil));
        for (NSString *key in expectedFields) {
            NSMutableDictionary *invalid = [[report mutableCopy] autorelease];
            invalid[key] = @"private details";
            assert(!CGXUploadStartupReport(invalid, @"fixture.pem"));
        }
        assert(calls == 1);
        assert([CGXUploadStartupReport(report, @"fixture.pem") isEqual:@"K7XT-2345"]);
        assert(calls == 2);
        for (NSDictionary *fields in @[@{@"status":@200}, @{@"status":@429}, @{@"certificateVerified":@NO},
                @{@"headers":@{@"Content-Type":@"text/html"}}, @{@"headers":@{}}, @{@"data":Body(@[])},
                @{@"data":Body(@{@"id":@"AAAA-0000"})}, @{@"data":Body(@{@"id":@"K7XT-2345\n"})},
                @{@"data":Body(@{@"id":@123})}, @{@"data":[NSMutableData dataWithLength:1025]}]) {
            NSMutableDictionary *r = [[saved mutableCopy] autorelease];
            [r addEntriesFromDictionary:fields];
            uploadResponse = r;
            assert(!CGXUploadStartupReport(report, @"fixture.pem"));
        }
        expectedFields = @{@"code":@"AP00", @"version":@"? (?)", @"system":@"?"};
        uploadResponse = saved;
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        expectedFields = @{@"code":@"WP05", @"version":@"1.1.8 (397)", @"system":@"6.1.3",
                           @"preload":@"STBridge, SSL, Crypto, WK26, WebKit, WKLib, ICU, JSC, WebCore, VLC, Other"};
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        expectedFields = @{@"code":@"AP05", @"version":@"1.1.8 (397)", @"system":@"6.1.3", @"storage":@"Inbox"};
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        int sent = calls;
        NSMutableDictionary *bad = [[expectedFields mutableCopy] autorelease];
        bad[@"storage"] = @"private path";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        [bad removeObjectForKey:@"storage"];
        bad[@"preload"] = @"WK26";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        bad[@"code"] = @"WP04";
        bad[@"preload"] = @"/private/fixture/WK26";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem") && sent == calls);
        expectedFields = @{@"code":@"WP06", @"version":@"1.1.12 (417)", @"system":@"10.3.3",
                           @"component":@"WebCore", @"integrity":@"signature"};
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        sent = calls;
        bad = [[expectedFields mutableCopy] autorelease];
        bad[@"code"] = @"WP05";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        bad[@"code"] = @"WP06";
        bad[@"component"] = @"/private/fixture";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        [bad removeObjectForKey:@"component"];
        assert(!CGXUploadStartupReport(bad, @"fixture.pem") && sent == calls);
        bad[@"component"] = @"WebCore";
        bad[@"integrity"] = @"previous";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem") && sent == calls);
        for (NSString *reason in @[@"previous", @"short"]) {
            expectedFields = @{@"code":@"WP06", @"version":@"1.1.12 (417)", @"system":@"10.3.3",
                               @"component":@"WK26", @"integrity":reason};
            assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        }
        sent = calls;
        bad = [[expectedFields mutableCopy] autorelease];
        bad[@"loader"] = @"image not found";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        [bad removeObjectsForKeys:@[@"component", @"integrity", @"loader"]];
        bad[@"code"] = @"WP05";
        bad[@"preload"] = @"WK26, WK26";
        assert(!CGXUploadStartupReport(bad, @"fixture.pem") && sent == calls);
        NSDictionary *device = @{@"version":@"1.1.12 (417)",@"system":@"8.4.1",@"model":@"iPhone4,1"};
        NSMutableData *marker = [[Body(device) mutableCopy] autorelease];
        assert(!CGXIncidentRead(marker));
        unsigned char bytes[] = {0,SIGSEGV,CGXPhaseWebPort,1,0xa7};
        [marker appendBytes:bytes length:4];
        assert(!CGXIncidentRead(marker));
        [marker appendBytes:bytes+4 length:1];
        expectedFields = CGXIncidentRead(marker);
        assert(CGXIncidentEarlyCrash(expectedFields) && [expectedFields[@"signal"] isEqual:@"SIGSEGV"]);
        assert([expectedFields[@"memory"] isEqual:@"warning"] && [expectedFields[@"phase"] isEqual:@"webport"]);
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        ((unsigned char *)marker.mutableBytes)[marker.length-3] = CGXPhaseLogin;
        assert(!CGXIncidentEarlyCrash(CGXIncidentRead(marker)));
        ((unsigned char *)marker.mutableBytes)[marker.length-4] = SIGKILL;
        assert(!CGXIncidentRead(marker));
        NSString *cache = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"incident-fixture"];
        assert([NSFileManager.defaultManager createDirectoryAtPath:cache withIntermediateDirectories:YES attributes:nil error:NULL]);
        NSString *path = [cache stringByAppendingPathComponent:@"CGXLastRun-v1"];
        [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
        assert(!CGXBeginCrashCapture(cache,device));
        CGXIncidentSetPhase(CGXPhaseLaunch);
        expectedFields = CGXIncidentRead([NSData dataWithContentsOfFile:path]);
        assert([expectedFields[@"code"] isEqual:@"CR02"] && CGXIncidentEarlyCrash(expectedFields));
        assert(expectedFields[@"elapsed"] && !expectedFields[@"signal"]);
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        CGXIncidentForeground(NO);
        assert(!CGXIncidentRead([NSData dataWithContentsOfFile:path]));
        CGXIncidentBackground(YES);
        CGXIncidentSetPhase(CGXPhaseLogin);
        CGXIncidentMemoryWarning();
        CGXIncidentBackground(NO);
        assert(!CGXIncidentRead([NSData dataWithContentsOfFile:path]));
        CGXIncidentForeground(YES);
        NSMutableData *record = [NSMutableData dataWithContentsOfFile:path];
        expectedFields = CGXIncidentRead(record);
        assert([expectedFields[@"code"] isEqual:@"CR03"] && !CGXIncidentEarlyCrash(expectedFields));
        assert([expectedFields[@"phase"] isEqual:@"login"] && [expectedFields[@"memory"] isEqual:@"warning"]);
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        for (NSString *key in @[@"elapsed",@"phase",@"signal"]) {
            bad = [[expectedFields mutableCopy] autorelease];
            bad[key] = @{@"elapsed":@"65536",@"phase":@"launch",@"signal":@"SIGSEGV"}[key];
            assert(!CGXUploadStartupReport(bad, @"fixture.pem"));
        }
        ((unsigned char *)record.mutableBytes)[9] ^= 1;
        assert(!CGXIncidentRead(record));
        ((unsigned char *)record.mutableBytes)[9] ^= 1;
        [record appendBytes:bytes length:4];
        assert(!CGXIncidentRead(record));
        [record appendBytes:bytes+4 length:1];
        expectedFields = CGXIncidentRead(record);
        assert([expectedFields[@"code"] isEqual:@"CR01"] && expectedFields[@"elapsed"]);
        assert([CGXUploadStartupReport(expectedFields, @"fixture.pem") isEqual:@"K7XT-2345"]);
        CGXIncidentForeground(NO);
        [NSFileManager.defaultManager removeItemAtPath:cache error:NULL];
        CGXIncidentBeginSend(@"private-id");
        CGXIncidentBeginSend(@"other-id");
        CGXIncidentTransport(@"private-id",@{@"status":@200,@"mimeClass":@"sse",@"events":@3,
            @"streamWork":@{@"decoder":@{@"failure":@{@"reason":@"error_envelope",@"path":@"private"}}}},@"send");
        CGXIncidentTransport(@"other-id",@{@"status":@403},@"owner");
        NSError *issue = [NSError errorWithDomain:@"fixture" code:1 userInfo:@{@"code":@"upstream_error",
            @"dispatch":@"possible",@"stage":@"S1",@"message":@"private"}];
        NSDictionary *facts = CGXIncidentEndSend(@"private-id",issue,YES);
        assert(facts.count==9 && [facts[@"http"] isEqual:@"200"] && [facts[@"progress"] isEqual:@"events"]);
        assert([facts[@"wire"] isEqual:@"error_envelope"] && [facts[@"issue"] isEqual:@"upstream_error"]);
        assert(!CGXIncidentEndSend(@"private-id",issue,YES));
        assert(!CGXIncidentEndSend(@"other-id",nil,NO));
        bad = [[device mutableCopy] autorelease];
        [bad addEntriesFromDictionary:facts];
        expectedFields = [[bad copy] autorelease];
        bad[@"text"] = @"private";
        bad[@"operationId"] = @"private";
        assert([CGXUploadStartupReport(bad, @"fixture.pem") isEqual:@"K7XT-2345"]);
        sent = calls;
        for (NSString *key in facts) {
            NSMutableDictionary *invalid = [[bad mutableCopy] autorelease];
            invalid[key] = @"private";
            assert(!CGXUploadStartupReport(invalid, @"fixture.pem") && sent == calls);
        }
        CGXIncidentBeginSend(@"cancel");
        assert(!CGXIncidentEndSend(@"cancel",[NSError errorWithDomain:@"fixture" code:1 userInfo:@{@"code":@"cancelled"}],YES));
        CGXIncidentBeginSend(@"unknown");
        assert([CGXIncidentEndSend(@"unknown",nil,YES)[@"issue"] isEqual:@"uncertain_outcome"]);
        uploadResponse = nil;
        ReplayUpdatePrompts(&feedBuild);
        puts("APP_UPDATES_OK");
    }
}
