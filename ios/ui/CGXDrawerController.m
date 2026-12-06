#import "CGXDrawerController.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

static UIColor *CGXDrawerInk(void) { return [CGXTheme isDark] ? CGXHex(0xececee) : CGXHex(0xe6f2ec); }
static UIColor *CGXDrawerDim(CGFloat a) { return [CGXTheme isDark] ? CGXHexA(0xececf0, a) : CGXHexA(0xe6f2ec, a); }
static UIColor *CGXDrawerGlyphTint(void) { return [CGXTheme isDark] ? CGXHex(0xc4c5c9) : CGXHex(0xcfe7da); }

@implementation CGXDrawerItem
@synthesize title = _title, glyph = _glyph, count = _count, dotColor = _dotColor, style = _style, current = _current, busy = _busy, userInfo = _userInfo, actionsAvailable = _actionsAvailable, accessibilityIdentifier = _accessibilityIdentifier;
+ (id)itemWithTitle:(NSString *)title glyph:(NSString *)glyph style:(CGXDrawerRowStyle)style {
    CGXDrawerItem *i = [[[self alloc] init] autorelease];
    i.title = title; i.glyph = glyph; i.style = style;
    return i;
}
- (void)dealloc { [_title release]; [_glyph release]; [_count release]; [_dotColor release]; [_userInfo release]; [_accessibilityIdentifier release]; [super dealloc]; }
@end

@implementation CGXDrawerSection
@synthesize title = _title, items = _items, emptyText = _emptyText;
+ (id)sectionWithTitle:(NSString *)title items:(NSArray *)items {
    CGXDrawerSection *s = [[[self alloc] init] autorelease];
    s.title = title; s.items = items;
    return s;
}
- (void)dealloc { [_title release]; [_items release]; [_emptyText release]; [super dealloc]; }
@end

#pragma mark - Row backgrounds

typedef enum { CGXRowBgNormal, CGXRowBgPressed, CGXRowBgCurrent } CGXRowBg;

@interface CGXDrawerRowBackground : UIImageView { @public CGXRowBg _kind; BOOL _dark; }
- (void)setKind:(CGXRowBg)kind;
@end
@implementation CGXDrawerRowBackground
+ (UIImage *)imageForKind:(CGXRowBg)kind dark:(BOOL)dark {
    NSString *key = [NSString stringWithFormat:@"drawer-row-%d-%d", kind, dark];
    return [CGXTheme imageForKey:key size:CGSizeMake(4, 44) capInsets:UIEdgeInsetsMake(5, 1, 2, 1) drawing:^(CGContextRef ctx, CGRect b) {
        if (kind == CGXRowBgPressed) CGXDrawVerticalGradient(ctx, b, [NSArray arrayWithObjects:CGXHex(0x3a8a63), CGXHex(0x1d6a45), nil], nil);
        if (kind == CGXRowBgCurrent) {
            CGContextSetFillColorWithColor(ctx, CGXHexA(0, dark ? .38 : .25).CGColor); CGContextFillRect(ctx, b);
            CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, b.size.width, 4), [NSArray arrayWithObjects:CGXHexA(0, dark ? .5 : .35), CGXHexA(0, 0), nil], nil);
        }
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, kind == CGXRowBgPressed ? .2 : (dark ? .055 : .07)).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, dark ? .55 : .35).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, b.size.height - 1, b.size.width, 1));
    }];
}
- (id)initWithKind:(CGXRowBg)k {
    BOOL d = [CGXTheme isDark];
    if ((self = [super initWithImage:[CGXDrawerRowBackground imageForKind:k dark:d]])) {
        _kind = k; _dark = d; self.frame = CGRectMake(0, 0, CGXIsPad() ? 320 : 270, 44);
    }
    return self;
}
- (void)setKind:(CGXRowBg)kind {
    BOOL d = [CGXTheme isDark];
    if (kind == _kind && d == _dark) return;
    _kind = kind; _dark = d;
    self.image = [CGXDrawerRowBackground imageForKind:kind dark:d];
}
@end

