#import "CGXGridViewController.h"
#import "CGXFileIcon.h"
#import "CGXTheme.h"
#import "CGXSegmentedControl.h"

@implementation CGXGridItem
@synthesize title = _title, subtitle = _subtitle, detail = _detail, image = _image, glyph = _glyph, tile = _tile, fileIcon = _fileIcon, photoPlaceholder = _photoPlaceholder, loading = _loading, value = _value, showsDisclosure = _showsDisclosure, userInfo = _userInfo;
+ (id)itemWithTitle:(NSString *)title subtitle:(NSString *)subtitle glyph:(NSString *)glyph tile:(CGXTileColor)tile {
    CGXGridItem *i = [[[self alloc] init] autorelease];
    i.title = title; i.subtitle = subtitle; i.glyph = glyph; i.tile = tile;
    return i;
}
+ (id)itemWithImage:(UIImage *)image title:(NSString *)title { CGXGridItem *i = [[[self alloc] init] autorelease]; i.image = image; i.title = title; return i; }
- (void)dealloc { [_title release]; [_subtitle release]; [_detail release]; [_image release]; [_glyph release]; [_value release]; [_userInfo release]; [super dealloc]; }
@end

@implementation CGXGridSection
@synthesize title = _title, footer = _footer, items = _items;
+ (id)sectionWithTitle:(NSString *)title items:(NSArray *)items { CGXGridSection *s = [[[self alloc] init] autorelease]; s.title = title; s.items = items; return s; }
- (void)dealloc { [_title release]; [_footer release]; [_items release]; [super dealloc]; }
@end

static const CGFloat CGXGridCellSide = 100, CGXGridGap = 4;

