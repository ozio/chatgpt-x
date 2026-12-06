#import "CGXGallery.h"
#import "CGXGalleryPages.h"
#import "CGXTheme.h"
#import "CGXActivitySheet.h"
#import "CGXGlyph.h"

@interface CGXGalleryViewController : UITableViewController {
@public
    NSArray *_sections;
@private
    UISegmentedControl *_scenario, *_size, *_look;
    UILabel *_scenarioLabel;
    NSMutableArray *_engraved;
}
@end

@implementation CGXGalleryViewController

- (id)init {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) {
        self.title = CGXKitL(@"Components");
        NSArray *base = [NSArray arrayWithObjects:
                         [NSArray arrayWithObjects:CGXKitL(@"Theme and buttons"), CGXKitL(@"colors, linen, CGXButton"), @"CGXGalleryThemePage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"System controls"), CGXKitL(@"UIAppearance: bars, UISwitch, tables"), @"CGXGalleryStockPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Glyphs and tiles"), CGXKitL(@"CGXGlyph from the prototype"), @"CGXGalleryGlyphPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"HUD and progress"), @"CGXHUD, CGXProgressView", @"CGXGalleryHUDPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"iPad layout"), CGXKitL(@"reading column, form sheet, popovers"), @"CGXGalleryPadPage", nil], nil];
        NSArray *nav = [NSArray arrayWithObjects:
                        [NSArray arrayWithObjects:CGXKitL(@"Title and lamp"), @"CGXTitleView, CGXLampView", @"CGXGalleryTitlePage", nil],
                        [NSArray arrayWithObjects:CGXKitL(@"Banners"), @"CGXBannerView: warn, err", @"CGXGalleryBannerPage", nil],
                        [NSArray arrayWithObjects:CGXKitL(@"Side drawer"), @"CGXRevealController + CGXDrawerController", @"CGXGalleryDrawerPage", nil], nil];
        NSArray *chat = [NSArray arrayWithObjects:
                         [NSArray arrayWithObjects:CGXKitL(@"Empty chat"), @"CGXEmptyChatView", @"CGXGalleryEmptyPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"User messages"), CGXKitL(@"CGXUserMessageView: bubble, attachments, versions"), @"CGXGalleryUserMessagePage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Answers"), @"CGXAnswerCardView, CGXActionBar", @"CGXGalleryAnswerPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Markdown and code"), @"CGXMarkdownView, CGXCodeBlockView", @"CGXGalleryMarkdownPage", nil],
#ifdef CGX_MERMAN
                         [NSArray arrayWithObjects:CGXKitL(@"Mermaid diagram"), @"CGXMarkdownView", @"CGXGalleryMermaidPage", nil],
#endif
                         [NSArray arrayWithObjects:CGXKitL(@"Visual answers"), @"CGXVisualAnswerView, CGXChartView", @"CGXGalleryVisualPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Long chat navigation"), @"CGXScrollToBottomButton, CGXBottomRefreshView", @"CGXGalleryScrollPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Answer parts"), CGXKitL(@"image, chart, research, email…"), @"CGXGalleryPartsPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Composer"), @"CGXComposerView, CGXDictationView", @"CGXGalleryComposerPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"“+” menu"), @"CGXActivitySheet", @"CGXGalleryActivityPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Cancel, failure, attachments"), CGXKitL(@"CGXDictationView, CGXComposerView: new properties"), @"CGXGalleryComposerStatesPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Model choice"), CGXKitL(@"CGXChecklistViewController: family, mode, effort"), @"CGXGalleryChecklistPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Settings form"), CGXKitL(@"CGXFormViewController: values, input, choice"), @"CGXGalleryFormPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Player, questions, link"), CGXKitL(@"CGXPlaybackView, CGXClarifyPartView, CGXShareLinkSheet"), @"CGXGalleryPlaybackPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Codex: task history"), CGXKitL(@"terminal, files, permission, diff"), @"CGXGalleryCodexPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Codex: plan and review"), CGXKitL(@"plan, network, MCP, review, connections, model"), @"CGXGalleryCodexPlanPage", nil],
                         [NSArray arrayWithObjects:CGXKitL(@"Codex: goals and settings"), CGXKitL(@"goal, subagents, hooks, settings, files, archive"), @"CGXGalleryCodexGoalPage", nil], nil];
        NSArray *shells = [NSArray arrayWithObjects:
                           [NSArray arrayWithObjects:CGXKitL(@"Small controls"), CGXKitL(@"text size, segments, account, swipe"), @"CGXGalleryControlsPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Welcome and sign-in"), @"CGXWelcomeViewController, CGXWebFrameController", @"CGXGalleryWelcomePage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"“Select Text”"), @"CGXSelectTextViewController", @"CGXGallerySelectPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Sources and share link"), @"CGXSourcesSheet, CGXShareLinkSheet", @"CGXGallerySheetsPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Voice"), CGXKitL(@"CGXVoiceViewController: orb"), @"CGXGalleryVoicePage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Translate"), @"CGXTranslateViewController", @"CGXGalleryTranslatePage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Image viewer and scanner"), @"CGXImageViewerController, CGXScannerViewController", @"CGXGalleryMediaPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Grids"), CGXKitL(@"CGXGridViewController: images, GPTs, library"), @"CGXGalleryGridsPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Research report"), @"CGXReportViewController", @"CGXGalleryReportPage", nil],
                           [NSArray arrayWithObjects:CGXKitL(@"Locked chats PIN"), @"CGXPINViewController", @"CGXGalleryPINPage", nil], nil];
        NSArray *codex = [NSArray arrayWithObjects:
                          [NSArray arrayWithObjects:CGXKitL(@"Tasks"), CGXKitL(@"list, search, archive, empty and offline"), @"CGXGalleryCxTasksPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Where to Run"), CGXKitL(@"computers and cloud, Wi-Fi style"), @"CGXGalleryCxWherePage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Computer"), CGXKitL(@"details, rename, forget"), @"CGXGalleryCxComputerPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Add Computer"), CGXKitL(@"QR, code, pairing steps, SSH"), @"CGXGalleryCxPairPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"New Task"), CGXKitL(@"Mail-style compose"), @"CGXGalleryCxComposePage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Task"), CGXKitL(@"history, approvals, plan, subagents"), @"CGXGalleryCxTaskPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Changes"), CGXKitL(@"diff scopes and review"), @"CGXGalleryCxChangesPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Commands"), CGXKitL(@"running and finished"), @"CGXGalleryCxCommandsPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Project Files"), CGXKitL(@"browse, preview, choose a folder"), @"CGXGalleryCxFilesPage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Task Settings"), CGXKitL(@"model, reasoning, speed, personality"), @"CGXGalleryCxOptionsPage", nil],
                          [NSArray arrayWithObjects:@"Codex", CGXKitL(@"profile, figures, defaults"), @"CGXGalleryCxProfilePage", nil],
                          [NSArray arrayWithObjects:CGXKitL(@"Report a Problem"), CGXKitL(@"feedback with logs"), @"CGXGalleryCxReportPage", nil], nil];
        _sections = [[NSArray alloc] initWithObjects:
                     [NSArray arrayWithObjects:CGXKitL(@"Codex section (new design)"), codex, nil],
                     [NSArray arrayWithObjects:CGXKitL(@"Foundation"), base, nil],
                     [NSArray arrayWithObjects:CGXKitL(@"Navigation"), nav, nil],
                     [NSArray arrayWithObjects:CGXKitL(@"Chat"), chat, nil],
                     [NSArray arrayWithObjects:CGXKitL(@"Screens"), shells, nil], nil];
    }
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_sections release]; [_scenario release]; [_scenarioLabel release]; [_size release]; [_look release]; [_engraved release]; [super dealloc]; }

