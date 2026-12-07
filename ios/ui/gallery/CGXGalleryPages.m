#import "CGXGalleryPages.h"
#import "CGXFileIcon.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXLampView.h"
#import "CGXButton.h"
#import "CGXTitleView.h"
#import "CGXBannerView.h"
#import "CGXUserMessageView.h"
#import "CGXAnswerCardView.h"
#import "CGXPartPlaceholderView.h"
#import "CGXComposerView.h"
#import "CGXActivitySheet.h"
#import "CGXRevealController.h"
#import "CGXDrawerController.h"
#import "CGXHUD.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

static UIBarButtonItem *CGXGlyphItem(NSString *glyph, id target, SEL action) {
    UIBarButtonItem *i = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:glyph size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:target action:action] autorelease];
    return i;
}

void CGXGalleryHUD(UIView *anyView, NSString *text) {
    UIView *host = anyView.window ? anyView.window : anyView;
    [CGXHUD showText:text kind:CGXHUDDone inView:host seconds:0];
}

void CGXGalleryAlert(NSString *title, NSString *message) {
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:title message:message delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil] autorelease];
    [a show];
}

static UIImage *CGXSampleArt(unsigned top, unsigned bottom) {
    NSString *key = [NSString stringWithFormat:@"art-%06x-%06x", top, bottom];
    return [CGXTheme imageForKey:key size:CGSizeMake(52, 52) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(top), CGXHex(bottom), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .5).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(32, 8, 10, 10));
    }];
}

#pragma mark - Page base

@interface CGXGalleryPage () {
    UIScrollView *_scroll;
    NSMutableArray *_items; // [view, NSNumber height (-1 = dynamic, -2 = note text), inset]
    CGFloat _y, _laidOutWidth;
}
@end

@interface CGXGalleryActivityPage (Items)
+ (NSArray *)scenarioItems;
@end

@implementation CGXGalleryPage
@synthesize scrollView = _scroll;

- (id)init {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _items = [[NSMutableArray alloc] init];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(settingsChanged) name:CGXGalleryScenarioDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(settingsChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(settingsChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillShowNotification object:nil];
        [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillHideNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scroll release]; [_items release];
    [super dealloc];
}

- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme contentBackgroundColor];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.alwaysBounceVertical = YES;
    [v addSubview:_scroll];
    self.view = v;
}

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.navigationController setToolbarHidden:YES animated:animated]; [self rebuild]; }
- (void)settingsChanged { if (self.isViewLoaded) [self rebuild]; }
- (void)build {}

- (void)rebuild {
    self.view.backgroundColor = [CGXTheme contentBackgroundColor];
    for (NSArray *it in _items) [[it objectAtIndex:0] removeFromSuperview];
    [_items removeAllObjects];
    [self build];
    [self relayout];
}

- (CGFloat)width { return self.view.bounds.size.width; }

// Rotation (iPad) and form sheets change the width after -build: lay the items out again.
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    if ([self width] != _laidOutWidth) [self relayout];
}

- (void)relayout {
    CGFloat y = 4, w = [self width];
    for (NSArray *it in _items) {
        UIView *v = [it objectAtIndex:0];
        CGFloat h = [[it objectAtIndex:1] floatValue];
        CGFloat x = [[it objectAtIndex:2] floatValue];
        if (h == -2) h = CGXMeasureText([(UILabel *)v text], [(UILabel *)v font], w - 2 * x).height + 8;
        else if (h < 0) h = [v respondsToSelector:@selector(heightForWidth:)] ? [(id)v heightForWidth:w - 2 * x] : v.frame.size.height;
        v.frame = CGRectMake(x, y, w - 2 * x, h);
        y += h;
    }
    _y = y;
    _laidOutWidth = w;
    _scroll.contentSize = CGSizeMake(w, y + 24);
}

- (void)add:(UIView *)v height:(CGFloat)h inset:(CGFloat)x {
    [_scroll addSubview:v];
    [_items addObject:[NSArray arrayWithObjects:v, [NSNumber numberWithFloat:h], [NSNumber numberWithFloat:x], nil]];
}

- (void)addCaption:(NSString *)caption {
    UIView *wrap = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(20, 17, 280, 21)] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.font = [UIFont boldSystemFontOfSize:16];
    l.textColor = [CGXTheme engravedTextColor];
    l.shadowColor = [CGXTheme engravedShadowColor];
    l.shadowOffset = [CGXTheme engravedShadowOffset];
    l.text = caption;
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [wrap addSubview:l];
    [self add:wrap height:44 inset:0];
}

- (void)addNote:(NSString *)note {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.font = [UIFont systemFontOfSize:13];
    l.textColor = [CGXTheme noteTextColor];
    l.shadowColor = [CGXTheme engravedShadowColor];
    l.shadowOffset = [CGXTheme engravedShadowOffset];
    l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping;
    CGXLabelSetText(l, note);
    [self add:l height:-2 inset:20]; // measured at the page width in -relayout
}

- (void)addView:(UIView *)view { [self add:view height:-1 inset:0]; }
- (void)addView:(UIView *)view height:(CGFloat)height { [self add:view height:height inset:0]; }
- (void)addInsetView:(UIView *)view height:(CGFloat)height { [self add:view height:height inset:10]; }
- (void)addSpace:(CGFloat)space { [self add:[[[UIView alloc] init] autorelease] height:space inset:0]; }

- (void)keyboard:(NSNotification *)n {
    if (!self.isViewLoaded || !self.view.window) return;
    CGRect kb = [self.view convertRect:[[n.userInfo objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat overlap = [n.name isEqualToString:UIKeyboardWillShowNotification] ? MAX(0, CGRectGetMaxY(self.view.bounds) - kb.origin.y) : 0;
    UIEdgeInsets in = _scroll.contentInset;
    in.bottom = overlap;
    _scroll.contentInset = in;
    _scroll.scrollIndicatorInsets = in;
}
@end

#pragma mark - Theme

@implementation CGXGalleryThemePage
- (UIView *)swatches {
    struct { unsigned c; const char *n; } s[] = {
        {0x1d2924, "ink"}, {0x6b7a72, "secondary"}, {0x4b5d55, "header"}, {0x1f8a57, "jade"},
        {0x1c7449, "link"}, {0xa26b00, "warning"}, {0xa3261a, "error"}, {0xc7d2cc, "card border"},
        {0x23935f, "navbar"}, {0x1f8656, "bar button"}, {0x2ea96a, "switch on"}, {0x1e4838, "drawer"}};
    int n = sizeof s / sizeof s[0];
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 3 * 64)] autorelease];
    for (int i = 0; i < n; i++) {
        CGFloat x = 14 + (i % 4) * 74, y = (i / 4) * 64;
        UIView *sw = [[[UIView alloc] initWithFrame:CGRectMake(x + 15, y + 4, 40, 34)] autorelease];
        sw.backgroundColor = CGXHex(s[i].c);
        sw.layer.cornerRadius = 6;
        sw.layer.borderWidth = 1;
        sw.layer.borderColor = CGXHexA(0, .15).CGColor;
        [v addSubview:sw];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(x, y + 40, 70, 22)] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.font = [UIFont systemFontOfSize:9];
        l.textColor = [CGXTheme engravedTextColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.numberOfLines = 2;
        l.text = [NSString stringWithFormat:@"%s\n#%06x", s[i].n, s[i].c];
        [v addSubview:l];
    }
    return v;
}

