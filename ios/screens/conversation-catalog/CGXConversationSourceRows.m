#import "CGXConversationSourceRows.h"
#import "../common/CGXModelValidation.h"
#import "../../core/CGXContent.h"

NSArray *CGXConversationSourceDTOs(NSArray *sources) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *s in sources) {
        if (![s isKindOfClass:[NSDictionary class]] || !CGXModelStringWithinLimit(s[@"url"], 4096) || !CGXContentSafeURL(s[@"url"], NO) || out.count >= 100) continue;
        NSString *identifier = CGXModelStringWithinLimit(s[@"id"], 128) ? s[@"id"] : [NSString stringWithFormat:@"source-%lu", (unsigned long)out.count];
        NSString *title = [s[@"title"] isKindOfClass:[NSString class]] ? s[@"title"] : @"";
        [out addObject:@{@"id": identifier, @"title": [title substringToIndex:MIN(title.length, (NSUInteger)2000)], @"url": s[@"url"], @"start": [NSNull null], @"end": [NSNull null]}];
    }
    return out;
}
NSArray *CGXConversationSourceRows(NSArray *dtos) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *s in dtos) {
        if (![s isKindOfClass:[NSDictionary class]]) continue;
        NSString *safe = CGXModelStringWithinLimit(s[@"url"], 4096) ? CGXContentSafeURL(s[@"url"], NO) : nil;
        NSURL *u = safe ? [NSURL URLWithString:safe] : nil;
        if (!u.host.length) continue;
        NSString *title = CGXModelStringWithinLimit(s[@"title"], 2000) ? s[@"title"] : u.host;
        [out addObject:@{@"id": CGXModelStringWithinLimit(s[@"id"], 128) ? s[@"id"] : @"source", @"title": [title substringToIndex:MIN(title.length, (NSUInteger)300)], @"url": safe, @"host": u.host}];
    }
    return out;
}