// One row of up to three thumbnails (.grid .gi).
@interface CGXGridRowCell : UITableViewCell { @public NSArray *items; id target; }
@end
@implementation CGXGridRowCell
- (id)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundView = [[[UIView alloc] init] autorelease];
        self.backgroundColor = [UIColor clearColor];
    }
    return self;
}
- (void)dealloc { [items release]; [super dealloc]; }
- (void)configure:(NSArray *)row tags:(NSInteger)firstTag {
    [items release]; items = [row retain];
    for (UIView *v in [[self.contentView.subviews copy] autorelease]) [v removeFromSuperview];
    for (NSUInteger i = 0; i < row.count; i++) {
        CGXGridItem *it = [row objectAtIndex:i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = firstTag + (NSInteger)i;
        b.frame = CGRectMake(i * (CGXGridCellSide + CGXGridGap), 0, CGXGridCellSide, CGXGridCellSide);
        [b setBackgroundImage:[CGXGridRowCell thumbFor:it] forState:UIControlStateNormal];
        b.adjustsImageWhenHighlighted = YES;
        b.isAccessibilityElement = YES;
        b.accessibilityLabel = it.title.length ? it.title : CGXKitL(@"Image");
        b.accessibilityTraits = UIAccessibilityTraitButton | (it.image && !it.fileIcon ? UIAccessibilityTraitImage : 0);
        [b addTarget:target action:@selector(thumbTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:b];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat total = 3 * CGXGridCellSide + 2 * CGXGridGap, x0 = round((self.bounds.size.width - total) / 2);
    NSInteger i = 0;
    for (UIView *b in self.contentView.subviews) { b.frame = CGRectMake(x0 + i * (CGXGridCellSide + CGXGridGap), 0, CGXGridCellSide, CGXGridCellSide); i++; }
    self.contentView.frame = self.bounds;
}
+ (UIImage *)thumbFor:(CGXGridItem *)it {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(CGXGridCellSide, CGXGridCellSide), YES, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectMake(0, 0, CGXGridCellSide, CGXGridCellSide);
    [[CGXTheme contentBackgroundColor] setFill];
    CGContextFillRect(ctx, r);
    CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(r, 1, 1), 4);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, CGXHexA(0, .3).CGColor);
    CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
    CGContextAddPath(ctx, p); CGContextClip(ctx);
    if (it.image && !it.fileIcon) {
        CGSize s = it.image.size; CGFloat k = MAX(CGXGridCellSide / MAX(1, s.width), CGXGridCellSide / MAX(1, s.height));
        [it.image drawInRect:CGRectMake((CGXGridCellSide - s.width * k) / 2, (CGXGridCellSide - s.height * k) / 2, s.width * k, s.height * k)];
    } else {
        // a file: tile + name (library grid)
        if (it.fileIcon) [[CGXFileIcon iconForFileName:it.title glyph:it.glyph photo:it.image size:CGSizeMake(44, 48) failed:NO] drawAtPoint:CGPointMake(28, 14)];
        else [[CGXGlyph tileNamed:(it.glyph ? it.glyph : @"file") color:it.tile size:40] drawAtPoint:CGPointMake(30, 18)];
        [CGXHex(0x4b5d55) set];
        [(it.title ? it.title : @"") drawInRect:CGRectMake(4, 66, CGXGridCellSide - 8, 14) withFont:[UIFont systemFontOfSize:10] lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentCenter];
    }
    CGPathRelease(p);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}
@end


// The camera roll (Images). Squares edge to edge, CGXRollGap apart and inset.
static const CGFloat CGXRollGap = 4;
static NSString *const CGXRollSkeleton = @"CGXRollSkeleton"; // userInfo of the grey squares shown before the first page
static void CGXRollMetrics(CGFloat width, NSUInteger *columns, CGFloat *side) {
    CGFloat target = CGXIsPad() ? 120 : 75;
    NSUInteger n = (NSUInteger)MAX(4, floor((width - CGXRollGap) / (target + CGXRollGap)));
    *columns = n;
    *side = MAX(20, floor((width - CGXRollGap * (n + 1)) / n));
}
static UIColor *CGXRollPlaceholderColor(void) { return [CGXTheme trackColor]; }

// One square: the preview filling it, or grey with a spinner or a file icon. It
// darkens while touched, as Photos does. A preview that arrives for the item the
// square already shows fades in.
@interface CGXRollTile : UIControl { UIImageView *_photo; UIActivityIndicatorView *_spinner; UIView *_shade; id _key; BOOL _hasPhoto; }
- (void)showItem:(CGXGridItem *)it;
@end
@implementation CGXRollTile
- (id)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.clipsToBounds = YES;
        self.isAccessibilityElement = YES;
        _photo = [[UIImageView alloc] initWithFrame:self.bounds];
        _photo.clipsToBounds = YES;
        _photo.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_photo];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _spinner.hidesWhenStopped = YES;
        [self addSubview:_spinner];
        _shade = [[UIView alloc] initWithFrame:self.bounds];
        _shade.backgroundColor = CGXHexA(0, .35);
        _shade.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _shade.userInteractionEnabled = NO;
        _shade.hidden = YES;
        [self addSubview:_shade];
    }
    return self;
}
- (void)dealloc { [_photo release]; [_spinner release]; [_shade release]; [_key release]; [super dealloc]; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; _shade.hidden = !h; }
- (void)layoutSubviews { [super layoutSubviews]; _spinner.center = CGPointMake(round(self.bounds.size.width / 2), round(self.bounds.size.height / 2)); }
- (void)showItem:(CGXGridItem *)it {
    id key = it.userInfo ? it.userInfo : it.title;
    BOOL same = key && [key isEqual:_key], skeleton = [key isEqual:CGXRollSkeleton];
    [_key release]; _key = [key retain];
    self.backgroundColor = CGXRollPlaceholderColor();
    BOOL photo = it.image && !it.fileIcon;
    UIImage *image = nil;
    if (photo) image = it.image;
    else if (it.fileIcon) image = [CGXGlyph imageNamed:(it.glyph.length ? it.glyph : @"file") size:26 color:[CGXTheme secondaryInkColor]];
    _photo.contentMode = photo ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _photo.alpha = photo ? 1 : .6;
    if (photo && same && !_hasPhoto) {
        _photo.image = nil;
        [UIView transitionWithView:_photo duration:.35 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{ _photo.image = image; } completion:NULL];
    } else _photo.image = image;
    _hasPhoto = photo;
    _spinner.activityIndicatorViewStyle = [CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray;
    if (it.loading && !photo) [_spinner startAnimating]; else [_spinner stopAnimating];
    self.userInteractionEnabled = !skeleton;
    self.isAccessibilityElement = !skeleton;
    self.accessibilityLabel = it.title.length ? it.title : CGXKitL(@"Image");
    self.accessibilityValue = it.loading && !photo ? CGXKitL(@"Loading…") : nil;
    self.accessibilityTraits = UIAccessibilityTraitButton | (photo ? UIAccessibilityTraitImage : 0);
}
@end

@interface CGXRollRowCell : UITableViewCell { @public NSMutableArray *tiles; id target; NSUInteger columns; CGFloat side; }
- (void)configure:(NSArray *)row tags:(NSInteger)firstTag;
@end
@implementation CGXRollRowCell
- (id)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if ((self = [super initWithStyle:s reuseIdentifier:r])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundView = [[[UIView alloc] init] autorelease];
        self.backgroundColor = [UIColor clearColor];
        tiles = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void)dealloc { [tiles release]; [super dealloc]; }
- (void)configure:(NSArray *)row tags:(NSInteger)firstTag {
    while (tiles.count < row.count) {
        CGXRollTile *t = [[[CGXRollTile alloc] initWithFrame:CGRectZero] autorelease];
        [self.contentView addSubview:t];
        [tiles addObject:t];
    }
    for (NSUInteger i = 0; i < tiles.count; i++) {
        CGXRollTile *t = [tiles objectAtIndex:i];
        t.hidden = i >= row.count;
        if (t.hidden) continue;
        t.tag = firstTag + (NSInteger)i;
        [t removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
        [t addTarget:target action:@selector(thumbTapped:) forControlEvents:UIControlEventTouchUpInside];
        [t showItem:[row objectAtIndex:i]];
    }
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.frame = self.bounds;
    CGFloat total = columns * side + (columns - 1) * CGXRollGap, x0 = round((self.bounds.size.width - total) / 2);
    for (NSUInteger i = 0; i < tiles.count; i++) [[tiles objectAtIndex:i] setFrame:CGRectMake(x0 + i * (side + CGXRollGap), CGXRollGap, side, side)];
}
@end

@interface CGXGridViewController () {
    UITableView *_table;
    UIView *_header;
    UISearchBar *_search;
    CGXSegmentedControl *_segments;
    UIView *_emptyView;
    NSMutableArray *_flat; // grid: every item, for button tags
    NSArray *_shown;       // the sections on screen: _sections, or the grey squares before the first page
    NSUInteger _columns;   // Images: squares per row
    CGFloat _side, _rollWidth, _endNotifiedHeight;
    BOOL _reloadPending;   // a setter asked for a reload: done once, before the next layout or run-loop pass
}
@end

@implementation CGXGridViewController
@synthesize style = _style, showsGrid = _showsGrid, sections = _sections, searchPlaceholder = _searchPlaceholder, segmentTitles = _segmentTitles,
    selectedSegment = _selectedSegment, emptyTitle = _emptyTitle, emptyText = _emptyText, emptyGlyph = _emptyGlyph, delegate = _delegate, tableView = _table,
    loadingMore = _loadingMore, footerText = _footerText, footerActionTitle = _footerActionTitle;

- (id)initWithStyle:(CGXGridStyle)style title:(NSString *)title {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _style = style;
        _showsGrid = style == CGXGridStyleImages;
        _flat = [[NSMutableArray alloc] init];
        self.title = title;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _table.delegate = nil; _table.dataSource = nil; _search.delegate = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_table release]; [_header release]; [_search release]; [_segments release]; [_emptyView release]; [_flat release]; [_shown release]; [_footerText release]; [_footerActionTitle release];
    [_sections release]; [_searchPlaceholder release]; [_segmentTitles release]; [_emptyTitle release]; [_emptyText release]; [_emptyGlyph release];
    [super dealloc];
}

- (void)loadView {
    _table = [[UITableView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame style:[self isRoll] ? UITableViewStylePlain : UITableViewStyleGrouped];
    _table.dataSource = self; _table.delegate = self;
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = _table;
    [self themeChanged];
    [self rebuildHeader];
}

- (BOOL)isRoll { return _style == CGXGridStyleImages; }
- (void)themeChanged {
    if (!_table) return;
    if ([self isRoll]) {
        _table.backgroundView = nil;
        _table.backgroundColor = [CGXTheme paperBackgroundColor];
        _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    } else [CGXTheme styleGroupedTableView:_table];
    [self reloadData];
}
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(checkNearEnd) object:nil]; }
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; if ([self isRoll]) { _endNotifiedHeight = -1; [self checkNearEnd]; } }
- (void)viewWillLayoutSubviews { [super viewWillLayoutSubviews]; [self flushReload]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if ([self isRoll] && _table.bounds.size.width != _rollWidth) [self reloadData]; // rotation: a new number of columns
}
- (NSUInteger)perRow { return !_showsGrid ? 1 : ([self isRoll] ? _columns : 3); }