@interface CGXDrawerCell : UITableViewCell { @public UILabel *_count; UIImageView *_glyph; UIView *_dot; UIActivityIndicatorView *_spin; CGXDrawerItem *_item; }
@end
@implementation CGXDrawerCell
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:rid])) {
        self.backgroundView = [[[CGXDrawerRowBackground alloc] initWithKind:CGXRowBgNormal] autorelease];
        self.selectedBackgroundView = [[[CGXDrawerRowBackground alloc] initWithKind:CGXRowBgPressed] autorelease];
        self.textLabel.backgroundColor = [UIColor clearColor];
        self.textLabel.textColor = CGXDrawerInk();
        self.textLabel.highlightedTextColor = [UIColor whiteColor];
        self.textLabel.shadowColor = CGXHexA(0, .6);
        self.textLabel.shadowOffset = CGSizeMake(0, -1);
        _glyph = [[UIImageView alloc] initWithFrame:CGRectZero];
        _glyph.alpha = .85;
        [self.contentView addSubview:_glyph];
        _count = [[UILabel alloc] initWithFrame:CGRectZero];
        _count.backgroundColor = [UIColor clearColor];
        _count.font = [UIFont systemFontOfSize:12];
        _count.textColor = CGXDrawerDim(.55);
        _count.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_count];
        _dot = [[UIView alloc] initWithFrame:CGRectMake(20, 16, 12, 12)];
        [self.contentView addSubview:_dot];
        _spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        [self.contentView addSubview:_spin];
    }
    return self;
}
- (void)dealloc { [_count release]; [_glyph release]; [_dot release]; [_spin release]; [_item release]; [super dealloc]; }

- (void)setItem:(CGXDrawerItem *)item {
    [_item release]; _item = [item retain];
    CGXDrawerRowStyle s = item.style;
    self.textLabel.text = item.title;
    self.textLabel.font = s == CGXDrawerRowNav ? [UIFont boldSystemFontOfSize:16] : (s == CGXDrawerRowMore ? [UIFont boldSystemFontOfSize:14] : [UIFont systemFontOfSize:15]);
    self.textLabel.textColor = s == CGXDrawerRowMore ? CGXDrawerDim(.55) : CGXDrawerInk();
    self.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _count.textColor = CGXDrawerDim(.55);
    CGFloat gs = s == CGXDrawerRowChat ? 16 : 20;
    _glyph.image = item.glyph ? [CGXGlyph imageNamed:item.glyph size:gs color:CGXDrawerGlyphTint()] : nil;
    _glyph.hidden = item.glyph == nil;
    _count.text = item.count;
    _dot.hidden = !(s == CGXDrawerRowSub && item.dotColor && !item.glyph);
    _dot.backgroundColor = item.dotColor;
    if (item.busy) [_spin startAnimating]; else [_spin stopAnimating];
    _spin.hidden = !item.busy;
    [(CGXDrawerRowBackground *)self.backgroundView setKind:item.current ? CGXRowBgCurrent : CGXRowBgNormal];
    [(CGXDrawerRowBackground *)self.selectedBackgroundView setKind:CGXRowBgPressed];
    self.accessibilityLabel = item.count.length ? [NSString stringWithFormat:@"%@, %@", item.title, item.count] : item.title;
    self.accessibilityIdentifier = item.accessibilityIdentifier;
    self.accessibilityTraits = item.current ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    self.accessibilityHint = item.actionsAvailable ? CGXKitL(@"Double-tap and hold for chat actions") : nil;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
    CGXDrawerRowStyle s = _item.style;
    CGFloat left = 14;
    if (s == CGXDrawerRowNav || s == CGXDrawerRowSub) left = 46;
    if (s == CGXDrawerRowChat && _item.glyph) left = 36;
    if (s == CGXDrawerRowMore && _item.busy) left = 14 + 20 + 6;
    if (s == CGXDrawerRowChat) _glyph.frame = CGRectMake(12, 14, 16, 16);
    else _glyph.frame = CGRectMake(13, 11, 20, 20);
    _spin.center = CGPointMake(14 + 10, h / 2);
    CGFloat cw = _count.text.length ? ceil([_count.text sizeWithFont:_count.font].width) + 8 : 0;
    _count.frame = CGRectMake(w - 12 - cw, 0, cw, h);
    self.textLabel.frame = CGRectMake(left, 0, w - left - 12 - cw, h);
}
@end

