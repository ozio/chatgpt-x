#import "CGXActivitySheet.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@implementation CGXActivityItem
@synthesize title = _title, glyph = _glyph, tile = _tile, on = _on;
+ (id)itemWithTitle:(NSString *)title glyph:(NSString *)glyph tile:(CGXTileColor)tile {
    CGXActivityItem *i = [[[self alloc] init] autorelease];
    i.title = title; i.glyph = glyph; i.tile = tile;
    return i;
}
- (void)dealloc { [_title release]; [_glyph release]; [super dealloc]; }
@end

@interface CGXActivityPanel : UIView
@end
@implementation CGXActivityPanel
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    CGContextSetFillColorWithColor(ctx, CGXHexA(0x1e2228, .88).CGColor);
    CGContextFillRect(ctx, b);
    CGFloat h = b.size.height;
    NSArray *c = [NSArray arrayWithObjects:CGXHexA(0x969baa, .55), CGXHexA(0x464b5a, .45), CGXHexA(0x1e2028, .2), CGXHexA(0, 0), nil];
    NSArray *l = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:3 / h], [NSNumber numberWithFloat:40 / h], [NSNumber numberWithFloat:1], nil];
    CGXDrawVerticalGradient(ctx, b, c, l);
    CGContextSetFillColorWithColor(ctx, CGXHexA(0, .8).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .35).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 1, b.size.width, 1));
}
@end

@interface CGXActivitySheet () <UIPopoverControllerDelegate> {
    UIView *_dim;
    CGXActivityPanel *_panel;
    UILabel *_title;
    UIButton *_cancel;
    NSArray *_items;
    NSMutableArray *_cells;
    NSString *_cancelTitle;
    UIPopoverController *_popover;
    BOOL _dismissing, _popoverMode;
}
@end

// The sheet shown as an iPad popover, if any (not retained here: it retains itself while open).
static CGXActivitySheet *gPopoverSheet;

@implementation CGXActivitySheet
@synthesize delegate = _delegate, items = _items;

+ (void)dismissPresentedSheet {
    CGXActivitySheet *s = gPopoverSheet;
    if (!s) return;
    s.delegate = nil; // its owner may be going away: no callback
    [s dismiss];
}

+ (UIImage *)cancelImage:(BOOL)pressed {
    return [CGXTheme imageForKey:(pressed ? @"sheet-cancel-p" : @"sheet-cancel") size:CGSizeMake(24, 44) capInsets:UIEdgeInsetsMake(20, 11, 20, 11) drawing:^(CGContextRef ctx, CGRect r) {
        CGRect b = CGRectInset(r, .5, .5);
        CGPathRef p = CGXCreateRoundedRectPath(b, 9);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        if (pressed) CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(0x2f8bf1), CGXHex(0x0d5ad9), nil], nil);
        else {
            NSArray *l = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:.5], [NSNumber numberWithFloat:.51], [NSNumber numberWithFloat:1], nil];
            CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(0x7d818b), CGXHex(0x3d4049), CGXHex(0x2b2d34), CGXHex(0x33363e), nil], l);
            CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .35).CGColor); CGContextFillRect(ctx, CGRectMake(0, 1, r.size.width, 1));
        }
        CGContextRestoreGState(ctx);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, [UIColor blackColor].CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
        CGPathRelease(p);
    }];
}

+ (UIImage *)ringImage {
    return [CGXTheme imageForKey:@"actgrid-ring" size:CGSizeMake(71, 71) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGRect t = CGRectMake(7, 7, 57, 57);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 10, CGXHexA(0x78ffaa, .9).CGColor);
        CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(t, -1, -1), 11);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor); CGContextSetLineWidth(ctx, 2); CGContextStrokePath(ctx);
        CGPathRelease(p);
        CGContextRestoreGState(ctx);
        (void)r;
    }];
}