- (void)rebuildHeader {
    if (!_table) return;
    CGFloat w = _table.bounds.size.width, y = 0;
    [_header release];
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 0)];
    if (_searchPlaceholder) {
        if (!_search) { _search = [[UISearchBar alloc] initWithFrame:CGRectZero]; _search.delegate = self; }
        _search.placeholder = _searchPlaceholder;
        _search.frame = CGRectMake(0, 0, w, 44);
        _search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_header addSubview:_search];
        y = 44;
    }
    if (_segmentTitles.count) {
        if (!_segments) { _segments = [[CGXSegmentedControl alloc] initWithItems:_segmentTitles style:CGXSegmentedLight]; [_segments addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged]; }
        _segments.items = _segmentTitles;
        _segments.selectedSegmentIndex = _selectedSegment;
        _segments.frame = CGRectMake(9, y + 12, w - 18, 31);
        _segments.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_header addSubview:_segments];
        y += 12 + 31;
    }
    _header.frame = CGRectMake(0, 0, w, y + (y ? 0 : 1));
    _table.tableHeaderView = _header;
}

- (NSUInteger)itemCount { NSUInteger n = 0; for (CGXGridSection *s in _sections) n += s.items.count; return n; }

// A screen's render sets sections, empty texts and footer one after another; each used to
// rebuild the whole table (and the empty state, measuring its text). They now mark the
// table dirty and it reloads once: before the table's next layout (so nothing stale is
// drawn), at the end of this run-loop pass at the latest, or as soon as someone reads the
// table (-tableView, -visibleItems). -reloadData itself still reloads at once.
- (void)setNeedsReload {
    if (!_table || _reloadPending) return;
    _reloadPending = YES;
    [_table setNeedsLayout];
    [self performSelector:@selector(flushReload) withObject:nil afterDelay:0 inModes:[NSArray arrayWithObject:NSRunLoopCommonModes]];
}
- (void)flushReload { if (_reloadPending) [self reloadData]; }
- (UITableView *)tableView { [self flushReload]; return _table; }

