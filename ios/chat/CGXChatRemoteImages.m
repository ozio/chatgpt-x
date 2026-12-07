#import "CGXChatRemoteImages.h"
#import "CGXVisualAnswerView.h"
#import "CGXChatFavicons.h"
#import "../api/CGXAPIHTTP.h"
#import <ImageIO/ImageIO.h>

// Main-thread state: decoded pictures, the loads in flight (their waiting callbacks)
// and the URLs that failed since the app was last activated.
static NSCache *pictures;
static NSMutableDictionary *waiting;
static NSMutableSet *failed;
static NSOperationQueue *queue;
static NSLock *lifecycleLock;
static BOOL backgrounded;
// Outcomes by reason ("ok", "status 403", "certificate", "too_large", "decode", ...) and
// the host and reason of the last failures, guarded by statsLock (fetches run on a queue).
static NSMutableDictionary *outcomes;
static NSMutableArray *recentFailures;
static NSLock *statsLock;
static void Note(NSString *host, NSString *reason) {
    [statsLock lock]; outcomes[reason] = @([outcomes[reason] unsignedIntegerValue] + 1);
    if (![reason isEqual:@"ok"]) { if (recentFailures.count >= 12) [recentFailures removeObjectAtIndex:0]; [recentFailures addObject:@{@"host": host.length ? host : @"", @"reason": reason}]; }
    [statsLock unlock];
}
NSDictionary *CGXChatRemoteImagesDiagnostics(void) {
    if (!statsLock) return @{};
    [statsLock lock]; NSDictionary *d = @{@"outcomes": [[outcomes copy] autorelease], @"recentFailures": [[recentFailures copy] autorelease], @"waiting": @(waiting.count), @"queued": @(queue.operationCount)}; [statsLock unlock];
    return d;
}
static BOOL Backgrounded(void) { [lifecycleLock lock]; BOOL value = backgrounded; [lifecycleLock unlock]; return value; }

static const NSUInteger CGXRemoteImageMaxBytes = 6 * 1024 * 1024;
static const double CGXRemoteImageMaxPixels = 40e6; // a larger source is not decoded at all

@interface CGXChatRemoteImagesLifecycle : NSObject
@end
@implementation CGXChatRemoteImagesLifecycle
- (void)background { [lifecycleLock lock]; backgrounded = YES; [lifecycleLock unlock]; }
- (void)active { [lifecycleLock lock]; backgrounded = NO; [lifecycleLock unlock]; [failed removeAllObjects]; }
- (void)memory { [pictures removeAllObjects]; }
@end

// The decoded picture, its longer side at most maxPixels, upright.
static UIImage *Decode(NSData *data, CGFloat maxPixels, CGFloat scale) {
    if (!data.length || data.length > CGXRemoteImageMaxBytes) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)data, NULL); if (!source) return nil;
    NSDictionary *props = (NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source, 0, NULL);
    double w = [props[(id)kCGImagePropertyPixelWidth] doubleValue], h = [props[(id)kCGImagePropertyPixelHeight] doubleValue];
    CGImageRef image = NULL;
    if (w >= 1 && h >= 1 && w * h <= CGXRemoteImageMaxPixels)
        image = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)@{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (id)kCGImageSourceCreateThumbnailWithTransform: @YES, (id)kCGImageSourceThumbnailMaxPixelSize: @(MIN(MAX(w, h), MAX(64, maxPixels)))});
    UIImage *result = image ? [UIImage imageWithCGImage:image scale:scale orientation:UIImageOrientationUp] : nil;
    if (image) CGImageRelease(image);
    [props release]; CFRelease(source);
    return result;
}

