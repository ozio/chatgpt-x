#import "CGXMarkdownText.h"

NSRegularExpression *CGXCachedRegex(NSString *pattern, NSRegularExpressionOptions options) {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once; dispatch_once(&once, ^{ cache = [[NSMutableDictionary alloc] init]; });
    NSString *key = [NSString stringWithFormat:@"%lu|%@", (unsigned long)options, pattern];
    NSRegularExpression *re;
    @synchronized (cache) { re = [[[cache objectForKey:key] retain] autorelease]; }
    if (re) return re;
    re = [NSRegularExpression regularExpressionWithPattern:pattern options:options error:NULL];
    if (re) @synchronized (cache) { [cache setObject:re forKey:key]; }
    return re;
}