#pragma mark - Headers and footer

@interface CGXDrawerHeader : UIImageView { @public UILabel *_label; }
@end
@implementation CGXDrawerHeader
- (id)initWithTitle:(NSString *)title {
    CGFloat w = CGXIsPad() ? 320 : 270;
    if ((self = [super initWithImage:[CGXDrawerHeader backgroundImage]])) {
        self.frame = CGRectMake(0, 0, w, 24);
        self.userInteractionEnabled = YES;
        _label = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, w - 28, 24)];
        _label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _label.backgroundColor = [UIColor clearColor];
        NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:11], NSFontAttributeName, CGXDrawerDim([CGXTheme isDark] ? .5 : .65), NSForegroundColorAttributeName, [NSNumber numberWithFloat:1], NSKernAttributeName, nil];
        _label.attributedText = [[[NSAttributedString alloc] initWithString:[title uppercaseString] attributes:a] autorelease];
        _label.shadowColor = CGXHexA(0, .6);
        _label.shadowOffset = CGSizeMake(0, -1);
        [self addSubview:_label];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitHeader;
    }
    return self;
}
- (void)dealloc { [_label release]; [super dealloc]; }
+ (UIImage *)backgroundImage {
    BOOL dark = [CGXTheme isDark];
    return [CGXTheme imageForKey:(dark ? @"drawer-header-dark" : @"drawer-header") size:CGSizeMake(270, 24) capInsets:UIEdgeInsetsMake(0, 1, 0, 1) drawing:^(CGContextRef ctx, CGRect b) {
        CGContextSetFillColorWithColor(ctx, [CGXTheme drawerBackgroundColor].CGColor); CGContextFillRect(ctx, b);
        CGXDrawVerticalGradient(ctx, b, [NSArray arrayWithObjects:CGXHexA(0, dark ? .32 : .18), CGXHexA(0, dark ? .48 : .32), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, dark ? .04 : .06).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, dark ? .6 : .45).CGColor); CGContextFillRect(ctx, CGRectMake(0, b.size.height - 1, b.size.width, 1));
    }];
}
@end

@interface CGXDrawerFooter : UIControl { @public UILabel *_avatar, *_name, *_email; UIImageView *_gear; }
- (void)applyAppearance;
@end
@implementation CGXDrawerFooter
+ (UIImage *)avatarImage {
    return [CGXTheme imageForKey:@"drawer-avatar" size:CGSizeMake(34, 35) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGRect c = CGRectMake(1, 1, 32, 32);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, CGXHexA(0, .5).CGColor);
        CGContextSetFillColorWithColor(ctx, CGXHex(0x2b9a62).CGColor); CGContextFillEllipseInRect(ctx, c);
        CGContextRestoreGState(ctx);
        CGContextAddEllipseInRect(ctx, c); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, c, [NSArray arrayWithObjects:CGXHex(0x8bd6ae), CGXHex(0x2b9a62), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .4).CGColor); CGContextFillRect(ctx, CGRectMake(0, 2, 34, 1));
        (void)r;
    }];
}
- (id)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.contentMode = UIViewContentModeRedraw;
        UIImageView *av = [[[UIImageView alloc] initWithImage:[CGXDrawerFooter avatarImage]] autorelease];
        av.frame = CGRectMake(11, 8, 34, 35);
        [self addSubview:av];
        _avatar = [[UILabel alloc] initWithFrame:CGRectMake(12, 9, 32, 32)];
        _avatar.font = [UIFont boldSystemFontOfSize:13];
        _avatar.textAlignment = NSTextAlignmentCenter;
        _name = [[UILabel alloc] initWithFrame:CGRectMake(56, 8, f.size.width - 56 - 38, 19)];
        _name.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _name.font = [UIFont boldSystemFontOfSize:15];
        _name.shadowColor = [UIColor blackColor]; _name.shadowOffset = CGSizeMake(0, -1);
        _email = [[UILabel alloc] initWithFrame:CGRectMake(56, 27, f.size.width - 56 - 38, 15)];
        _email.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        _email.font = [UIFont systemFontOfSize:12];
        for (UILabel *l in [NSArray arrayWithObjects:_avatar, _name, _email, nil]) { l.backgroundColor = [UIColor clearColor]; l.textColor = CGXDrawerInk(); l.userInteractionEnabled = NO; [self addSubview:l]; }
        _avatar.textColor = [UIColor whiteColor];
        _email.textColor = CGXDrawerDim(.6);
        _gear = [[UIImageView alloc] initWithImage:[CGXGlyph imageNamed:@"gear" size:20 color:CGXDrawerGlyphTint()]];
        _gear.frame = CGRectMake(f.size.width - 12 - 20, 15, 20, 20);
        _gear.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        _gear.alpha = .75;
        [self addSubview:_gear];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)dealloc { [_avatar release]; [_name release]; [_email release]; [_gear release]; [super dealloc]; }
