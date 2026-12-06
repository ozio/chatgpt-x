#import "../attachments/CGXAssetRevalidator.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXUnresolvedIntents.h"
#import "CGXImageExport.h"
#import "../common/CGXChatCapabilities.h"
#import "CGXImagePreview.h"
#import <ImageIO/ImageIO.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

static CGXAssetDataReader (^gPreviewResolver)(NSString *);
static void LocalThumbnailsReset(void);
void CGXImagePreviewSetResolver(CGXAssetDataReader (^r)(NSString *)) {
    if (r == gPreviewResolver) return;
    [gPreviewResolver release]; gPreviewResolver = [r copy];
    LocalThumbnailsReset(); // another binding source: nothing decoded for the old one is reused
}
NSData *CGXImagePreviewReadData(NSString *assetId) {
    CGXAssetDataReader read = gPreviewResolver && [assetId isKindOfClass:NSString.class] ? gPreviewResolver(assetId) : nil;
    return read ? read() : nil;
}
BOOL CGXImagePreviewCanResolve(void) { return gPreviewResolver != nil; }
#ifdef CGX_CHAT_ACCEPTANCE
CGXAssetDataReader (^CGXImagePreviewCopyResolverForFixture(void))(NSString *) { return [gPreviewResolver copy]; }
#endif
static dispatch_queue_t PreviewQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("io.ozio.chatgptx.image-preview", DISPATCH_QUEUE_SERIAL);
        dispatch_set_target_queue(queue, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0));
    });
    return queue;
}