- (void)build {
    [self addCaption:CGXKitL(@"Palette")];
    [self addView:[self swatches] height:3 * 64];
    [self addCaption:CGXKitL(@"44 pt buttons (CGXButton)")];
    struct { CGXButtonStyle s; NSString *t; } large[] = {
        {CGXButtonStyleLarge, CGXKitL(@"Log in with browser")}, {CGXButtonStyleLargeGreen, CGXKitL(@"Continue")},
        {CGXButtonStyleLargeRed, CGXKitL(@"Delete all chats")}, {CGXButtonStyleLargeDark, CGXKitL(@"Log in")}};
    for (int i = 0; i < 4; i++) {
        [self addInsetView:[CGXButton buttonWithStyle:large[i].s title:large[i].t] height:44];
        [self addSpace:10];
    }
    CGXButton *dis = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Disabled (alpha .5)")];
    dis.enabled = NO;
    [self addInsetView:dis height:44];
    [self addCaption:CGXKitL(@"Pills (App Store 2012)")];
    UIView *row = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 30)] autorelease];
    CGFloat x = 20;
    struct { CGXButtonStyle s; NSString *t; } pills[] = {{CGXButtonStylePill, CGXKitL(@"Copy")}, {CGXButtonStylePillGo, CGXKitL(@"Log in")}, {CGXButtonStylePillRed, CGXKitL(@"Delete")}};
    for (int i = 0; i < 3; i++) {
        CGXButton *p = [CGXButton buttonWithStyle:pills[i].s title:pills[i].t];
        p.frame = CGRectMake(x, 2, p.frame.size.width, 26);
        [row addSubview:p];
        x += p.frame.size.width + 8;
    }
    [self addView:row height:30];
    [self addCaption:CGXKitL(@"Materials")];
    UIView *mat = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 90)] autorelease];
    UIView *dark = [[[UIView alloc] initWithFrame:CGRectMake(160, 0, 150, 90)] autorelease];
    dark.backgroundColor = [CGXTheme linenDarkColor];
    dark.layer.cornerRadius = 8; dark.clipsToBounds = YES;
    [mat addSubview:dark];
    UIImageView *icon57 = [[[UIImageView alloc] initWithImage:[CGXTheme appIconImage:57]] autorelease];
    icon57.frame = CGRectMake(20, 10, 57, 57);
    icon57.layer.cornerRadius = 10; icon57.clipsToBounds = YES;
    [mat addSubview:icon57];
    UIImageView *icon29 = [[[UIImageView alloc] initWithImage:[CGXTheme appIconImage:29]] autorelease];
    icon29.frame = CGRectMake(92, 24, 29, 29);
    icon29.layer.cornerRadius = 6; icon29.clipsToBounds = YES;
    [mat addSubview:icon29];
    UILabel *dl = [[[UILabel alloc] initWithFrame:CGRectInset(dark.bounds, 10, 10)] autorelease];
    dl.backgroundColor = [UIColor clearColor]; dl.numberOfLines = 0;
    dl.font = [UIFont boldSystemFontOfSize:13]; dl.textColor = CGXHex(0xe6f2ec);
    dl.shadowColor = CGXHexA(0, .6); dl.shadowOffset = CGSizeMake(0, -1);
    dl.text = CGXKitL(@"Dark drawer linen");
    [dark addSubview:dl];
    [self addView:mat height:90];
    [self addNote:CGXKitL(@"Page background: light linen (rc-linen-light.png). Without the PNG, components fall back to a solid color.")];
    [self addCaption:CGXKitL(@"Mark without a tile (CGXBrandMark)")];
    UIView *marks = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 96)] autorelease];
    UIView *darkMarks = [[[UIView alloc] initWithFrame:CGRectMake(240, 0, 72, 96)] autorelease];
    darkMarks.backgroundColor = [CGXTheme linenDarkColor];
    darkMarks.layer.cornerRadius = 8; darkMarks.clipsToBounds = YES;
    [marks addSubview:darkMarks];
    struct { CGXBrandMark m; BOOL grey; CGFloat x; NSString *t; } ms[] = {
        {CGXBrandMarkDebossed, NO, 8, CGXKitL(@"Debossed")}, {CGXBrandMarkDebossed, YES, 82, CGXKitL(@"Temporary")},
        {CGXBrandMarkEmbossedEmerald, NO, 160, CGXKitL(@"Emerald")}, {CGXBrandMarkEmbossedWhite, NO, 244, CGXKitL(@"White")}};
    for (int i = 0; i < 4; i++) {
        UIImageView *m = [[[UIImageView alloc] initWithImage:[CGXTheme brandMarkImage:ms[i].m size:64 grey:ms[i].grey]] autorelease];
        m.frame = CGRectMake(ms[i].x, 4, 64, 64);
        m.accessibilityLabel = ms[i].t;
        m.isAccessibilityElement = YES;
        [marks addSubview:m];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(ms[i].x - 6, 72, 76, 16)] autorelease];
        l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont boldSystemFontOfSize:11];
        BOOL onDark = ms[i].m == CGXBrandMarkEmbossedWhite;
        l.textColor = onDark ? CGXHex(0xe6f2ec) : [CGXTheme engravedTextColor];
        l.shadowColor = onDark ? CGXHexA(0, .6) : [CGXTheme engravedShadowColor];
        l.shadowOffset = onDark ? CGSizeMake(0, -1) : [CGXTheme engravedShadowOffset];
        l.text = ms[i].t;
        l.isAccessibilityElement = NO;
        [marks addSubview:l];
    }
    [self addView:marks height:96];
    [self addNote:CGXKitL(@"Debossed mark: the empty chat (light or dark artwork by appearance, grey for a temporary chat). White embossed: welcome and launch on the dark linen; emerald: light backgrounds. The tile (icon) only in small headers.")];
}
@end

#pragma mark - Stock controls (UIAppearance)

@interface CGXGalleryStockPage () <UIActionSheetDelegate>
@end

@implementation CGXGalleryStockPage
- (id)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped]))
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [super dealloc]; }
- (void)appearanceChanged { if (self.isViewLoaded) { [CGXTheme styleGroupedTableView:self.tableView]; [self.tableView reloadData]; } }

- (void)viewDidLoad {
    [super viewDidLoad];
    [CGXTheme styleGroupedTableView:self.tableView];
    self.navigationItem.rightBarButtonItems = [NSArray arrayWithObjects:
        [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nil action:nil] autorelease],
        CGXGlyphItem(@"compose", nil, nil), nil];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.toolbarItems = [NSArray arrayWithObjects:
        CGXGlyphItem(@"share", nil, nil),
        [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease],
        [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Translate") style:UIBarButtonItemStyleBordered target:nil action:nil] autorelease],
        [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease],
        CGXGlyphItem(@"trash", nil, nil), nil];
    [self.navigationController setToolbarHidden:NO animated:animated];
}
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [self.navigationController setToolbarHidden:YES animated:animated]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return 4; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return s == 0 ? 2 : (s == 1 ? 4 : 3); }
- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    NSArray *t = [NSArray arrayWithObjects:@"UISwitch", CGXKitL(@"Cells and selection"), @"UISegmentedControl · UIProgressView · UISlider", CGXKitL(@"System sheets and alerts"), nil];
    return [CGXTheme groupedHeaderViewWithTitle:[t objectAtIndex:(NSUInteger)s] width:tv.bounds.size.width];
}
- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return 44; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil] autorelease];
    NSInteger s = ip.section, r = ip.row;
    if (s == 0) {
        c.textLabel.text = r == 0 ? CGXKitL(@"Temporary chat") : CGXKitL(@"Read answers aloud");
        if (r == 0) c.imageView.image = [CGXGlyph imageNamed:@"ghost" size:20 color:[CGXTheme engravedTextColor]];
        UISwitch *sw = [[[UISwitch alloc] init] autorelease];
        sw.on = r == 0;
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (s == 1) {
        NSArray *t = [NSArray arrayWithObjects:CGXKitL(@"Model"), CGXKitL(@"Text size"), CGXKitL(@"Medium"), CGXKitL(@"Log out"), nil];
        c.textLabel.text = [t objectAtIndex:(NSUInteger)r];
        if (r == 0) { c.detailTextLabel.text = @"GPT-5"; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
        if (r == 1) { c.detailTextLabel.text = @"M"; c.accessoryType = UITableViewCellAccessoryDisclosureIndicator; }
        if (r == 2) { c.accessoryView = [CGXTheme checkmarkAccessoryView]; c.accessibilityTraits |= UIAccessibilityTraitSelected; }
        if (r == 3) { c.textLabel.textAlignment = NSTextAlignmentCenter; }
    } else if (s == 2) {
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        if (r == 0) {
            UISegmentedControl *seg = [[[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Light"), CGXKitL(@"Dark"), CGXKitL(@"Auto"), nil]] autorelease];
            seg.segmentedControlStyle = UISegmentedControlStyleBar;
            seg.selectedSegmentIndex = 0;
            seg.frame = CGRectMake(10, 7, 280, 30);
            seg.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [c.contentView addSubview:seg];
        } else if (r == 1) {
            UIProgressView *p = [[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleBar] autorelease];
            p.frame = CGRectMake(14, 18, 270, 9);
            p.progress = .6;
            [c.contentView addSubview:p];
        } else {
            UISlider *sl = [[[UISlider alloc] initWithFrame:CGRectMake(14, 7, 270, 30)] autorelease];
            sl.value = .5;
            [c.contentView addSubview:sl];
        }
    } else {
        NSArray *t = [NSArray arrayWithObjects:@"UIAlertView", @"UIActionSheet", @"UIActivityIndicatorView", nil];
        c.textLabel.text = [t objectAtIndex:(NSUInteger)r];
        if (r == 2) {
            UIActivityIndicatorView *ai = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray] autorelease];
            [ai startAnimating];
            c.accessoryView = ai;
        }
    }
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:r count:[self tableView:tv numberOfRowsInSection:s]]];
    if (s == 1 && r == 3) c.textLabel.textColor = CGXHex(0xc42515);
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section != 3) return;
    if (ip.row == 0) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Replace attachment?") message:CGXKitL(@"You can attach up to 4 files to a message. Replace the last one?") delegate:nil cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Replace"), nil] autorelease];
        [a show];
    } else if (ip.row == 1) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Chat “Trip plan”") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:CGXKitL(@"Delete chat") otherButtonTitles:CGXKitL(@"Pin"), CGXKitL(@"Rename"), CGXKitL(@"Archive"), nil] autorelease];
        [s showFromToolbar:self.navigationController.toolbar];
    }
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {}
@end