- (void)reloadData {
    if (!_table) return;
    if (_reloadPending) { _reloadPending = NO; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(flushReload) object:nil]; }
    if ([self isRoll]) { _rollWidth = _table.bounds.size.width; CGXRollMetrics(_rollWidth, &_columns, &_side); }
    [_shown release]; _shown = [_sections copy];
    if ([self isRoll] && _loadingMore && [self itemCount] == 0) {
        NSMutableArray *grey = [NSMutableArray array];
        for (NSUInteger i = 0; i < 2 * _columns; i++) { CGXGridItem *g = [[[CGXGridItem alloc] init] autorelease]; g.userInfo = CGXRollSkeleton; g.photoPlaceholder = YES; [grey addObject:g]; }
        [_shown release]; _shown = [[NSArray alloc] initWithObjects:[CGXGridSection sectionWithTitle:nil items:grey], nil];
    }
    [_flat removeAllObjects];
    for (CGXGridSection *s in _shown) [_flat addObjectsFromArray:s.items];
    BOOL empty = [self itemCount] == 0 && !([self isRoll] && _loadingMore) && (_emptyTitle.length || _emptyText.length);
    [_emptyView removeFromSuperview]; [_emptyView release]; _emptyView = nil;
    if (empty) {
        _emptyView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, _table.bounds.size.width, 200)];
        CGFloat y = 40;
        if (_emptyGlyph) { UIImageView *t = [[[UIImageView alloc] initWithImage:[CGXGlyph tileNamed:_emptyGlyph color:CGXTileGray size:57]] autorelease]; t.frame = CGRectMake(round((_emptyView.bounds.size.width - 57) / 2), y, 57, 57); [_emptyView addSubview:t]; y += 70; }
        for (int i = 0; i < 2; i++) {
            NSString *txt = i ? _emptyText : _emptyTitle;
            if (!txt.length) continue;
            UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
            l.backgroundColor = [UIColor clearColor];
            l.font = i ? [UIFont systemFontOfSize:14] : [UIFont boldSystemFontOfSize:17];
            l.textColor = i ? [CGXTheme noteTextColor] : [CGXTheme engravedTextColor];
            l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset];
            l.textAlignment = NSTextAlignmentCenter;
            CGXLabelSetText(l, txt);
            CGFloat h = CGXMeasureText(txt, l.font, _emptyView.bounds.size.width - 60).height;
            l.frame = CGRectMake(30, y, _emptyView.bounds.size.width - 60, h);
            [_emptyView addSubview:l];
            y += h + 6;
        }
        _emptyView.frame = CGRectMake(0, 0, _table.bounds.size.width, y + 20);
        _emptyView.isAccessibilityElement = YES;
        _emptyView.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", _emptyTitle ? _emptyTitle : @"", _emptyText ? _emptyText : @""];
    }
    _table.tableFooterView = _emptyView ? _emptyView : ([self isRoll] ? [self rollFooter] : nil);
    [_table reloadData];
    if ([self isRoll]) { _endNotifiedHeight = -1; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(checkNearEnd) object:nil]; [self performSelector:@selector(checkNearEnd) withObject:nil afterDelay:0]; }
}