- (void)applyAppearance {
    _name.textColor = CGXDrawerInk();
    _email.textColor = CGXDrawerDim(.55);
    _gear.image = [CGXGlyph imageNamed:@"gear" size:20 color:CGXDrawerGlyphTint()];
    [self setNeedsDisplay];
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    BOOL dark = [CGXTheme isDark];
    NSArray *c = self.highlighted
        ? [NSArray arrayWithObjects:CGXHex(0x3a8a63), CGXHex(0x1d6a45), nil]
        : (dark ? [NSArray arrayWithObjects:CGXHex(0x3b3c40), CGXHex(0x1e1f22), nil]
                : [NSArray arrayWithObjects:CGXHex(0x2c5143), CGXHex(0x183a2d), nil]);
    CGXDrawVerticalGradient(ctx, b, c, nil);
    CGContextSetFillColorWithColor(ctx, (dark ? [UIColor blackColor] : CGXHex(0x0a2219)).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, dark ? .1 : .12).CGColor); CGContextFillRect(ctx, CGRectMake(0, 1, b.size.width, 1));
}
@end

#pragma mark - Controller

@interface CGXDrawerController () {
    UISearchBar *_search;
    UITableView *_table;
    CGXDrawerFooter *_footer;
    NSArray *_sections;
    NSString *_searchPlaceholder, *_accountName, *_accountEmail, *_accountInitials;
    NSMutableDictionary *_headers;
}
@end

@implementation CGXDrawerController
@synthesize showsSearch = _showsSearch, delegate = _delegate, tableView = _table;

- (id)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _showsSearch = YES;
        _searchPlaceholder = [CGXKitL(@"Search chats") copy];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyAppearance) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _search.delegate = nil; _table.delegate = nil; _table.dataSource = nil;
    [_search release]; [_table release]; [_footer release];
    [_sections release]; [_headers release]; [_searchPlaceholder release]; [_accountName release]; [_accountEmail release]; [_accountInitials release];
    [super dealloc];
}

- (void)applyAppearance {
    if (!self.isViewLoaded) return;
    self.view.backgroundColor = [CGXTheme drawerBackgroundColor];
    [CGXTheme styleDarkSearchBar:_search];
    [_footer applyAppearance];
    [_headers removeAllObjects];
    [_table reloadData];
}

- (void)loadView {
    CGFloat w = CGXIsPad() ? 320 : 270;
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 460)] autorelease];
    v.backgroundColor = [CGXTheme drawerBackgroundColor];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
    _search = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, w, 44)];
    _search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _search.delegate = self;
    [CGXTheme styleDarkSearchBar:_search];
    [v addSubview:_search];
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.backgroundColor = [UIColor clearColor];
    _table.backgroundView = nil;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = 44;
    _table.dataSource = self;
    _table.delegate = self;
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.scrollsToTop = NO;
    [v addSubview:_table];
    UILongPressGestureRecognizer *press = [[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)] autorelease];
    [_table addGestureRecognizer:press];
    _footer = [[CGXDrawerFooter alloc] initWithFrame:CGRectMake(0, 0, w, 50)];
    _footer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [_footer addTarget:self action:@selector(tapAccount) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:_footer];
    [self applyAccount];
    [self applySearch];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height, top = _showsSearch ? 44 : 0;
    _search.frame = CGRectMake(0, 0, w, 44);
    _table.frame = CGRectMake(0, top, w, h - top - 50);
    _footer.frame = CGRectMake(0, h - 50, w, 50);
}