#pragma mark - Title and lamp

@interface CGXGalleryTitlePage () <UIActionSheetDelegate> {
    NSTimer *_timer;
    CGXTitleView *_preparing;
    int _left;
}
@end

@implementation CGXGalleryTitlePage
- (void)dealloc { [_timer invalidate]; [_preparing release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_timer invalidate]; _timer = nil; }

- (UIView *)lampRow:(CGFloat)d {
    UIView *row = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease];
    CGXLampState states[] = {CGXLampOK, CGXLampBusy, CGXLampWarn, CGXLampError, CGXLampInfo, CGXLampOff};
    for (int i = 0; i < 6; i++) {
        CGXLampView *l = [[[CGXLampView alloc] initWithDiameter:d] autorelease];
        l.state = states[i];
        l.center = CGPointMake(35 + i * 50, 12);
        [row addSubview:l];
        UILabel *t = [[[UILabel alloc] initWithFrame:CGRectMake(10 + i * 50, 22, 50, 14)] autorelease];
        t.backgroundColor = [UIColor clearColor];
        t.font = [UIFont boldSystemFontOfSize:10];
        t.textColor = [CGXTheme metaTextColor];
        t.textAlignment = NSTextAlignmentCenter;
        t.text = [NSString stringWithFormat:@"%@ %g", [CGXLampView nameForState:states[i]], d];
        [row addSubview:t];
    }
    return row;
}

