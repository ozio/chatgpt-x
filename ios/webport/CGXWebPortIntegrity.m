#import "CGXWebPortIntegrity.h"
#import <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <stdio.h>
#include <sys/stat.h>

// Compare the entire prefix up to LC_CODE_SIGNATURE's data offset, masking
// only its size and __LINKEDIT's two size fields. Never trust offsets read
// from the failed binary. Stream even the large WebCore image in small chunks.
static BOOL SignatureRegionChanged(NSString *path, NSDictionary *probe, off_t length) {
    if (![probe isKindOfClass:NSDictionary.class]) return NO;
    NSArray *offsets = probe[@"offsets"];
    if (![offsets isKindOfClass:NSArray.class] || offsets.count != 3 ||
        ![probe[@"start"] isKindOfClass:NSNumber.class] ||
        ![probe[@"sizeField"] isKindOfClass:NSNumber.class] ||
        ![probe[@"sha256"] isKindOfClass:NSString.class]) return NO;
    uint32_t start = [probe[@"start"] unsignedIntValue];
    if (start < 16 || length < (off_t)start + 8 || length > UINT32_MAX) return NO;
    for (id offset in offsets) {
        if (![offset isKindOfClass:NSNumber.class] || [offset unsignedIntValue] > start - 4 ||
            [offset unsignedIntValue] % 4) return NO;
    }
    if (![offsets containsObject:probe[@"sizeField"]]) return NO;
    FILE *file = fopen(path.fileSystemRepresentation, "rb");
    if (!file) return NO;
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    unsigned char buffer[16384], digest[CC_SHA256_DIGEST_LENGTH];
    uint32_t size = 0;
    for (uint32_t pos = 0; pos < start;) {
        uint32_t n = MIN((uint32_t)sizeof(buffer), start - pos);
        if (fread(buffer, 1, n, file) != n) { fclose(file); return NO; }
        for (NSNumber *offset in offsets) {
            uint32_t at = offset.unsignedIntValue;
            if (at < pos || at - pos >= n) continue;
            if ([offset isEqual:probe[@"sizeField"]]) memcpy(&size, buffer + (at - pos), 4);
            memset(buffer + (at - pos), 0, 4);
        }
        CC_SHA256_Update(&ctx, buffer, n);
        pos += n;
    }
    BOOL blob = size == length - start && fread(buffer, 1, 4, file) == 4 &&
        !memcmp(buffer, "\xfa\xde\x0c\xc0", 4);
    fclose(file);
    if (!blob) return NO;
    CC_SHA256_Final(digest, &ctx);
    NSMutableString *hex = [NSMutableString string];
    for (unsigned i = 0; i < sizeof(digest); i++) [hex appendFormat:@"%02x", digest[i]];
    return [hex isEqual:probe[@"sha256"]];
}

NSString *CGXWebPortFailure(NSString *path, NSDictionary *probe, NSString *actual, BOOL stable) {
    struct stat st;
    if (stat(path.fileSystemRepresentation, &st)) return errno == ENOENT ? @"missing" : @"unreadable";
    if (!actual || !S_ISREG(st.st_mode)) return @"unreadable";
    if (!stable) return @"changed";
    // These released SHA-256 values identify stale copies only. They never
    // authorize a load and are never included in a report.
    if ([path.lastPathComponent isEqual:@"WK26.dylib"] &&
        [actual isEqual:@"dc40832034b6aa16212a4409a8048d732a2a69448d8704e585292c40b90cb7ae"]) return @"previous";
    if ([path.lastPathComponent isEqual:@"STBridge.dylib"] &&
        ([actual isEqual:@"ab2cc8c0b88dcec20b3da896d49b1be3d08bc5c78830dddba5735d0add0d6b98"] ||
         [actual isEqual:@"8bb1f85989bededd56112bb34906c2205b1864fbafbc9614fe665b18dd6b5cec"])) return @"previous";
    // The manifest's bytes field describes the input before signing.
    // Use the packaged signature offset as a lower bound on the image size.
    if ([probe isKindOfClass:NSDictionary.class] && [probe[@"start"] isKindOfClass:NSNumber.class] &&
        st.st_size < [probe[@"start"] longLongValue]) return @"short";
    return SignatureRegionChanged(path, probe, st.st_size) ? @"signature" : @"checksum";
}

