#import "CGXChatPictureActions.h"
#import <AssetsLibrary/AssetsLibrary.h>
#import "CGXImageViewerController.h"
#import "CGXVisualAnswerView.h"
#import "CGXHUD.h"
#import "CGXTheme.h"
#import "../localization/CGXLocalization.h"

@interface CGXChatPictureActions () <CGXImageViewerControllerDelegate, UIActionSheetDelegate> {
    UIViewController *_presenter; void (^_openPage)(NSURL *);
    CGXImageViewerController *_viewer; // the one shown, until it closes
    NSDictionary *_sheetPicture; NSInteger _openIndex, _saveIndex, _copyIndex, _shareIndex, _pageIndex;
    ALAssetsLibrary *_library; CGXHUD *_hud; NSUInteger _generation; BOOL _saving;
}
@end

@implementation CGXChatPictureActions
- (id)initWithPresenter:(UIViewController *)presenter openPage:(void (^)(NSURL *))openPage {
    if ((self = [super init])) { _presenter = presenter; _openPage = [openPage copy]; }
    return self;
}
- (void)detach { _presenter = nil; _generation++; _viewer.delegate = nil; [_viewer release]; _viewer = nil; [_hud hide]; [_hud release]; _hud = nil; }
- (void)dealloc { [self detach]; [_openPage release]; [_sheetPicture release]; [_library release]; [super dealloc]; }

#pragma mark Viewer

- (CGXImageViewerController *)viewerWithImage:(UIImage *)image caption:(NSString *)caption {
    CGXImageViewerController *v = [[[CGXImageViewerController alloc] initWithImage:image caption:caption] autorelease];
    v.delegate = self; v.saveAvailable = v.shareAvailable = v.copyAvailable = YES; v.editAvailable = NO;
    v.view.accessibilityIdentifier = @"chat.visual.image";
    return v;
}
- (void)present:(CGXImageViewerController *)v {
    _viewer.delegate = nil; [_viewer release]; _viewer = [v retain];
    [_presenter presentViewController:[[[UINavigationController alloc] initWithRootViewController:v] autorelease] animated:YES completion:nil];
}
// The viewer shows what the frame shows at once, then the full-size picture when it has
// loaded; only that one is saved, copied or shared.
- (void)openImage:(UIImage *)image fullURL:(NSURL *)full title:(NSString *)title returnFocus:(UIView *)view {
    if (!image || !_presenter || _presenter.presentedViewController) return;
    CGXVisualImageLoader load = [CGXVisualAnswerView imageLoader];
    CGXImageViewerController *v = [self viewerWithImage:image caption:title.length ? title : nil];
    v.previewOnly = full && load; v.returnFocusView = view; // VoiceOver comes back to the answer
    [self present:v];
    if (!v.previewOnly) return;
    CGFloat px = image.size.width * image.scale, py = image.size.height * image.scale;
    [v retain];
    load(full, 2048, ^(UIImage *big) { if (big) v.image = big.size.width * big.scale > px && big.size.height * big.scale >= py ? big : v.image; [v release]; });
}
// A group: each full-size picture is loaded when it is shown. An item with no full-size
// address is all there is of it, so it is the original.
- (void)openPictures:(NSArray *)items index:(NSUInteger)index {
    if (!items.count || !_presenter || _presenter.presentedViewController) return;
    NSMutableArray *all = [NSMutableArray arrayWithCapacity:items.count];
    for (NSDictionary *it in items) {
        if ([it objectForKey:@"full"]) { [all addObject:it]; continue; }
        NSMutableDictionary *m = [[it mutableCopy] autorelease]; [m setObject:@YES forKey:@"original"]; [all addObject:m];
    }
    CGXVisualImageLoader load = [CGXVisualAnswerView imageLoader];
    CGXImageViewerController *v = [self viewerWithImage:[[all objectAtIndex:MIN(index, all.count - 1)] objectForKey:@"image"] caption:nil];
    v.previewOnly = YES;
    v.loadItem = ^(CGXImageViewerController *viewer, NSUInteger k) {
        NSURL *full = [[viewer.items objectAtIndex:k] objectForKey:@"full"]; if (!full || !load) return;
        [viewer retain]; load(full, 2048, ^(UIImage *big) { [viewer setImage:big forItemAtIndex:k]; [viewer release]; });
    };
    v.index = index; v.items = all;
    [self present:v];
}
- (void)imageViewerDidTapSave:(CGXImageViewerController *)v { if (v.originalShown) [self saveImage:v.image]; }
- (void)imageViewerDidTapCopy:(CGXImageViewerController *)v { if (v.originalShown) [self copyImage:v.image]; }
- (void)imageViewerDidTapShare:(CGXImageViewerController *)v { if (v.originalShown) [self shareImage:v.image from:v anchor:nil]; }
- (void)imageViewer:(CGXImageViewerController *)v didTapPage:(NSURL *)page {
    [[page retain] autorelease];
    [self imageViewerDidFinish:v];
    if (_openPage) _openPage(page); // the link sheet comes up on the conversation
}
- (void)imageViewerDidFinish:(CGXImageViewerController *)v {
    [v.presentingViewController dismissViewControllerAnimated:YES completion:nil];
    if (v == _viewer) { _viewer.delegate = nil; [_viewer release]; _viewer = nil; }
}

#pragma mark Long press