// Under the grid: the spinner while more is loading, the count or an error, a button.
- (UIView *)rollFooter {
    CGFloat w = _table.bounds.size.width, y = 8;
    UIView *f = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 0)] autorelease];
    f.backgroundColor = [UIColor clearColor];
    if (_loadingMore) {
        UIActivityIndicatorView *spin = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:[CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray] autorelease];
        spin.center = CGPointMake(round(w / 2), y + 14);
        spin.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        spin.accessibilityLabel = CGXKitL(@"Loading…");
        [spin startAnimating];
        [f addSubview:spin];
        y += 36;
    }
    if (_footerText.length) {
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.font = [UIFont systemFontOfSize:17];
        l.textColor = [CGXTheme secondaryInkColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.numberOfLines = 0;
        CGXLabelSetText(l, _footerText);
        CGFloat h = CGXMeasureText(_footerText, l.font, w - 40).height;
        l.frame = CGRectMake(20, y + 4, w - 40, h);
        l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [f addSubview:l];
        y += h + 12;
    }
    if (_footerActionTitle.length) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        [b setTitle:_footerActionTitle forState:UIControlStateNormal];
        [b setTitleColor:[CGXTheme linkColor] forState:UIControlStateNormal];
        [b setTitleColor:[[CGXTheme linkColor] colorWithAlphaComponent:.4] forState:UIControlStateHighlighted];
        CGFloat bw = MIN(w - 40, ceil([_footerActionTitle sizeWithFont:b.titleLabel.font].width) + 40);
        b.frame = CGRectMake(round((w - bw) / 2), y, bw, 36);
        b.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
        [b addTarget:self action:@selector(footerAction) forControlEvents:UIControlEventTouchUpInside];
        [f addSubview:b];
        y += 40;
    }
    f.frame = CGRectMake(0, 0, w, y + 12);
    return f;
}
- (void)footerAction { if ([_delegate respondsToSelector:@selector(gridDidTapFooterAction:)]) [_delegate gridDidTapFooterAction:self]; }
// Only while on screen: the delayed call can outlive the screen's owner (its delegate).
- (void)checkNearEnd {
    if (![self isRoll] || !_table || !_table.window || ![self itemCount] || ![_delegate respondsToSelector:@selector(gridDidScrollNearEnd:)]) return;
    CGFloat height = _table.contentSize.height, bottom = _table.contentOffset.y + _table.bounds.size.height;
    if (height - bottom > _table.bounds.size.height || height == _endNotifiedHeight) return;
    _endNotifiedHeight = height;
    [_delegate gridDidScrollNearEnd:self];
}