CGImageRef CGXImagePreviewCreateThumbnail(NSData *data, NSUInteger maxPixels) {
    if (![data isKindOfClass:NSData.class] || !data.length || data.length > 8 * 1024 * 1024 || maxPixels < 16 || maxPixels > 2048) return NULL;
    CGImageSourceRef src = CGImageSourceCreateWithData((CFDataRef)data, (CFDictionaryRef)@{(id)kCGImageSourceShouldCache: @NO});
    if (!src) return NULL;
    CGImageRef out = NULL; NSString *type = (NSString *)CGImageSourceGetType(src);
    if (CGImageSourceGetCount(src) == 1 && ([type isEqual:@"public.png"] || [type isEqual:@"public.jpeg"])) {
        NSDictionary *p = [(NSDictionary *)CGImageSourceCopyPropertiesAtIndex(src, 0, NULL) autorelease];
        double w = [p[(id)kCGImagePropertyPixelWidth] doubleValue], h = [p[(id)kCGImagePropertyPixelHeight] doubleValue];
        // Header bounds before any pixel is decoded: no full-size bitmap of an oversized image.
        if (w >= 1 && h >= 1 && w <= 8192 && h <= 8192 && w * h <= 24e6)
            out = CGImageSourceCreateThumbnailAtIndex(src, 0, (CFDictionaryRef)@{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES, (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                                                                                (id)kCGImageSourceThumbnailMaxPixelSize: @(maxPixels), (id)kCGImageSourceShouldCache: @NO});
        if (out && (CGImageGetWidth(out) > maxPixels || CGImageGetHeight(out) > maxPixels)) { CGImageRelease(out); out = NULL; }
    }
    CFRelease(src);
    return out;
}

CGImageRef CGXImagePreviewLocalThumbnail(NSString *identifier) {
 if(![identifier isKindOfClass:NSString.class]||!identifier.length||identifier.length>128||!gPreviewResolver)return NULL;
 return CGXImagePreviewCreateThumbnail(CGXImagePreviewReadData(identifier),160);
}

#pragma mark - Cached local thumbnails

// Attachment thumbnails (sent bubbles, composer tray, library, file cards) were read, checked and
// decoded again on the main thread at every cell configure and measure (124–375 ms for a 6–8 MB
// photo on an iPhone 5). Main thread only; cleared with the resolver.
NSString *const CGXImagePreviewLocalThumbnailDidLoadNotification = @"CGXImagePreviewLocalThumbnailDidLoad";
static NSCache *gLocalThumbs;          // identifier → CGImage, or NSNumber (retry time after a failed read)
static NSMutableSet *gLocalInflight;   // identifiers decoding on the worker
static NSUInteger gLocalEpoch;
static const CFAbsoluteTime kLocalRetry = 30;
static void LocalThumbnailsReset(void) { gLocalEpoch++; [gLocalThumbs removeAllObjects]; [gLocalInflight removeAllObjects]; }
static dispatch_queue_t LocalThumbnailQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("io.ozio.chatgptx.local-thumbnail", DISPATCH_QUEUE_SERIAL); });
    return queue;
}
static void LocalThumbnailStore(NSString *identifier, CGImageRef cg) {
    if (cg) [gLocalThumbs setObject:(id)cg forKey:identifier cost:CGImageGetBytesPerRow(cg) * CGImageGetHeight(cg)];
    else [gLocalThumbs setObject:@(CFAbsoluteTimeGetCurrent() + kLocalRetry) forKey:identifier];
}
CGImageRef CGXImagePreviewCachedLocalThumbnail(NSString *identifier, BOOL wait, BOOL *pending) {
    if (pending) *pending = NO;
    if (!NSThread.isMainThread || ![identifier isKindOfClass:NSString.class] || !identifier.length || identifier.length > 128 || !gPreviewResolver) return NULL;
    CGXAssetDataReader read = gPreviewResolver(identifier); // the exact current binding, asked on every call as before
    if (!read) return NULL;
    if (!gLocalThumbs) { gLocalThumbs = [NSCache new]; gLocalThumbs.countLimit = 64; gLocalThumbs.totalCostLimit = 6 * 1024 * 1024; gLocalInflight = [NSMutableSet new]; }
    id hit = [gLocalThumbs objectForKey:identifier];
    if (hit && CFGetTypeID((CFTypeRef)hit) == CGImageGetTypeID()) return CGImageRetain((CGImageRef)hit);
    if ([hit isKindOfClass:NSNumber.class] && CFAbsoluteTimeGetCurrent() < [hit doubleValue]) return NULL; // failed a moment ago
    if (!wait) { CGImageRef cg = CGXImagePreviewCreateThumbnail(read(), 160); LocalThumbnailStore(identifier, cg); return cg; }
    if (pending) *pending = YES;
    if ([gLocalInflight containsObject:identifier]) return NULL;
    NSString *key = [[identifier copy] autorelease]; NSUInteger epoch = gLocalEpoch;
    [gLocalInflight addObject:key];
    dispatch_async(LocalThumbnailQueue(), ^{
        NSAutoreleasePool *pool = [NSAutoreleasePool new];
        CGImageRef cg = CGXImagePreviewCreateThumbnail(read(), 160); // the reader verifies its binding's bytes on this worker
        dispatch_async(dispatch_get_main_queue(), ^{
            if (epoch == gLocalEpoch) { // else the resolver changed: the picture is dropped
                [gLocalInflight removeObject:key]; LocalThumbnailStore(key, cg);
                [[NSNotificationCenter defaultCenter] postNotificationName:CGXImagePreviewLocalThumbnailDidLoadNotification object:key userInfo:cg ? @{@"image": (id)cg} : nil];
            }
            if (cg) CGImageRelease(cg);
        });
        [pool drain];
    });
    return NULL;
}

#pragma mark - Per-Core store

// One store per Core instance (associated object): the cache lives as long as the app's Core
// and is dropped wholesale when the owner/credential generation changes.
@interface CGXImagePreviewStore : NSObject { @public NSUInteger generation, downloadStarts; // downloadStarts: every assets.download dispatched on this Core (kept across owner changes)
 NSMutableDictionary *assets, *images, *states; NSMutableArray *assetOrder, *imageOrder; NSMutableSet *inflight; }