- (NSArray *)sections { return _sections; }
- (void)setSections:(NSArray *)s { [_sections release]; _sections = [s copy]; if (_headers.count > 24) [_headers removeAllObjects]; [_table reloadData]; }

// A stable key per row: a chat by its ID, a destination by its key, otherwise its title.
// Repeats (a chat both pinned and in its day) get "#n" so each key names one row.
static NSArray *CGXDrawerKeys(NSArray *sections, NSMutableArray *sectionKeys) {
    NSMutableArray *rows = [NSMutableArray array];
    NSMutableDictionary *seen = [NSMutableDictionary dictionary];
    NSString *(^unique)(NSString *) = ^NSString *(NSString *k) {
        NSUInteger n = [[seen objectForKey:k] unsignedIntegerValue];
        [seen setObject:[NSNumber numberWithUnsignedInteger:n + 1] forKey:k];
        return n ? [NSString stringWithFormat:@"%@#%lu", k, (unsigned long)n] : k;
    };
    for (CGXDrawerSection *sec in sections) {
        NSString *sk = unique([@"section:" stringByAppendingString:sec.title.length ? sec.title : @""]);
        [sectionKeys addObject:sk];
        NSMutableArray *keys = [NSMutableArray array];
        if (!sec.items.count) { if (sec.emptyText.length) [keys addObject:unique([@"empty:" stringByAppendingString:sec.emptyText])]; }
        else for (CGXDrawerItem *i in sec.items) {
            id u = i.userInfo; NSString *k;
            if ([u isKindOfClass:[NSDictionary class]] && [[u objectForKey:@"id"] isKindOfClass:[NSString class]]) k = [@"chat:" stringByAppendingString:[u objectForKey:@"id"]];
            else if ([u isKindOfClass:[NSString class]]) k = [@"key:" stringByAppendingString:u];
            else k = [@"title:" stringByAppendingString:i.title ? i.title : @""];
            [keys addObject:unique(k)];
        }
        [rows addObject:keys];
    }
    return rows;
}

// What a row shows: an unchanged row on screen is not configured again.
static BOOL CGXDrawerSame(id a, id b) { return a == b || [a isEqual:b]; }
static BOOL CGXDrawerItemLooksSame(CGXDrawerItem *a, CGXDrawerItem *b) {
    return a.style == b.style && a.current == b.current && a.busy == b.busy && a.actionsAvailable == b.actionsAvailable
        && CGXDrawerSame(a.title, b.title) && CGXDrawerSame(a.glyph, b.glyph) && CGXDrawerSame(a.count, b.count)
        && CGXDrawerSame(a.dotColor, b.dotColor) && CGXDrawerSame(a.accessibilityIdentifier, b.accessibilityIdentifier);
}

// A row's place packed into a CFDictionary value: section << 16 | row, plus one (NULL: not there).
static const void *CGXDrawerPack(NSUInteger s, NSUInteger r) { return (const void *)(uintptr_t)(((s << 16) | r) + 1); }
static NSUInteger CGXDrawerSectionOf(const void *p) { return ((uintptr_t)p - 1) >> 16; }
static NSUInteger CGXDrawerRowOf(const void *p) { return ((uintptr_t)p - 1) & 0xffff; }

// The largest set of rows that keep their relative order (a longest increasing subsequence of
// their old indexes) stays where it is; only the other rows are moved. seq[i] < 0: must move.
static void CGXDrawerStableRows(const NSInteger *seq, NSUInteger n, BOOL *stable) {
    NSUInteger *tails = malloc(sizeof(NSUInteger) * (n + 1)), *prev = malloc(sizeof(NSUInteger) * (n + 1)), len = 0;
    for (NSUInteger i = 0; i < n; i++) {
        stable[i] = NO;
        if (seq[i] < 0) continue;
        NSUInteger lo = 0, hi = len;
        while (lo < hi) { NSUInteger mid = (lo + hi) / 2; if (seq[tails[mid]] < seq[i]) lo = mid + 1; else hi = mid; }
        prev[i] = lo ? tails[lo - 1] : NSNotFound;
        tails[lo] = i;
        if (lo == len) len++;
    }
    for (NSUInteger i = len ? tails[len - 1] : NSNotFound; i != NSNotFound; i = prev[i]) stable[i] = YES;
    free(tails); free(prev);
}