// Fixed order makes the first failure reproducible. Check the small loaders
// before hashing the engine, including when a previous update left one behind.
NSArray *CGXWebPortNativeFiles(BOOL system) {
    return @[system ? @"Loaders/system/WK26.dylib" : @"Loaders/bundled/WK26.dylib",
             system ? @"Loaders/system/STBridge.dylib" : @"Loaders/bundled/STBridge.dylib",
             @"LibSSL/libcrypto.3.dylib", @"LibSSL/libssl.3.dylib", @"LibVLC/libvlc.dylib",
             @"WebKit/libWK26Compat.dylib", @"WebKit/libWK26Fix.dylib",
             @"WebKit/libWK26Interpose.dylib", @"WebKit/libWK26Media.dylib",
             @"WebKit/libWK26Movie.dylib", @"WebKit/libWK26Stubs.dylib", @"WebKit/libicu-wk26.dylib",
             @"WebKit/WebKitLegacy.framework/WebKitLegacy", @"WebKit/JavaScriptCore.framework/JavaScriptCore",
             @"WebKit/WebCore.framework/WebCore"];
}

NSString *CGXWebPortSystemPath(NSString *relative) {
    if ([relative hasPrefix:@"WebKit/"])
        return [@"/var/wkd/" stringByAppendingString:[relative substringFromIndex:7]];
    NSString *root = [relative hasPrefix:@"Loaders/"] ? @"/Library/MobileSubstrate/DynamicLibraries" : @"/usr/lib";
    return [root stringByAppendingPathComponent:relative.lastPathComponent];
}

BOOL CGXWebPortValidManifest(id manifest) {
    if (![manifest isKindOfClass:NSDictionary.class] || ![manifest[@"schema"] isEqual:@1]) return NO;
    NSDictionary *files = manifest[@"files"];
    if (![files isKindOfClass:NSDictionary.class] || files.count > 5000) return NO;
    NSMutableSet *expected = [NSMutableSet setWithArray:CGXWebPortNativeFiles(NO)];
    [expected addObjectsFromArray:CGXWebPortNativeFiles(YES)];
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet];
    for (NSString *key in files) {
        NSDictionary *record = files[key];
        if (![record isKindOfClass:NSDictionary.class]) return NO;
        if (!record[@"macho"]) continue;
        if (![record[@"macho"] isEqual:@YES] || ![expected containsObject:key] ||
            ![record[@"systemPath"] isEqual:CGXWebPortSystemPath(key)]) return NO;
        for (NSString *field in @[@"sha256", @"originalSHA256"]) {
            NSString *hash = record[field];
            if (![hash isKindOfClass:NSString.class] || hash.length != 64 ||
                [hash rangeOfCharacterFromSet:invalid].location != NSNotFound) return NO;
        }
        [expected removeObject:key];
    }
    return expected.count == 0;
}

BOOL CGXWebPortCacheComplete(NSDictionary *files, NSString *payload, BOOL system) {
    NSArray *required = CGXWebPortNativeFiles(system);
    if (![files isKindOfClass:NSDictionary.class] || files.count != required.count) return NO;
    for (NSString *key in required) {
        NSString *path = system && ![key hasPrefix:@"Loaders/"] ? CGXWebPortSystemPath(key) :
            [payload stringByAppendingPathComponent:key];
        NSString *fp = files[path];
        if (![fp isKindOfClass:NSString.class] || !fp.length || [fp isEqual:@"absent"]) return NO;
    }
    return YES;
}
