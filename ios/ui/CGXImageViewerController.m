#import "CGXImageViewerController.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

// iOS 6 black translucent glass (Photos): a dark veil with a soft upper sheen.
// Top bar: highlight above, black hairline below; toolbar: black hairline above, highlight under it.
static UIImage *CGXLightboxBar(BOOL top) {
    return [CGXTheme imageForKey:(top ? @"lightbox-navbar" : @"lightbox-toolbar") size:CGSizeMake(4, 44) capInsets:UIEdgeInsetsMake(2, 1, 2, 1) drawing:^(CGContextRef ctx, CGRect r) {
        CGFloat px = 1 / [UIScreen mainScreen].scale, w = r.size.width, h = r.size.height;
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, .5).CGColor); CGContextFillRect(ctx, r);
        CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, w, h / 2), [NSArray arrayWithObjects:CGXHexA(0xffffff, .2), CGXHexA(0xffffff, .07), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .26).CGColor); CGContextFillRect(ctx, CGRectMake(0, top ? 0 : px, w, px));
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, .7).CGColor); CGContextFillRect(ctx, CGRectMake(0, top ? h - px : 0, w, px));
    }];
}
static UIImage *CGXLightboxNoShadow(void) {
    return [CGXTheme imageForKey:@"lightbox-noshadow" size:CGSizeMake(1, 1) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) { (void)ctx; (void)r; }];
}
static UIColor *CGXLightboxButtonTint(void) { return CGXHex(0x2c2c2e); } // dark bordered buttons on the black glass, not the jade default

@interface CGXImageViewerController (Access)
- (void)zoomBy:(CGFloat)factor;
- (NSString *)zoomText;
- (BOOL)pageBy:(NSInteger)step;
@end
// The picture for VoiceOver: adjustable (swipe up or down zooms, the value says how far),
// a three-finger swipe moves through a group, the escape gesture closes the viewer.
@interface CGXViewerImageView : UIImageView { @public CGXImageViewerController *owner; }
@end
@implementation CGXViewerImageView
- (void)accessibilityIncrement { [owner zoomBy:2]; }
- (void)accessibilityDecrement { [owner zoomBy:.5f]; }
- (NSString *)accessibilityValue { return self.image ? [owner zoomText] : nil; }
- (BOOL)accessibilityScroll:(UIAccessibilityScrollDirection)d {
    if (d == UIAccessibilityScrollDirectionLeft || d == UIAccessibilityScrollDirectionNext) return [owner pageBy:1];
    if (d == UIAccessibilityScrollDirectionRight || d == UIAccessibilityScrollDirectionPrevious) return [owner pageBy:-1];
    return NO;
}
@end

@interface CGXImageViewerController () <UIActionSheetDelegate> {
    UIScrollView *_scroll;
    CGXViewerImageView *_imageView; UILabel *_stateLabel; NSMutableIndexSet *_failed;
    UIView *_captionBand;
    UILabel *_captionLabel;
    UIToolbar *_toolbar;
    UIStatusBarStyle _savedStatus;
    CGXHUD *_hud;
    NSInteger _saveIndex, _shareIndex, _copyIndex, _pageIndex; NSMutableIndexSet *_original; NSURL *_sheetPage;
    NSArray *_items; NSUInteger _index; NSMutableDictionary *_loaded; void (^_loadItem)(CGXImageViewerController *, NSUInteger);
}
@end

@implementation CGXImageViewerController
@synthesize returnFocusView = _returnFocusView, image = _image, caption = _caption, saveAvailable = _saveAvailable, shareAvailable = _shareAvailable, editAvailable = _editAvailable, copyAvailable = _copyAvailable, previewOnly = _previewOnly, pageURL = _pageURL, barsHidden = _barsHidden, delegate = _delegate;

+ (UINavigationController *)navigationControllerWithImage:(UIImage *)image caption:(NSString *)caption delegate:(id<CGXImageViewerControllerDelegate>)delegate {
    CGXImageViewerController *c = [[[self alloc] initWithImage:image caption:caption] autorelease];
    c.delegate = delegate;
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:c] autorelease];
    nav.wantsFullScreenLayout = YES;
    nav.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    return nav;
}