// Above this many inserted, deleted and moved rows and sections one batch costs more than a reload.
#define CGX_DRAWER_MAX_ANIMATED_CHANGES 40

- (void)setSections:(NSArray *)s animated:(BOOL)animated {
    NSArray *old = [[_sections retain] autorelease];
    if (!animated || !_table.window || !old.count || !s.count) { [self setSections:s]; return; }
    NSMutableArray *oldSec = [NSMutableArray array], *newSec = [NSMutableArray array];
    NSArray *oldRows = CGXDrawerKeys(old, oldSec), *newRows = CGXDrawerKeys(s, newSec);
    NSUInteger os = oldSec.count, ns = newSec.count;
    // Sections that stay must keep their order; otherwise a plain reload.
    NSMutableDictionary *newSecAt = [NSMutableDictionary dictionaryWithCapacity:ns];
    for (NSUInteger i = 0; i < ns; i++) [newSecAt setObject:[NSNumber numberWithUnsignedInteger:i] forKey:[newSec objectAtIndex:i]];
    NSInteger *oldToNew = malloc(sizeof(NSInteger) * (os + 1)), *newToOld = malloc(sizeof(NSInteger) * (ns + 1));
    for (NSUInteger i = 0; i < ns; i++) newToOld[i] = -1;
    NSMutableIndexSet *delSec = [NSMutableIndexSet indexSet], *insSec = [NSMutableIndexSet indexSet];
    BOOL ordered = YES; NSInteger lastKept = -1;
    for (NSUInteger i = 0; i < os; i++) {
        NSNumber *n = [newSecAt objectForKey:[oldSec objectAtIndex:i]];
        if (!n) { oldToNew[i] = -1; [delSec addIndex:i]; continue; }
        NSInteger ni = n.integerValue;
        if (ni <= lastKept) ordered = NO;
        lastKept = ni; oldToNew[i] = ni; newToOld[ni] = (NSInteger)i;
        if (((NSArray *)[oldRows objectAtIndex:i]).count >= 0xffff) ordered = NO;
    }
    for (NSUInteger i = 0; i < ns; i++) if (newToOld[i] < 0) [insSec addIndex:i]; else if (((NSArray *)[newRows objectAtIndex:i]).count >= 0xffff) ordered = NO;
    if (!ordered) { free(oldToNew); free(newToOld); [self setSections:s]; return; }
    // Rows in sections that stay: deleted, inserted, and moved only when their order among the rows
    // that stay changed (or they changed section). Unmoved rows follow the inserts and deletes.
    CFMutableDictionaryRef oldAt = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, NULL);
    CFMutableDictionaryRef newAt = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, NULL);
    for (NSUInteger si = 0; si < os; si++) if (oldToNew[si] >= 0) { NSArray *r = [oldRows objectAtIndex:si]; for (NSUInteger ri = 0; ri < r.count; ri++) CFDictionarySetValue(oldAt, [r objectAtIndex:ri], CGXDrawerPack(si, ri)); }
    for (NSUInteger si = 0; si < ns; si++) if (newToOld[si] >= 0) { NSArray *r = [newRows objectAtIndex:si]; for (NSUInteger ri = 0; ri < r.count; ri++) CFDictionarySetValue(newAt, [r objectAtIndex:ri], CGXDrawerPack(si, ri)); }
    NSMutableArray *del = [NSMutableArray array], *ins = [NSMutableArray array], *moves = [NSMutableArray array];
    for (NSUInteger si = 0; si < os; si++) if (oldToNew[si] >= 0) {
        NSArray *r = [oldRows objectAtIndex:si];
        for (NSUInteger ri = 0; ri < r.count; ri++) if (!CFDictionaryGetValue(newAt, [r objectAtIndex:ri])) [del addObject:[NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si]];
    }
    for (NSUInteger si = 0; si < ns; si++) if (newToOld[si] >= 0) {
        NSArray *r = [newRows objectAtIndex:si]; NSUInteger n = r.count;
        NSInteger *seq = malloc(sizeof(NSInteger) * (n + 1)); const void **from = malloc(sizeof(void *) * (n + 1)); BOOL *stable = malloc(n + 1);
        for (NSUInteger ri = 0; ri < n; ri++) {
            const void *p = CFDictionaryGetValue(oldAt, [r objectAtIndex:ri]);
            from[ri] = p;
            if (!p) { seq[ri] = -1; [ins addObject:[NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si]]; }
            else seq[ri] = (NSInteger)CGXDrawerSectionOf(p) == newToOld[si] ? (NSInteger)CGXDrawerRowOf(p) : -1;
        }
        CGXDrawerStableRows(seq, n, stable);
        for (NSUInteger ri = 0; ri < n; ri++) if (from[ri] && !stable[ri])
            [moves addObject:[NSArray arrayWithObjects:[NSIndexPath indexPathForRow:(NSInteger)CGXDrawerRowOf(from[ri]) inSection:(NSInteger)CGXDrawerSectionOf(from[ri])], [NSIndexPath indexPathForRow:(NSInteger)ri inSection:(NSInteger)si], nil]];
        free(seq); free(from); free(stable);
    }
    free(oldToNew); free(newToOld); CFRelease(newAt);
    NSUInteger changes = del.count + ins.count + moves.count + delSec.count + insSec.count;
    [_sections release]; _sections = [s copy];
    if (_headers.count > 24) [_headers removeAllObjects];
    BOOL reloaded = NO;
    if (changes > CGX_DRAWER_MAX_ANIMATED_CHANGES) { [_table reloadData]; reloaded = YES; }
    else if (changes) {
        @try {
            [_table beginUpdates];
            if (delSec.count) [_table deleteSections:delSec withRowAnimation:UITableViewRowAnimationFade];
            if (insSec.count) [_table insertSections:insSec withRowAnimation:UITableViewRowAnimationFade];
            if (del.count) [_table deleteRowsAtIndexPaths:del withRowAnimation:UITableViewRowAnimationFade];
            if (ins.count) [_table insertRowsAtIndexPaths:ins withRowAnimation:UITableViewRowAnimationFade];
            for (NSArray *m in moves) [_table moveRowAtIndexPath:[m objectAtIndex:0] toIndexPath:[m objectAtIndex:1]];
            [_table endUpdates];
        } @catch (NSException *e) { [_table reloadData]; reloaded = YES; }
    }
    // Titles, "current" and the like may have changed in rows that stayed: reconfigure the rows on
    // screen that show something different. Inserted rows were configured as they were created, and
    // an empty-text row's key is its text.
    if (!reloaded) for (NSIndexPath *ip in [_table indexPathsForVisibleRows]) {
        if (ip.section >= (NSInteger)_sections.count) continue;
        NSArray *items = [self sectionAt:ip.section].items;
        if ((NSUInteger)ip.row >= items.count) continue;
        const void *p = CFDictionaryGetValue(oldAt, [[newRows objectAtIndex:(NSUInteger)ip.section] objectAtIndex:(NSUInteger)ip.row]);
        if (!p) continue;
        NSArray *was = [[old objectAtIndex:CGXDrawerSectionOf(p)] items];
        CGXDrawerItem *item = [items objectAtIndex:(NSUInteger)ip.row];
        if (CGXDrawerRowOf(p) < was.count && CGXDrawerItemLooksSame([was objectAtIndex:CGXDrawerRowOf(p)], item)) continue;
        UITableViewCell *c = [_table cellForRowAtIndexPath:ip];
        if ([c isKindOfClass:[CGXDrawerCell class]]) [(CGXDrawerCell *)c setItem:item];
    }
    CFRelease(oldAt);
}
- (void)setShowsSearch:(BOOL)v { _showsSearch = v; [self applySearch]; [self.view setNeedsLayout]; }
- (NSString *)searchPlaceholder { return _searchPlaceholder; }
- (void)setSearchPlaceholder:(NSString *)p { [_searchPlaceholder release]; _searchPlaceholder = [p copy]; [self applySearch]; }
- (void)applySearch { _search.hidden = !_showsSearch; _search.placeholder = _searchPlaceholder; }

