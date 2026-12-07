#import "CGXGeneratedImageLibraryController.h"
#import "CGXImagePreview.h"
#import "CGXGridViewController.h"
#import "CGXImageViewerController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXRequestOutcome.h"
#import "../library/CGXLibraryManagement.h"
#import "../../ui/CGXSVGView.h"
#import "../../ui/CGXTheme.h"

static NSString *Text(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }

// Small previews on disk (Caches/ImageLibraryThumbnails-v1/<library id>.jpg), so the
// screen shows them at once when it opens again; the full image is fetched only for
// the viewer. Cleared on logout. The service offers no smaller rendition: each new
// preview costs one full download, so only what is on screen is fetched, one at a time.
static NSString *CGXThumbnailDirectory(void) {
    NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    return dirs.count ? [dirs[0] stringByAppendingPathComponent:@"ImageLibraryThumbnails-v1"] : nil;
}
static NSString *CGXThumbnailFile(NSString *identifier, NSString *extension) {
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"] invertedSet];
    if (![identifier isKindOfClass:NSString.class] || !identifier.length || identifier.length > 128 || [identifier rangeOfCharacterFromSet:bad].location != NSNotFound) return nil;
    NSString *dir = CGXThumbnailDirectory();
    return dir ? [dir stringByAppendingPathComponent:[identifier stringByAppendingPathExtension:extension]] : nil;
}
static NSString *CGXThumbnailPath(NSString *identifier) { return CGXThumbnailFile(identifier, @"jpg"); }
static NSString *CGXVectorPath(NSString *identifier) { return CGXThumbnailFile(identifier, @"svg"); } // the SVG source itself (drawn per theme)
static BOOL CGXPreviewable(NSDictionary *node) { return [@[@"image/png", @"image/jpeg", @"image/svg+xml"] containsObject:node[@"mediaType"]]; }
static BOOL CGXVector(NSDictionary *node) { return [node[@"mediaType"] isEqual:@"image/svg+xml"]; }
static UIImage *CGXVectorImage(NSString *source, CGFloat side) { return [CGXSVGView imageWithSVG:source side:side background:[CGXTheme cardColor]]; }
void CGXImageLibraryThumbnailsClear(void) { NSString *dir = CGXThumbnailDirectory(); if (dir) [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL]; }
static const NSUInteger CGXThumbnailMemory = 64, CGXThumbnailPixels = 220;

@interface CGXGeneratedImageLibraryController : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate, CGXImageViewerControllerDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXOperationPager *_pager; CGXScopedOperation *_open;
    BOOL _loaded, _visible, _wantsViewer, _previewsStopped, _dark, _openingVector; NSUInteger _generation;
    NSString *_caption, *_openingId, *_requestedId; NSMutableDictionary *_thumbnails; NSMutableArray *_thumbnailOrder; NSMutableSet *_attempted, *_failed;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav;