- (id)initWithImage:(UIImage *)image caption:(NSString *)caption {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _image = [image retain];
        _caption = [caption copy];
        _saveAvailable = _shareAvailable = YES;
        _saveIndex = _shareIndex = _copyIndex = _pageIndex = -1;
        _original = [[NSMutableIndexSet alloc] init];
        self.wantsFullScreenLayout = YES;
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    _scroll.delegate = nil; [_scroll release]; _imageView->owner = nil; [_imageView release]; [_stateLabel release]; [_failed release]; [_returnFocusView release]; [_captionBand release]; [_captionLabel release]; [_toolbar release];
    [_items release]; [_loaded release]; [_loadItem release]; [_original release]; [_pageURL release]; [_sheetPage release];
    [_hud release]; [_image release]; [_caption release]; [super dealloc];
}

- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds] autorelease];
    v.backgroundColor = [UIColor blackColor];
    self.view = v;
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.delegate = self;
    _scroll.maximumZoomScale = 4;
    _scroll.showsHorizontalScrollIndicator = _scroll.showsVerticalScrollIndicator = NO;
    _scroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [v addSubview:_scroll];
    _imageView = [[CGXViewerImageView alloc] initWithImage:_image]; _imageView->owner = self;
    _imageView.isAccessibilityElement = YES;
    [_scroll addSubview:_imageView];
    // No picture yet, or none to be had: said in the middle of the screen.
    _stateLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _stateLabel.backgroundColor = [UIColor clearColor]; _stateLabel.textColor = CGXHex(0xbbbbbb);
    _stateLabel.font = [UIFont systemFontOfSize:15]; _stateLabel.textAlignment = NSTextAlignmentCenter; _stateLabel.numberOfLines = 2;
    _stateLabel.isAccessibilityElement = NO; // the picture element says it
    [v addSubview:_stateLabel];
    // Caption band (.lightbox .cap): the prompt under the navigation bar, on the same black glass.
    _captionBand = [[UIView alloc] initWithFrame:CGRectZero];
    _captionBand.backgroundColor = CGXHexA(0, .5);
    _captionBand.userInteractionEnabled = NO;
    [v addSubview:_captionBand];
    _captionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _captionLabel.backgroundColor = [UIColor clearColor];
    _captionLabel.font = [UIFont systemFontOfSize:13];
    _captionLabel.textColor = CGXHex(0xdddddd);
    _captionLabel.shadowColor = CGXHexA(0, .8); _captionLabel.shadowOffset = CGSizeMake(0, -1);
    _captionLabel.textAlignment = NSTextAlignmentCenter;
    _captionLabel.numberOfLines = 3;
    _captionLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_captionBand addSubview:_captionLabel];
    _toolbar = [[UIToolbar alloc] initWithFrame:CGRectZero];
    _toolbar.barStyle = UIBarStyleBlackTranslucent;
    _toolbar.translucent = YES;
    [_toolbar setBackgroundImage:CGXLightboxBar(NO) forToolbarPosition:UIToolbarPositionAny barMetrics:UIBarMetricsDefault];
    _toolbar.tintColor = CGXLightboxButtonTint();
    [v addSubview:_toolbar];
    UITapGestureRecognizer *two = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTap:)] autorelease];
    two.numberOfTapsRequired = 2;
    UITapGestureRecognizer *one = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(singleTap:)] autorelease];
    [one requireGestureRecognizerToFail:two];
    [_scroll addGestureRecognizer:two];
    [_scroll addGestureRecognizer:one];
    for (NSNumber *d in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *swipe = [[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)] autorelease];
        swipe.direction = [d unsignedIntegerValue];
        [_scroll addGestureRecognizer:swipe];
    }
    [self refresh];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.barStyle = UIBarStyleBlackTranslucent;
    bar.translucent = YES;
    [bar setBackgroundImage:CGXLightboxBar(YES) forBarMetrics:UIBarMetricsDefault];
    if ([bar respondsToSelector:@selector(setShadowImage:)]) bar.shadowImage = CGXLightboxNoShadow();
    bar.tintColor = CGXLightboxButtonTint();
    bar.titleTextAttributes = [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:20], UITextAttributeFont, [UIColor whiteColor], UITextAttributeTextColor,
                               CGXHexA(0, .8), UITextAttributeTextShadowColor, [NSValue valueWithUIOffset:UIOffsetMake(0, -1)], UITextAttributeTextShadowOffset, nil];
    _savedStatus = [UIApplication sharedApplication].statusBarStyle;
    [[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleBlackTranslucent animated:animated];
    [self refreshBarItems];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:NO withAnimation:UIStatusBarAnimationFade];
    [[UIApplication sharedApplication] setStatusBarStyle:_savedStatus animated:animated];
}