- (void)showActionsForPicture:(NSDictionary *)p {
    UIView *view = [p objectForKey:@"view"];
    if (![p objectForKey:@"image"] || !_presenter || _presenter.presentedViewController || !view.window) return;
    [_sheetPicture release]; _sheetPicture = [p copy];
    NSString *title = [p objectForKey:@"title"];
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:(title.length ? title : nil) delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    _openIndex = [view isKindOfClass:[UIControl class]] ? [s addButtonWithTitle:CGXL(@"Open")] : -1;
    _saveIndex = [s addButtonWithTitle:CGXL(@"Save to Photos")];
    _copyIndex = [s addButtonWithTitle:CGXL(@"Copy")];
    _shareIndex = [s addButtonWithTitle:CGXL(@"Share…")];
    _pageIndex = [p objectForKey:@"page"] && _openPage ? [s addButtonWithTitle:CGXL(@"Open Source Page")] : -1;
    if (!CGXIsPad()) s.cancelButtonIndex = [s addButtonWithTitle:CGXL(@"Cancel")];
    if (CGXIsPad()) [s showFromRect:view.bounds inView:view animated:YES]; else [s showInView:_presenter.view.window ?: _presenter.view];
}
- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)i {
    NSDictionary *p = [[_sheetPicture retain] autorelease]; [_sheetPicture release]; _sheetPicture = nil;
    if (!p || i < 0 || i == sheet.cancelButtonIndex || !_presenter) return;
    UIView *view = [p objectForKey:@"view"];
    if (i == _openIndex) { if (view.window) [(UIControl *)view sendActionsForControlEvents:UIControlEventTouchUpInside]; } // the tap: the viewer, or the group at this picture
    else if (i == _pageIndex) { if (_openPage) _openPage([p objectForKey:@"page"]); }
    else if (i == _saveIndex) [self withOriginal:p perform:^(UIImage *image) { [self saveImage:image]; }];
    else if (i == _copyIndex) [self withOriginal:p perform:^(UIImage *image) { [self copyImage:image]; }];
    else if (i == _shareIndex) [self withOriginal:p perform:^(UIImage *image) { [self shareImage:image from:_presenter anchor:view.window ? view : nil]; }];
}
// The full-size picture, loaded now; the shown one only when there is no other.
- (void)withOriginal:(NSDictionary *)p perform:(void (^)(UIImage *image))act {
    NSURL *full = [p objectForKey:@"full"]; CGXVisualImageLoader load = [CGXVisualAnswerView imageLoader];
    if (!full) { act([p objectForKey:@"image"]); return; }
    if (!load) { [self fail:CGXL(@"The full-size picture could not be loaded.")]; return; }
    NSUInteger generation = ++_generation;
    [self busy:CGXL(@"Loading the picture…")];
    [self retain];
    load(full, 2048, ^(UIImage *big) {
        if (generation == _generation && _presenter) {
            if (big) { [self hideBusy]; act(big); } else [self fail:CGXL(@"The full-size picture could not be loaded.")];
        }
        [self release];
    });
}

#pragma mark Actions

- (void)saveImage:(UIImage *)image {
    if (!image || _saving) return;
    NSString *denied = CGXL(@"ChatGPT X may not save to Photos. Allow it in Settings, Privacy, Photos.");
    ALAuthorizationStatus a = [ALAssetsLibrary authorizationStatus];
    if (a == ALAuthorizationStatusDenied || a == ALAuthorizationStatusRestricted) { [self fail:denied]; return; }
    _saving = YES; [self busy:CGXL(@"Saving to Photos…")];
    if (!_library) _library = [[ALAssetsLibrary alloc] init];
    [self retain];
    [_library writeImageToSavedPhotosAlbum:image.CGImage orientation:(ALAssetOrientation)image.imageOrientation completionBlock:^(NSURL *url, NSError *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            _saving = NO;
            if (_presenter) {
                if (!e && url) [self done:CGXL(@"Saved to Photos")];
                else if (e.code == ALAssetsLibraryAccessUserDeniedError || e.code == ALAssetsLibraryAccessGloballyDeniedError) [self fail:denied];
                else [self fail:CGXL(@"The picture could not be saved to Photos.")];
            }
            [self release];
        });
    }];
}
- (void)copyImage:(UIImage *)image { if (!image) return; [UIPasteboard generalPasteboard].image = image; [self done:CGXL(@"Copied")]; }
- (void)shareImage:(UIImage *)image from:(UIViewController *)from anchor:(UIView *)anchor {
    if (!image || !from) return;
    [CGXTheme presentActivityController:[[[UIActivityViewController alloc] initWithActivityItems:@[image] applicationActivities:nil] autorelease] fromViewController:from anchorView:anchor];
}

#pragma mark Feedback

- (BOOL)inViewer { return _viewer && _viewer.isViewLoaded && _viewer.view.window; }
- (void)busy:(NSString *)text {
    if ([self inViewer]) { [_viewer showHUDText:text kind:CGXHUDBusy seconds:0]; return; }
    [_hud hide]; [_hud release]; _hud = [[CGXHUD showText:text kind:CGXHUDBusy inView:_presenter.view.window seconds:0] retain];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)hideBusy { if ([self inViewer]) [_viewer hideHUD]; [_hud hide]; [_hud release]; _hud = nil; }
- (void)done:(NSString *)text {
    if ([self inViewer]) { [_viewer finishHUDWithText:text]; return; }
    if (_hud) { [_hud finishWithText:text]; [_hud release]; _hud = nil; }
    else [CGXHUD showText:text kind:CGXHUDDone inView:_presenter.view.window seconds:0];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)fail:(NSString *)text {
    if ([self inViewer]) { [_viewer hideHUD]; [_viewer showHUDText:text kind:CGXHUDTextOnly seconds:2.5]; return; }
    [_hud hide]; [_hud release]; _hud = nil;
    [CGXHUD showText:text kind:CGXHUDTextOnly inView:_presenter.view.window seconds:2.5];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
@end