- (id)initWithTitle:(NSString *)title items:(NSArray *)items {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 320, 480)])) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _items = [items copy];
        _cells = [[NSMutableArray alloc] init];
        _cancelTitle = [CGXKitL(@"Cancel") copy];
        _dim = [[UIView alloc] initWithFrame:self.bounds];
        _dim.backgroundColor = CGXHexA(0, .45);
        _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_dim addGestureRecognizer:[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(cancel)] autorelease]];
        [self addSubview:_dim];
        _panel = [[CGXActivityPanel alloc] initWithFrame:CGRectZero];
        _panel.contentMode = UIViewContentModeRedraw;
        [self addSubview:_panel];
        if (title.length) {
            _title = [[UILabel alloc] initWithFrame:CGRectZero];
            _title.backgroundColor = [UIColor clearColor];
            _title.font = [UIFont systemFontOfSize:13];
            _title.textColor = [UIColor colorWithWhite:1 alpha:.8];
            _title.shadowColor = [UIColor blackColor]; _title.shadowOffset = CGSizeMake(0, -1);
            _title.textAlignment = NSTextAlignmentCenter;
            _title.text = title;
            [_panel addSubview:_title];
        }
        NSUInteger i = 0;
        for (CGXActivityItem *it in _items) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.tag = i++;
            [b addTarget:self action:@selector(tapItem:) forControlEvents:UIControlEventTouchUpInside];
            b.accessibilityLabel = it.title;
            if (it.on) { UIImageView *ring = [[[UIImageView alloc] initWithImage:[CGXActivitySheet ringImage]] autorelease]; ring.frame = CGRectMake(1.5, -7, 71, 71); [b addSubview:ring]; }
            UIImageView *tile = [[[UIImageView alloc] initWithImage:[CGXGlyph tileNamed:it.glyph color:it.tile size:57]] autorelease];
            tile.frame = CGRectMake(8.5, 0, 57, 59);
            tile.tag = 100;
            [b addSubview:tile];
            UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(0, 62, 74, 26)] autorelease];
            l.backgroundColor = [UIColor clearColor];
            l.font = [UIFont boldSystemFontOfSize:11];
            l.textColor = [UIColor whiteColor];
            l.shadowColor = [UIColor blackColor]; l.shadowOffset = CGSizeMake(0, -1);
            l.textAlignment = NSTextAlignmentCenter;
            l.numberOfLines = 2;
            l.text = it.title;
            [l sizeToFit];
            l.frame = CGRectMake(0, 62, 74, MIN(26, l.frame.size.height));
            [b addSubview:l];
            [b addTarget:self action:@selector(itemDown:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
            [b addTarget:self action:@selector(itemUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchCancel];
            [_panel addSubview:b];
            [_cells addObject:b];
        }
        _cancel = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        [_cancel setBackgroundImage:[CGXActivitySheet cancelImage:NO] forState:UIControlStateNormal];
        [_cancel setBackgroundImage:[CGXActivitySheet cancelImage:YES] forState:UIControlStateHighlighted];
        _cancel.titleLabel.font = [UIFont boldSystemFontOfSize:18];
        _cancel.titleLabel.shadowOffset = CGSizeMake(0, -1);
        [_cancel setTitleShadowColor:[UIColor blackColor] forState:UIControlStateNormal];
        [_cancel setTitle:_cancelTitle forState:UIControlStateNormal];
        [_cancel addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
        [_panel addSubview:_cancel];
    }
    return self;
}

- (void)dealloc {
    _popover.delegate = nil; [_popover release];
    [_dim release]; [_panel release]; [_title release]; [_cancel release];
    [_items release]; [_cells release]; [_cancelTitle release];
    [super dealloc];
}

- (NSString *)cancelTitle { return _cancelTitle; }
- (void)setCancelTitle:(NSString *)t { [_cancelTitle release]; _cancelTitle = [t copy]; [_cancel setTitle:t forState:UIControlStateNormal]; }

- (CGFloat)panelHeightForWidth:(CGFloat)width {
    NSUInteger perRow = MAX(1, (NSUInteger)((width - 20) / 74));
    NSUInteger rows = (_items.count + perRow - 1) / perRow;
    CGFloat y = _title ? 12 + 16 + 10 : 16;
    y += rows * (62 + 26 + 12);
    return _popoverMode ? (y + 6) : (y + 4 + 44 + 16);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, ph = [self panelHeightForWidth:w];
    if (_popoverMode) _panel.frame = self.bounds;
    else if (!_dismissing) _panel.frame = CGRectMake(0, self.bounds.size.height - ph, w, ph);
    CGFloat y = 16;
    if (_title) { _title.frame = CGRectMake(10, 12, w - 20, 16); y = 12 + 16 + 10; }
    NSUInteger perRow = MAX(1, (NSUInteger)((w - 20) / 74));
    for (NSUInteger i = 0; i < _cells.count; i++) {
        NSUInteger row = i / perRow, col = i % perRow;
        NSUInteger inRow = MIN(perRow, _cells.count - row * perRow);
        CGFloat x0 = floor((w - inRow * 74) / 2);
        [[_cells objectAtIndex:i] setFrame:CGRectMake(x0 + col * 74, y + row * 100, 74, 88)];
    }
    NSUInteger rows = (_cells.count + perRow - 1) / perRow;
    _cancel.hidden = _popoverMode;
    if (!_popoverMode) _cancel.frame = CGRectMake(20, y + rows * 100 + 4, w - 40, 44);
}

- (UIPopoverController *)makePopover {
    _popoverMode = YES;
    _dim.hidden = YES;
    _cancel.hidden = YES;
    NSUInteger cols = MIN(4, MAX(1, _items.count));
    CGFloat w = MAX(260, cols * 76 + 24);
    CGFloat h = [self panelHeightForWidth:w];
    UIViewController *vc = [[[UIViewController alloc] init] autorelease];
    self.frame = CGRectMake(0, 0, w, h);
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    vc.view = self;
    vc.contentSizeForViewInPopover = CGSizeMake(w, h);
    UIPopoverController *pop = [[UIPopoverController alloc] initWithContentViewController:vc];
    pop.delegate = self;
    pop.popoverContentSize = CGSizeMake(w, h);
    return [pop autorelease];
}

- (void)showFromRect:(CGRect)rect inView:(UIView *)view {
    if (!CGXIsPad() || !view || CGRectIsEmpty(rect)) { [self showInView:view]; return; }
    [_popover release];
    _popover = [[self makePopover] retain];
    [self retain]; // kept alive until popover closes
    [[self class] dismissPresentedSheet]; gPopoverSheet = self;
    [_popover presentPopoverFromRect:rect inView:view permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
}

- (void)showFromBarButtonItem:(UIBarButtonItem *)item inView:(UIView *)fallbackView {
    if (!CGXIsPad() || !item) { [self showInView:fallbackView]; return; }
    [_popover release];
    _popover = [[self makePopover] retain];
    [self retain];
    [[self class] dismissPresentedSheet]; gPopoverSheet = self;
    [_popover presentPopoverFromBarButtonItem:item permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
}

- (void)popoverControllerDidDismissPopover:(UIPopoverController *)popoverController {
    (void)popoverController;
    if (_dismissing) return;
    _dismissing = YES;
    _popover.delegate = nil;
    [_popover release]; _popover = nil;
    if (gPopoverSheet == self) gPopoverSheet = nil;
    if ([_delegate respondsToSelector:@selector(activitySheetDidCancel:)]) [_delegate activitySheetDidCancel:self];
    [self release];
}

- (void)showInView:(UIView *)view {
    self.frame = view.bounds;
    [view addSubview:self];
    [self layoutIfNeeded];
    CGRect end = _panel.frame, start = end;
    start.origin.y = self.bounds.size.height;
    _panel.frame = start;
    _dim.alpha = 0;
    [UIView animateWithDuration:.32 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ _panel.frame = end; _dim.alpha = 1; } completion:nil];
}

- (void)dismissThen:(void (^)(void))then {
    if (_dismissing) return;
    _dismissing = YES;
    void (^after)(void) = [[then copy] autorelease];
    if (_popover) {
        UIPopoverController *pop = _popover;
        _popover = nil;
        if (gPopoverSheet == self) gPopoverSheet = nil;
        pop.delegate = nil;
        [pop dismissPopoverAnimated:YES];
        [pop release];
        if (after) after();
        [self release];
        return;
    }
    [self retain];
    CGRect end = _panel.frame;
    end.origin.y = self.bounds.size.height;
    [UIView animateWithDuration:.32 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{ _panel.frame = end; _dim.alpha = 0; } completion:^(BOOL finished) {
        [self removeFromSuperview];
        if (after) after();
        [self release];
    }];
}
- (void)dismiss { [self dismissThen:nil]; }
- (void)cancel {
    [self dismissThen:^{ if ([_delegate respondsToSelector:@selector(activitySheetDidCancel:)]) [_delegate activitySheetDidCancel:self]; }];
}
- (void)tapItem:(UIButton *)b {
    NSUInteger idx = (NSUInteger)b.tag;
    [self dismissThen:^{ if ([_delegate respondsToSelector:@selector(activitySheet:didSelectItemAtIndex:)]) [_delegate activitySheet:self didSelectItemAtIndex:idx]; }];
}
- (void)itemDown:(UIButton *)b { [b viewWithTag:100].alpha = .7; }
- (void)itemUp:(UIButton *)b { [b viewWithTag:100].alpha = 1; }
@end