- (void)refreshBarItems {
    UIBarButtonItem *done = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Done") style:UIBarButtonItemStyleBordered target:self action:@selector(done)] autorelease];
    done.tintColor = CGXLightboxButtonTint();
    self.navigationItem.leftBarButtonItem = done;
    UIBarButtonItem *action = nil;
    BOOL exports = (_saveAvailable || _shareAvailable || _copyAvailable) && self.originalShown;
    if (exports || [self shownPage]) {
        action = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(showActions:)] autorelease];
        action.tintColor = CGXLightboxButtonTint();
        action.accessibilityLabel = CGXKitL(@"Actions");
        action.accessibilityHint = !exports ? CGXKitL(@"Opens the page the picture comes from") : _saveAvailable ? CGXKitL(@"Save to Photos or share") : _shareAvailable ? CGXKitL(@"Share") : CGXKitL(@"Copy");
    }
    self.navigationItem.rightBarButtonItem = action;
}

- (void)refresh {
    if (![self isViewLoaded]) return;
    _imageView.image = _image;
    BOOL failed = !_image && [_failed containsIndex:_items.count ? _index : 0];
    NSString *state = _image ? nil : failed ? CGXKitL(@"Could not show the image") : CGXKitL(@"Loading image");
    _stateLabel.text = state; _stateLabel.hidden = !state;
    // One element says the caption (the band is not read again), and the state when there is no picture.
    _imageView.accessibilityLabel = state ? (_caption.length ? [NSString stringWithFormat:@"%@. %@", _caption, state] : state) : (_caption.length ? _caption : CGXKitL(@"Image"));
    _imageView.accessibilityTraits = UIAccessibilityTraitImage | (_image ? UIAccessibilityTraitAdjustable : 0);
    _imageView.accessibilityHint = _image ? (_items.count > 1 ? CGXKitL(@"Swipe up or down to zoom, with three fingers left or right for another picture.") : CGXKitL(@"Swipe up or down to zoom.")) : nil;
    CGXLabelSetText(_captionLabel, _caption.length ? _caption : nil);
    _captionLabel.isAccessibilityElement = NO;
    self.title = _items.count > 1 ? [NSString stringWithFormat:CGXKitL(@"%lu of %lu"), (unsigned long)_index + 1, (unsigned long)_items.count] : nil;
    // Editing tools only (the prototype's toolbar): plain white glyphs on the black glass;
    // for a group, arrows to the previous and next picture.
    NSMutableArray *items = [NSMutableArray array];
    if (_items.count > 1) {
        UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:NULL] autorelease];
        UIBarButtonItem *back = [[[UIBarButtonItem alloc] initWithTitle:@"‹" style:UIBarButtonItemStylePlain target:self action:@selector(previous)] autorelease];
        UIBarButtonItem *next = [[[UIBarButtonItem alloc] initWithTitle:@"›" style:UIBarButtonItemStylePlain target:self action:@selector(next)] autorelease];
        for (UIBarButtonItem *b in @[back, next]) [b setTitleTextAttributes:@{UITextAttributeFont: [UIFont boldSystemFontOfSize:30], UITextAttributeTextColor: [UIColor whiteColor]} forState:UIControlStateNormal];
        back.accessibilityLabel = CGXKitL(@"Previous picture"); next.accessibilityLabel = CGXKitL(@"Next picture");
        back.enabled = _index > 0; next.enabled = _index + 1 < _items.count;
        [items addObjectsFromArray:@[flex, back, flex, next, flex]];
    }
    if (_editAvailable && _items.count <= 1) {
        UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:NULL] autorelease];
        UIBarButtonItem *edit = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:@"edit" size:22 color:[UIColor whiteColor]] style:UIBarButtonItemStylePlain target:self action:@selector(edit)] autorelease];
        edit.accessibilityLabel = CGXKitL(@"Edit");
        [items addObject:flex]; [items addObject:edit]; [items addObject:flex];
    }
    _toolbar.items = items;
    _toolbar.hidden = !items.count;
    if (self.navigationController) [self refreshBarItems];
    [self fitImage];
    [self.view setNeedsLayout];
}