@end
@implementation CGXImagePreviewStore
- (id)init { if ((self = [super init])) { assets = [NSMutableDictionary new]; images = [NSMutableDictionary new]; states = [NSMutableDictionary new]; assetOrder = [NSMutableArray new]; imageOrder = [NSMutableArray new]; inflight = [NSMutableSet new]; } return self; }
- (void)sync:(NSUInteger)gen { if (gen == generation) return; generation = gen; [assets removeAllObjects]; [images removeAllObjects]; [states removeAllObjects]; [assetOrder removeAllObjects]; [imageOrder removeAllObjects]; [inflight removeAllObjects]; }
- (void)forgetAsset:(NSArray *)k { [assets removeObjectForKey:k]; [assetOrder removeObject:k]; [images removeObjectForKey:k]; [imageOrder removeObject:k]; }
- (void)setAsset:(NSString *)a key:(NSArray *)k { if (!assets[k]) [assetOrder addObject:k]; assets[k] = a; while (assetOrder.count > 64) [self forgetAsset:assetOrder[0]]; } // a shown thumbnail always has its asset
// Thumbnails are at most 720 px: six of them stay in memory; an evicted one is decoded again
// from the cached asset (revalidated), never downloaded again.
- (void)setImage:(CGImageRef)cg key:(NSArray *)k { [imageOrder removeObject:k]; [imageOrder addObject:k]; images[k] = (id)cg; while (imageOrder.count > 6) { [images removeObjectForKey:imageOrder[0]]; [imageOrder removeObjectAtIndex:0]; } }
- (void)dealloc { [assets release]; [images release]; [states release]; [assetOrder release]; [imageOrder release]; [inflight release]; [super dealloc]; }
@end
static char gStoreKey;
static CGXImagePreviewStore *Store(CGXAPICore *core, BOOL create) {
    CGXImagePreviewStore *s = core ? objc_getAssociatedObject(core, &gStoreKey) : nil;
    if (!s && create && core) { s = [[[CGXImagePreviewStore alloc] init] autorelease]; s->generation = CGXOperationContextGeneration(core); objc_setAssociatedObject(core, &gStoreKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    return s;
}

#pragma mark - Preview

// Automatic display: an image is started automatically at most kAutoLimit times per screen (thumbnail
// evictions), a part without a window is given kAutoGrace seconds to appear, and queued parts that are
// not on screen are probed again every kAutoPoll seconds (local geometry only, never a request).
static const NSUInteger kAutoLimit = 8; static const NSTimeInterval kAutoGrace = 2, kAutoPoll = .5;
@interface CGXImagePreview () { CGXAPICore *_core; CGXAssetRevalidator *_gate; id<CGXAPITask> _task; NSUInteger _life; NSArray *_loading; NSString *_refusal; NSError *_error; BOOL _downloading; NSUInteger _downloadStarts;
 NSMutableArray *_wanted; NSMutableDictionary *_autoStarts, *_retryAt; NSUInteger _autoTotal; BOOL _pumpScheduled, _pumpSoon; } // _wanted: @[key, probe, queued-at], oldest first
@end
@implementation CGXImagePreview
@synthesize delegate = _delegate, refusal = _refusal, error = _error;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _gate = [[CGXAssetRevalidator alloc] initWithCore:core]; _wanted = [NSMutableArray new]; _autoStarts = [NSMutableDictionary new]; _retryAt = [NSMutableDictionary new]; } return self; }
- (BOOL)busy { return _loading != nil; }
static BOOL Part(NSString *s) { return [s isKindOfClass:NSString.class] && s.length && s.length <= 256; }
static NSArray *Key(NSString *f, NSString *m, NSString *c) { return f && m && c && Part(f) && Part(m) && Part(c) ? @[c, m, f] : nil; }
static NSString *Latch(NSArray *k) { return [NSString stringWithFormat:@"download:%@:%@", k[1], k[2]]; } // CGXImageExport's key
- (CGXImagePreviewStore *)current { CGXImagePreviewStore *s = Store(_core, NO); return s && s->generation == CGXOperationContextGeneration(_core) ? s : nil; } // read-only view