- (void)setSections:(NSArray *)s { [_sections release]; _sections = [s copy]; [self setNeedsReload]; }
- (void)setShowsGrid:(BOOL)g { _showsGrid = g; [self reloadData]; } // at once: -perRow changes the row count the table holds
- (void)setSearchPlaceholder:(NSString *)p { [_searchPlaceholder release]; _searchPlaceholder = [p copy]; [self rebuildHeader]; }
- (void)setSegmentTitles:(NSArray *)t { [_segmentTitles release]; _segmentTitles = [t copy]; [self rebuildHeader]; }
- (void)setSelectedSegment:(NSInteger)i { _selectedSegment = i; _segments.selectedSegmentIndex = i; }
- (void)setEmptyTitle:(NSString *)t { [_emptyTitle release]; _emptyTitle = [t copy]; [self setNeedsReload]; }
- (void)setEmptyText:(NSString *)t { [_emptyText release]; _emptyText = [t copy]; [self setNeedsReload]; }
- (void)setEmptyGlyph:(NSString *)t { [_emptyGlyph release]; _emptyGlyph = [t copy]; [self setNeedsReload]; }
- (void)setLoadingMore:(BOOL)l { if (l == _loadingMore) return; _loadingMore = l; [self setNeedsReload]; }
- (void)setFooterText:(NSString *)t { if (t == _footerText || [t isEqualToString:_footerText]) return; [_footerText release]; _footerText = [t copy]; [self setNeedsReload]; }
- (void)setFooterActionTitle:(NSString *)t { if (t == _footerActionTitle || [t isEqualToString:_footerActionTitle]) return; [_footerActionTitle release]; _footerActionTitle = [t copy]; [self setNeedsReload]; }

