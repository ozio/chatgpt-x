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

static NSString *Text(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }

@interface CGXGeneratedImageLibraryController : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate, CGXImageViewerControllerDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXOperationPager *_pager; CGXScopedOperation *_open;
    BOOL _loaded, _visible, _wantsViewer, _previewsStopped; NSUInteger _generation, _previewBudget;
    NSString *_caption, *_openingId, *_requestedId; NSMutableDictionary *_thumbnails; NSMutableArray *_thumbnailOrder; NSMutableSet *_attempted;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav;
@end
@implementation CGXGeneratedImageLibraryController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav {
    if ((self = [super initWithStyle:CGXGridStyleImages title:CGXL(@"Images")])) {
        _core = [core retain]; _nav = nav; _generation = CGXOperationContextGeneration(core); self.delegate = self; _previewBudget = 3;
        _thumbnails = [NSMutableDictionary new]; _thumbnailOrder = [NSMutableArray new]; _attempted = [NSMutableSet new];
        _pager = [[CGXOperationPager alloc] initWithCore:core operation:@"images.library" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _pager.delegate = self;
        _open = [[CGXScopedOperation alloc] initWithCore:core]; _open.delegate = self; self.emptyGlyph = @"images";
    } return self;
}
- (void)viewWillAppear:(BOOL)a { _visible = YES; [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [_pager reload]; } [self render]; }
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; [self schedulePreview]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; _visible = NO; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(nextPreview) object:nil]; if (self.isMovingFromParentViewController) { [_pager cancel]; [_open cancel]; } }
- (UIImage *)thumbnail:(NSString *)identifier { return _thumbnails[identifier]; }
- (UIImage *)cacheThumbnail:(NSString *)identifier {
    UIImage *image = _thumbnails[identifier]; if (image) return image;
    NSData *data = CGXImagePreviewReadData(identifier); CGImageRef cg = data ? CGXImagePreviewCreateThumbnail(data, 160) : NULL;
    if (!cg) return nil; image = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); _thumbnails[identifier] = image; [_thumbnailOrder addObject:identifier];
    while (_thumbnailOrder.count > 16) { [_thumbnails removeObjectForKey:_thumbnailOrder[0]]; [_thumbnailOrder removeObjectAtIndex:0]; } return image;
}
- (void)render {
    NSMutableArray *items = [NSMutableArray array], *sections = [NSMutableArray array];
    for (NSDictionary *node in _pager.items) {
        CGXGridItem *i = [CGXGridItem itemWithTitle:Text(node[@"name"]) subtitle:nil glyph:@"photo" tile:CGXTileBlue]; i.image = [self thumbnail:node[@"id"]]; i.fileIcon = YES; i.userInfo = node; [items addObject:i];
    }
    CGXGridSection *s = [CGXGridSection sectionWithTitle:nil items:items]; if (_pager.error) s.footer = CGXOperationErrorText(_pager.error); else if (_previewsStopped && _open.error) s.footer = CGXOperationErrorText(_open.error); else if (_pager.busy || _open.busy) s.footer = CGXL(@"Loading…"); [sections addObject:s];
    if (_pager.retryAvailable || _pager.hasMore) { CGXGridItem *m = [CGXGridItem itemWithTitle:_pager.retryAvailable ? CGXL(@"Read again") : CGXL(@"Show more") subtitle:nil glyph:@"down" tile:CGXTileGray]; m.userInfo = _pager.retryAvailable ? @"retry" : @"more"; [sections addObject:[CGXGridSection sectionWithTitle:nil items:@[m]]]; }
    self.sections = sections; self.emptyTitle = _pager.busy ? CGXL(@"Loading…") : CGXL(@"No images yet."); self.emptyText = _pager.error ? CGXOperationErrorText(_pager.error) : nil; self.tableView.accessibilityIdentifier = @"chat.images.library";
}
- (void)schedulePreview { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(nextPreview) object:nil]; if (_visible && !_open.busy && !_previewsStopped) [self performSelector:@selector(nextPreview) withObject:nil afterDelay:0.1]; }
- (void)openImage:(NSString *)identifier viewer:(BOOL)viewer {
    if (_generation != CGXOperationContextGeneration(_core) || _open.busy || _previewsStopped) return;
    [_openingId release]; _openingId = [identifier copy]; _wantsViewer = viewer; [_attempted addObject:identifier];
    for (NSDictionary *n in _pager.items) if ([n[@"id"] isEqual:identifier]) { [_caption release]; _caption = [Text(n[@"name"]) copy]; break; }
    [_open perform:@"images.library.open" parameters:@{@"libraryId":identifier}];
}
- (void)nextPreview {
    if (!_visible || !self.view.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive || _open.busy || _pager.busy || _pager.error || _previewsStopped || _generation != CGXOperationContextGeneration(_core)) return;
    if (_requestedId) { NSString *identifier = [[_requestedId retain] autorelease]; [_requestedId release]; _requestedId = nil; [self openImage:identifier viewer:YES]; return; }
    if (!_previewBudget) return;
    // Three initial on-screen thumbnails at most; every other image waits for an explicit tap.
    NSUInteger count = MIN((NSUInteger)3, _pager.items.count);
    for (NSUInteger n = 0; n < count; n++) { NSDictionary *node = _pager.items[n]; if (![@[@"image/png", @"image/jpeg"] containsObject:node[@"mediaType"]]) continue; NSString *identifier = node[@"id"]; if ([_attempted containsObject:identifier] || [self thumbnail:identifier]) continue; _previewBudget--; [self openImage:identifier viewer:NO]; return; }
}
- (void)grid:(CGXGridViewController *)grid didSelectItem:(CGXGridItem *)item {
    (void)grid; if (_generation != CGXOperationContextGeneration(_core) || _previewsStopped) return; id info = item.userInfo;
    if ([info isEqual:@"more"]) { [_pager loadMore]; return; } if ([info isEqual:@"retry"]) { [_pager retry]; return; }
    if (![info isKindOfClass:NSDictionary.class]) return;
    if (!CGXCanPerformOperation(_core, @"images.library.open")) { UIViewController *detail = CGXCreateLibraryItem(_core, info[@"id"], _nav); if (detail) [self.navigationController pushViewController:detail animated:YES]; return; }
    if (_open.busy) { [_requestedId release]; _requestedId = [info[@"id"] copy]; return; }
    [self openImage:info[@"id"] viewer:YES];
}
- (void)chatModelDidChange:(id)m {
    if (m == _open && !_open.busy && _generation == CGXOperationContextGeneration(_core)) {
        if (_open.error) { if (CGXIsServiceStopSignal(_open.error.userInfo[@"code"])) _previewsStopped = YES; if (_wantsViewer && _visible) CGXSay(self.view.window ?: self.view, CGXOperationErrorText(_open.error)); }
        else if (_visible) {
            [self cacheThumbnail:_openingId];
            if (_wantsViewer) {
                NSString *asset = _open.result[@"assetId"]; NSUInteger gen = _generation;
                [_core perform:@"images.gallery.prepare" parameters:@{@"assetId":asset ?: @""} event:nil completion:^(NSDictionary *r, NSError *e) {
                    if (!_visible || gen != CGXOperationContextGeneration(_core)) return;
                    NSData *data = !e && [r[@"available"] isEqual:@YES] ? CGXImagePreviewReadData(asset) : nil; CGImageRef cg = data ? CGXImagePreviewCreateThumbnail(data, 2048) : NULL;
                    if (!cg) { CGXSay(self.view.window ?: self.view, e ? CGXOperationErrorText(e) : CGXL(@"The image is no longer available.")); return; }
                    UINavigationController *viewer = [CGXImageViewerController navigationControllerWithImage:[UIImage imageWithCGImage:cg] caption:_caption delegate:self]; CGImageRelease(cg);
                    CGXImageViewerController *v = (id)viewer.topViewController; v.saveAvailable = v.shareAvailable = v.editAvailable = NO; v.view.accessibilityIdentifier = @"chat.images.gallery"; [self presentViewController:viewer animated:YES completion:nil];
                }];
            }
        }
    }
    [self render]; [self schedulePreview];
}
- (void)imageViewerDidFinish:(CGXImageViewerController *)viewer { viewer.delegate = nil; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; _pager.delegate = nil; [_pager cancel]; [_pager release]; _open.delegate = nil; [_open cancel]; [_open release]; [_core release]; [_caption release]; [_openingId release]; [_requestedId release]; [_thumbnails release]; [_thumbnailOrder release]; [_attempted release]; [super dealloc]; }
@end
UIViewController *CGXGeneratedImageLibraryScreen(CGXAPICore *core, id<CGXChatNavigator> navigator) {
    return [[[CGXGeneratedImageLibraryController alloc] initWithCore:core navigator:navigator] autorelease];
}