@end
@implementation CGXGeneratedImageLibraryController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav {
    if ((self = [super initWithStyle:CGXGridStyleImages title:CGXL(@"Images")])) {
        _core = [core retain]; _nav = nav; _generation = CGXOperationContextGeneration(core); self.delegate = self;
        _thumbnails = [NSMutableDictionary new]; _thumbnailOrder = [NSMutableArray new]; _attempted = [NSMutableSet new]; _failed = [NSMutableSet new];
        _pager = [[CGXOperationPager alloc] initWithCore:core operation:@"images.library" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _pager.delegate = self; _pager.maxPages = 40; // the roll loads on as it scrolls
        _open = [[CGXScopedOperation alloc] initWithCore:core]; _open.delegate = self; self.emptyGlyph = @"images";
    } return self;
}
- (void)viewWillAppear:(BOOL)a { _visible = YES; [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [_pager reload]; } [self render]; }
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; [self schedulePreview]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; _visible = NO; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(nextPreview) object:nil]; if (self.isMovingFromParentViewController) { [_pager cancel]; [_open cancel]; } }
- (void)remember:(UIImage *)image for:(NSString *)identifier {
    _thumbnails[identifier] = image; [_thumbnailOrder removeObject:identifier]; [_thumbnailOrder addObject:identifier];
    while (_thumbnailOrder.count > CGXThumbnailMemory) { [_thumbnails removeObjectForKey:_thumbnailOrder[0]]; [_thumbnailOrder removeObjectAtIndex:0]; }
}
// Memory, then the disk cache (a small JPEG, or the SVG source drawn for the current
// theme: cheap enough to read while drawing).
- (UIImage *)thumbnail:(NSString *)identifier {
    if (_dark != [CGXTheme isDark]) { _dark = [CGXTheme isDark]; [_thumbnails removeAllObjects]; [_thumbnailOrder removeAllObjects]; }
    UIImage *image = _thumbnails[identifier]; if (image) return image;
    NSString *path = CGXThumbnailPath(identifier); NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
    image = data ? [UIImage imageWithData:data scale:UIScreen.mainScreen.scale] : nil;
    if (!image && (path = CGXVectorPath(identifier)) && (data = [NSData dataWithContentsOfFile:path])) image = CGXVectorImage([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease], CGXThumbnailPixels / 2);
    if (image) [self remember:image for:identifier];
    return image;
}
// The full image was just fetched: scale it down off the main thread, keep it in
// memory and on disk, then redraw.
- (void)cacheThumbnail:(NSString *)identifier vector:(BOOL)vector {
    if (!identifier || _thumbnails[identifier]) return;
    NSData *data = CGXImagePreviewReadData(identifier); if (!data) return;
    if (vector) { // small text: kept as it is and drawn here
        NSString *path = CGXVectorPath(identifier), *dir = CGXThumbnailDirectory();
        UIImage *image = CGXVectorImage([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease], CGXThumbnailPixels / 2);
        if (!image) { [_failed addObject:identifier]; return; }
        if (path && dir) { [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]; [data writeToFile:path options:NSDataWritingAtomic error:NULL]; }
        [self remember:image for:identifier]; return;
    }
    NSString *path = CGXThumbnailPath(identifier), *dir = CGXThumbnailDirectory(); NSUInteger gen = _generation; [self retain];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        CGImageRef cg = CGXImagePreviewCreateThumbnail(data, CGXThumbnailPixels);
        UIImage *image = cg ? [UIImage imageWithCGImage:cg scale:UIScreen.mainScreen.scale orientation:UIImageOrientationUp] : nil; if (cg) CGImageRelease(cg);
        NSData *jpeg = image ? UIImageJPEGRepresentation(image, .8) : nil;
        if (jpeg && path && dir) { [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]; [jpeg writeToFile:path options:NSDataWritingAtomic error:NULL]; }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (image && gen == CGXOperationContextGeneration(_core)) { [self remember:image for:identifier]; if (_visible) [self render]; }
            [self release];
        });
    });
}
// The camera roll: a preview fills its square; one still coming is a grey square, with
// a spinner while it is fetched; a picture with no preview (another format, or one
// that failed) shows a file icon. Under it: a spinner while a page loads, then the
// count, or the error and "Try again".
- (void)render {
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *node in _pager.items) {
        CGXGridItem *i = [CGXGridItem itemWithTitle:Text(node[@"name"]) subtitle:nil glyph:@"photo" tile:CGXTileBlue]; i.image = [self thumbnail:node[@"id"]]; i.userInfo = node;
        BOOL previewable = CGXPreviewable(node) && !_previewsStopped && ![_failed containsObject:node[@"id"]];
        if (!i.image) { if (previewable) { i.photoPlaceholder = YES; i.loading = _open.busy && [node[@"id"] isEqual:_openingId]; } else { i.fileIcon = YES; i.glyph = @"file"; } }
        [items addObject:i];
    }
    NSString *footer = nil;
    if (_pager.error) footer = CGXOperationErrorText(_pager.error);
    else if (_previewsStopped && _open.error) footer = CGXOperationErrorText(_open.error);
    else if (items.count && !_pager.hasMore && !_pager.busy) footer = CGXCountL(@"%lu images", items.count);
    self.sections = @[[CGXGridSection sectionWithTitle:nil items:items]];
    self.loadingMore = _pager.busy; self.footerText = footer; self.footerActionTitle = _pager.retryAvailable && items.count ? CGXL(@"Try again") : nil;
    self.emptyTitle = CGXL(@"No images yet."); self.emptyText = _pager.error ? CGXOperationErrorText(_pager.error) : nil; self.tableView.accessibilityIdentifier = @"chat.images.library";
}
- (void)gridDidScrollNearEnd:(CGXGridViewController *)grid { (void)grid; if (_visible && _pager.hasMore && !_pager.busy && !_pager.error && _generation == CGXOperationContextGeneration(_core)) [_pager loadMore]; }
- (void)gridDidTapFooterAction:(CGXGridViewController *)grid { (void)grid; if (_pager.retryAvailable && _generation == CGXOperationContextGeneration(_core)) [_pager retry]; }
- (void)schedulePreview { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(nextPreview) object:nil]; if (_visible && !_open.busy && !_previewsStopped) [self performSelector:@selector(nextPreview) withObject:nil afterDelay:0.1]; }
- (void)openImage:(NSString *)identifier viewer:(BOOL)viewer {
    if (_generation != CGXOperationContextGeneration(_core) || _open.busy || _previewsStopped) return;
    [_openingId release]; _openingId = [identifier copy]; _wantsViewer = viewer; [_attempted addObject:identifier];
    _openingVector = NO;
    for (NSDictionary *n in _pager.items) if ([n[@"id"] isEqual:identifier]) { [_caption release]; _caption = [Text(n[@"name"]) copy]; _openingVector = CGXVector(n); break; }
    [_open perform:@"images.library.open" parameters:@{@"libraryId":identifier}];
}
- (void)nextPreview {
    if (!_visible || !self.view.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive || _open.busy || _pager.busy || _pager.error || _previewsStopped || _generation != CGXOperationContextGeneration(_core)) return;
    if (_requestedId) { NSString *identifier = [[_requestedId retain] autorelease]; [_requestedId release]; _requestedId = nil; [self openImage:identifier viewer:YES]; return; }
    // What is on screen (and the next row), top to bottom, one image at a time; an
    // image that failed once is not asked again while the screen is open.
    for (CGXGridItem *item in [self visibleItems]) {
        NSDictionary *node = item.userInfo; if (![node isKindOfClass:NSDictionary.class]) continue;
        if (!CGXPreviewable(node)) continue;
        NSString *identifier = node[@"id"]; if ([_attempted containsObject:identifier] || [self thumbnail:identifier]) continue;
        [self openImage:identifier viewer:NO]; return;
    }
}
- (void)gridVisibleItemsDidChange:(CGXGridViewController *)grid { (void)grid; [self schedulePreview]; }
- (void)grid:(CGXGridViewController *)grid didSelectItem:(CGXGridItem *)item {
    (void)grid; if (_generation != CGXOperationContextGeneration(_core) || _previewsStopped) return; id info = item.userInfo;
    if (![info isKindOfClass:NSDictionary.class]) return;
    if (!CGXCanPerformOperation(_core, @"images.library.open")) { UIViewController *detail = CGXCreateLibraryItem(_core, info[@"id"], _nav); if (detail) [self.navigationController pushViewController:detail animated:YES]; return; }
    if (_open.busy) { [_requestedId release]; _requestedId = [info[@"id"] copy]; return; }
    [self openImage:info[@"id"] viewer:YES];
}
- (void)chatModelDidChange:(id)m {
    if (m == _open && !_open.busy && _generation == CGXOperationContextGeneration(_core)) {
        if (_open.error) { if (_openingId) [_failed addObject:_openingId]; if (CGXIsServiceStopSignal(_open.error.userInfo[@"code"])) _previewsStopped = YES; if (_wantsViewer && _visible) CGXSay(self.view.window ?: self.view, CGXOperationErrorText(_open.error)); }
        else if (_visible) {
            [self cacheThumbnail:_openingId vector:_openingVector];
            if (_wantsViewer) {
                NSString *asset = _open.result[@"assetId"]; NSUInteger gen = _generation; BOOL vector = _openingVector;
                [_core perform:@"images.gallery.prepare" parameters:@{@"assetId":asset ?: @""} event:nil completion:^(NSDictionary *r, NSError *e) {
                    if (!_visible || gen != CGXOperationContextGeneration(_core)) return;
                    NSData *data = !e && [r[@"available"] isEqual:@YES] ? CGXImagePreviewReadData(asset) : nil;
                    CGImageRef cg = data && !vector ? CGXImagePreviewCreateThumbnail(data, 2048) : NULL;
                    UIImage *picture = cg ? [UIImage imageWithCGImage:cg] : (data && vector ? CGXVectorImage([[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease], CGXIsPad() ? 700 : 320) : nil);
                    if (cg) CGImageRelease(cg);
                    if (!picture) { CGXSay(self.view.window ?: self.view, e ? CGXOperationErrorText(e) : CGXL(@"The image is no longer available.")); return; }
                    UINavigationController *viewer = [CGXImageViewerController navigationControllerWithImage:picture caption:_caption delegate:self];
                    CGXImageViewerController *v = (id)viewer.topViewController; v.saveAvailable = v.shareAvailable = v.editAvailable = NO; v.view.accessibilityIdentifier = @"chat.images.gallery"; [self presentViewController:viewer animated:YES completion:nil];
                }];
            }
        }
    }
    [self render]; [self schedulePreview];
}
- (void)imageViewerDidFinish:(CGXImageViewerController *)viewer { viewer.delegate = nil; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; _pager.delegate = nil; [_pager cancel]; [_pager release]; _open.delegate = nil; [_open cancel]; [_open release]; [_core release]; [_caption release]; [_openingId release]; [_requestedId release]; [_thumbnails release]; [_thumbnailOrder release]; [_attempted release]; [_failed release]; [super dealloc]; }
@end
UIViewController *CGXGeneratedImageLibraryScreen(CGXAPICore *core, id<CGXChatNavigator> navigator) {
    return [[[CGXGeneratedImageLibraryController alloc] initWithCore:core navigator:navigator] autorelease];
}
