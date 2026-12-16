#import "CGXWebPortIntegrity.h"
#import "CGXStartupIntegrity.h"
#include <assert.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 3);
        NSString *root = [NSString stringWithUTF8String:argv[1]];
        NSString *test = [NSString stringWithUTF8String:argv[2]];
        NSData *data = [NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"Manifest.json"]];
        NSDictionary *manifest = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        assert(CGXWebPortValidManifest(manifest));
        assert(!CGXWebPortValidManifest(@{@"schema":@1, @"files":@[]}));
        NSMutableDictionary *files = [NSMutableDictionary dictionaryWithDictionary:manifest[@"files"]];
        NSDictionary *fixture = @{@"schema":@1, @"files":files};
        NSString *required = @"WebKit/WebCore.framework/WebCore";
        [files removeObjectForKey:required];
        assert(!CGXWebPortValidManifest(fixture));
        files[@"WebKit/unrelated"] = manifest[@"files"][required];
        assert(!CGXWebPortValidManifest(fixture));
        files[required] = NSNull.null;
        assert(!CGXWebPortValidManifest(fixture));
        for (NSNumber *system in @[@YES, @NO]) {
            NSMutableDictionary *cache = [NSMutableDictionary dictionary];
            NSArray *keys = CGXWebPortNativeFiles(system.boolValue);
            assert(keys.count == 15 && [keys[0] hasSuffix:@"/WK26.dylib"]);
            for (NSString *name in keys) {
                NSString *path = system.boolValue && ![name hasPrefix:@"Loaders/"] ?
                    manifest[@"files"][name][@"systemPath"] : [root stringByAppendingPathComponent:name];
                cache[path] = @"fingerprint";
            }
            assert(CGXWebPortCacheComplete(cache, root, system.boolValue));
            NSString *loader = [root stringByAppendingPathComponent:keys[0]];
            cache[loader] = @"absent";
            assert(!CGXWebPortCacheComplete(cache, root, system.boolValue));
            [cache removeObjectForKey:loader];
            assert(!CGXWebPortCacheComplete(cache, root, system.boolValue));
            cache[@"other"] = @"fingerprint";
            assert(!CGXWebPortCacheComplete(cache, root, system.boolValue));
        }
        NSMutableSet *labels = [NSMutableSet set];
        for (NSString *key in manifest[@"files"]) {
            NSDictionary *record = manifest[@"files"][key];
            if (![record[@"flavor"] isEqual:@"bundled"]) continue;
            [labels addObject:CGXIntegrityComponents()[key.lastPathComponent]];
            assert(record[@"signatureProbe"]);
        }
        assert(labels.count == 15);
        NSString *key = @"Loaders/bundled/WK26.dylib";
        NSDictionary *probe = manifest[@"files"][key][@"signatureProbe"];
        NSMutableData *bytes = [NSMutableData dataWithContentsOfFile:[root stringByAppendingPathComponent:key]];
        assert(bytes.length > [probe[@"start"] unsignedIntValue] + 8);
        unsigned char *p = bytes.mutableBytes;
        p[bytes.length - 1] ^= 1;
        assert([bytes writeToFile:test atomically:YES]);
        assert([CGXWebPortFailure(test, probe, @"digest", YES) isEqual:@"signature"]);
        assert([CGXWebPortFailure(test, probe, nil, YES) isEqual:@"unreadable"]);
        assert([CGXWebPortFailure(test, probe, @"digest", NO) isEqual:@"changed"]);
        p[4096] ^= 1;
        assert([bytes writeToFile:test atomically:YES]);
        assert([CGXWebPortFailure(test, probe, @"digest", YES) isEqual:@"checksum"]);
        NSString *older = @"dc40832034b6aa16212a4409a8048d732a2a69448d8704e585292c40b90cb7ae";
        assert([CGXWebPortFailure([root stringByAppendingPathComponent:key], probe, older, YES) isEqual:@"previous"]);
        assert([CGXWebPortFailure(test, probe, older, YES) isEqual:@"checksum"]);
        assert([[NSData data] writeToFile:test atomically:YES]);
        assert([CGXWebPortFailure(test, probe, @"digest", YES) isEqual:@"short"]);
        assert([NSFileManager.defaultManager removeItemAtPath:test error:NULL]);
        assert([CGXWebPortFailure(test, probe, nil, NO) isEqual:@"missing"]);
        puts("WP06_OK");
    }
}
