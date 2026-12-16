#import "../../ios/chat/CGXStartupDiagnostics.h"
#import "../../ios/chat/codex/CGXCodexSchedule.h"
#import "../../ios/localization/CGXLocalization.h"
#include <assert.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc > 2);
        BOOL ru = !strcmp(argv[1], "ru");
        NSMutableSet *codes = [NSMutableSet set];
        for (int i = 2; i < argc; i++) {
            NSString *issue = [NSString stringWithUTF8String:argv[i]];
            NSDictionary *d = CGXStartupReport(@{@"ready":@NO, @"issue":issue, @"source":@"bundled",
                @"runtimeRoot":@"/private/forbidden-fixture/local-folder", @"loaderError":@"dlopen(/private/forbidden-fixture/module): Image not found"},
                nil, @"1.2.3", @"388", @"6.1.3", @"iPhone5,2");
            assert([d[@"code"] hasPrefix:@"WP"] && ![codes containsObject:d[@"code"]]);
            [codes addObject:d[@"code"]];
            assert([d[@"message"] length] && [d[@"action"] length]);
            assert([d[@"reason"] isEqual:issue]);
            assert([d[@"version"] isEqual:@"1.2.3 (388)"] && [d[@"system"] isEqual:@"6.1.3"]);
            assert([d[@"model"] isEqual:@"iPhone5,2"] && [d[@"engine"] isEqual:@"bundled"]);
            BOOL loading = [issue isEqual:@"tls_loader"] || [issue isEqual:@"engine_loader"] || [issue isEqual:@"substrate_load_failed"];
            assert([d[@"loader"] isEqual:@"image not found"] == loading && (d[@"loader"] != nil) == loading);
            assert([[d description] rangeOfString:@"forbidden-fixture"].location == NSNotFound);
            NSURL *repair = CGXStartupPackageURL(d);
            BOOL dependency = [issue isEqual:@"missing_platform_hooking_api"] ||
                              [issue isEqual:@"substrate_not_found"] || [issue isEqual:@"substrate_load_failed"];
            assert(dependency == (repair != nil));
            if (repair) assert([repair.absoluteString isEqual:@"cydia://package/mobilesubstrate"]);
            if ([issue isEqual:@"substrate_not_found"]) {
                assert([d[@"code"] isEqual:@"WP15"]);
            }
            if ([issue isEqual:@"substrate_load_failed"]) assert([d[@"code"] isEqual:@"WP16"]);
            if (dependency) {
                // The bundled shim makes a fresh copy the first fix; Substrate stays an alternative.
                assert([d[@"action"] rangeOfString:@"revivr.sh"].location != NSNotFound);
                assert([d[@"action"] rangeOfString:@"MobileSubstrate"].location != NSNotFound);
            }
            if ([issue isEqual:@"missing_platform_hooking_api"]) {
                assert([d[@"code"] isEqual:@"WP08"]);
                assert([d[@"message"] rangeOfString:ru ? @"библиотеке перехвата" : @"hooking library"].location != NSNotFound);
            }
        }
        for (NSString *issue in @[@"app_resources", @"session_setup", @"chat_transport", @"dictation_storage",
              @"file_storage", @"attachments", @"message_controls", @"chat_core", @"session_binding", @"chat_window"]) {
            NSDictionary *d = CGXStartupReport(@{@"ready":@YES}, CGXStartupError(issue), @"1.2.3", @"388", @"6.1.3", @"iPad2,5");
            assert([d[@"model"] isEqual:@"iPad2,5"] && !d[@"engine"] && !d[@"loader"]);
            assert([d[@"reason"] isEqual:issue]);
            assert(!CGXStartupPackageURL(d));
            assert([d[@"code"] hasPrefix:@"AP"] && ![d[@"code"] isEqual:@"AP00"]);
            assert(![codes containsObject:d[@"code"]] && [d[@"action"] length]);
            [codes addObject:d[@"code"]];
        }
        NSDictionary *unknown = CGXStartupReport(@{@"issue":@"secret", @"source":@"secret", @"loaderError":@"secret"},
            nil, @"secret", @"secret", @"secret", @"iPhone5,2-secret");
        assert([unknown[@"code"] isEqual:@"AP00"] && [[unknown description] rangeOfString:@"secret"].location == NSNotFound);
        assert([unknown[@"version"] isEqual:@"? (?)"] && [unknown[@"system"] isEqual:@"?"] && !unknown[@"model"] && !unknown[@"engine"]);
        for (NSString *key in @[@"Error %@", @"What to do", @"Device", @"Loader", @"Report it with a photo of this screen:"])
            assert(!ru || ![CGXL(key) isEqual:key]);
        assert(!CGXStartupPackageURL(unknown));
        NSDictionary *wp = CGXStartupReport(@{@"issue":@"bundle_integrity", @"integrityFile":@"WK26.dylib",
            @"integrityFailure":@"signature"}, nil, nil, nil, nil, nil);
        assert([wp[@"component"] isEqual:@"WK26"] && [wp[@"integrity"] isEqual:@"signature"]);
        assert([wp[@"action"] rangeOfString:ru ? @"переподписания" : @"re-signing"].location != NSNotFound);
        NSDictionary *effective = CGXStartupReport(@{@"issue":@"partial_or_inactive_runtime_preloaded",
            @"initialImages":@[@{@"name":@"WK26.dylib"}, @{@"name":@"STBridge.dylib"}],
            @"effectiveImages":@[@{@"name":@"STBridge.dylib"}]}, nil, nil, nil, nil, nil);
        assert([effective[@"preload"] isEqual:@"STBridge"]);
        NSDictionary *raw = CGXStartupReport(@{@"issue":@"bundle_integrity", @"integrityFile":@"/private/WK26.dylib",
            @"integrityFailure":@"missing"}, nil, nil, nil, nil, nil);
        assert(!raw[@"component"] && !raw[@"integrity"]);
        NSDictionary *early = CGXStartupReport(@{@"issue":@"partial_or_inactive_runtime_preloaded",
            @"initialImages":@[@{@"name":@"STBridge.dylib"}, @{@"name":@"libcrypto.3.dylib"},
                               @{@"name":@"private-name", @"reported":@"/forbidden-fixture"}, @{@"name":@"STBridge.dylib"}]},
            nil, @"1.1.8", @"397", @"6.1.3", @"iPhone4,1");
        assert([early[@"preload"] isEqual:@"STBridge, Crypto, Other"]);
        assert([[early description] rangeOfString:@"private-name"].location == NSNotFound);
        for (NSString *cause in @[@"files.inbox", @"files.orphan", @"/private/forbidden-fixture"]) {
            NSError *e = [NSError errorWithDomain:@"CGXFiles" code:2 userInfo:@{NSLocalizedDescriptionKey:cause}];
            assert(CGXStartupCanSkipStorage(CGXStartupStorageError(e)) == [cause isEqual:@"files.inbox"]);
            NSDictionary *d = CGXStartupReport(@{@"ready":@YES}, CGXStartupStorageError(e), nil, nil, nil, nil);
            assert([d[@"code"] isEqual:@"AP05"] && [d[@"storage"] isEqual:
                [cause isEqual:@"files.inbox"] ? @"Inbox" : [cause isEqual:@"files.orphan"] ? @"Orphan" : @"Other"]);
            assert([[d description] rangeOfString:@"forbidden-fixture"].location == NSNotFound);
        }
        NSError *foreign = [NSError errorWithDomain:@"foreign" code:1 userInfo:@{@"issue":@"file_storage"}];
        assert([CGXStartupReport(@{@"ready":@YES}, foreign, nil, nil, nil, nil)[@"code"] isEqual:@"AP00"]);
        assert([CGXL(@"Work · %@") isEqual:ru ? @"Работа · %@" : @"Work · %@"]);
        NSBundle *bundle = NSBundle.mainBundle;
        assert([[bundle localizedStringForKey:@"Loading…" value:nil table:@"Kit"] isEqual:ru ? @"Загрузка…" : @"Loading…"]);
        for (NSNumber *number in @[@0,@1,@2,@4,@5,@11,@12,@14,@21,@22,@25,@101]) {
            NSUInteger n = number.unsignedIntegerValue;
            NSString *form = ru ? ((n == 1 || n == 21 || n == 101) ? @"one" :
                (n == 2 || n == 4 || n == 22) ? @"few" : @"many") : (n == 1 ? @"one" : @"other");
            assert([CGXPluralCategory(n) isEqual:form]);
            NSString *key = [NSString stringWithFormat:@"%%lu sources (%@)", CGXPluralCategory(n)];
            NSString *word = ru ? ([form isEqual:@"one"] ? @"источник" : [form isEqual:@"few"] ? @"источника" : @"источников")
                                : n == 1 ? @"source" : @"sources";
            assert([[bundle localizedStringForKey:key value:nil table:@"Kit"] hasSuffix:word]);
        }
        NSString *leap = CGXCodexScheduleText(@"FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=29");
        assert([leap rangeOfString:@"29"].location != NSNotFound);
        assert([leap.lowercaseString rangeOfString:ru ? @"фев" : @"feb"].location != NSNotFound);
        NSString *daily = CGXCodexScheduleText(@"FREQ=DAILY;BYHOUR=9,17;BYMINUTE=0,30;COUNT=3");
        assert([[daily componentsSeparatedByString:@":30"] count] == 3);
        assert([daily hasSuffix:ru ? @"3 раза" : @"3 times"]);
        assert([CGXCodexScheduleText(@"FREQ=DAILY;COUNT=1") hasSuffix:ru ? @"1 раз" : @"1 time"]);
        NSString *unboundMonth = @"FREQ=YEARLY;BYMONTHDAY=15";
        assert([CGXCodexScheduleText(unboundMonth) hasSuffix:unboundMonth]);
        NSString *quarter = CGXCodexScheduleText(@"FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15");
        assert([quarter rangeOfString:ru ? @"3 месяца" : @"3 months"].location != NSNotFound);
        assert([quarter rangeOfString:@"15"].location != NSNotFound);
        NSString *complex = @"FREQ=MONTHLY;BYDAY=1MO";
        assert([CGXCodexScheduleText(complex) hasSuffix:complex]);
    }
    return 0;
}
