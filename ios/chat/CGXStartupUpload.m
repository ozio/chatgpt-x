#import "CGXIncident.h"
#import "CGXStartupIntegrity.h"
#import "CGXStartupUpload.h"
#import "../api/CGXAPIHTTP.h"

static BOOL Matches(id text, NSString *pattern) {
    return [text isKindOfClass:NSString.class] && [text length] && [text length] <= 96 &&
        [text rangeOfString:pattern options:NSRegularExpressionSearch].length == [text length];
}

NSString *CGXUploadStartupReport(NSDictionary *report, NSString *roots) {
    if (!roots.length) return nil;
    // Never serialize the original dictionary, even for a locally generated report.
    NSDictionary *patterns = @{
        @"code":@"WP(?:0[1-9]|1[0-6])|AP(?:0[0-9]|10)|CR0[123]|SM01",
        @"storage":@"Documents|Inbox|Vault|Lock|Changed|Capacity|Metadata|Payload|Orphan|Journal|Other",
        @"preload":@"(?:WK26|STBridge|SSL|Crypto|VLC|ICU|WebKit|JSC|WebCore|WKLib|Other)(?:, (?:WK26|STBridge|SSL|Crypto|VLC|ICU|WebKit|JSC|WebCore|WKLib|Other)){0,10}",
        @"engine":@"bundled|system-active|system",
        @"loader":@"image not found|symbol not found|wrong architecture|code signature invalid|permission denied|operation not permitted"
    };
    if (report[@"loader"] && ![@[@"WP09", @"WP11", @"WP16"] containsObject:report[@"code"] ?: @""]) return nil;
    if (report[@"storage"] && ![report[@"code"] isEqual:@"AP05"]) return nil;
    if (report[@"preload"] && ![@[@"WP04", @"WP05"] containsObject:report[@"code"] ?: @""]) return nil;
    NSMutableDictionary *fields = [[CGXReportDevice(report) mutableCopy] autorelease];
    if (!fields) return nil;
    if ([@[@"CR01",@"CR02",@"CR03"] containsObject:report[@"code"] ?: @""] || [report[@"code"] isEqual:@"SM01"]) {
        NSDictionary *incident = CGXIncidentFields(report);
        if (!incident || report[@"engine"]) return nil;
        [fields addEntriesFromDictionary:incident];
    }
    for (NSString *key in patterns) {
        id value = report[key];
        if (!value && [@[@"model", @"engine", @"loader", @"preload", @"storage"] containsObject:key]) continue;
        if (!Matches(value, patterns[key])) return nil;
        fields[key] = value;
    }
    if (fields[@"preload"]) {
        NSArray *parts = [fields[@"preload"] componentsSeparatedByString:@", "];
        if ([[NSSet setWithArray:parts] count] != parts.count) return nil;
    }
    if (report[@"component"] || report[@"integrity"]) {
        if (![fields[@"code"] isEqual:@"WP06"] ||
            !CGXValidIntegrityCheck(report[@"component"], report[@"integrity"])) return nil;
        fields[@"component"] = report[@"component"];
        fields[@"integrity"] = report[@"integrity"];
    }
    NSData *body = [NSJSONSerialization dataWithJSONObject:fields options:0 error:NULL];
    if (!body.length || body.length > 1024) return nil;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://revivr.sh/chatgpt-x/reports"]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
    request.HTTPMethod = @"POST";
    request.HTTPShouldHandleCookies = NO;
    request.HTTPBody = body;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"ChatGPTX-Reports/1.0" forHTTPHeaderField:@"User-Agent"];
    NSDictionary *response = CGXAPIHTTPPerform(request, roots, [NSSet setWithObject:@"revivr.sh"],
        @{@"connectTimeout":@5, @"idleTimeout":@6, @"overallTimeout":@12,
          @"maxEncodedBytes":@1024, @"maxDecodedBytes":@1024}, nil, nil, nil, NULL);
    NSString *type = CGXAPIHTTPHeaderValue(response[@"headers"], @"Content-Type");
    NSData *data = response[@"data"];
    if (![response[@"certificateVerified"] boolValue] || [response[@"status"] integerValue] != 201 ||
        ![[[type componentsSeparatedByString:@";"][0] lowercaseString] isEqual:@"application/json"] ||
        ![data isKindOfClass:NSData.class] || !data.length || data.length > 1024) return nil;
    id result = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![result isKindOfClass:NSDictionary.class]) return nil;
    return Matches(result[@"id"], @"[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}") ? result[@"id"] : nil;
}