- (UILabel *)engraved:(NSString *)text frame:(CGRect)f {
    UILabel *l = [[[UILabel alloc] initWithFrame:f] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.font = [UIFont boldSystemFontOfSize:14];
    l.text = text;
    if (!_engraved) _engraved = [[NSMutableArray alloc] init];
    [_engraved addObject:l];
    [self styleEngraved:l];
    return l;
}

- (void)styleEngraved:(UILabel *)l {
    l.textColor = [CGXTheme engravedTextColor];
    l.shadowColor = [CGXTheme engravedShadowColor];
    l.shadowOffset = [CGXTheme engravedShadowOffset];
}

- (void)appearanceChanged {
    // The gallery's one navigation bar follows the appearance, as the app's bars do: jade or black glass.
    if (self.navigationController) [CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[CGXTheme defaultBarVariant]];
    if (!self.isViewLoaded) return;
    [CGXTheme styleGroupedTableView:self.tableView];
    for (UILabel *l in _engraved) [self styleEngraved:l];
    _look.selectedSegmentIndex = [CGXTheme appearance];
    [self.tableView reloadData];
}

// The segments carry short titles; the label above names the whole scenario.
- (void)scenarioChanged {
    NSString *current = CGXGalleryScenarioCurrent();
    NSUInteger i = [CGXGalleryScenarioIDs() indexOfObject:current];
    _scenario.selectedSegmentIndex = i == NSNotFound ? UISegmentedControlNoSegment : (NSInteger)i;
    _scenarioLabel.text = [NSString stringWithFormat:CGXKitL(@"Scenario · %@"), CGXGalleryScenarioTitle(current)];
    _scenario.accessibilityValue = CGXGalleryScenarioTitle(current);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [CGXTheme styleGroupedTableView:self.tableView];
    UIView *h = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 112)] autorelease];
    _scenarioLabel = [[self engraved:@"" frame:CGRectMake(20, 10, 280, 18)] retain];
    _scenarioLabel.adjustsFontSizeToFitWidth = YES;
    _scenarioLabel.minimumScaleFactor = .8;
    [h addSubview:_scenarioLabel];
    NSMutableArray *titles = [NSMutableArray array];
    for (NSString *ident in CGXGalleryScenarioIDs()) [titles addObject:CGXGalleryScenarioShortTitle(ident)];
    _scenario = [[UISegmentedControl alloc] initWithItems:titles];
    _scenario.segmentedControlStyle = UISegmentedControlStyleBar;
    _scenario.apportionsSegmentWidthsByContent = YES;
    _scenario.frame = CGRectMake(10, 30, 300, 30);
    _scenario.accessibilityLabel = CGXKitL(@"Scenario");
    [_scenario addTarget:self action:@selector(scenarioPicked) forControlEvents:UIControlEventValueChanged];
    [h addSubview:_scenario];
    [self scenarioChanged];
    [h addSubview:[self engraved:CGXKitL(@"Answer text size") frame:CGRectMake(20, 64, 280, 18)]];
    _size = [[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:@"XS", @"S", @"M", @"L", @"XL", nil]];
    _size.segmentedControlStyle = UISegmentedControlStyleBar;
    _size.frame = CGRectMake(10, 84, 300, 30);
    _size.selectedSegmentIndex = [CGXTheme textSize];
    [_size addTarget:self action:@selector(sizeChanged) forControlEvents:UIControlEventValueChanged];
    [h addSubview:_size];
    [h addSubview:[self engraved:CGXKitL(@"Appearance") frame:CGRectMake(20, 118, 280, 18)]];
    _look = [[UISegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Light"), CGXKitL(@"Dark"), nil]];
    _look.segmentedControlStyle = UISegmentedControlStyleBar;
    _look.frame = CGRectMake(10, 138, 300, 30);
    _look.selectedSegmentIndex = [CGXTheme appearance];
    [_look addTarget:self action:@selector(lookChanged) forControlEvents:UIControlEventValueChanged];
    [h addSubview:_look];
    h.frame = CGRectMake(0, 0, 320, 176);
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(scenarioChanged) name:CGXGalleryScenarioDidChangeNotification object:nil];
    self.tableView.tableHeaderView = h;
    UIView *f = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 70)] autorelease];
    UILabel *note = [self engraved:CGXKitL(@"Offline showcase: no network, account or session. Build: CGX_UI_GALLERY=1.") frame:CGRectMake(20, 8, 280, 54)];
    note.font = [UIFont systemFontOfSize:13];
    note.numberOfLines = 0; note.lineBreakMode = NSLineBreakByWordWrapping;
    note.textAlignment = NSTextAlignmentCenter;
    [f addSubview:note];
    self.tableView.tableFooterView = f;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setToolbarHidden:YES animated:animated];
    [CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[CGXTheme defaultBarVariant]];
    [self scenarioChanged];
    _size.selectedSegmentIndex = [CGXTheme textSize];
    _look.selectedSegmentIndex = [CGXTheme appearance];
}

