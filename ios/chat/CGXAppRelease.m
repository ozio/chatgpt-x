#import "CGXAppRelease.h"
#import "../api/CGXAPIHTTP.h"

static BOOL Matches(id value, NSString *pattern) {
    return [value isKindOfClass:NSString.class] && [value length] && [value length] <= 64 &&
        [value rangeOfString:pattern options:NSRegularExpressionSearch].length == [value length];
}

static BOOL Version(id value) {
    return Matches(value, @"^(0|[1-9][0-9]{0,3})([.](0|[1-9][0-9]{0,3})){2}$");
}

static BOOL BuildNumber(id value) {
    return Matches(value, @"^[1-9][0-9]{0,8}$");
}

NSDictionary *CGXAppReleaseFromResponse(NSDictionary *response) {
    NSString *type = CGXAPIHTTPHeaderValue(response[@"headers"], @"Content-Type");
    NSString *mime = [[type componentsSeparatedByString:@";"][0]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSData *data = response[@"data"];
    if (![response[@"certificateVerified"] boolValue] || [response[@"status"] integerValue] != 200 ||
        ![mime.lowercaseString isEqual:@"application/json"] || ![data isKindOfClass:NSData.class] ||
        !data.length || data.length > 4096) return nil;
    NSDictionary *feed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![feed isKindOfClass:NSDictionary.class] || ![feed[@"schema"] isEqual:@1] ||
        feed[@"schema"] == (id)kCFBooleanTrue || feed[@"bytes"] == (id)kCFBooleanTrue ||
        ![feed[@"bundle"] isEqual:@"io.ozio.chatgptx"] || ![feed[@"minimumOS"] isEqual:@"6.0"] ||
        !Version(feed[@"version"]) || !BuildNumber(feed[@"build"]) ||
        !Matches(feed[@"sha256"], @"^[a-f0-9]{64}$") || ![feed[@"bytes"] isKindOfClass:NSNumber.class] ||
        [feed[@"bytes"] longLongValue] <= 0 || [feed[@"bytes"] longLongValue] > 250000000) return nil;
    return @{@"version":feed[@"version"], @"build":feed[@"build"], @"bytes":feed[@"bytes"]};
}

NSDictionary *CGXFetchAppRelease(NSString *roots) {
    if (!roots.length) return nil;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://revivr.sh/chatgpt-x/latest.json"]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    request.HTTPShouldHandleCookies = NO;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];
    [request setValue:@"ChatGPTX-Updates/1.0" forHTTPHeaderField:@"User-Agent"];
    return CGXAppReleaseFromResponse(CGXAPIHTTPPerform(request, roots, [NSSet setWithObject:@"revivr.sh"],
        @{@"connectTimeout":@6, @"idleTimeout":@6, @"overallTimeout":@15,
          @"maxEncodedBytes":@4096, @"maxDecodedBytes":@4096}, nil, nil, nil, NULL));
}

CGXReleaseComparison CGXCompareAppRelease(NSDictionary *release, NSDictionary *info) {
    NSString *installed = info[@"CFBundleShortVersionString"], *build = info[@"CFBundleVersion"];
    if (!Version(installed) || !BuildNumber(build) || !Version(release[@"version"]) ||
        !BuildNumber(release[@"build"])) return CGXReleaseUnknown;
    NSComparisonResult order = [release[@"version"] compare:installed options:NSNumericSearch];
    BOOL higherBuild = [release[@"build"] integerValue] > build.integerValue;
    // A re-signed app may have a different build number. Never offer an
    // automatic downgrade or claim the app is current when the two disagree.
    if (order == NSOrderedDescending && !higherBuild) return CGXReleaseUnknown;
    if (order == NSOrderedAscending && higherBuild) return CGXReleaseUnknown;
    return higherBuild ? CGXReleaseNewer : CGXReleaseNotNewer;
}

BOOL CGXAppReleaseIsNewer(NSDictionary *release, NSDictionary *info) {
    return CGXCompareAppRelease(release, info) == CGXReleaseNewer;
}

NSURL *CGXAppInstallURL(NSDictionary *release) {
    // Never pass a remote-supplied URL or scheme to UIApplication.
    if (!Version(release[@"version"])) return nil;
    return [NSURL URLWithString:[NSString stringWithFormat:
        @"itms-services://?action=download-manifest&url=https://revivr.sh/chatgpt-x/%@/manifest.plist",
        release[@"version"]]];
}

BOOL CGXAppUpdateDue(NSDate *lastAttempt, NSDate *now, BOOL failed) {
    if (![lastAttempt isKindOfClass:NSDate.class]) return YES;
    NSTimeInterval age = [now timeIntervalSinceDate:lastAttempt];
    return age < 0 || age >= (failed ? 15 * 60 : 24 * 3600);
}

BOOL CGXAppUpdateShouldOffer(NSString *version, NSString *skipped, NSString *offered, BOOL manual) {
    return Version(version) && (manual || (![version isEqual:skipped] && ![version isEqual:offered]));
}