// One GET, following at most two https redirects (the HTTP client follows none).
static NSData *Fetch(NSURL *url, NSString **why) {
    NSString *roots = [[NSBundle mainBundle] pathForResource:@"roots" ofType:@"pem"];
    for (int hop = 0; hop < 3 && url; hop++) {
        if (Backgrounded()) { *why = @"background"; return nil; }
        if (![url.scheme.lowercaseString isEqual:@"https"] || !url.host.length || (url.port && url.port.integerValue != 443) || url.user || url.password) { *why = @"not_https"; return nil; }
        NSError *error = nil;
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
        request.HTTPShouldHandleCookies = NO;
        [request setValue:@"image/jpeg,image/png,image/gif,image/*;q=0.8" forHTTPHeaderField:@"Accept"];
        NSDictionary *r = CGXAPIHTTPPerform(request, roots, [NSSet setWithObject:url.host.lowercaseString],
            @{@"connectTimeout": @6, @"idleTimeout": @8, @"overallTimeout": @20, @"maxEncodedBytes": @(CGXRemoteImageMaxBytes), @"maxDecodedBytes": @(CGXRemoteImageMaxBytes)},
            ^BOOL{ return Backgrounded(); }, nil, nil, &error);
        NSInteger status = [r[@"status"] integerValue];
        if (!r) { *why = [NSString stringWithFormat:@"transport %ld", (long)error.code]; return nil; }
        if (![r[@"certificateVerified"] boolValue]) { *why = @"certificate"; return nil; }
        if (status == 200) { if (![r[@"data"] isKindOfClass:[NSData class]]) *why = @"no_body"; return [r[@"data"] isKindOfClass:[NSData class]] ? r[@"data"] : nil; }
        if (status != 301 && status != 302 && status != 303 && status != 307 && status != 308) { *why = [NSString stringWithFormat:@"status %ld", (long)status]; return nil; }
        NSString *location = CGXAPIHTTPHeaderValue(r[@"headers"], @"Location");
        url = location.length && location.length < 8192 ? [[NSURL URLWithString:location relativeToURL:url] absoluteURL] : nil;
    }
    *why = @"redirects";
    return nil;
}

static void Finish(NSString *key, UIImage *image) {
    NSArray *callbacks = [[waiting[key] retain] autorelease];
    [waiting removeObjectForKey:key];
    if (image) [pictures setObject:image forKey:key cost:(NSUInteger)(image.size.width * image.size.height * image.scale * image.scale * 4)];
    else { if (failed.count >= 256) [failed removeAllObjects]; [failed addObject:key]; }
    for (CGXVisualImageDone done in callbacks) done(image);
}

static void Load(NSURL *url, CGFloat maxPixels, CGXVisualImageDone done) {
    // Sizes are rounded up so frames of about the same size share one decoded copy.
    CGFloat bucket = MIN(2048, ceil(MAX(64, maxPixels) / 256) * 256);
    NSString *key = [NSString stringWithFormat:@"%.0f %@", bucket, url.absoluteString];
    UIImage *cached = [pictures objectForKey:key];
    if (!cached && bucket < 2048) cached = [pictures objectForKey:[NSString stringWithFormat:@"2048 %@", url.absoluteString]];
    if (cached) { done(cached); return; }
    if ([failed containsObject:key] || Backgrounded()) { done(nil); return; }
    NSMutableArray *callbacks = waiting[key];
    if (callbacks) { [callbacks addObject:[[done copy] autorelease]]; return; }
    waiting[key] = [NSMutableArray arrayWithObject:[[done copy] autorelease]];
    NSURL *source = [[url copy] autorelease]; CGFloat scale = [UIScreen mainScreen].scale;
    [queue addOperationWithBlock:^{ @autoreleasepool {
        NSString *why = nil; NSData *data = Fetch(source, &why); UIImage *image = data ? Decode(data, bucket, scale) : nil;
        Note(source.host, image ? @"ok" : why ?: data.length > CGXRemoteImageMaxBytes ? @"too_large" : @"decode");
        dispatch_async(dispatch_get_main_queue(), ^{ Finish(key, image); });
    }}];
}

void CGXChatRemoteImagesInstall(void) {
    if (pictures) return;
    lifecycleLock = [NSLock new]; statsLock = [NSLock new]; outcomes = [NSMutableDictionary new]; recentFailures = [NSMutableArray new];
    pictures = [NSCache new]; pictures.totalCostLimit = 24 * 1024 * 1024;
    waiting = [NSMutableDictionary new]; failed = [NSMutableSet new];
    queue = [NSOperationQueue new]; queue.maxConcurrentOperationCount = 2;
    static CGXChatRemoteImagesLifecycle *life; life = [CGXChatRemoteImagesLifecycle new];
    [NSNotificationCenter.defaultCenter addObserver:life selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:life selector:@selector(active) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:life selector:@selector(memory) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    [CGXVisualAnswerView setImageLoader:^(NSURL *url, CGFloat maxPixels, CGXVisualImageDone done) { Load(url, maxPixels, done); }];
    // Cite pills in visual answers: the site's favicon when cached (one load starts), else its tile.
    [CGXVisualAnswerView setSiteIconProvider:^UIImage *(NSURL *url) { NSArray *i = CGXChatSourceIcons(@[@{@"url": url.absoluteString ?: @"", @"title": url.host ?: @""}], YES); return i.count ? i[0] : nil; }];
}