- (UINavigationBar *)barWithTitle:(CGXTitleView *)tv variant:(CGXBarVariant)variant {
    UINavigationBar *bar = [[[UINavigationBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease];
    if (variant != CGXBarVariantJade) [CGXTheme styleNavigationBar:bar variant:variant];
    UINavigationItem *item = [[[UINavigationItem alloc] initWithTitle:@""] autorelease];
    tv.variant = variant;
    item.titleView = tv;
    item.leftBarButtonItem = CGXGlyphItem(@"menu", nil, nil);
    item.rightBarButtonItem = CGXGlyphItem(@"compose", nil, nil);
    if (variant != CGXBarVariantJade) {
        item.leftBarButtonItem.tintColor = [CGXTheme barButtonTintForVariant:variant];
        item.rightBarButtonItem.tintColor = [CGXTheme barButtonTintForVariant:variant];
    }
    [bar pushNavigationItem:item animated:NO];
    return bar;
}

- (CGXTitleView *)title:(NSString *)t sub:(NSString *)s lamp:(CGXLampState)l showsLamp:(BOOL)sl caret:(BOOL)c {
    CGXTitleView *tv = [[[CGXTitleView alloc] initWithFrame:CGRectMake(0, 0, [CGXTitleView defaultWidth], 44)] autorelease];
    tv.animatesSubtitleAppearance = YES;
    [tv setTitle:t subtitle:s lamp:l showsLamp:sl caret:c];
    return tv;
}

- (void)build {
    [self addCaption:@"CGXLampView: 9 / 8 / 7 pt"];
    [self addView:[self lampRow:9] height:44];
    [self addView:[self lampRow:8] height:44];
    [self addView:[self lampRow:7] height:44];
    BOOL model = CGXGalleryHas(CGXGalleryCapModelPicker);
    [self addCaption:model ? CGXKitL(@"Ready: model picker") : CGXKitL(@"Ready, without model choice")];
    CGXTitleView *ready = model ? [self title:CGXKitL(@"New chat") sub:@"GPT-5" lamp:CGXLampOK showsLamp:NO caret:YES]
                               : [self title:CGXKitL(@"New chat") sub:CGXKitL(@"Ready to send") lamp:CGXLampOK showsLamp:YES caret:NO];
    if (model) [ready addTarget:self action:@selector(pickModel) forControlEvents:UIControlEventTouchUpInside];
    [self addView:[self barWithTitle:ready variant:CGXBarVariantJade] height:44];
    [self addCaption:CGXKitL(@"Preparing to send (live countdown)")];
    [_preparing release];
    _preparing = [[self title:CGXKitL(@"New chat") sub:@"" lamp:CGXLampBusy showsLamp:YES caret:NO] retain];
    _left = 42;
    [self tick];
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [self addView:[self barWithTitle:_preparing variant:CGXBarVariantJade] height:44];
    [self addCaption:CGXKitL(@"No network")];
    [self addView:[self barWithTitle:[self title:CGXKitL(@"Trip plan") sub:CGXKitL(@"No network") lamp:CGXLampError showsLamp:YES caret:NO] variant:CGXBarVariantJade] height:44];
    [self addCaption:CGXKitL(@"Single line and read-only")];
    [self addView:[self barWithTitle:[self title:CGXKitL(@"Account") sub:nil lamp:CGXLampOff showsLamp:NO caret:NO] variant:CGXBarVariantJade] height:44];
    [self addSpace:8];
    [self addView:[self barWithTitle:[self title:CGXKitL(@"Borscht recipe") sub:CGXKitL(@"Shared conversation · read-only") lamp:CGXLampOff showsLamp:NO caret:NO] variant:CGXBarVariantJade] height:44];
    if (CGXGalleryHas(CGXGalleryCapTemporaryChat)) {
        [self addCaption:CGXKitL(@"Temporary chat: graphite")];
        [self addView:[self barWithTitle:[self title:CGXKitL(@"Temporary chat") sub:@"GPT-5" lamp:CGXLampOK showsLamp:NO caret:YES] variant:CGXBarVariantTemporary] height:44];
    }
    [self addCaption:CGXKitL(@"Dark variant")];
    [self addView:[self barWithTitle:[self title:CGXKitL(@"Image") sub:nil lamp:CGXLampOff showsLamp:NO caret:NO] variant:CGXBarVariantDark] height:44];
    [self addCaption:CGXKitL(@"iPad chat list column: dark jade")];
    [self addView:[self barWithTitle:[self title:CGXKitL(@"Chats") sub:nil lamp:CGXLampOff showsLamp:NO caret:NO] variant:CGXBarVariantSide] height:44];
    [self addNote:CGXKitL(@"Tapping the title with ▾ opens the model picker. iOS 6 takes the status bar tint from the navigation bar.")];
}

- (void)tick {
    if (_left <= 0) {
        BOOL model = CGXGalleryHas(CGXGalleryCapModelPicker);
        [_preparing setTitle:CGXKitL(@"New chat") subtitle:(model ? @"GPT-5" : CGXKitL(@"Ready to send")) lamp:CGXLampOK showsLamp:!model caret:model];
        if (_left < -2) _left = 43;
    } else {
        [_preparing setTitle:CGXKitL(@"New chat") subtitle:[NSString stringWithFormat:CGXKitL(@"Preparing to send… %d s"), _left] lamp:CGXLampBusy showsLamp:YES caret:NO];
    }
    _left--;
}

- (void)pickModel {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Model") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:@"GPT-5", @"GPT-5 Thinking", @"GPT-4o", nil] autorelease];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {}
@end

#pragma mark - Banners

@implementation CGXGalleryBannerPage
- (void)build {
    [self addCaption:CGXKitL(@"warn: session expired")];
    [self addView:[[[CGXBannerView alloc] initWithKind:CGXBannerBusy text:CGXKitL(@"Thinking") actionTitle:CGXKitL(@"Retry")] autorelease]];
    CGXBannerView *b1 = [[[CGXBannerView alloc] initWithKind:CGXBannerWarning text:CGXKitL(@"Session expired. Your draft and chats are safe.") actionTitle:CGXKitL(@"Log in")] autorelease];
    [b1.actionButton addTarget:self action:@selector(signIn) forControlEvents:UIControlEventTouchUpInside];
    [self addView:b1];
    [self addCaption:CGXKitL(@"err: no network")];
    [self addView:[[[CGXBannerView alloc] initWithKind:CGXBannerError text:CGXKitL(@"No internet connection. Your draft is saved.") actionTitle:nil] autorelease]];
    [self addCaption:CGXKitL(@"Long text")];
    [self addView:[[[CGXBannerView alloc] initWithKind:CGXBannerWarning text:CGXKitL(@"The service rate-limited requests. Sending will resume automatically in 2 minutes; your draft is saved.") actionTitle:nil] autorelease]];
    [self addSpace:10];
    [self addView:[[[CGXBannerView alloc] initWithKind:CGXBannerError text:CGXKitL(@"Could not refresh chat history.") actionTitle:CGXKitL(@"Retry")] autorelease]];
}
- (void)signIn { CGXGalleryAlert(CGXKitL(@"Log in"), CGXKitL(@"In the app, this opens the service sign-in page. The showcase never contacts the network.")); }
@end

#pragma mark - User messages

@interface CGXGalleryUserMessagePage () <CGXUserMessageViewDelegate, UIActionSheetDelegate>
@end

@implementation CGXGalleryUserMessagePage
- (CGXUserMessageView *)message:(NSString *)text delivery:(CGXDeliveryState)d meta:(NSString *)meta tint:(CGXBubbleTint)tint {
    CGXUserMessageView *m = [[[CGXUserMessageView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease];
    m.text = text; m.delivery = d; m.metaText = meta; m.tint = tint;
    m.copyMenuEnabled = CGXGalleryHas(CGXGalleryCapHoldMenu);
    m.editMenuEnabled = CGXGalleryHas(CGXGalleryCapEditMessage);
    m.delegate = self;
    return m;
}

- (void)build {
    BOOL retry = CGXGalleryHas(CGXGalleryCapSafeRetry);
    [self addCaption:CGXKitL(@"Sent")];
    [self addView:[self message:CGXKitL(@"Hi! How are you?") delivery:CGXDeliverySent meta:nil tint:CGXBubbleGreen]];
    [self addView:[self message:CGXKitL(@"Please make a weekend trip plan for Kazan: what to see, where to eat, and how to get from the airport.") delivery:CGXDeliverySent meta:nil tint:CGXBubbleGreen]];
    if (CGXGalleryHas(CGXGalleryCapTemporaryChat)) {
        [self addCaption:CGXKitL(@"Temporary chat")];
        [self addView:[self message:CGXKitL(@"This won’t be saved in history.") delivery:CGXDeliverySent meta:nil tint:CGXBubbleGraphite]];
    }
    if (CGXGalleryHas(CGXGalleryCapAttachments)) {
        [self addCaption:CGXKitL(@"Attachments and versions")];
        CGXUserMessageView *att = [self message:CGXKitL(@"What is in these photos?") delivery:CGXDeliverySent meta:nil tint:CGXBubbleGreen];
        att.attachments = [NSArray arrayWithObjects:[CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Photo.jpg") glyph:nil image:CGXSampleArt(0x9cbfae, 0x24453a)],
                           [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Quarterly report.pdf") glyph:@"file" image:nil], nil];
        [self addView:att];
        CGXUserMessageView *only = [self message:nil delivery:CGXDeliverySent meta:nil tint:CGXBubbleGreen];
        only.attachments = [NSArray arrayWithObject:[CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Recording 0:07") glyph:@"voice" image:nil]];
        [self addView:only];
        CGXUserMessageView *ver = [self message:CGXKitL(@"Translate to English, but keep it short") delivery:CGXDeliverySent meta:nil tint:CGXBubbleGreen];
        ver.pagerCount = 2; ver.pagerIndex = 1;
        [self addView:ver];
    }
    [self addCaption:CGXKitL(@"Delivery: honest states")];
    [self addView:[self message:CGXKitL(@"Will send as soon as connected") delivery:CGXDeliveryQueued meta:CGXKitL(@"Waiting for connection — will be sent once") tint:CGXBubbleGreen]];
    [self addView:[self message:CGXKitL(@"How much does the Moon weigh?") delivery:CGXDeliverySending meta:CGXKitL(@"Sending…") tint:CGXBubbleGreen]];
    [self addView:[self message:CGXKitL(@"Translate to English") delivery:CGXDeliveryFailed meta:(retry ? CGXKitL(@"Not sent · tap “!”") : CGXKitL(@"Not sent · text returned to the input field")) tint:CGXBubbleGreen]];
    [self addView:[self message:CGXKitL(@"Remind me about the meeting") delivery:CGXDeliveryUncertain meta:(retry ? CGXKitL(@"Delivery not confirmed · tap “?”") : CGXKitL(@"Delivery not confirmed")) tint:CGXBubbleGreen]];
    [self addView:[self message:CGXKitL(@"Tell a long story") delivery:CGXDeliveryStopped meta:CGXKitL(@"Answer stopped") tint:CGXBubbleGreen]];
    [self addNote:retry ? CGXKitL(@"Hold a bubble: “Copy”, and “Edit” where editing is on. “!” means retry is safe; “?” means connection dropped after tap, check history only.") : CGXKitL(@"Without the hold menu and retry, unsent text returns to the input field.")];
}

- (void)userMessageViewDidTapBadge:(CGXUserMessageView *)view {
    if (!CGXGalleryHas(CGXGalleryCapSafeRetry)) return;
    UIActionSheet *s;
    if (view.delivery == CGXDeliveryUncertain)
        s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Connection dropped after sending. The message may have arrived.") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Check in history"), nil] autorelease];
    else
        s = [[[UIActionSheet alloc] initWithTitle:nil delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:CGXKitL(@"Delete") otherButtonTitles:CGXKitL(@"Send again"), nil] autorelease];
    [s showInView:self.view];
}
- (void)userMessageViewDidRequestEdit:(CGXUserMessageView *)view { CGXGalleryAlert(CGXKitL(@"Edit"), view.text); }
- (void)userMessageViewDidTapPager:(CGXUserMessageView *)view {
    view.pagerIndex = (view.pagerIndex + 1) % view.pagerCount;
    view.text = view.pagerIndex == 0 ? CGXKitL(@"Translate to English") : CGXKitL(@"Translate to English, but keep it short");
    [self relayout];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {}
@end

#pragma mark - Answers

static NSString *kAnswerText(void) { return CGXKitL(@"Kazan in a weekend: on Saturday — the Kremlin, Kul Sharif Mosque, and Bauman Street, and the Kazanka embankment in the evening. On Sunday — the Old Tatar Quarter and the Chak-Chak Museum.\n\nFrom the airport, the Aeroexpress is most convenient: about 25 minutes to the station."); }

@interface CGXGalleryAnswerPage () <CGXAnswerCardViewDelegate, CGXCodeBlockViewDelegate> {
    NSTimer *_stream;
    CGXAnswerCardView *_streaming;
    NSUInteger _shown;
}
@end

@implementation CGXGalleryAnswerPage
- (void)dealloc { [_stream invalidate]; [_streaming release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_stream invalidate]; _stream = nil; }

- (CGXAnswerCardView *)card:(CGXAnswerState)state text:(NSString *)text {
    CGXAnswerCardView *c = [[[CGXAnswerCardView alloc] initWithFrame:CGRectMake(0, 0, 320, 100)] autorelease];
    c.text = text;
    c.state = state;
    c.delegate = self;
    c.copyMenuEnabled = CGXGalleryHas(CGXGalleryCapHoldMenu);
    c.selectMenuEnabled = CGXGalleryHas(CGXGalleryCapHoldMenu);
    c.textMode = CGXGalleryHas(CGXGalleryCapMarkdown) ? CGXAnswerTextMarkdown : CGXAnswerTextPlain;
    c.copyCodeEnabled = CGXGalleryHas(CGXGalleryCapCopyCode);
    c.codeDelegate = self;
    c.showsReasoning = CGXGalleryHas(CGXGalleryCapReasoning);
    NSUInteger actions = 0;
    if (CGXGalleryHas(CGXGalleryCapAnswerActions)) actions |= CGXAnswerActionCopy | CGXAnswerActionRegenerate;
    if (CGXGalleryHas(CGXGalleryCapReadAloud)) actions |= CGXAnswerActionSpeak;
    if (CGXGalleryHas(CGXGalleryCapSharing)) actions |= CGXAnswerActionShare;
    if (CGXGalleryHas(CGXGalleryCapMoreActions)) actions |= CGXAnswerActionMore;
    c.actionBar.actions = actions;
    return c;
}

- (void)build {
    [self addCaption:CGXKitL(@"Completed answer")];
    CGXAnswerCardView *done = [self card:CGXAnswerDone text:kAnswerText()];
    if (CGXGalleryHas(CGXGalleryCapReasoning)) {
        done.reasoningTitle = CGXKitL(@"Thought for 4 s · searched the web");
        done.reasoningSteps = [NSArray arrayWithObjects:CGXKitL(@"Searching for sights in Kazan"), CGXKitL(@"Checking travel time from the airport"), CGXKitL(@"Putting together a two-day plan"), nil];
    }
    if (CGXGalleryHas(CGXGalleryCapWebSearch)) done.actionBar.sourcesCount = 3;
    if (CGXGalleryHas(CGXGalleryCapAnswerActions)) done.actionBar.pagerCount = 2;
    if (CGXGalleryHas(CGXGalleryCapAnswerActions)) done.actionBar.memoryShown = YES; // the answer drew on saved memory
    [self addView:done];
    [self addCaption:CGXGalleryHas(CGXGalleryCapReasoning) ? CGXKitL(@"Thinking: reasoning steps") : CGXKitL(@"Waiting for answer: dots")];
    CGXAnswerCardView *thinking = [self card:CGXAnswerThinking text:nil];
    if (CGXGalleryHas(CGXGalleryCapReasoning)) {
        thinking.reasoningTitle = CGXKitL(@"Thinking");
        thinking.reasoningSteps = [NSArray arrayWithObjects:CGXKitL(@"Analyzing the question"), CGXKitL(@"Searching the web"), nil];
    }
    [self addView:thinking];
    [self addCaption:CGXKitL(@"Writing, then finished (icons appear one by one)")];
    [_streaming release];
    _streaming = [[self card:CGXAnswerStreaming text:@""] retain];
    _shown = 0;
    [self addView:_streaming];
    [_stream invalidate];
    _stream = [NSTimer scheduledTimerWithTimeInterval:.12 target:self selector:@selector(streamTick) userInfo:nil repeats:YES];
    [self addCaption:CGXKitL(@"Interrupted answer")];
    CGXAnswerCardView *cut = [self card:CGXAnswerCut text:CGXKitL(@"Here are the first steps: install Python 3, then create a virtual environment and")];
    cut.continueAvailable = CGXGalleryHas(CGXGalleryCapContinueAnswer);
    [self addView:cut];
    [self addCaption:CGXKitL(@"Answer with an error of its own")];
    CGXAnswerCardView *unknown = [self card:CGXAnswerCut text:@""];
    unknown.cutNoteText = CGXKitL(@"This answer's format is not supported yet. Whether the message was sent is unknown.");
    unknown.cutActionTitle = CGXKitL(@"Check");
    unknown.continueAvailable = YES; // not offered while the note has its own action
    [self addView:unknown];
    [self addCaption:CGXKitL(@"Part not shown in this scenario")];
    CGXAnswerCardView *part = [self card:CGXAnswerDone text:CGXKitL(@"Here is the monthly sales chart:")];
    part.partViews = [NSArray arrayWithObject:[[[CGXPartPlaceholderView alloc] initWithGlyph:@"chart" tile:CGXTileTeal title:CGXKitL(@"Chart") text:nil] autorelease]];
    [self addView:part];
    [self addNote:CGXKitL(@"Hold a card: “Copy | Select Text”. Action bar, as the scenario allows: copy and regenerate, speak and share, “More”.")];
}

- (void)streamTick {
    NSArray *words = [kAnswerText() componentsSeparatedByString:@" "];
    if (_shown >= words.count + 24) _shown = 0;
    _shown++;
    NSUInteger n = MIN(_shown, words.count);
    NSString *t = [[words subarrayWithRange:NSMakeRange(0, n)] componentsJoinedByString:@" "];
    CGFloat before = [_streaming heightForWidth:320];
    _streaming.text = t;
    // The answer finishes (its action icons pop in one by one), rests, and streams again.
    _streaming.state = _shown > words.count ? CGXAnswerDone : CGXAnswerStreaming;
    if ([_streaming heightForWidth:320] != before) [self relayout];
}

- (void)answerCardDidToggleReasoning:(CGXAnswerCardView *)card { [self relayout]; }
- (void)codeBlockViewDidCopy:(CGXCodeBlockView *)view { CGXGalleryHUD(self.view, CGXKitL(@"Code copied")); }
- (void)answerCardDidTapContinue:(CGXAnswerCardView *)card { card.text = kAnswerText(); card.state = CGXAnswerDone; [self relayout]; }
- (void)answerCardDidRequestSelect:(CGXAnswerCardView *)card { CGXGalleryAlert(CGXKitL(@"Select Text"), CGXKitL(@"Opens the answer text selection screen.")); }
- (void)answerCard:(CGXAnswerCardView *)card didSelectAction:(CGXAnswerAction)action {
    switch (action) {
        case CGXAnswerActionPager: card.actionBar.pagerIndex = (card.actionBar.pagerIndex + 1) % card.actionBar.pagerCount; break;
        case CGXAnswerActionSpeak: card.actionBar.speaking = !card.actionBar.speaking; break;
        case CGXAnswerActionCopy: [UIPasteboard generalPasteboard].string = card.text; CGXGalleryHUD(self.view, CGXKitL(@"Copied")); break;
        case CGXAnswerActionMemory: CGXGalleryAlert(CGXKitL(@"Memory used"), CGXKitL(@"Opens the saved memory and past chats this answer used.")); break;
        case CGXAnswerActionSources: CGXGalleryAlert(CGXKitL(@"Sources"), @"kazan.travel, wikipedia.org, aeroexpress.ru"); break;
        default: CGXGalleryAlert(CGXKitL(@"Action"), [NSString stringWithFormat:@"%lu", (unsigned long)action]); break;
    }
}
@end

#pragma mark - Composer

@interface CGXGalleryComposerPage () <CGXComposerViewDelegate, CGXActivitySheetDelegate> {
    NSMutableArray *_composers;
    NSTimer *_dictTimer;
    CGXComposerView *_dictating;
    NSTimeInterval _dictElapsed;
}
@end

@implementation CGXGalleryComposerPage
- (void)dealloc { [_dictTimer invalidate]; [_composers release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_dictTimer invalidate]; _dictTimer = nil; }

- (CGXComposerView *)composer {
    CGXComposerView *c = [[[CGXComposerView alloc] initWithFrame:CGRectMake(0, 0, 320, 46)] autorelease];
    c.showsPlus = CGXGalleryHas(CGXGalleryCapAttachments);
    c.showsMic = CGXGalleryHas(CGXGalleryCapDictation);
    c.stopAvailable = CGXGalleryHas(CGXGalleryCapStop);
    c.voiceAvailable = CGXGalleryHas(CGXGalleryCapVoice);
    c.expandAvailable = CGXGalleryHas(CGXGalleryCapExpandComposer);
    c.delegate = self;
    if (!_composers) _composers = [[NSMutableArray alloc] init];
    [_composers addObject:c];
    return c;
}

- (void)build {
    [_composers removeAllObjects];
    [self addCaption:CGXKitL(@"Empty field")];
    [self addView:[self composer]];
    [self addNote:CGXGalleryHas(CGXGalleryCapVoice) ? CGXKitL(@"Empty field + voice: the voice conversation button replaces “Send”.") : CGXKitL(@"Without voice, “Send” is simply disabled when the field is empty.")];
    [self addCaption:CGXKitL(@"Preparing to send: lamp on “Send”")];
    CGXComposerView *prep = [self composer];
    prep.text = CGXKitL(@"How much does the Moon weigh?");
    prep.preparing = YES;
    [self addView:prep];
    [self addCaption:CGXGalleryHas(CGXGalleryCapStop) ? CGXKitL(@"Streaming answer: “Stop”") : CGXKitL(@"Streaming answer: send disabled")];
    CGXComposerView *st = [self composer];
    st.streaming = YES;
    [self addView:st];
    [self addCaption:CGXKitL(@"Multi-line text")];
    CGXComposerView *tall = [self composer];
    tall.text = CGXKitL(@"Make a trip plan:\n— Saturday: Kremlin, Kul Sharif\n— Sunday: Old Quarter\n— how to get from the airport");
    [self addView:tall];
    if (CGXGalleryHas(CGXGalleryCapAttachments)) {
        [self addCaption:CGXKitL(@"Mode, attachments, limit")];
        CGXComposerView *rich = [self composer];
        [rich setModeChipTitle:CGXKitL(@"Search") glyph:@"globe" color:CGXChipBlue];
        CGXComposerAttachment *a1 = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Photo.jpg") glyph:nil image:CGXSampleArt(0x9cbfae, 0x24453a)];
        CGXComposerAttachment *a2 = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Report.pdf") glyph:@"file" image:nil];
        a2.progress = .5;
        CGXComposerAttachment *a3 = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Recording 0:07") glyph:@"voice" image:nil];
        a3.failed = YES;
        rich.attachments = [NSArray arrayWithObjects:a1, a2, a3, nil];
        rich.trayNote = CGXKitL(@"Today’s upload limit is reached — resets at 18:40. You can send text without the attachment.");
        rich.text = CGXKitL(@"What is in the photo?");
        [self addView:rich];
    }
    if (CGXGalleryHas(CGXGalleryCapDictation)) {
        [self addCaption:CGXKitL(@"Dictation")];
        CGXComposerView *d1 = [self composer];
        d1.dictating = YES; d1.dictationView.elapsed = 4; d1.dictationView.cancelAvailable = CGXGalleryHas(CGXGalleryCapDictationRecovery);
        [self wireDictation:d1];
        [self addView:d1];
        if (CGXGalleryHas(CGXGalleryCapLiveDictation)) {
            CGXComposerView *d2 = [self composer];
            d2.dictating = YES; d2.dictationView.elapsed = 2; d2.dictationView.liveText = CGXKitL(@"Tell me how to make syrniki…"); d2.dictationView.cancelAvailable = YES;
            [self wireDictation:d2];
            [self addView:d2];
        }
        CGXComposerView *d3 = [self composer];
        d3.dictating = YES; d3.dictationView.state = CGXDictationRecognising;
        [self addView:d3];
        if (CGXGalleryHas(CGXGalleryCapDictationRecovery)) {
            CGXComposerView *d4 = [self composer];
            d4.dictating = YES; d4.dictationView.state = CGXDictationFailed; d4.dictationView.cancelAvailable = YES;
            [self wireDictation:d4];
            [self addView:d4];
        }
        [self addNote:CGXKitL(@"The microphone in any field above starts a live simulation: recording → “Recognizing…” → text in the field.")];
    }
    [self addNote:CGXKitL(@"The field grows up to 118 pt; “⤢” appears on a tall field when expanding is on. All fields are interactive: “+”, microphone, send.")];
    [self addSpace:20];
}

- (void)composerView:(CGXComposerView *)view didChangeHeight:(CGFloat)height { if (self.isViewLoaded) [self relayout]; }
- (void)composerViewDidTapSend:(CGXComposerView *)view { view.text = @""; view.attachments = nil; [view setModeChipTitle:nil glyph:nil color:CGXChipBlue]; view.trayNote = nil; }
- (void)composerViewDidTapStop:(CGXComposerView *)view { view.streaming = NO; }
- (void)composerViewDidTapVoice:(CGXComposerView *)view { CGXGalleryAlert(CGXKitL(@"Turn-by-turn voice"), CGXKitL(@"Record → answer → read aloud.")); }
- (void)wireDictation:(CGXComposerView *)c {
    [c.dictationView.cancelButton addTarget:self action:@selector(dictationCancel:) forControlEvents:UIControlEventTouchUpInside];
    [c.dictationView.doneButton addTarget:self action:@selector(dictationDone:) forControlEvents:UIControlEventTouchUpInside];
}
- (CGXComposerView *)composerFor:(UIView *)v { while (v && ![v isKindOfClass:[CGXComposerView class]]) v = v.superview; return (CGXComposerView *)v; }
- (void)composerViewDidTapMic:(CGXComposerView *)view {
    view.dictating = YES;
    view.dictationView.state = CGXDictationRecording;
    view.dictationView.cancelAvailable = CGXGalleryHas(CGXGalleryCapDictationRecovery);
    view.dictationView.liveText = nil;
    [self wireDictation:view];
    _dictating = view; _dictElapsed = 0;
    [_dictTimer invalidate];
    _dictTimer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(dictTick) userInfo:nil repeats:YES];
}
- (void)dictTick { _dictElapsed += 1; if (_dictating.dictating && _dictating.dictationView.state == CGXDictationRecording) _dictating.dictationView.elapsed = _dictElapsed; }
- (void)dictationCancel:(UIButton *)b { CGXComposerView *c = [self composerFor:b]; c.dictating = NO; if (c == _dictating) { [_dictTimer invalidate]; _dictTimer = nil; } }
- (void)dictationDone:(UIButton *)b {
    CGXComposerView *c = [self composerFor:b];
    c.dictationView.state = CGXDictationRecognising;
    [self performSelector:@selector(dictationFinish:) withObject:c afterDelay:1.1];
}
- (void)dictationFinish:(CGXComposerView *)c {
    c.dictating = NO;
    c.text = [c.text.length ? [c.text stringByAppendingString:@" "] : @"" stringByAppendingString:CGXKitL(@"Tell me how to make flourless syrniki")];
    if (c == _dictating) { [_dictTimer invalidate]; _dictTimer = nil; }
}
- (void)composerViewDidTapExpand:(CGXComposerView *)view { CGXGalleryAlert(CGXKitL(@"Full-screen editor"), nil); }
- (void)composerViewDidClearMode:(CGXComposerView *)view { [view setModeChipTitle:nil glyph:nil color:CGXChipBlue]; }
- (void)composerView:(CGXComposerView *)view didRemoveAttachmentAtIndex:(NSUInteger)index {
    NSMutableArray *a = [[view.attachments mutableCopy] autorelease];
    if (index < a.count) [a removeObjectAtIndex:index];
    view.attachments = a;
    if (!a.count) view.trayNote = nil;
}
- (void)composerViewDidTapPlus:(CGXComposerView *)view {
    [view resignFirstResponder];
    CGXActivitySheet *s = [[[CGXActivitySheet alloc] initWithTitle:nil items:[CGXGalleryActivityPage scenarioItems]] autorelease];
    s.delegate = self;
    [s showInView:self.view.window];
}
- (void)activitySheet:(CGXActivitySheet *)sheet didSelectItemAtIndex:(NSUInteger)index {}
@end

#pragma mark - Activity sheet

@interface CGXGalleryActivityPage () <CGXActivitySheetDelegate> { UILabel *_result; UIView *_plainButton, *_titledButton; } // buttons: weak, rebuilt with the page
@end

@implementation CGXGalleryActivityPage
+ (NSArray *)scenarioItems {
    NSMutableArray *it = [NSMutableArray array];
    struct { NSString *t; const char *g; CGXTileColor c; CGXGalleryCapability cap; BOOL on; } spec[] = {
        {CGXKitL(@"Camera"), "camera", CGXTileGraphite, CGXGalleryCapAttachments, NO}, {CGXKitL(@"Photos"), "photo", CGXTileOrange, CGXGalleryCapAttachments, NO},
        {CGXKitL(@"File"), "file", CGXTileBlue, CGXGalleryCapAttachments, NO},
        {CGXKitL(@"From library"), "library", CGXTileTeal, CGXGalleryCapLibrary, NO}, {CGXKitL(@"Web search"), "globe", CGXTileBlue, CGXGalleryCapWebSearch, YES},
        {CGXKitL(@"Create image"), "photo", CGXTilePurple, CGXGalleryCapRichParts, NO}, {CGXKitL(@"Deep research"), "research", CGXTileOrange, CGXGalleryCapRichParts, NO},
        {CGXKitL(@"Study"), "book", CGXTileGreen, CGXGalleryCapRichParts, NO}, {CGXKitL(@"Scan"), "scan", CGXTileGray, CGXGalleryCapScanner, NO},
        {CGXKitL(@"Audio"), "voice", CGXTileRed, CGXGalleryCapExtraModes, NO}, {CGXKitL(@"Work"), "bag", CGXTileDark, CGXGalleryCapExtraModes, NO}};
    for (unsigned i = 0; i < sizeof spec / sizeof spec[0]; i++) {
        if (!CGXGalleryHas(spec[i].cap)) continue;
        CGXActivityItem *a = [CGXActivityItem itemWithTitle:spec[i].t glyph:[NSString stringWithUTF8String:spec[i].g] tile:spec[i].c];
        a.on = spec[i].on;
        [it addObject:a];
    }
    return it;
}

- (void)dealloc { [_result release]; [super dealloc]; }

- (void)build {
    if (!CGXGalleryHas(CGXGalleryCapAttachments)) {
        [self addCaption:CGXKitL(@"Without “+”")];
        [self addNote:CGXKitL(@"“+” comes with attachments (camera, photos, files, web search). Without them there is nothing to the left of the input field.")];
        return;
    }
    [self addCaption:CGXKitL(@"“+” menu for the current scenario")];
    CGXButton *open = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Open “+”")];
    [open addTarget:self action:@selector(openPlain) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:open height:44];
    _plainButton = open;
    [self addSpace:10];
    CGXButton *titled = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"With title")];
    [titled addTarget:self action:@selector(openTitled) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:titled height:44];
    _titledButton = titled;
    [self addSpace:6];
    [_result release];
    _result = [[UILabel alloc] initWithFrame:CGRectZero];
    _result.backgroundColor = [UIColor clearColor];
    _result.font = [UIFont boldSystemFontOfSize:14];
    _result.textColor = [CGXTheme engravedTextColor];
    _result.textAlignment = NSTextAlignmentCenter;
    _result.text = CGXKitL(@"Nothing selected");
    [self addView:_result height:30];
    [self addNote:CGXKitL(@"The active mode (here “Web search”) is marked with a glowing white ring. Tapping the dim background or “Cancel” closes the menu.")];
}

// On the iPad the sheet is a popover pointing at the button; on the iPhone it slides up.
- (void)show:(NSString *)title from:(UIView *)anchor {
    CGXActivitySheet *s = [[[CGXActivitySheet alloc] initWithTitle:title items:[CGXGalleryActivityPage scenarioItems]] autorelease];
    s.delegate = self;
    if (anchor.window) [s showFromRect:anchor.bounds inView:anchor];
    else [s showInView:self.view.window];
}
- (void)openPlain { [self show:nil from:_plainButton]; }
- (void)openTitled { [self show:CGXKitL(@"Add to message") from:_titledButton]; }
- (void)activitySheet:(CGXActivitySheet *)sheet didSelectItemAtIndex:(NSUInteger)index {
    _result.text = [NSString stringWithFormat:CGXKitL(@"Selected: %@"), [[sheet.items objectAtIndex:index] title]];
}
- (void)activitySheetDidCancel:(CGXActivitySheet *)sheet { _result.text = CGXKitL(@"Cancel"); }
@end

#pragma mark - Drawer + a screen assembled from the kit

@interface CGXGalleryMiniChat : UIViewController <CGXComposerViewDelegate> {
    UIScrollView *_list;
    CGXComposerView *_composer;
    CGXTitleView *_titleView;
    CGXUserMessageView *_user;
    CGXAnswerCardView *_answer;
}
@end

@implementation CGXGalleryMiniChat
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; _composer.delegate = nil; [_list release]; [_composer release]; [_titleView release]; [_user release]; [_answer release]; [super dealloc]; }

- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme contentBackgroundColor];
    self.view = v;
    _list = [[UIScrollView alloc] initWithFrame:v.bounds];
    _list.alwaysBounceVertical = YES;
    [v addSubview:_list];
    // Laid out at the view's width: the message views keep the iPad reading column themselves.
    _composer = [[CGXComposerView alloc] initWithFrame:CGRectMake(0, v.bounds.size.height - 46, v.bounds.size.width, 46)];
    _composer.showsPlus = CGXGalleryHas(CGXGalleryCapAttachments); _composer.showsMic = CGXGalleryHas(CGXGalleryCapDictation); _composer.stopAvailable = CGXGalleryHas(CGXGalleryCapStop);
    _composer.voiceAvailable = CGXGalleryHas(CGXGalleryCapVoice); _composer.expandAvailable = CGXGalleryHas(CGXGalleryCapExpandComposer);
    _composer.delegate = self;
    [v addSubview:_composer];
    CGXUserMessageView *u = _user = [[CGXUserMessageView alloc] initWithFrame:CGRectZero];
    u.text = CGXKitL(@"Make a weekend trip plan for Kazan");
    [_list addSubview:u];
    CGXAnswerCardView *a = _answer = [[CGXAnswerCardView alloc] initWithFrame:CGRectZero];
    a.text = kAnswerText();
    NSUInteger miniActions = 0;
    if (CGXGalleryHas(CGXGalleryCapAnswerActions)) miniActions |= CGXAnswerActionCopy | CGXAnswerActionRegenerate;
    if (CGXGalleryHas(CGXGalleryCapReadAloud)) miniActions |= CGXAnswerActionSpeak;
    if (CGXGalleryHas(CGXGalleryCapSharing)) miniActions |= CGXAnswerActionShare;
    if (miniActions) a.actionBar.actions = miniActions;
    [_list addSubview:a];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _titleView = [[CGXTitleView alloc] initWithFrame:CGRectMake(0, 0, [CGXTitleView defaultWidth], 44)];
    BOOL model = CGXGalleryHas(CGXGalleryCapModelPicker);
    [_titleView setTitle:CGXKitL(@"Trip plan") subtitle:(model ? @"GPT-5" : CGXKitL(@"Ready to send")) lamp:CGXLampOK showsLamp:!model caret:model];
    self.navigationItem.titleView = _titleView;
    self.navigationItem.leftBarButtonItem = CGXGlyphItem(@"menu", self, @selector(menu));
    self.navigationItem.rightBarButtonItem = CGXGlyphItem(@"compose", nil, nil);
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self layoutComposer:self.view.bounds.size.height];
}
- (void)layoutComposer:(CGFloat)bottom {
    CGFloat w = self.view.bounds.size.width, h = [_composer heightForWidth:w], y = 10;
    _composer.frame = CGRectMake(0, bottom - h, w, h);
    _list.frame = CGRectMake(0, 0, w, bottom - h);
    _user.frame = CGRectMake(0, y, w, [_user heightForWidth:w]);
    y = CGRectGetMaxY(_user.frame);
    _answer.frame = CGRectMake(0, y, w, [_answer heightForWidth:w]);
    _list.contentSize = CGSizeMake(w, CGRectGetMaxY(_answer.frame) + 10);
}
- (void)keyboard:(NSNotification *)n {
    CGRect kb = [self.view convertRect:[[n.userInfo objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat bottom = MIN(self.view.bounds.size.height, kb.origin.y);
    [UIView animateWithDuration:[[n.userInfo objectForKey:UIKeyboardAnimationDurationUserInfoKey] doubleValue] animations:^{ [self layoutComposer:bottom]; }];
}
- (void)composerView:(CGXComposerView *)view didChangeHeight:(CGFloat)height { [self layoutComposer:CGRectGetMaxY(_composer.frame)]; }
- (void)composerViewDidTapSend:(CGXComposerView *)view { view.text = @""; [view resignFirstResponder]; }
- (void)menu { [self.rc_revealController toggleDrawer:nil]; }
@end

@interface CGXGalleryDrawerPage () <CGXDrawerControllerDelegate> { CGXRevealController *_reveal; NSArray *_all; BOOL _refreshing, _refreshed; }
@end

@implementation CGXGalleryDrawerPage
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_reveal release]; [_all release]; [super dealloc]; }

- (void)build {
    [self addCaption:CGXKitL(@"Screen assembled from components")];
    CGXButton *open = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Open chat with drawer")];
    [open addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:open height:44];
    [self addNote:CGXKitL(@"☰ or swiping the navbar right opens the drawer; tapping or swiping the screen back closes it. “Close showcase” or the account row at the bottom returns here.")];
    [self addNote:CGXGalleryHas(CGXGalleryCapChatSearch) ? CGXKitL(@"Search, projects and library, images, GPTs, tasks, locked chats, and “Search everywhere” appear when the scenario includes them.") : CGXKitL(@"Without search: “New chat” and history by date.")];
    CGXButton *refresh = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Drawer with background refresh")];
    [refresh addTarget:self action:@selector(openRefreshing) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:refresh height:44];
    [self addNote:CGXKitL(@"Every 3 s the history “arrives again”: a new chat fades in, one moves up to Today, one disappears. Nothing reloads or blinks.")];
}

// open=3: the drawer stays open while the history is refreshed in the background.
- (void)openVariant:(NSNumber *)n { [self openRefreshing]; }
- (void)openRefreshing {
    _refreshing = YES; _refreshed = NO;
    [self openWithDrawer];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(refreshTick) object:nil];
    [self performSelector:@selector(refreshTick) withObject:nil afterDelay:2.5];
}
- (void)refreshTick {
    if (!_refreshing || !_reveal.presentingViewController) { _refreshing = NO; return; }
    _refreshed = !_refreshed;
    NSMutableArray *sections = [NSMutableArray arrayWithArray:[self scenarioSections]];
    if (_refreshed) {
        CGXDrawerSection *today = nil, *yesterday = nil;
        for (CGXDrawerSection *x in sections) { if ([x.title isEqualToString:CGXKitL(@"Today")]) today = x; else if ([x.title isEqualToString:CGXKitL(@"Yesterday")]) yesterday = x; }
        if (today && yesterday && today.items.count >= 3 && yesterday.items.count >= 3) {
            CGXDrawerItem *fresh = [CGXDrawerItem itemWithTitle:CGXKitL(@"Weather in Kazan") glyph:nil style:CGXDrawerRowChat];
            NSArray *t = today.items, *y = yesterday.items;
            today.items = [NSArray arrayWithObjects:fresh, [y objectAtIndex:0], [t objectAtIndex:0], [t objectAtIndex:1], nil];
            yesterday.items = [NSArray arrayWithObjects:[t objectAtIndex:2], [y objectAtIndex:2], nil];
        }
    }
    [_all release]; _all = [sections retain];
    [(CGXDrawerController *)_reveal.drawerViewController setSections:sections animated:YES];
    [self performSelector:@selector(refreshTick) withObject:nil afterDelay:3];
}

- (NSArray *)sectionsFiltered:(NSString *)q {
    NSMutableArray *sections = [NSMutableArray array];
    for (CGXDrawerSection *s in _all) {
        if (!q.length) { [sections addObject:s]; continue; }
        NSMutableArray *items = [NSMutableArray array];
        for (CGXDrawerItem *i in s.items) if (i.style == CGXDrawerRowChat && [i.title rangeOfString:q options:NSCaseInsensitiveSearch].location != NSNotFound) [items addObject:i];
        if (items.count) [sections addObject:[CGXDrawerSection sectionWithTitle:s.title items:items]];
    }
    if (q.length && !sections.count) {
        CGXDrawerSection *e = [CGXDrawerSection sectionWithTitle:CGXKitL(@"Results") items:nil];
        e.emptyText = CGXKitL(@"Nothing found");
        [sections addObject:e];
    }
    return sections;
}

- (NSArray *)scenarioSections {
    NSMutableArray *nav = [NSMutableArray array];
    CGXDrawerItem *newChat = [CGXDrawerItem itemWithTitle:CGXKitL(@"New chat") glyph:@"compose" style:CGXDrawerRowNav];
    newChat.current = YES;
    [nav addObject:newChat];
    if (CGXGalleryHas(CGXGalleryCapTranslate)) [nav addObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"Translate") glyph:@"translate" style:CGXDrawerRowNav]];
    if (CGXGalleryHas(CGXGalleryCapLibrary)) [nav addObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"Library") glyph:@"library" style:CGXDrawerRowNav]];
    if (CGXGalleryHas(CGXGalleryCapImagesAndGPTs)) {
        [nav addObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"Images") glyph:@"images" style:CGXDrawerRowNav]];
        [nav addObject:[CGXDrawerItem itemWithTitle:@"GPT" glyph:@"gpt" style:CGXDrawerRowNav]];
    }
    if (CGXGalleryHas(CGXGalleryCapScheduledTasks)) {
        CGXDrawerItem *tasks = [CGXDrawerItem itemWithTitle:CGXKitL(@"Tasks") glyph:@"clock" style:CGXDrawerRowNav];
        tasks.count = @"2";
        [nav addObject:tasks];
    }
    if (CGXGalleryHas(CGXGalleryCapLockedChats)) [nav addObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"Locked chats") glyph:@"lock" style:CGXDrawerRowNav]];
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[CGXDrawerSection sectionWithTitle:nil items:nav]];
    if (CGXGalleryHas(CGXGalleryCapProjects)) {
        NSMutableArray *pr = [NSMutableArray array];
        if (CGXGalleryHas(CGXGalleryCapNewProject)) [pr addObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"New project") glyph:@"plus" style:CGXDrawerRowSub]];
        CGXDrawerItem *p1 = [CGXDrawerItem itemWithTitle:CGXKitL(@"Vacation") glyph:nil style:CGXDrawerRowSub];
        p1.dotColor = CGXHex(0xf3b95f); p1.count = @"3";
        CGXDrawerItem *p2 = [CGXDrawerItem itemWithTitle:CGXKitL(@"Work") glyph:nil style:CGXDrawerRowSub];
        p2.dotColor = CGXHex(0x6ea9ef); p2.count = @"5";
        [pr addObject:p1]; [pr addObject:p2];
        [sections addObject:[CGXDrawerSection sectionWithTitle:CGXKitL(@"Projects") items:pr]];
    }
    CGXDrawerItem *pinned = [CGXDrawerItem itemWithTitle:CGXKitL(@"Trip plan to Kazan") glyph:(CGXGalleryHas(CGXGalleryCapChatManagement) ? @"pin" : nil) style:CGXDrawerRowChat];
    [sections addObject:[CGXDrawerSection sectionWithTitle:CGXKitL(@"Today") items:[NSArray arrayWithObjects:pinned,
        [CGXDrawerItem itemWithTitle:CGXKitL(@"Borscht recipe") glyph:nil style:CGXDrawerRowChat],
        [CGXDrawerItem itemWithTitle:CGXKitL(@"Python: reading CSV") glyph:nil style:CGXDrawerRowChat], nil]]];
    [sections addObject:[CGXDrawerSection sectionWithTitle:CGXKitL(@"Yesterday") items:[NSArray arrayWithObjects:
        [CGXDrawerItem itemWithTitle:CGXKitL(@"Email to landlord") glyph:nil style:CGXDrawerRowChat],
        [CGXDrawerItem itemWithTitle:CGXKitL(@"How much does the Moon weigh") glyph:nil style:CGXDrawerRowChat],
        [CGXDrawerItem itemWithTitle:CGXKitL(@"Show more") glyph:nil style:CGXDrawerRowMore], nil]]];
    [sections addObject:[CGXDrawerSection sectionWithTitle:CGXKitL(@"Showcase") items:[NSArray arrayWithObject:[CGXDrawerItem itemWithTitle:CGXKitL(@"Close showcase") glyph:@"collapse" style:CGXDrawerRowNav]]]];
    return sections;
}