- (void)fitImage {
    CGSize b = self.view.bounds.size, s = _image.size;
    if (s.width <= 0 || s.height <= 0) { // no picture: the element covers the screen, for VoiceOver
        _scroll.zoomScale = 1; _imageView.frame = CGRectMake(0, 0, b.width, b.height); _scroll.contentSize = b; [self centre]; return;
    }
    _scroll.zoomScale = 1;
    CGFloat k = MIN(b.width / s.width, b.height / s.height);
    _imageView.frame = CGRectMake(0, 0, round(s.width * k), round(s.height * k));
    _scroll.contentSize = _imageView.frame.size;
    [self centre];
}

- (void)centre {
    CGSize b = _scroll.bounds.size, c = _imageView.frame.size;
    _scroll.contentInset = UIEdgeInsetsMake(MAX(0, (b.height - c.height) / 2), MAX(0, (b.width - c.width) / 2), 0, 0);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    CGFloat top = 20 + 44, lw = w - 24;
    CGFloat lh = _captionLabel.text.length ? MIN(ceil(CGXMeasureText(_captionLabel.text, _captionLabel.font, lw).height), ceil(_captionLabel.font.lineHeight * 3)) : 0;
    _captionBand.frame = CGRectMake(0, top, w, lh ? lh + 14 : 0);
    _captionLabel.frame = CGRectMake(12, 7, lw, lh);
    _captionBand.hidden = !lh;
    _toolbar.frame = CGRectMake(0, h - 44, w, 44);
    _stateLabel.frame = CGRectMake(20, round(h / 2 - 25), w - 40, 50);
    if (_scroll.zoomScale == 1) [self fitImage];
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)s { (void)s; return _imageView; }
- (void)scrollViewDidZoom:(UIScrollView *)s { (void)s; [self centre]; }

- (void)doubleTap:(UITapGestureRecognizer *)g {
    if (_scroll.zoomScale > 1.01) { [_scroll setZoomScale:1 animated:YES]; return; }
    CGPoint p = [g locationInView:_imageView];
    CGFloat k = 2.5;
    CGSize s = _scroll.bounds.size;
    [_scroll zoomToRect:CGRectMake(p.x - s.width / k / 2, p.y - s.height / k / 2, s.width / k, s.height / k) animated:YES];
}
- (void)singleTap:(UITapGestureRecognizer *)g { (void)g; if (UIAccessibilityIsVoiceOverRunning() && !_barsHidden) return; [self setBarsHidden:!_barsHidden animated:YES]; } // VoiceOver keeps Done in reach

#pragma mark - VoiceOver

- (void)zoomBy:(CGFloat)factor { [_scroll setZoomScale:MAX(1, MIN(_scroll.maximumZoomScale, _scroll.zoomScale * factor)) animated:NO]; [self centre]; }
- (NSString *)zoomText { return _scroll.zoomScale < 1.01 ? CGXKitL(@"Fitted to the screen") : [NSString stringWithFormat:CGXKitL(@"Zoomed to %d%%"), (int)round(_scroll.zoomScale * 100)]; }
- (BOOL)pageBy:(NSInteger)step {
    if (_items.count < 2 || (step < 0 && _index == 0) || (step > 0 && _index + 1 >= _items.count)) return NO;
    [self showItem:_index + step direction:0];
    UIAccessibilityPostNotification(UIAccessibilityPageScrolledNotification, self.title);
    return YES;
}
- (BOOL)accessibilityPerformEscape { [self done]; return YES; }
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, _imageView); }
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // Back where it was opened: the picture now shown if it is on the screen behind, else the one tapped.
    UIView *back = _items.count ? [[_items objectAtIndex:_index] objectForKey:@"view"] : nil;
    if (![back isKindOfClass:[UIView class]] || !back.window) back = _returnFocusView.window ? _returnFocusView : nil;
    if (back && !self.presentedViewController) UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, back);
}

