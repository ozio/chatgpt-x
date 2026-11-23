#import "CGXFilePresentation.h"
#import "../../localization/CGXLocalization.h"
#import "../common/CGXModelValidation.h"

BOOL CGXIsMessageFileID(id value) {
    if (!CGXModelStringWithinLimit(value, 128)) return NO;
    static NSRegularExpression *re;
    if (!re) re = [[NSRegularExpression alloc] initWithPattern:@"^file[-_][A-Za-z0-9_-]+$" options:0 error:NULL];
    return [re numberOfMatchesInString:value options:0 range:NSMakeRange(0, [value length])] == 1;
}
NSDictionary *CGXMessageAssets(NSArray *parts) {
    NSMutableArray *files = [NSMutableArray array], *images = [NSMutableArray array];
    NSMutableSet *imageIDs = [NSMutableSet set], *fileIDs = [NSMutableSet set];
    if ([parts isKindOfClass:[NSArray class]]) for (NSDictionary *p in parts) {
        if (![p isKindOfClass:[NSDictionary class]] || ![p[@"kind"] isEqual:@"asset"]) continue;
        NSDictionary *d = [p[@"data"] isKindOfClass:[NSDictionary class]] ? p[@"data"] : p;
        NSString *pointer = [d[@"asset_pointer"] isKindOfClass:[NSString class]] ? d[@"asset_pointer"] : nil;
        NSString *prefix = [pointer hasPrefix:@"sediment://"] ? @"sediment://" : [pointer hasPrefix:@"file-service://"] ? @"file-service://" : nil;
        if (pointer) {
            NSString *file = prefix ? [pointer substringFromIndex:prefix.length] : nil;
            if (!file || !CGXIsMessageFileID(file) || [imageIDs containsObject:file] || images.count >= 16) continue;
            [imageIDs addObject:file];
            [images addObject:@{@"fileId": file, @"width": d[@"width"] ?: @0, @"height": d[@"height"] ?: @0}];
        } else if (CGXIsMessageFileID(d[@"id"]) && ![fileIDs containsObject:d[@"id"]] && files.count < 16) {
            [fileIDs addObject:d[@"id"]];
            NSString *name = CGXModelStringWithinLimit(d[@"name"], 240) ? d[@"name"] : CGXL(@"File");
            [files addObject:@{@"fileId": d[@"id"], @"name": name, @"mediaType": CGXModelStringWithinLimit(d[@"mime_type"], 128) ? d[@"mime_type"] : @"application/octet-stream", @"bytes": [d[@"size"] isKindOfClass:[NSNumber class]] ? d[@"size"] : @0}];
        }
    }
    NSMutableArray *plain = [NSMutableArray array];
    for (NSDictionary *f in files) if (![imageIDs containsObject:f[@"fileId"]]) [plain addObject:f];
    return @{@"files": plain, @"images": images};
}

NSString *CGXFormatByteCount(unsigned long long bytes) {
    if (bytes < 1024) return [NSString stringWithFormat:CGXL(@"%lu bytes"), (unsigned long)bytes];
    if (bytes < 1024 * 1024) return [NSString stringWithFormat:CGXL(@"%lu KB"), (unsigned long)((bytes + 512) / 1024)];
    NSNumberFormatter *f = [[[NSNumberFormatter alloc] init] autorelease];
    f.numberStyle = NSNumberFormatterDecimalStyle; f.maximumFractionDigits = 1; f.minimumFractionDigits = 1;
    return [NSString stringWithFormat:CGXL(@"%@ MB"), [f stringFromNumber:@((double)bytes / 1048576.0)]];
}
