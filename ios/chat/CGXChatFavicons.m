#import "CGXChatFavicons.h"
#import "../api/CGXAPIHTTP.h"
#import <ImageIO/ImageIO.h>
#import "CGXSourcesSheet.h"

NSString *const CGXChatFaviconDidLoadNotification = @"CGXChatFaviconDidLoad";
static NSCache *icons;
static NSMutableSet *attempted;
static NSMutableSet *checking; // hosts whose disk copy is being read off the main thread
static NSMutableSet *missing;  // hosts with no fresh disk copy (checked once, not on every configure)
static NSOperationQueue *queue;
static NSString *directory;
static BOOL backgrounded;
static NSLock *lifecycleLock;
static BOOL Backgrounded(void) { [lifecycleLock lock]; BOOL value=backgrounded; [lifecycleLock unlock]; return value; }

@interface CGXChatFaviconLifecycle : NSObject
@end
@implementation CGXChatFaviconLifecycle
- (void)background { [lifecycleLock lock]; backgrounded = YES; [lifecycleLock unlock]; }
- (void)active { [lifecycleLock lock]; backgrounded = NO; [lifecycleLock unlock]; }
@end

static NSString *Host(NSString *raw) {
    NSURL *url = [NSURL URLWithString:raw]; NSString *host = url.host.lowercaseString;
    if (![@[@"https", @"http"] containsObject:url.scheme.lowercaseString] || host.length > 253 || host.length < 3 || [host rangeOfString:@"."].location == NSNotFound) return nil;
    if ([host rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789.-"] invertedSet]].location != NSNotFound) return nil;
    return host;
}
static void Setup(void) {
    if (icons) return;
    lifecycleLock = [NSLock new]; icons = [NSCache new]; icons.countLimit = 64;
    attempted = [NSMutableSet new]; checking = [NSMutableSet new]; missing = [NSMutableSet new]; queue = [NSOperationQueue new]; queue.maxConcurrentOperationCount = 1;
    directory = [[NSSearchPathForDirectoriesInDomains(NSCachesDirectory,NSUserDomainMask,YES)[0] stringByAppendingPathComponent:@"SourceFavicons-v1"] copy];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL];
    static CGXChatFaviconLifecycle *life; life = [CGXChatFaviconLifecycle new];
    [NSNotificationCenter.defaultCenter addObserver:life selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:life selector:@selector(active) name:UIApplicationDidBecomeActiveNotification object:nil];
}
static UIImage *Decode(NSData *data) {
    if (!data.length || data.length > 65536) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)data,NULL); if (!source) return nil;
    NSDictionary *props = (NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source,0,NULL);
    NSUInteger w = [props[(id)kCGImagePropertyPixelWidth] unsignedIntegerValue], h = [props[(id)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    CGImageRef image = NULL;
    if (w && h && w <= 512 && h <= 512) image = CGImageSourceCreateThumbnailAtIndex(source,0,(CFDictionaryRef)@{(id)kCGImageSourceCreateThumbnailFromImageAlways:@YES,(id)kCGImageSourceThumbnailMaxPixelSize:@32});
    UIImage *result = image ? [UIImage imageWithCGImage:image] : nil;
    if (image) CGImageRelease(image); [props release]; CFRelease(source); return result;
}
UIImage *CGXChatFavicon(NSString *raw, BOOL load) {
    NSCAssert(NSThread.isMainThread,@"Favicon UI cache is main-thread owned");
    NSString *host = Host(raw); if (!host) return nil; Setup();
    UIImage *icon = [icons objectForKey:host]; if (icon) return icon;
    NSString *path = [directory stringByAppendingPathComponent:[host stringByAppendingString:@".png"]];
    // An answer row is configured on every stream tick and again to be measured: the disk copy is
    // looked up and decoded once, in the background, and a miss is remembered. A found icon arrives
    // like a downloaded one (CGXChatFaviconDidLoadNotification); a miss goes on to the download.
    if (![missing containsObject:host]) {
        if (![checking containsObject:host]) {
            [checking addObject:host]; NSString *copy = [[raw copy] autorelease];
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW,0),^{ @autoreleasepool {
                NSFileManager *files = [[NSFileManager new] autorelease];
                NSDictionary *attrs = [files attributesOfItemAtPath:path error:NULL];
                UIImage *found = [attrs[NSFileModificationDate] timeIntervalSinceNow] > -7*86400 ? Decode([NSData dataWithContentsOfFile:path]) : nil;
                dispatch_async(dispatch_get_main_queue(),^{
                    [checking removeObject:host];
                    if (found) { [icons setObject:found forKey:host]; [NSNotificationCenter.defaultCenter postNotificationName:CGXChatFaviconDidLoadNotification object:host]; return; }
                    if (missing.count >= 256) [missing removeAllObjects];
                    [missing addObject:host]; if (load) CGXChatFavicon(copy,YES);
                });
            }});
        }
        return nil;
    }
    if ([host hasSuffix:@".invalid"] || [host hasSuffix:@".example"]) return nil;
    if (!load || Backgrounded() || [attempted containsObject:host] || attempted.count >= 64) return nil;
    [attempted addObject:host];
    // Same public favicon service used by ChatGPT's citations. Only the site's
    // origin is sent; never its path/query, referrer, cookies or account headers.
    NSString *origin = [@"https://" stringByAppendingString:host];
    NSString *escaped = [(NSString *)CFURLCreateStringByAddingPercentEscapes(NULL,(CFStringRef)origin,NULL,CFSTR(":/?&=+#"),kCFStringEncodingUTF8) autorelease];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://t0.gstatic.com/faviconV2?client=SOCIAL&type=FAVICON&fallback_opts=TYPE,SIZE,URL&url=%@&size=32&drop_404_icon=true",escaped]];
    [queue addOperationWithBlock:^{ @autoreleasepool {
        if (Backgrounded()) return;
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
        request.HTTPShouldHandleCookies = NO; [request setValue:@"image/png,image/*" forHTTPHeaderField:@"Accept"];
        NSDictionary *r = CGXAPIHTTPPerform(request,[[NSBundle mainBundle] pathForResource:@"roots" ofType:@"pem"],[NSSet setWithObject:@"t0.gstatic.com"],@{@"connectTimeout":@4,@"idleTimeout":@4,@"overallTimeout":@8,@"maxEncodedBytes":@65536,@"maxDecodedBytes":@65536},^BOOL{return Backgrounded();},^BOOL(NSInteger status,NSDictionary *headers){ return status==200; },nil,NULL);
        UIImage *image = [r[@"status"] integerValue]==200 && [r[@"certificateVerified"] boolValue] ? Decode(r[@"data"]) : nil;
        if (!image) return;
        // The disk copy is trimmed and written here, on the download queue, not on the main thread.
        NSFileManager *fm = [[NSFileManager new] autorelease];
        NSArray *files = [fm contentsOfDirectoryAtPath:directory error:NULL];
        if (files.count >= 64) { NSString *oldest = nil; NSDate *date = nil; for (NSString *f in files) { NSString *p = [directory stringByAppendingPathComponent:f]; NSDate *d = [[fm attributesOfItemAtPath:p error:NULL] objectForKey:NSFileModificationDate]; if (!date || [d compare:date]==NSOrderedAscending) { oldest=p; date=d; } } if (oldest) [fm removeItemAtPath:oldest error:NULL]; }
        [UIImagePNGRepresentation(image) writeToFile:path atomically:YES];
        dispatch_async(dispatch_get_main_queue(),^{
            [icons setObject:image forKey:host]; [missing removeObject:host];
            [NSNotificationCenter.defaultCenter postNotificationName:CGXChatFaviconDidLoadNotification object:host];
        });
    }}];
    return nil;
}
NSArray *CGXChatSourceIcons(NSArray *sources, BOOL load) {
    NSMutableArray *out = [NSMutableArray array]; NSMutableSet *hosts = [NSMutableSet set];
    for (NSDictionary *source in sources) {
        NSString *host = Host(source[@"url"]); if (!host || [hosts containsObject:host]) continue; [hosts addObject:host];
        UIImage *icon = CGXChatFavicon(source[@"url"],load);
        if (!icon) { CGXSourceItem *item = [CGXSourceItem sourceWithTitle:source[@"title"] host:host URL:nil]; icon = [CGXSourceRowView tileForSource:item]; }
        if (icon) [out addObject:icon]; if (out.count == 3) break;
    }
    return out;
}
NSArray *CGXChatPillIcons(NSArray *groups, BOOL load) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSArray *group in groups) {
        NSArray *icon = [group isKindOfClass:NSArray.class] && group.count ? CGXChatSourceIcons(@[group[0]], load) : nil;
        [out addObject:icon.count ? icon[0] : (id)[NSNull null]];
    }
    return out;
}