- (void)segmentChanged { _selectedSegment = _segments.selectedSegmentIndex; if ([_delegate respondsToSelector:@selector(grid:didSelectSegment:)]) [_delegate grid:self didSelectSegment:_selectedSegment]; }
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text { if ([_delegate respondsToSelector:@selector(grid:searchTextDidChange:)]) [_delegate grid:self searchTextDidChange:text]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; if ([_delegate respondsToSelector:@selector(grid:searchDidSubmit:)]) [_delegate grid:self searchDidSubmit:bar.text ?: @""]; }
- (void)scrollViewWillBeginDragging:(UIScrollView *)s { [_search resignFirstResponder]; }
- (void)visibleItemsChanged { if ([_delegate respondsToSelector:@selector(gridVisibleItemsDidChange:)]) [_delegate gridVisibleItemsDidChange:self]; }
- (void)scrollViewDidEndDragging:(UIScrollView *)s willDecelerate:(BOOL)d { if (!d) [self visibleItemsChanged]; }
- (void)scrollViewDidEndDecelerating:(UIScrollView *)s { [self visibleItemsChanged]; }
- (void)scrollViewDidScrollToTop:(UIScrollView *)s { [self visibleItemsChanged]; }
- (void)scrollViewDidScroll:(UIScrollView *)s { if ([self isRoll]) [self checkNearEnd]; }
- (NSArray *)visibleItems {
    [self flushReload];
    NSMutableArray *out = [NSMutableArray array];
    NSArray *paths = [_table indexPathsForVisibleRows];
    if (!paths.count) return out;
    NSMutableArray *all = [NSMutableArray arrayWithArray:paths];
    NSIndexPath *last = [paths lastObject];
    NSInteger extra = _showsGrid ? 1 : 3, rows = [self tableView:_table numberOfRowsInSection:last.section];
    NSUInteger per = [self perRow];
    for (NSInteger r = last.row + 1; r < rows && r <= last.row + extra; r++) [all addObject:[NSIndexPath indexPathForRow:r inSection:last.section]];
    for (NSIndexPath *ip in all) {
        if (ip.section >= (NSInteger)_shown.count) continue;
        NSArray *items = [self sectionAt:ip.section].items;
        NSUInteger from = (NSUInteger)ip.row * per, n = per;
        for (NSUInteger i = from; i < MIN(items.count, from + n); i++) [out addObject:[items objectAtIndex:i]];
    }
    return out;
}

#pragma mark - Table

