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
        assert([CGXWebPortFailure(test, probe, YES, YES) isEqual:@"signature"]);
        assert([CGXWebPortFailure(test, probe, NO, YES) isEqual:@"unreadable"]);
        assert([CGXWebPortFailure(test, probe, YES, NO) isEqual:@"changed"]);
        p[4096] ^= 1;
        assert([bytes writeToFile:test atomically:YES]);
        assert([CGXWebPortFailure(test, probe, YES, YES) isEqual:@"checksum"]);
        assert([NSFileManager.defaultManager removeItemAtPath:test error:NULL]);
        assert([CGXWebPortFailure(test, probe, NO, NO) isEqual:@"missing"]);
        puts("WP06_OK");
    }
}