- (void)open {
    [_all release];
    _all = [[self scenarioSections] retain];
    CGXDrawerController *drawer = [[[CGXDrawerController alloc] init] autorelease];
    drawer.showsSearch = CGXGalleryHas(CGXGalleryCapChatSearch);
    drawer.searchPlaceholder = CGXGalleryHas(CGXGalleryCapGlobalSearch) ? CGXKitL(@"Search everywhere") : CGXKitL(@"Search chats");
    drawer.accountName = CGXKitL(@"Anna Smirnova");
    drawer.accountEmail = @"anna@example.com";
    drawer.accountInitials = CGXKitL(@"AS");
    drawer.sections = _all;
    drawer.delegate = self;
    UINavigationController *front = [[[UINavigationController alloc] initWithRootViewController:[[[CGXGalleryMiniChat alloc] init] autorelease]] autorelease];
    [_reveal release];
    _reveal = [[CGXRevealController alloc] initWithFrontViewController:front drawerViewController:drawer];
    _reveal.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    [self presentViewController:_reveal animated:YES completion:nil];
}

- (void)openWithDrawer {
    [self open];
    [_reveal performSelector:@selector(toggleDrawer:) withObject:nil afterDelay:.8];
}

- (void)drawer:(CGXDrawerController *)drawer didSelectItem:(CGXDrawerItem *)item {
    if ([item.title isEqualToString:CGXKitL(@"Close showcase")]) { [self dismissViewControllerAnimated:YES completion:nil]; return; }
    if (item.style == CGXDrawerRowMore) { item.busy = !item.busy; [drawer.tableView reloadData]; return; }
    for (CGXDrawerSection *s in _all) for (CGXDrawerItem *i in s.items) i.current = i == item;
    [drawer.tableView reloadData];
    [_reveal setDrawerOpen:NO animated:YES];
}
- (void)drawer:(CGXDrawerController *)drawer searchTextDidChange:(NSString *)text { drawer.sections = [self sectionsFiltered:text]; }
- (void)drawerDidTapAccount:(CGXDrawerController *)drawer { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - Glyphs

@implementation CGXGalleryGlyphPage
- (void)build {
    NSArray *names = [CGXGlyph allGlyphNames];
    [self addCaption:[NSString stringWithFormat:CGXKitL(@"Glyphs (%lu, from icons.js)"), (unsigned long)names.count]];
    NSUInteger perRow = 5, rows = (names.count + perRow - 1) / perRow;
    UIView *grid = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, rows * 58)] autorelease];
    for (NSUInteger i = 0; i < names.count; i++) {
        CGFloat x = 10 + (i % perRow) * 60, y = (i / perRow) * 58;
        UIImageView *iv = [[[UIImageView alloc] initWithImage:[CGXGlyph imageNamed:[names objectAtIndex:i] size:24 color:[CGXTheme answerTextColor]]] autorelease];
        iv.frame = CGRectMake(x + 18, y + 6, 24, 24);
        [grid addSubview:iv];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(x, y + 34, 60, 14)] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.font = [UIFont systemFontOfSize:9];
        l.textColor = [CGXTheme metaTextColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.adjustsFontSizeToFitWidth = YES;
        l.text = [names objectAtIndex:i];
        [grid addSubview:l];
    }
    [self addView:grid height:rows * 58];
    [self addCaption:CGXKitL(@"40 pt tiles")];
    const char *tn[] = {"green", "blue", "orange", "red", "purple", "gray", "teal", "pink", "graphite", "yellow", "dark"};
    const char *tg[] = {"compose", "globe", "research", "voice", "photo", "scan", "library", "star", "camera", "bell", "bag"};
    UIView *tiles = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 3 * 64)] autorelease];
    for (int i = 0; i <= CGXTileDark; i++) {
        CGFloat x = 14 + (i % 5) * 60, y = (i / 5) * 64;
        UIImageView *iv = [[[UIImageView alloc] initWithImage:[CGXGlyph tileNamed:[NSString stringWithUTF8String:tg[i]] color:(CGXTileColor)i size:40]] autorelease];
        iv.frame = CGRectMake(x + 10, y + 4, 40, 42);
        [tiles addSubview:iv];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(x, y + 48, 60, 14)] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.font = [UIFont systemFontOfSize:9];
        l.textColor = [CGXTheme metaTextColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.text = [NSString stringWithUTF8String:tn[i]];
        [tiles addSubview:l];
    }
    [self addView:tiles height:3 * 64];
    [self addCaption:CGXKitL(@"File icons (CGXFileIcon): a concrete file, not the attach action")];
    const char *fn[] = {"Report.pdf", "Letter.docx", "Budget.xlsx", "Pitch.key", "Notes.txt", "main.py", "Backup.zip", "Memo.m4a", "Clip.mov", "README", "Photo.jpg"};
    UIView *files = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 4 * 76)] autorelease];
    for (int i = 0; i < 13; i++) {
        CGFloat x = 14 + (i % 4) * 74, y = (i / 4) * 76;
        UIImage *img = i < 11 ? [CGXFileIcon iconForFileName:[NSString stringWithUTF8String:fn[i]] glyph:nil photo:nil size:CGSizeMake(54, 54) failed:NO]
                              : [CGXFileIcon iconForFileName:CGXKitL(@"Photo.jpg") glyph:nil photo:CGXSampleArt(0x9cbfae, 0x24453a) size:CGSizeMake(54, 54) failed:(i == 12)];
        UIImageView *iv = [[[UIImageView alloc] initWithImage:img] autorelease];
        iv.frame = CGRectMake(x + 6, y + 2, 54, 54);
        [files addSubview:iv];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(x, y + 58, 66, 14)] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.font = [UIFont systemFontOfSize:9];
        l.textColor = [CGXTheme metaTextColor];
        l.textAlignment = NSTextAlignmentCenter;
        l.text = i < 11 ? [NSString stringWithUTF8String:fn[i]] : CGXKitL(@"failed");
        [files addSubview:l];
    }
    [self addView:files height:4 * 76];
}
@end