- (CGXGridSection *)sectionAt:(NSInteger)i { return [_shown objectAtIndex:(NSUInteger)i]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return (NSInteger)_shown.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {
    NSUInteger n = [self sectionAt:s].items.count, per = [self perRow];
    return (NSInteger)((n + per - 1) / per);
}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {
    if (_showsGrid && [self isRoll]) return _side + CGXRollGap;
    if (_showsGrid) return CGXGridCellSide + CGXGridGap;
    CGXGridItem *it = [[self sectionAt:ip.section].items objectAtIndex:(NSUInteger)ip.row];
    if (_style == CGXGridStyleGPT) {
        CGFloat h = 10 + 20 + CGXMeasureText(it.subtitle, [UIFont systemFontOfSize:13], t.bounds.size.width - 20 - 62 - 30).height + (it.detail.length ? 16 : 0) + 10;
        return MAX(64, h);
    }
    return it.subtitle.length ? 54 : 44;
}
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    NSString *title = [self sectionAt:s].title;
    return title.length ? [CGXTheme groupedHeaderViewWithTitle:title width:t.bounds.size.width] : nil;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { if ([self isRoll]) return 0; return [self sectionAt:s].title.length ? 44 : (s == 0 ? 10 : 6); }
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s { return [self isRoll] ? nil : [self sectionAt:s].footer; }

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    CGXGridSection *sec = [self sectionAt:ip.section];
    if (_showsGrid && [self isRoll]) {
        CGXRollRowCell *c = (CGXRollRowCell *)[t dequeueReusableCellWithIdentifier:@"roll"];
        if (!c) c = [[[CGXRollRowCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"roll"] autorelease];
        c->target = self; c->columns = _columns; c->side = _side;
        NSUInteger from = (NSUInteger)ip.row * _columns, n = MIN(_columns, sec.items.count - from);
        NSArray *row = [sec.items subarrayWithRange:NSMakeRange(from, n)];
        [c configure:row tags:(NSInteger)[_flat indexOfObjectIdenticalTo:[row objectAtIndex:0]]];
        return c;
    }
    if (_showsGrid) {
        CGXGridRowCell *c = (CGXGridRowCell *)[t dequeueReusableCellWithIdentifier:@"grid"];
        if (!c) c = [[[CGXGridRowCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"grid"] autorelease];
        c->target = self;
        NSUInteger from = (NSUInteger)ip.row * 3, n = MIN((NSUInteger)3, sec.items.count - from);
        NSArray *row = [sec.items subarrayWithRange:NSMakeRange(from, n)];
        [c configure:row tags:(NSInteger)[_flat indexOfObjectIdenticalTo:[row objectAtIndex:0]]];
        return c;
    }
    CGXGridItem *it = [sec.items objectAtIndex:(NSUInteger)ip.row];
    NSString *rid = _style == CGXGridStyleGPT ? @"gpt" : @"row";
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:rid];
    if (!c) c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:rid] autorelease];
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:ip.row count:(NSInteger)sec.items.count]];
    c.textLabel.text = it.title;
    c.textLabel.font = [UIFont boldSystemFontOfSize:_style == CGXGridStyleGPT ? 16 : 15];
    c.detailTextLabel.font = [UIFont systemFontOfSize:13];
    c.detailTextLabel.textColor = [CGXTheme secondaryInkColor];
    NSString *sub = it.subtitle;
    if (it.detail.length) sub = sub.length ? [NSString stringWithFormat:@"%@\n%@", sub, it.detail] : it.detail;
    c.detailTextLabel.numberOfLines = _style == CGXGridStyleGPT ? 0 : 1;
    if (_style == CGXGridStyleGPT) CGXLabelSetText(c.detailTextLabel, sub); else { c.detailTextLabel.attributedText = nil; c.detailTextLabel.text = sub; }
    CGFloat side = _style == CGXGridStyleGPT ? 40 : 29;
    if (it.image && !it.fileIcon) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), NO, 0);
        CGPathRef p = CGXCreateRoundedRectPath(CGRectMake(0, 0, side, side), 5);
        CGContextAddPath(UIGraphicsGetCurrentContext(), p); CGContextClip(UIGraphicsGetCurrentContext()); CGPathRelease(p);
        CGSize s = it.image.size; CGFloat k = MAX(side / MAX(1, s.width), side / MAX(1, s.height));
        [it.image drawInRect:CGRectMake((side - s.width * k) / 2, (side - s.height * k) / 2, s.width * k, s.height * k)];
        c.imageView.image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    } else if (it.fileIcon) c.imageView.image = [CGXFileIcon iconForFileName:it.title glyph:it.glyph photo:it.image size:CGSizeMake(side, side) failed:NO];
    else c.imageView.image = it.glyph ? [CGXGlyph tileNamed:it.glyph color:it.tile size:side] : nil;
    c.accessoryType = it.showsDisclosure || _style == CGXGridStyleGPT ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    if (it.value.length) {
        UILabel *v = [[[UILabel alloc] initWithFrame:CGRectMake(0, 0, 60, 20)] autorelease];
        v.backgroundColor = [UIColor clearColor]; v.font = [UIFont systemFontOfSize:15]; v.textColor = CGXHex(0x3c6f57); v.textAlignment = NSTextAlignmentRight; v.text = it.value;
        c.accessoryView = v;
    } else c.accessoryView = nil;
    c.accessibilityLabel = [NSString stringWithFormat:@"%@%@", it.title ? it.title : @"", sub.length ? [@", " stringByAppendingString:sub] : @""];
    return c;
}

- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [t deselectRowAtIndexPath:ip animated:YES];
    if (_showsGrid) return;
    CGXGridItem *it = [[self sectionAt:ip.section].items objectAtIndex:(NSUInteger)ip.row];
    if ([_delegate respondsToSelector:@selector(grid:didSelectItem:)]) [_delegate grid:self didSelectItem:it];
}

- (void)thumbTapped:(UIControl *)b {
    if (b.tag < 0 || b.tag >= (NSInteger)_flat.count) return;
    if ([_delegate respondsToSelector:@selector(grid:didSelectItem:)]) [_delegate grid:self didSelectItem:[_flat objectAtIndex:(NSUInteger)b.tag]];
}
@end
