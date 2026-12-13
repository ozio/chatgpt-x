#import "CGXAppRelease.h"
#import "CGXAPIHTTP.h"
#include <assert.h>

static NSDictionary *Feed(void) {
    return @{@"schema":@1, @"bundle":@"io.ozio.chatgptx", @"minimumOS":@"6.0", @"build":@"401",
             @"version":@"1.10.0", @"bytes":@99000000,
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
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *request, NSString *ca, NSSet *hosts, NSDictionary *options,
        BOOL (^cancelled)(void), CGXAPIHTTPHeaders onHeaders, CGXAPIHTTPBytes onBytes, NSError **error) {
    (void)cancelled; (void)onHeaders; (void)onBytes; (void)error;
    calls++;
    assert([request.URL.absoluteString isEqual:@"https://revivr.sh/chatgpt-x/latest.json"]);
    assert([request.HTTPMethod isEqual:@"GET"] && !request.HTTPShouldHandleCookies && !request.HTTPBody);
    assert([request.allHTTPHeaderFields count] == 2);
    assert([[request valueForHTTPHeaderField:@"User-Agent"] isEqual:@"ChatGPTX-Updates/1.0"]);
    assert([[request valueForHTTPHeaderField:@"Accept"] isEqual:@"application/json"]);
    assert([ca isEqual:@"fixture.pem"] && [hosts isEqual:[NSSet setWithObject:@"revivr.sh"]]);
    assert([options[@"maxDecodedBytes"] intValue] == 4096 && [options[@"overallTimeout"] intValue] == 15);
    return Response();
}

int main(void) {
    @autoreleasepool {
        assert(!CGXFetchAppRelease(nil) && !calls);
        NSDictionary *release = CGXFetchAppRelease(@"fixture.pem");
        assert(calls == 1 && Newer(release, @"1.9.9", @"400"));
        assert(Newer(release, @"1.10.0", @"400"));
        assert(!Newer(release, @"1.10.0", @"401"));
        assert(!Newer(release, @"1.10.1", @"399"));
        assert(!Newer(release, @"1.9.0", @"402"));
        assert(!Newer(release, @"1.9", @"1"));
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
        puts("APP_UPDATES_OK");
    }
}
