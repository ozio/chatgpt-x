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

NSString *CGXWebPortFailure(NSString *path, NSDictionary *probe, BOOL readable, BOOL stable) {
    struct stat st;
    if (stat(path.fileSystemRepresentation, &st)) return errno == ENOENT ? @"missing" : @"unreadable";
    if (!readable || !S_ISREG(st.st_mode)) return @"unreadable";
    if (!stable) return @"changed";
    return SignatureRegionChanged(path, probe, st.st_size) ? @"signature" : @"checksum";
}