- (NSUInteger)queued:(NSArray *)k { NSUInteger i = 0; for (NSArray *e in _wanted) { if ([e[0] isEqual:k]) return i; i++; } return NSNotFound; }
- (NSString *)stateForFile:(NSString *)f message:(NSString *)m conversation:(NSString *)c {
    NSArray *k = Key(f, m, c); if (!k) return @"unavailable";
    NSString *st = [self modelState:k];
    return [st isEqual:@"offer"] && [self queued:k] != NSNotFound ? @"loading" : st; // queued for the automatic start: shown as loading
}
- (NSString *)modelState:(NSArray *)k {
    CGXImagePreviewStore *s = [self current];
    if ([_loading isEqual:k] || (s && [s->inflight containsObject:k])) return @"loading";
    if (s && s->images[k]) return @"shown";
    if (CGXIntentIsUnresolved(Latch(k))) return @"unknown";
    return (s ? s->states[k] : nil) ?: @"offer";
}
- (CGImageRef)imageForFile:(NSString *)f message:(NSString *)m conversation:(NSString *)c { NSArray *k = Key(f, m, c); CGXImagePreviewStore *s = [self current]; return k && s ? (CGImageRef)s->images[k] : NULL; }
- (NSString *)assetForFile:(NSString *)f message:(NSString *)m conversation:(NSString *)c { NSArray *k = Key(f, m, c); CGXImagePreviewStore *s = [self current]; return k && s ? s->assets[k] : nil; }

- (BOOL)refuse:(NSString *)why { [_refusal release]; _refusal = [why copy]; return NO; }
- (void)changed { [[self retain] autorelease]; [_delegate chatModelDidChange:self]; }
- (void)end:(NSArray *)k state:(NSString *)state error:(NSError *)e {
    CGXImagePreviewStore *s = Store(_core, YES); [s->inflight removeObject:k];
    // Gone or refused for good: no Retry, and a picture kept from before is dropped with its asset.
    NSString *code = e.userInfo[@"code"];
    if ([state isEqual:@"failed"] && [@[@"not_found", @"expired"] containsObject:code ?: @""]) state = @"deleted";
    else if ([state isEqual:@"failed"] && [@[@"access_denied", @"permission_denied"] containsObject:code ?: @""]) state = @"blocked";
    if ([state isEqual:@"deleted"] || [state isEqual:@"blocked"]) [s forgetAsset:k];
    if (state) s->states[k] = state; else [s->states removeObjectForKey:k];
    [_error release]; _error = [e retain]; [_loading release]; _loading = nil; _downloading = NO; [_task release]; _task = nil;
    [self changed];
    if (_wanted.count) [self schedulePump:0]; // the next queued image, on a later turn
}

#pragma mark Automatic display

- (NSString *)autoShowFile:(NSString *)f message:(NSString *)m conversation:(NSString *)c visibility:(CGXImagePreviewVisibility)probe {
    NSArray *k = Key(f, m, c); if (!k || !_core || !gPreviewResolver || !probe) return @"unavailable";
    NSString *st = [self modelState:k];
    BOOL watch = [st isEqual:@"loading"] && ![_loading isEqual:k]; // another screen's download: re-rendered here when it settles
    if (![st isEqual:@"offer"] && !watch) return st; // shown, ours loading, failed, unknown, unavailable: never started automatically
    if (!watch) {
        CGXImagePreviewStore *s = [self current];
        if (!(s && s->assets[k]) && !CGXChatSupportsFeature(_core, CGXChatFeatureDownload)) return @"unavailable"; // -showFile: would refuse
        if ([_autoStarts[k] unsignedIntegerValue] >= kAutoLimit) return @"offer"; // storm breaker: the tap stays
    }
    NSUInteger i = [self queued:k]; if (i != NSNotFound) [_wanted removeObjectAtIndex:i]; // a re-render replaces the probe
    [_wanted addObject:@[k, [[probe copy] autorelease], @(CFAbsoluteTimeGetCurrent())]];
    [self schedulePump:0]; // never inside the render that queued it
    return @"loading";
}
- (void)retryLater:(NSArray *)k { _retryAt[k] = @(CFAbsoluteTimeGetCurrent() + 1.5); } // still bounded by kAutoLimit
- (void)schedulePump:(NSTimeInterval)delay {
    if (_pumpScheduled) { if (delay > 0 || _pumpSoon) return; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(pump) object:nil]; }
    _pumpScheduled = YES; _pumpSoon = delay <= 0;
    [self performSelector:@selector(pump) withObject:nil afterDelay:delay]; // default mode: waits while the user drags the list
}
// Drops settled and gone parts, starts at most one on-screen queued image (newest part first) when
// this screen is idle, and probes again later only while queued parts wait off screen.
- (void)pump {
    _pumpScheduled = NO; if (!_wanted.count) return;
    NSArray *snapshot = [[_wanted copy] autorelease]; CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    NSMutableArray *drop = [NSMutableArray array]; NSArray *next = nil; BOOL wait = NO, settled = NO;
    for (NSArray *e in snapshot.reverseObjectEnumerator) {
        NSArray *k = e[0]; NSString *st = [self modelState:k];
        if ([st isEqual:@"loading"]) { if ([_loading isEqual:k]) [drop addObject:e]; else wait = YES; continue; } // ours (a tap) reports itself
        if (![st isEqual:@"offer"]) { [drop addObject:e]; settled = YES; continue; } // settled elsewhere: re-render the part
        NSInteger v = ((CGXImagePreviewVisibility)e[1])();
        if (v < 0 && now - [e[2] doubleValue] > kAutoGrace) { [drop addObject:e]; continue; } // left its window: a later render queues it again
        if (v <= 0 || [_retryAt[k] doubleValue] > now) { wait = YES; continue; } // off screen, or a stale-context retry not due yet
        if (!next && !_loading && [_autoStarts[k] unsignedIntegerValue] < kAutoLimit) next = e;
    }
    for (NSArray *e in drop) [_wanted removeObjectIdenticalTo:e];
    if (next) {
        NSArray *k = next[0]; [_wanted removeObjectIdenticalTo:next];
        _autoStarts[k] = @([_autoStarts[k] unsignedIntegerValue] + 1); _autoTotal++;
        if (![self showFile:k[2] message:k[1] conversation:k[0]]) { _autoStarts[k] = @(kAutoLimit); settled = YES; } // refused: left to an explicit tap
    }
    if (settled) [self changed];
    if (wait && _wanted.count) [self schedulePump:kAutoPoll];
}