#define CGX_ACCOUNT(Get, Set, ivar) - (NSString *)Get { return ivar; } - (void)Set:(NSString *)v { [ivar release]; ivar = [v copy]; [self applyAccount]; }
CGX_ACCOUNT(accountName, setAccountName, _accountName)
CGX_ACCOUNT(accountEmail, setAccountEmail, _accountEmail)
CGX_ACCOUNT(accountInitials, setAccountInitials, _accountInitials)
#undef CGX_ACCOUNT

- (void)applyAccount {
    if (!_footer) return; // set before the view loads: -loadView applies it
    _footer->_avatar.text = _accountInitials;
    _footer->_name.text = _accountName;
    _footer->_email.text = _accountEmail;
    _footer.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"Account and settings, %@"), _accountName ? _accountName : @""];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)_sections.count; }
- (CGXDrawerSection *)sectionAt:(NSInteger)i { return [_sections objectAtIndex:(NSUInteger)i]; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    CGXDrawerSection *sec = [self sectionAt:s];
    return sec.items.count ? (NSInteger)sec.items.count : (sec.emptyText.length ? 1 : 0);
}
- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return [self sectionAt:s].title.length ? 24 : 0; }
- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    NSString *t = [self sectionAt:s].title;
    if (!t.length) return nil;
    if (!_headers) _headers = [[NSMutableDictionary alloc] init];
    NSString *key = [NSString stringWithFormat:@"%ld|%@", (long)s, t];
    CGXDrawerHeader *h = [_headers objectForKey:key];
    if (!h) { h = [[[CGXDrawerHeader alloc] initWithTitle:t] autorelease]; [_headers setObject:h forKey:key]; }
    return h;
}
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    CGXDrawerSection *sec = [self sectionAt:ip.section];
    if (!sec.items.count) return 50;
    return 44;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    CGXDrawerSection *sec = [self sectionAt:ip.section];
    if (!sec.items.count) {
        UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"empty"];
        if (!c) {
            c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"empty"] autorelease];
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            c.backgroundView = [[[UIView alloc] init] autorelease];
            c.textLabel.font = [UIFont systemFontOfSize:14];
            c.textLabel.textColor = CGXDrawerDim(.6);
            c.textLabel.backgroundColor = [UIColor clearColor];
            c.textLabel.shadowColor = CGXHexA(0, .5); c.textLabel.shadowOffset = CGSizeMake(0, -1);
            c.textLabel.numberOfLines = 0;
            c.textLabel.lineBreakMode = NSLineBreakByWordWrapping;
        }
        c.textLabel.text = sec.emptyText;
        return c;
    }
    CGXDrawerCell *c = (CGXDrawerCell *)[tv dequeueReusableCellWithIdentifier:@"row"];
    if (!c) c = [[[CGXDrawerCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"row"] autorelease];
    [c setItem:[sec.items objectAtIndex:(NSUInteger)ip.row]];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    CGXDrawerSection *sec = [self sectionAt:ip.section];
    if (!sec.items.count) return;
    if ([_delegate respondsToSelector:@selector(drawer:didSelectItem:)]) [_delegate drawer:self didSelectItem:[sec.items objectAtIndex:(NSUInteger)ip.row]];
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [_table indexPathForRowAtPoint:[g locationInView:_table]];
    CGXDrawerSection *sec = ip ? [self sectionAt:ip.section] : nil;
    if ((NSUInteger)ip.row >= sec.items.count) return;
    CGXDrawerItem *item = [sec.items objectAtIndex:(NSUInteger)ip.row];
    if (item.actionsAvailable && [_delegate respondsToSelector:@selector(drawer:didLongPressItem:)]) [_delegate drawer:self didLongPressItem:item];
}

#pragma mark - Search and account

- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text {
    if ([_delegate respondsToSelector:@selector(drawer:searchTextDidChange:)]) [_delegate drawer:self searchTextDidChange:text];
}
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }
- (void)tapAccount { if ([_delegate respondsToSelector:@selector(drawerDidTapAccount:)]) [_delegate drawerDidTapAccount:self]; }
@end