#pragma mark - Groups

- (NSArray *)items { return _items; }
- (NSUInteger)index { return _index; }
- (void (^)(CGXImageViewerController *, NSUInteger))loadItem { return _loadItem; }
- (void)setLoadItem:(void (^)(CGXImageViewerController *, NSUInteger))b { [_loadItem release]; _loadItem = [b copy]; }
- (void)setItems:(NSArray *)items { [_items release]; _items = [items copy]; [_original removeAllIndexes]; [_loaded release]; _loaded = [[NSMutableDictionary alloc] init]; [self showItem:MIN(_index, items.count ? items.count - 1 : 0) direction:0]; }
- (void)setIndex:(NSUInteger)i { if (!_items.count) _index = i; else [self showItem:i direction:0]; }
- (void)showItem:(NSUInteger)i direction:(int)direction {
    if (i >= _items.count) return;
    _index = i;
    NSDictionary *it = [_items objectAtIndex:i];
    NSString *t = [it objectForKey:@"title"], *a = [it objectForKey:@"attribution"];
    [_caption release]; _caption = [(t.length && a.length ? [NSString stringWithFormat:@"%@ · %@", t, a] : t.length ? t : a) copy];
    [_image release]; _image = [([_loaded objectForKey:@(i)] ?: [it objectForKey:@"image"]) retain];
    if (direction && [self isViewLoaded]) [UIView transitionWithView:_scroll duration:.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ [self refresh]; } completion:nil];
    else [self refresh];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _imageView);
    if (_loadItem && ![_loaded objectForKey:@(i)]) _loadItem(self, i);
}
- (void)setImage:(UIImage *)image forItemAtIndex:(NSUInteger)i {
    if (i >= MAX(_items.count, (NSUInteger)1)) return;
    if (!image) { // none to be had: say so unless something is already shown
        if (!_failed) _failed = [[NSMutableIndexSet alloc] init];
        [_failed addIndex:i];
        if (i == (_items.count ? _index : 0) && !_image) [self refresh];
        return;
    }
    if (!_items.count) { [_failed removeAllIndexes]; [self setImage:image]; return; }
    [_original addIndex:i];
    [_loaded setObject:image forKey:@(i)];
    if (i == _index) { [_image release]; _image = [image retain]; [self refresh]; }
}
- (void)previous { if (_index > 0) [self showItem:_index - 1 direction:-1]; }
- (void)next { if (_index + 1 < _items.count) [self showItem:_index + 1 direction:1]; }
- (void)swiped:(UISwipeGestureRecognizer *)g {
    if (_items.count < 2 || _scroll.zoomScale > 1.01) return; // zoomed: the swipe pans the picture
    if (g.direction == UISwipeGestureRecognizerDirectionLeft) [self next]; else [self previous];
}

- (void)setBarsHidden:(BOOL)hidden { [self setBarsHidden:hidden animated:NO]; }
- (void)setBarsHidden:(BOOL)hidden animated:(BOOL)animated {
    _barsHidden = hidden;
    [[UIApplication sharedApplication] setStatusBarHidden:hidden withAnimation:(animated ? UIStatusBarAnimationFade : UIStatusBarAnimationNone)];
    [self.navigationController setNavigationBarHidden:hidden animated:animated];
    [UIView animateWithDuration:(animated ? .25 : 0) animations:^{
        _toolbar.alpha = hidden ? 0 : 1;
        _captionBand.alpha = hidden ? 0 : 1;
    }];
}