- (BOOL)showFile:(NSString *)f message:(NSString *)m conversation:(NSString *)c {
    [_refusal release]; _refusal = nil;
    NSArray *k = Key(f, m, c); if (!k || !_core || !gPreviewResolver) return [self refuse:@"invalid"];
    NSUInteger gen = CGXOperationContextGeneration(_core); CGXImagePreviewStore *s = Store(_core, YES); [s sync:gen];
    if (_loading || [s->inflight containsObject:k]) return [self refuse:@"busy"];
    if (s->images[k]) return YES; // already shown: nothing to do
    NSString *asset = s->assets[k];
    if (!asset && CGXIntentIsUnresolved(Latch(k))) return [self refuse:@"unresolved"]; // an unknown download is never replayed
    if (!asset && !CGXChatSupportsFeature(_core, CGXChatFeatureDownload)) return [self refuse:@"invalid"]; // the attachment download capability (as CGXImageExport)
    NSUInteger life = ++_life; _loading = [k retain]; [s->inflight addObject:k]; [s->states removeObjectForKey:k];
    if (asset) { // cached vault asset: revalidated for this owner in the current context before its bytes are read
        if (![_gate revalidate:asset completion:^(NSDictionary *st, NSError *e) {
            (void)st; if (life != _life) return;
            if (gen != CGXOperationContextGeneration(_core)) { [self end:k state:@"failed" error:CGXAPIError(@"stale_context", @"none")]; return; }
            if (e) { if ([@[@"not_found", @"unavailable", @"conflict"] containsObject:e.userInfo[@"code"] ?: @""]) [Store(_core, YES) forgetAsset:k]; [self end:k state:@"failed" error:e]; return; }
            [self resolve:asset key:k life:life generation:gen];
        }]) { [_loading release]; _loading = nil; [s->inflight removeObject:k]; return [self refuse:@"busy"]; }
        [self changed]; return YES;
    }
    __block BOOL finished = NO; _downloading = YES; [self changed];
    _downloadStarts++; s->downloadStarts++; // diagnostics: counts only real download dispatches, never renders or cache hits
    id<CGXAPITask> t = [_core perform:@"assets.download" parameters:@{@"operationId": CGXNewOperationID(), @"conversationId": c, @"messageId": m, @"fileId": f} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (life != _life) return; // invalidated: already latched, nothing applies
        _downloading = NO; [_task release]; _task = nil;
        if (gen != CGXOperationContextGeneration(_core)) { [self retryLater:k]; [self end:k state:nil error:CGXAPIError(@"stale_context", @"possible")]; return; } // a read: fetched again in the new context
        if (e || ![r[@"assetId"] isKindOfClass:NSString.class]) {
            // The context moved under the request (e.g. the session rebinding at launch): offered again shortly, in the new context.
            if ([e.userInfo[@"code"] isEqual:@"stale_context"]) { [self retryLater:k]; [self end:k state:nil error:e]; return; }
            // A download is a read: an interrupted or possibly-sent one is Failed (a tap retries), never latched.
            [self end:k state:@"failed" error:e ?: CGXAPIError(@"invalid_response", @"possible")]; return;
        }
        [Store(_core, YES) setAsset:r[@"assetId"] key:k]; // validated by the download in this context
        [self changed]; // the asset is usable now (Save/Share) while the thumbnail decodes
        [self resolve:r[@"assetId"] key:k life:life generation:gen];
    }];
    if (!finished && life == _life) _task = [t retain];
    return YES;
}
// Trusted bytes of the exact current binding → bounded thumbnail off the main thread → cache.
- (void)resolve:(NSString *)asset key:(NSArray *)k life:(NSUInteger)life generation:(NSUInteger)gen {
    CGXAssetDataReader read = gPreviewResolver ? gPreviewResolver(asset) : nil;
    if (!read) { [self end:k state:@"unavailable" error:nil]; return; }
    dispatch_async(PreviewQueue(), ^{
        NSAutoreleasePool *pool = [NSAutoreleasePool new];
        CGImageRef cg = CGXImagePreviewCreateThumbnail(read(), 720);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (life == _life && gen == CGXOperationContextGeneration(_core)) {
                if (cg) [Store(_core, YES) setImage:cg key:k];
                [self end:k state:cg ? nil : @"unavailable" error:nil];
            } else if (life == _life) [self end:k state:nil error:CGXAPIError(@"stale_context", @"none")]; // another owner now: the picture is dropped
            if (cg) CGImageRelease(cg);
        });
        [pool drain];
    });
}
- (void)invalidate {
    _life++; [_gate invalidate];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(pump) object:nil]; _pumpScheduled = NO; [_wanted removeAllObjects]; // nothing starts automatically after background/teardown
    if (_loading) { CGXImagePreviewStore *s = Store(_core, NO); if (s) [s->inflight removeObject:_loading]; } // our own cancelled read: offered again on the next display
    [_task cancel]; [_task release]; _task = nil; [_loading release]; _loading = nil; _downloading = NO;
}
// Counts only (no IDs, paths or bytes): downloadStarts is this screen's, coreDownloadStarts survives screens and history reloads.
// Numbers only: 0 none; 1 stale_context, 2 network_unavailable, 3 timeout, 4 not_authenticated,
// 5 service_challenge, 6 rate_limited, 7 not_found, 8 upstream_error, 9 cancelled, 10 invalid_response; 99 other.
static NSUInteger ErrorIndex(NSError *e) {
    if (!e) return 0;
    NSUInteger i = [@[@"stale_context", @"network_unavailable", @"timeout", @"not_authenticated", @"service_challenge", @"rate_limited", @"not_found", @"upstream_error", @"cancelled", @"invalid_response"] indexOfObject:e.userInfo[@"code"] ?: @""];
    return i == NSNotFound ? 99 : i + 1;
}
- (NSDictionary *)diagnostics { CGXImagePreviewStore *s = [self current], *any = Store(_core, NO); return @{@"busy": @(_loading != nil), @"assets": @(s ? s->assets.count : 0), @"images": @(s ? s->images.count : 0), @"life": @(_life), @"downloadStarts": @(_downloadStarts), @"coreDownloadStarts": @(any ? any->downloadStarts : 0), @"autoQueued": @(_wanted.count), @"autoStarts": @(_autoTotal), @"lastError": @(ErrorIndex(_error))}; }
- (void)dealloc { _delegate = nil; [self invalidate]; [_gate release]; [_core release]; [_refusal release]; [_error release]; [_wanted release]; [_autoStarts release]; [_retryAt release]; [super dealloc]; }
@end