- (void)lookChanged { [CGXTheme setAppearance:(CGXAppearance)_look.selectedSegmentIndex]; }
- (void)scenarioPicked {
    NSArray *ids = CGXGalleryScenarioIDs();
    NSInteger i = _scenario.selectedSegmentIndex;
    if (i >= 0 && (NSUInteger)i < ids.count) CGXGallerySetScenario([ids objectAtIndex:(NSUInteger)i]);
}
- (void)sizeChanged { [CGXTheme setTextSize:(CGXTextSize)_size.selectedSegmentIndex]; }

- (NSArray *)rowsIn:(NSInteger)s { return [[_sections objectAtIndex:(NSUInteger)s] objectAtIndex:1]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return (NSInteger)_sections.count; }
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[self rowsIn:s].count; }
- (UIView *)tableView:(UITableView *)tv viewForHeaderInSection:(NSInteger)s {
    return [CGXTheme groupedHeaderViewWithTitle:[[_sections objectAtIndex:(NSUInteger)s] objectAtIndex:0] width:tv.bounds.size.width];
}
- (CGFloat)tableView:(UITableView *)tv heightForHeaderInSection:(NSInteger)s { return 44; }
- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip { return 52; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"g"];
    if (!c) {
        c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"g"] autorelease];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    NSArray *row = [[self rowsIn:ip.section] objectAtIndex:(NSUInteger)ip.row];
    c.textLabel.text = [row objectAtIndex:0];
    c.detailTextLabel.text = [row objectAtIndex:1];
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:ip.row count:[self tableView:tv numberOfRowsInSection:ip.section]]];
    c.detailTextLabel.textColor = [CGXTheme secondaryInkColor];
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSArray *row = [[self rowsIn:ip.section] objectAtIndex:(NSUInteger)ip.row];
    Class cls = NSClassFromString([row objectAtIndex:2]);
    UIViewController *vc = [[[cls alloc] init] autorelease];
    vc.title = [row objectAtIndex:0];
    [self.navigationController pushViewController:vc animated:YES];
}
@end