- (void)setImage:(UIImage *)i { if (i) [_original addIndex:_items.count ? _index : 0]; [_image release]; _image = [i retain]; [self refresh]; }
- (BOOL)originalShown {
    if (!_image) return NO;
    if (!_previewOnly) return YES;
    NSUInteger k = _items.count ? _index : 0;
    return [_original containsIndex:k] || (_items.count && [[[_items objectAtIndex:k] objectForKey:@"original"] boolValue]);
}
- (NSURL *)shownPage {
    if (![_delegate respondsToSelector:@selector(imageViewer:didTapPage:)]) return nil;
    id page = _items.count ? [[_items objectAtIndex:_index] objectForKey:@"page"] : _pageURL;
    return [page isKindOfClass:[NSURL class]] ? page : nil;
}
- (void)setCopyAvailable:(BOOL)v { _copyAvailable = v; [self refresh]; }
- (void)setPreviewOnly:(BOOL)v { _previewOnly = v; [self refresh]; }
- (void)setPageURL:(NSURL *)u { [_pageURL release]; _pageURL = [u retain]; [self refresh]; }
- (void)setCaption:(NSString *)c { [_caption release]; _caption = [c copy]; [self refresh]; }
- (void)setSaveAvailable:(BOOL)v { _saveAvailable = v; [self refresh]; }
- (void)setShareAvailable:(BOOL)v { _shareAvailable = v; [self refresh]; }
- (void)setEditAvailable:(BOOL)v { _editAvailable = v; [self refresh]; }

#pragma mark Actions

- (void)showActions:(id)sender {
    (void)sender;
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:nil delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    sheet.actionSheetStyle = UIActionSheetStyleBlackTranslucent;
    BOOL exports = self.originalShown;
    _saveIndex = _saveAvailable && exports ? [sheet addButtonWithTitle:CGXKitL(@"Save to Photos")] : -1;
    _copyIndex = _copyAvailable && exports ? [sheet addButtonWithTitle:CGXKitL(@"Copy")] : -1;
    _shareIndex = _shareAvailable && exports ? [sheet addButtonWithTitle:CGXKitL(@"Share…")] : -1;
    [_sheetPage release]; _sheetPage = [[self shownPage] retain];
    _pageIndex = _sheetPage ? [sheet addButtonWithTitle:CGXKitL(@"Open Source Page")] : -1;
    if (_saveIndex < 0 && _copyIndex < 0 && _shareIndex < 0 && _pageIndex < 0) return;
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:CGXKitL(@"Cancel")];
    UIBarButtonItem *button = self.navigationItem.rightBarButtonItem;
    if (CGXIsPad() && button && !self.navigationController.navigationBarHidden) [sheet showFromBarButtonItem:button animated:YES]; // on the iPad, a popover from the Action button
    else [sheet showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)index {
    (void)sheet;
    if (index == _saveIndex) [self save]; else if (index == _shareIndex) [self share];
    else if (index == _copyIndex) { if ([_delegate respondsToSelector:@selector(imageViewerDidTapCopy:)]) [_delegate imageViewerDidTapCopy:self]; }
    else if (index == _pageIndex && _sheetPage) { NSURL *page = [[_sheetPage retain] autorelease]; if ([_delegate respondsToSelector:@selector(imageViewer:didTapPage:)]) [_delegate imageViewer:self didTapPage:page]; }
    [_sheetPage release]; _sheetPage = nil;
}
- (void)save { if ([_delegate respondsToSelector:@selector(imageViewerDidTapSave:)]) [_delegate imageViewerDidTapSave:self]; }
- (void)share { if ([_delegate respondsToSelector:@selector(imageViewerDidTapShare:)]) [_delegate imageViewerDidTapShare:self]; }
- (void)edit { if ([_delegate respondsToSelector:@selector(imageViewerDidTapEdit:)]) [_delegate imageViewerDidTapEdit:self]; }
- (void)done {
    [self hideHUD];
    if ([_delegate respondsToSelector:@selector(imageViewerDidFinish:)]) [_delegate imageViewerDidFinish:self];
    else [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark Feedback

- (CGXHUD *)showHUDText:(NSString *)text kind:(CGXHUDKind)kind seconds:(NSTimeInterval)seconds {
    if (![self isViewLoaded]) return nil;
    if (kind == CGXHUDBusy) [self hideHUD];
    CGXHUD *hud = [CGXHUD showText:text kind:kind inView:self.view seconds:seconds];
    if (kind == CGXHUDBusy) { [_hud release]; _hud = [hud retain]; }
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
    return hud;
}
- (void)finishHUDWithText:(NSString *)text {
    if (!_hud) { [self showHUDText:text kind:CGXHUDDone seconds:0]; return; }
    [_hud finishWithText:text]; [_hud release]; _hud = nil;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text);
}
- (void)hideHUD { [_hud hide]; [_hud release]; _hud = nil; }
@end