UIViewController *CGXGalleryCreateRootController(void) {
    [CGXTheme applyAppearance];
    CGXGalleryViewController *root = [[[CGXGalleryViewController alloc] init] autorelease];
    return [[[UINavigationController alloc] initWithRootViewController:root] autorelease];
}

// Compatibility boundary for published routes: page names that carried a build
// epoch keep opening the renamed page.
static NSString *CGXGalleryPageNameForLegacyName(NSString *name) {
    static NSDictionary *aliases = nil;
    if (!aliases) aliases = [[NSDictionary alloc] initWithObjectsAndKeys:
                             @"ComposerStates", @"Priority8", @"Playback", @"Priority7",
                             @"CodexPlan", @"CodexTwo", @"CodexGoal", @"CodexThree", nil];
    NSString *renamed = [aliases objectForKey:name];
    return renamed ? renamed : name;
}

BOOL CGXGalleryOpenURL(UIViewController *root, NSURL *url) {
    if (![root isKindOfClass:[UINavigationController class]] || ![url.host isEqualToString:@"page"]) return NO;
    NSString *name = url.path.lastPathComponent;
    if (!name.length || name.length > 24) return NO;
    name = CGXGalleryPageNameForLegacyName(name);
    NSCharacterSet *bad = [[NSCharacterSet letterCharacterSet] invertedSet];
    if ([name rangeOfCharacterFromSet:bad].location != NSNotFound) return NO;
    Class cls = NSClassFromString([NSString stringWithFormat:@"CGXGallery%@Page", name]);
    if (!cls) return NO;
    int open = 0;
    CGFloat scrollY = 0;
    NSString *scenario = nil, *legacyScenario = nil;
    for (NSString *pair in [url.query componentsSeparatedByString:@"&"]) {
        NSArray *kv = [pair componentsSeparatedByString:@"="];
        if (kv.count != 2) continue;
        int v = [[kv objectAtIndex:1] intValue];
        if ([[kv objectAtIndex:0] isEqualToString:@"scenario"]) scenario = [kv objectAtIndex:1];
        else if ([[kv objectAtIndex:0] isEqualToString:@"stage"]) legacyScenario = CGXGalleryScenarioForLegacyStage(v); // old links: 6…10
        else if ([[kv objectAtIndex:0] isEqualToString:@"size"]) [CGXTheme setTextSize:(CGXTextSize)MAX(0, MIN(4, v))];
        else if ([[kv objectAtIndex:0] isEqualToString:@"open"]) open = v;
        else if ([[kv objectAtIndex:0] isEqualToString:@"y"]) scrollY = MAX(0, v);
        else if ([[kv objectAtIndex:0] isEqualToString:@"dark"]) [CGXTheme setAppearance:(v == 1 ? CGXAppearanceDark : CGXAppearanceLight)];
    }
    // A known named scenario wins over a legacy stage; unknown values change nothing.
    CGXGallerySetScenario([CGXGalleryScenarioIDs() containsObject:scenario] ? scenario : legacyScenario);
    UINavigationController *nav = (UINavigationController *)root;
    [nav dismissViewControllerAnimated:NO completion:nil];
    [CGXTheme dismissActivityPopoverAnimated:NO]; // iPad popovers outlive the page they came from
    [CGXActivitySheet dismissPresentedSheet];
    for (UIView *v in [[nav.view.window.subviews copy] autorelease]) if ([v isKindOfClass:NSClassFromString(@"CGXActivitySheet")]) [v removeFromSuperview];
    [nav popToRootViewControllerAnimated:NO];
    [nav.topViewController.view setNeedsLayout];
    UIViewController *vc = [[[cls alloc] init] autorelease];
    vc.title = name;
    CGXGalleryViewController *list = [nav.viewControllers objectAtIndex:0];
    if ([list isKindOfClass:[CGXGalleryViewController class]])
        for (NSArray *section in list->_sections) for (NSArray *row in [section objectAtIndex:1])
            if ([[row objectAtIndex:2] isEqualToString:NSStringFromClass(cls)]) vc.title = [row objectAtIndex:0];
    [nav pushViewController:vc animated:NO];
    if (scrollY > 0 && [vc respondsToSelector:@selector(scrollView)]) {
        UIViewController *page = vc; BOOL late = ![vc isKindOfClass:[CGXGalleryPage class]]; // Codex screens rebuild for open= first
        // Applied twice: content that grows after the first pass (images, streams) moves the end of the page.
        for (int pass = 0; pass < 2; pass++)
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(((late ? 1.2 : .4) + pass) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UIScrollView *sv = [page performSelector:@selector(scrollView)];
                [sv setContentOffset:CGPointMake(0, MIN(scrollY, MAX(0, sv.contentSize.height - sv.bounds.size.height))) animated:NO];
            });
    }
    SEL action = NSSelectorFromString(open == 2 ? @"openWithDrawer" : ([cls isSubclassOfClass:NSClassFromString(@"CGXGalleryActivityPage")] ? @"openPlain" : @"open"));
    if (open >= 3 && [vc respondsToSelector:@selector(openVariant:)]) [vc performSelector:@selector(openVariant:) withObject:[NSNumber numberWithInt:open] afterDelay:.6]; // shell pages: open=3…9 variants
    else if (open && [vc respondsToSelector:action]) [vc performSelector:action withObject:nil afterDelay:.6];
    return YES;
}
