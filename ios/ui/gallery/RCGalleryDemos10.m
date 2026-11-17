// Codex section, clean-slate design (docs/codex-ui.md). Every screen of the section
// built from the kit with sample data, no API. Routes (letters only):
//   chatgptxkit://page/CxTasks     task list   (open=3 no computer, 4 offline, 5 archive)
//   chatgptxkit://page/CxWhere     where to run (open=3 searching)
//   chatgptxkit://page/CxComputer  computer details
//   chatgptxkit://page/CxPair      add a computer (open=3 code, 4 pairing, 5 failed,
//                                  6 OpenSSH missing, 7 SSH, 8 paired)
//   chatgptxkit://page/CxCompose   new task
//   chatgptxkit://page/CxTask      task (open=3 needs you, 4 plan, 5 finished, 6 subagent)
//   chatgptxkit://page/CxChanges   changes (open=3 review)
//   chatgptxkit://page/CxCommands  commands
//   chatgptxkit://page/CxFiles     project files (open=3 choose a folder, 4 file)
//   chatgptxkit://page/CxOptions   task settings (open=3 permissions)
//   chatgptxkit://page/CxProfile   Codex settings and profile
//   chatgptxkit://page/CxReport    report a problem
#import "RCGalleryDemos.h"
#import <objc/message.h>
#import "RCTheme.h"
#import "RCGlyph.h"
#import "RCButton.h"
#import "RCTitleView.h"
#import "RCBannerView.h"
#import "RCTaskCell.h"
#import "RCListHeaderView.h"
#import "RCEmptyStateView.h"
#import "RCComposeFieldView.h"
#import "RCCodeEntryView.h"
#import "RCSetupStepsView.h"
#import "RCDeviceHeaderView.h"
#import "RCFormViewController.h"
#import "RCChecklistViewController.h"
#import "RCSwipeToDelete.h"
#import "RCRefreshControl.h"
#import "RCSegmentedControl.h"
#import "RCComposerView.h"
#import "RCUserMessageView.h"
#import "RCAnswerCardView.h"
#import "RCTerminalPartView.h"
#import "RCFileChangesPartView.h"
#import "RCApprovalPartView.h"
#import "RCPlanPartView.h"
#import "RCTaskPartView.h"
#import "RCTimelineNoteView.h"
#import "RCClarifyPartView.h"
#import "RCChartPartView.h"
#import "RCGoalStripView.h"
#import "RCRatingRowView.h"
#import "RCStatsRowView.h"
#import "RCAccountHeaderView.h"
#import "RCCodeBlockView.h"
#import "RCDiffViewController.h"

static NSString *RCCxComputer(void) { return RCL(@"MacBook Pro (Nikolai)"); }

static UIBarButtonItem *RCCxGlyphItem(NSString *glyph, id target, SEL action, NSString *label) {
    UIBarButtonItem *i = [[[UIBarButtonItem alloc] initWithImage:[RCGlyph imageNamed:glyph size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:target action:action] autorelease];
    i.accessibilityLabel = label; return i;
}
static UIViewController *RCCxModal(UIViewController *vc) {
    UINavigationController *n = [[[UINavigationController alloc] initWithRootViewController:vc] autorelease];
    [RCTheme styleNavigationBar:n.navigationBar variant:RCBarVariantJade];
    return n;
}
static NSArray *RCCxChanges(void) {
    return [NSArray arrayWithObjects:
        [RCFileChange changeWithPath:@"ios/api/codex/pair/OR6CodexPairAgent.m" kind:RCFileChangeAdded added:212 removed:0],
        [RCFileChange changeWithPath:@"ios/api/codex/pair/OR6CodexPairRelay.m" kind:RCFileChangeModified added:38 removed:9],
        [RCFileChange changeWithPath:@"ios/api/codex/OR6CodexSession.m" kind:RCFileChangeModified added:21 removed:4],
        [RCFileChange changeWithPath:@"tests/codex-pair/session.m" kind:RCFileChangeAdded added:66 removed:0], nil];
}
static void RCCxOpenDiff(UINavigationController *nav, RCFileChange *c, BOOL review) {
    RCDiffViewController *d = [[[RCDiffViewController alloc] init] autorelease];
    d.title = c.fileName; d.change = c; d.fixAvailable = review;
    RCDiffHunk *h = [RCDiffHunk hunkWithHeader:@"- (void)openRelay:" oldStart:118 newStart:118 lines:[NSArray arrayWithObjects:
        @"     OR6CodexPairDebugLog(@\"relay: opening WebSocket\");", @"-    _stream=[NSProcessInfo.processInfo.globallyUniqueString copy];",
        @"+    _stream=[OR6CodexPairStreamID() copy];", @"+    // lowercase RFC 4122, as the reference clients send", @"     _outSequence=0;", nil]];
    if (review) h.comments = [NSArray arrayWithObject:[RCDiffComment commentAfterLine:2 text:RCL(@"The stream id changes on every initialize; keep it for a resumed stream so the server can replay.")]];
    d.hunks = [NSArray arrayWithObject:h];
    [nav pushViewController:d animated:YES];
}

#pragma mark - Stack page (linen scroll, pinned strips on top, optional composer below)

@interface RCGalleryCxStack : UIViewController <RCComposerViewDelegate, RCPartViewDelegate, RCTerminalPartViewDelegate> {
@protected
    UIScrollView *_scroll; NSMutableArray *_items, *_tops; RCComposerView *_composer; int _variant;
}
- (void)build;
- (void)add:(UIView *)v;                  // 10 pt side insets, 10 pt gap
- (void)add:(UIView *)v inset:(CGFloat)inset space:(CGFloat)space;
- (void)caption:(NSString *)t;
- (void)pin:(UIView *)v;                  // above the scroll, full width minus 10 pt insets
- (void)relayout;
@end

@implementation RCGalleryCxStack
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; _composer.delegate = nil; [_scroll release]; [_items release]; [_tops release]; [_composer release]; [super dealloc]; }
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [RCTheme contentBackgroundColor];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; [v addSubview:_scroll];
    _items = [NSMutableArray new]; _tops = [NSMutableArray new];
    self.view = v;
}
- (void)viewDidLoad { [super viewDidLoad]; [self reload]; [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:RCThemeAppearanceDidChangeNotification object:nil]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (UIScrollView *)scrollView { return _scroll; }
- (void)viewDidUnload { [[NSNotificationCenter defaultCenter] removeObserver:self]; [super viewDidUnload]; }
- (void)reload {
    for (NSDictionary *d in _items) [[d objectForKey:@"v"] removeFromSuperview];
    for (UIView *t in _tops) [t removeFromSuperview];
    [_items removeAllObjects]; [_tops removeAllObjects];
    [_composer removeFromSuperview]; _composer.delegate = nil; [_composer release]; _composer = nil;
    self.view.backgroundColor = [RCTheme contentBackgroundColor];
    [self build]; [self relayout];
}
- (void)build {}
- (void)add:(UIView *)v { [self add:v inset:10 space:10]; }
- (void)add:(UIView *)v inset:(CGFloat)inset space:(CGFloat)space {
    if ([v isKindOfClass:[RCPartView class]]) ((RCPartView *)v).delegate = self;
    [_scroll addSubview:v];
    [_items addObject:[NSDictionary dictionaryWithObjectsAndKeys:v, @"v", [NSNumber numberWithFloat:inset], @"i", [NSNumber numberWithFloat:space], @"s", nil]];
}
- (void)caption:(NSString *)t {
    UIView *h = [RCTheme groupedHeaderViewWithTitle:t width:320];
    [self add:h inset:0 space:0];
}
- (void)pin:(UIView *)v { [self.view addSubview:v]; [_tops addObject:v]; }
- (void)setComposer:(RCComposerView *)c { [_composer release]; _composer = [c retain]; _composer.delegate = self; [self.view addSubview:c]; }
static CGFloat RCCxHeight(UIView *v, CGFloat w) {
    if ([v respondsToSelector:@selector(heightForWidth:)]) return ceil(((CGFloat (*)(id, SEL, CGFloat))objc_msgSend)(v, @selector(heightForWidth:), w));
    return v.frame.size.height;
}
- (void)relayout {
    CGFloat w = self.view.bounds.size.width, H = self.view.bounds.size.height, y = 0;
    for (UIView *t in _tops) { CGFloat h = RCCxHeight(t, w - 20); t.frame = CGRectMake(10, y + 8, w - 20, h); y += h + 8; }
    if (_tops.count) y += 6;
    CGFloat ch = _composer ? RCCxHeight(_composer, w) : 0;
    if (_composer) _composer.frame = CGRectMake(0, H - ch, w, ch);
    _scroll.frame = CGRectMake(0, y, w, H - y - ch);
    CGFloat sy = 10;
    for (NSDictionary *d in _items) {
        UIView *v = [d objectForKey:@"v"]; CGFloat inset = [[d objectForKey:@"i"] floatValue];
        CGFloat h = RCCxHeight(v, w - inset * 2);
        v.frame = CGRectMake(inset, sy, w - inset * 2, h);
        sy += h + [[d objectForKey:@"s"] floatValue];
    }
    _scroll.contentSize = CGSizeMake(w, sy + 10);
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [self relayout]; }
- (void)partViewDidChangeHeight:(RCPartView *)p { (void)p; [self relayout]; }
- (void)terminalPartDidChangeHeight:(RCTerminalPartView *)t { (void)t; [self relayout]; }
- (void)terminalPartDidTapStop:(RCTerminalPartView *)t { t.state = RCTerminalFinished; t.exitCode = 130; t.stopped = YES; t.duration = 4.2; }
- (void)composerView:(RCComposerView *)v didChangeHeight:(CGFloat)h { (void)v; (void)h; [self relayout]; }
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; [self reload]; }
@end

#pragma mark - 1 · Tasks (Mail inbox)

@interface RCGalleryCxTasksPage : UITableViewController <UISearchBarDelegate, RCSwipeToDeleteDelegate, RCChecklistDelegate> {
    NSMutableArray *_sections; int _variant; NSInteger _scope; RCSwipeToDelete *_swipe; RCRefreshControl *_refresh; RCTitleView *_titleView;
}
@end

@implementation RCGalleryCxTasksPage
- (id)init { if ((self = [super initWithStyle:UITableViewStylePlain])) { self.title = @"Codex"; _sections = [NSMutableArray new]; } return self; }
- (void)dealloc { [_swipe detach]; [_swipe release]; [_refresh release]; [_titleView release]; [_sections release]; [super dealloc]; }

+ (NSDictionary *)task:(NSString *)title time:(NSString *)time project:(NSString *)project summary:(NSString *)summary added:(NSInteger)a removed:(NSInteger)r state:(RCTaskState)s {
    return [NSDictionary dictionaryWithObjectsAndKeys:title, @"title", time, @"time", project, @"project", summary, @"summary", [NSNumber numberWithInteger:a], @"a", [NSNumber numberWithInteger:r], @"r", [NSNumber numberWithInt:s], @"s", nil];
}
- (void)fill {
    [_sections removeAllObjects];
    _swipe.title = _scope == 2 ? RCL(@"Restore") : RCL(@"Archive (action)");
    Class C = [self class];
    if (_scope == 2) {
        [_sections addObject:[NSArray arrayWithObjects:RCL(@"Archive (tab)"), [NSMutableArray arrayWithObjects:
            [C task:RCL(@"Try the stock UIWebView for Reflect") time:RCL(@"Nov 12") project:@"chatgpt-x · main" summary:RCL(@"Done · 3 files changed") added:48 removed:12 state:RCTaskIdle],
            [C task:RCL(@"Check the iPhone 4 launch") time:RCL(@"Nov 9") project:@"chatgpt-x · launch-fix" summary:RCL(@"Stopped by you") added:-1 removed:-1 state:RCTaskIdle], nil], nil]];
        return;
    }
    if (_scope == 1) {
        [_sections addObject:[NSArray arrayWithObjects:RCL(@"Today"), [NSMutableArray arrayWithObjects:
            [C task:RCL(@"Make the drawer sections configurable") time:@"21:40" project:@"chatgpt-x · main" summary:RCL(@"Done · 5 files changed, tests passed") added:184 removed:31 state:RCTaskIdle], nil], nil]];
        [_sections addObject:[NSArray arrayWithObjects:RCL(@"Earlier"), [NSMutableArray arrayWithObjects:
            [C task:RCL(@"Release notes for 1.0.1") time:RCL(@"Mon") project:@"chatgpt-x · main" summary:RCL(@"Done · README updated") added:12 removed:3 state:RCTaskIdle],
            [C task:RCL(@"Tests for the date parser") time:RCL(@"Sun") project:@"enpass-toolkit · main" summary:RCL(@"Failed: 1 of 14 tests fails, see the last command") added:-1 removed:-1 state:RCTaskFailed], nil], nil]];
        return;
    }
    [_sections addObject:[NSArray arrayWithObjects:RCL(@"Waiting for you"), [NSMutableArray arrayWithObjects:
        [C task:RCL(@"Fix QR pairing on iPhone 5") time:@"01:04" project:@"chatgpt-x · main" summary:RCL(@"Asks to run: tests/codex-pair/run.sh") added:120 removed:8 state:RCTaskAttention],
        [C task:RCL(@"Design the Codex section") time:@"00:52" project:@"chatgpt-x · codex-ui" summary:RCL(@"Plan is ready: 6 steps. Run it?") added:-1 removed:-1 state:RCTaskAttention], nil], nil]];
    [_sections addObject:[NSArray arrayWithObjects:RCL(@"Running"), [NSMutableArray arrayWithObjects:
        [C task:RCL(@"Update the kit gallery screenshots") time:@"00:47" project:@"chatgpt-x · main" summary:RCL(@"Running: gmake package (2 min)") added:-1 removed:-1 state:RCTaskRunning], nil], nil]];
    [_sections addObject:[NSArray arrayWithObjects:RCL(@"Today"), [NSMutableArray arrayWithObjects:
        [C task:RCL(@"Make the drawer sections configurable") time:@"21:40" project:@"chatgpt-x · main" summary:RCL(@"Done · 5 files changed, tests passed") added:184 removed:31 state:RCTaskIdle],
        [C task:RCL(@"Collect the OpenRevive release picture") time:@"18:05" project:@"code · main" summary:RCL(@"Done · report in RELEASE.md") added:96 removed:0 state:RCTaskIdle], nil], nil]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _titleView = [[RCTitleView alloc] initWithFrame:CGRectMake(0, 0, 200, 44)];
    [_titleView addTarget:self action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _titleView;
    self.navigationItem.rightBarButtonItem = RCCxGlyphItem(@"compose", self, @selector(compose), RCL(@"New task"));
    self.tableView.rowHeight = 80;
    _swipe = [[RCSwipeToDelete alloc] initWithTableView:self.tableView]; _swipe.delegate = self;
    _refresh = [[RCRefreshControl alloc] init]; self.refreshControl = _refresh; [_refresh addTarget:self action:@selector(refreshed) forControlEvents:UIControlEventValueChanged];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(render) name:RCThemeAppearanceDidChangeNotification object:nil];
    [self fill]; [self render];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(0, 0, 170, 30)] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 2; l.font = [UIFont boldSystemFontOfSize:11]; l.textColor = [UIColor whiteColor];
    l.shadowColor = [UIColor colorWithWhite:0 alpha:.45]; l.shadowOffset = CGSizeMake(0, -1);
    l.text = _variant == 4 ? RCL(@"No connection to the computer") : [NSString stringWithFormat:@"%@\n%@", RCL(@"Updated at 01:04"), RCL(@"5 tasks")];
    self.toolbarItems = [NSArray arrayWithObjects:RCCxGlyphItem(@"sliders", self, @selector(filter), RCL(@"Filter")), flex, [[[UIBarButtonItem alloc] initWithCustomView:l] autorelease], flex, RCCxGlyphItem(@"gear", self, @selector(settings), RCL(@"Codex settings")), nil];
    [self.navigationController setToolbarHidden:_variant == 3 animated:a];
    [RCTheme styleToolbar:self.navigationController.toolbar];
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }

- (void)render {
    BOOL dark = [RCTheme isDark];
    [_titleView setTitle:@"Codex" subtitle:(_variant == 3 ? RCL(@"No computer") : RCCxComputer()) lamp:(_variant == 4 ? RCLampWarn : RCLampOK) showsLamp:(_variant != 3) caret:YES];
    self.tableView.backgroundColor = dark ? [RCTheme cardColor] : [UIColor whiteColor];
    self.tableView.separatorColor = RCHex(dark ? 0x2c3d35 : 0xdde3df);
    if (_variant == 3) {
        UIView *bg = [[[UIView alloc] initWithFrame:self.tableView.bounds] autorelease]; bg.backgroundColor = [RCTheme contentBackgroundColor];
        RCEmptyStateView *e = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease];
        e.glyph = @"devices"; e.title = RCL(@"Connect a computer");
        e.message = RCL(@"Codex works on your Mac or PC, or in a cloud environment. The iPhone follows the tasks, answers Codex and starts new ones.");
        e.primaryTitle = RCL(@"Connect Computer"); e.secondaryTitle = RCL(@"Cloud Environments");
        [e.primaryButton addTarget:self action:@selector(pair) forControlEvents:UIControlEventTouchUpInside];
        [e.secondaryButton addTarget:self action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
        CGFloat w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320;
        e.frame = CGRectMake(0, 20, w, [e heightForWidth:w]); e.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [bg addSubview:e]; self.tableView.backgroundView = bg; self.tableView.tableHeaderView = nil; self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        self.tableView.scrollEnabled = NO; [self.tableView reloadData]; return;
    }
    self.tableView.backgroundView = nil; self.tableView.scrollEnabled = YES; self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    UIView *head = [[[UIView alloc] initWithFrame:CGRectZero] autorelease]; CGFloat y = 0, w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320;
    if (_variant == 4) {
        RCBannerView *b = [[[RCBannerView alloc] initWithKind:RCBannerWarning text:[NSString stringWithFormat:RCL(@"No connection to %@. The list was saved at 00:58."), RCCxComputer()] actionTitle:RCL(@"Retry")] autorelease];
        CGFloat bh = [b heightForWidth:w]; b.frame = CGRectMake(0, 0, w, bh); [head addSubview:b]; y = bh;
    }
    UISearchBar *s = [[[UISearchBar alloc] initWithFrame:CGRectMake(0, y, w, 44)] autorelease];
    s.placeholder = RCL(@"Search tasks"); s.scopeButtonTitles = [NSArray arrayWithObjects:RCL(@"Active"), RCL(@"Done"), RCL(@"Archive (tab)"), nil];
    s.showsScopeBar = YES; s.selectedScopeButtonIndex = _scope; s.delegate = self; [s sizeToFit]; s.frame = CGRectMake(0, y, w, s.frame.size.height);
    [head addSubview:s]; y += s.frame.size.height;
    head.frame = CGRectMake(0, 0, w, y);
    self.tableView.tableHeaderView = head;
    [self.tableView reloadData];
}
- (void)searchBar:(UISearchBar *)bar selectedScopeButtonIndexDidChange:(NSInteger)scope { _scope = scope; [_swipe hideAnimated:NO]; [self fill]; [self.tableView reloadData]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _variant == 3 ? 0 : (NSInteger)_sections.count; }
- (NSMutableArray *)rows:(NSInteger)s { return [[_sections objectAtIndex:(NSUInteger)s] objectAtIndex:1]; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)[self rows:s].count; }
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    RCListHeaderView *h = [[[RCListHeaderView alloc] initWithFrame:CGRectMake(0, 0, t.bounds.size.width, [RCListHeaderView height])] autorelease];
    h.title = [[_sections objectAtIndex:(NSUInteger)s] objectAtIndex:0]; h.detail = [NSString stringWithFormat:@"%lu", (unsigned long)[self rows:s].count]; return h;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return [RCListHeaderView height]; }
- (NSDictionary *)taskAt:(NSIndexPath *)p { return [[self rows:p.section] objectAtIndex:(NSUInteger)p.row]; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p { return [RCTaskCell heightForSummary:[[self taskAt:p] objectForKey:@"summary"] width:t.bounds.size.width]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    RCTaskCell *c = (RCTaskCell *)[t dequeueReusableCellWithIdentifier:[RCTaskCell reuseIdentifier]];
    if (!c) c = [[[RCTaskCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:[RCTaskCell reuseIdentifier]] autorelease];
    NSDictionary *d = [self taskAt:p];
    c.taskTitle = [d objectForKey:@"title"]; c.time = [d objectForKey:@"time"]; c.project = [d objectForKey:@"project"]; c.summary = [d objectForKey:@"summary"];
    c.added = [[d objectForKey:@"a"] integerValue]; c.removed = [[d objectForKey:@"r"] integerValue]; c.state = (RCTaskState)[[d objectForKey:@"s"] intValue];
    c.archived = _scope == 2; c.accessibilityIdentifier = @"chat.codex.task";
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    RCTaskState s = (RCTaskState)[[[self taskAt:p] objectForKey:@"s"] intValue];
    UIViewController *vc = [[[NSClassFromString(@"RCGalleryCxTaskPage") alloc] init] autorelease];
    int v = s == RCTaskAttention ? (p.row == 0 ? 3 : 4) : s == RCTaskRunning ? 0 : 5;
    [vc performSelector:@selector(setVariantNumber:) withObject:[NSNumber numberWithInt:v]];
    [self.navigationController pushViewController:vc animated:YES];
}
- (BOOL)swipeToDelete:(RCSwipeToDelete *)s canDeleteRowAtIndexPath:(NSIndexPath *)p { return YES; }
- (void)swipeToDelete:(RCSwipeToDelete *)s deleteRowAtIndexPath:(NSIndexPath *)p {
    [[self rows:p.section] removeObjectAtIndex:(NSUInteger)p.row];
    [self.tableView deleteRowsAtIndexPaths:[NSArray arrayWithObject:p] withRowAnimation:UITableViewRowAnimationFade];
    RCGalleryHUD(self.view, _scope == 2 ? RCL(@"Restored") : RCL(@"Archived"));
}
- (void)refreshed { [_refresh performSelector:@selector(endRefreshing) withObject:nil afterDelay:1.2]; }
- (void)where { [self presentViewController:RCCxModal([[[NSClassFromString(@"RCGalleryCxWherePage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)compose { [self presentViewController:RCCxModal([[[NSClassFromString(@"RCGalleryCxComposePage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)pair { [self presentViewController:RCCxModal([[[NSClassFromString(@"RCGalleryCxPairPage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)settings { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxProfilePage") alloc] init] autorelease] animated:YES]; }
- (void)filter {
    RCChecklistViewController *c = [[[RCChecklistViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
    c.title = RCL(@"Show"); c.delegate = self;
    c.sections = [NSArray arrayWithObjects:
        [RCChecklistSection sectionWithTitle:RCL(@"Project") rows:[NSArray arrayWithObjects:[RCChecklistRow rowWithTitle:RCL(@"All projects") detail:nil checked:YES], [RCChecklistRow rowWithTitle:@"chatgpt-x" detail:@"~/Projects/chatgpt-x" checked:NO], [RCChecklistRow rowWithTitle:@"code" detail:@"~/Projects/code" checked:NO], [RCChecklistRow rowWithTitle:@"enpass-toolkit" detail:@"~/Projects/enpass-toolkit" checked:NO], nil]],
        [RCChecklistSection sectionWithTitle:RCL(@"Order") rows:[NSArray arrayWithObjects:[RCChecklistRow rowWithTitle:RCL(@"Waiting first") detail:nil checked:YES], [RCChecklistRow rowWithTitle:RCL(@"Newest first") detail:nil checked:NO], [RCChecklistRow rowWithTitle:RCL(@"By project") detail:nil checked:NO], nil]], nil];
    [self.navigationController pushViewController:c animated:YES];
}
- (BOOL)checklist:(RCChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { return YES; }
- (void)checklist:(RCChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {
    NSMutableArray *secs = [NSMutableArray array];
    for (NSUInteger i = 0; i < c.sections.count; i++) {
        RCChecklistSection *sec = [c.sections objectAtIndex:i]; NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger j = 0; j < sec.rows.count; j++) { RCChecklistRow *o = [sec.rows objectAtIndex:j]; [rows addObject:[RCChecklistRow rowWithTitle:o.title detail:o.detail checked:(i == s ? j == r : o.checked)]]; }
        [secs addObject:[RCChecklistSection sectionWithTitle:sec.title rows:rows]];
    }
    c.sections = secs;
}
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; if (_variant == 5) _scope = 2; [self fill]; [self viewWillAppear:NO]; [self render]; }
@end

#pragma mark - 2 · Where to run (Settings › Wi-Fi)

@interface RCGalleryCxWherePage : RCFormViewController <RCFormDelegate, RCChecklistDelegate> { NSUInteger _sel; BOOL _searching; }
@end
@implementation RCGalleryCxWherePage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = RCL(@"Where to Run"); self.delegate = self; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)] autorelease];
    [self bind];
}
- (void)done { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (RCFormRow *)place:(NSString *)title sub:(NSString *)sub lamp:(RCLampState)lamp index:(NSUInteger)i {
    RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:title]; r.subtitle = sub; r.leadingCheck = YES; r.checked = i == _sel; r.detailButton = YES;
    r.showsLamp = lamp != RCLampOff; r.lamp = lamp; r.userInfo = [NSNumber numberWithUnsignedInteger:i]; r.identifier = @"chat.codex.where"; return r;
}
- (void)bind {
    RCFormRow *other = [RCFormRow rowWithKind:RCFormRowValue title:RCL(@"Other Computer…")]; other.leadingCheck = YES; other.disclosure = YES; other.userInfo = @"pair";
    RCFormSection *pcs = [RCFormSection sectionWithTitle:RCL(@"Computers") rows:[NSArray arrayWithObjects:
        [self place:RCCxComputer() sub:RCL(@"Online · Codex 0.48 · via ChatGPT") lamp:RCLampOK index:0],
        [self place:@"dev-server" sub:RCL(@"Online · SSH 192.168.1.20") lamp:RCLampOK index:1],
        [self place:RCL(@"Mac mini (office)") sub:RCL(@"Offline · seen yesterday at 19:12") lamp:RCLampOff index:2], other, nil]];
    pcs.busy = _searching;
    RCFormSection *cloud = [RCFormSection sectionWithTitle:RCL(@"Cloud") rows:[NSArray arrayWithObjects:
        [self place:@"chatgpt-x" sub:RCL(@"openrevive/chatgpt-x · Ubuntu 24.04") lamp:RCLampOff index:3],
        [self place:@"code" sub:RCL(@"openrevive/code · Ubuntu 24.04") lamp:RCLampOff index:4], nil]];
    cloud.footer = RCL(@"Codex must be open on the computer. New cloud environments are created in Codex on the computer or on chatgpt.com.");
    self.sections = [NSArray arrayWithObjects:pcs, cloud, nil];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if ([row.userInfo isEqual:@"pair"]) { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxPairPage") alloc] init] autorelease] animated:YES]; return; }
    _sel = [row.userInfo unsignedIntegerValue]; [self bind];
}
- (void)form:(RCFormViewController *)f didTapDetailOfRow:(RCFormRow *)row {
    NSUInteger i = [row.userInfo unsignedIntegerValue];
    if (i >= 3) {
        RCChecklistViewController *c = [[[RCChecklistViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
        c.title = row.title; c.delegate = self; c.busy = YES; [c performSelector:@selector(setBusy:) withObject:nil afterDelay:1.5];
        c.sections = [NSArray arrayWithObject:[RCChecklistSection sectionWithTitle:RCL(@"Computers for cloud tasks") rows:[NSArray arrayWithObjects:[RCChecklistRow rowWithTitle:RCL(@"Any available") detail:RCL(@"Codex picks a free machine") checked:YES], [RCChecklistRow rowWithTitle:@"cx-runner-2" detail:RCL(@"4 cores · 16 GB · free") checked:NO], [RCChecklistRow rowWithTitle:@"cx-runner-5" detail:RCL(@"8 cores · 32 GB · busy") checked:NO], nil]]];
        c.footerText = RCL(@"The list refreshes when you open it.");
        [self.navigationController pushViewController:c animated:YES]; return;
    }
    UIViewController *vc = [[[NSClassFromString(@"RCGalleryCxComputerPage") alloc] init] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}
- (BOOL)checklist:(RCChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { return YES; }
- (void)checklist:(RCChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {}
- (void)openVariant:(NSNumber *)n { _searching = [n intValue] == 3; [self bind]; }
@end

#pragma mark - 3 · Computer (Wi-Fi network details)

@interface RCGalleryCxComputerPage : RCFormViewController <RCFormDelegate, UIActionSheetDelegate, UIAlertViewDelegate> { NSString *_name; BOOL _use; }
@end
@implementation RCGalleryCxComputerPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { _name = [RCCxComputer() copy]; _use = YES; self.title = RCL(@"Computer"); self.delegate = self; } return self; }
- (void)dealloc { [_name release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; [self bind]; }
- (RCFormRow *)value:(NSString *)t :(NSString *)v { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:t]; r.value = v; return r; }
- (void)bind {
    RCDeviceHeaderView *h = [[[RCDeviceHeaderView alloc] initWithFrame:CGRectZero] autorelease];
    h.glyph = @"devices"; h.tile = RCTileGraphite; h.name = _name; h.status = _use ? RCL(@"Online · via ChatGPT") : RCL(@"Paired · not used for tasks"); h.lamp = _use ? RCLampOK : RCLampOff;
    self.headerView = h;
    RCFormRow *name = [self value:RCL(@"Name") :_name]; name.disclosure = YES; name.userInfo = @"name";
    RCFormSection *info = [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:name, [self value:RCL(@"System") :@"macOS 15.1"], [self value:@"Codex" :@"0.48.0"], [self value:RCL(@"Connection") :RCL(@"ChatGPT · QR")], [self value:RCL(@"Last contact") :RCL(@"today, 01:04")], nil]];
    RCFormRow *use = [RCFormRow rowWithKind:RCFormRowSwitch title:RCL(@"Use for Tasks")]; use.on = _use;
    RCFormSection *u = [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:use]];
    u.footer = RCL(@"When off, the computer stays paired but is not offered for new tasks.");
    RCFormRow *key = [RCFormRow rowWithKind:RCFormRowNote title:RCL(@"This iPhone's key")];
    key.subtitle = RCL(@"The key is held by ssh-agent (OpenSSH from Cydia) and never leaves it. After the iPhone restarts, pair the computer again.");
    RCFormSection *k = [RCFormSection sectionWithTitle:RCL(@"This iPhone's key") rows:[NSArray arrayWithObject:key]];
    RCFormRow *forget = [RCFormRow rowWithKind:RCFormRowButton title:RCL(@"Forget This Computer")]; forget.destructive = YES; forget.userInfo = @"forget";
    self.sections = [NSArray arrayWithObjects:info, u, k, [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:forget]], nil];
}
- (void)form:(RCFormViewController *)f didToggleRow:(RCFormRow *)row { _use = row.on; [self bind]; }
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if ([row.userInfo isEqual:@"forget"]) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:RCL(@"Tasks on this computer stay on it. To use it from the iPhone again, pair it again.") delegate:self cancelButtonTitle:RCL(@"Cancel") destructiveButtonTitle:RCL(@"Forget This Computer") otherButtonTitles:nil] autorelease];
        [s showInView:self.view]; return;
    }
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:RCL(@"Computer name") message:RCL(@"Shown only on this iPhone.") delegate:self cancelButtonTitle:RCL(@"Cancel") otherButtonTitles:RCL(@"Save"), nil] autorelease];
    a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = _name; [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i == 1 && [a textFieldAtIndex:0].text.length) { [_name release]; _name = [[a textFieldAtIndex:0].text copy]; [self bind]; } }
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i { if (i == s.destructiveButtonIndex) [self.navigationController popViewControllerAnimated:YES]; }
@end

#pragma mark - 4 · Add a computer (Setup Assistant)

@interface RCGalleryCxPairPage : RCGalleryCxStack { RCCodeEntryView *_code; }
@end
@implementation RCGalleryCxPairPage
- (id)init { if ((self = [super init])) self.title = RCL(@"Add Computer"); return self; }
- (void)dealloc { [_code release]; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.navigationController.viewControllers.count == 1) self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
}
- (void)close { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (RCEmptyStateView *)hero:(NSString *)glyph title:(NSString *)t message:(NSString *)m {
    RCEmptyStateView *e = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease]; e.glyph = glyph; e.title = t; e.message = m; return e;
}
- (RCButton *)button:(RCButtonStyle)st title:(NSString *)t action:(SEL)a { RCButton *b = [RCButton buttonWithStyle:st title:t]; b.frame = CGRectMake(0, 0, 300, 44); [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside]; return b; }
- (void)build {
    self.navigationItem.rightBarButtonItem = nil; [_code release]; _code = nil;
    if (_variant == 6) {
        RCEmptyStateView *e = [self hero:@"key" title:RCL(@"OpenSSH is needed") message:RCL(@"Codex keeps this iPhone's key in ssh-agent from the OpenSSH package, so the key cannot be copied out of the app. Install OpenSSH in Cydia, then come back here.")];
        e.primaryTitle = RCL(@"Install in Cydia"); e.secondaryTitle = RCL(@"Not Now");
        [e.secondaryButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [self add:e inset:0 space:0]; return;
    }
    if (_variant == 3) {
        self.title = RCL(@"Enter Code");
        UIBarButtonItem *next = [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Next") style:UIBarButtonItemStyleDone target:self action:@selector(next)] autorelease];
        next.enabled = NO; self.navigationItem.rightBarButtonItem = next;
        [self add:[self hero:nil title:RCL(@"Code from the computer") message:RCL(@"Type the code shown under the QR code in Codex on the computer.")] inset:0 space:0];
        _code = [[RCCodeEntryView alloc] initWithFrame:CGRectZero]; [_code addTarget:self action:@selector(codeChanged) forControlEvents:UIControlEventValueChanged];
        [self add:_code inset:10 space:10];
        [_code performSelector:@selector(becomeFirstResponder) withObject:nil afterDelay:.5];
        return;
    }
    if (_variant == 4 || _variant == 5) {
        self.title = RCL(@"Pairing");
        [self add:[self hero:@"devices" title:RCCxComputer() message:nil] inset:0 space:0];
        RCSetupStepsView *s = [[[RCSetupStepsView alloc] initWithFrame:CGRectZero] autorelease];
        s.steps = [NSArray arrayWithObjects:
            [RCSetupStep stepWithTitle:RCL(@"ChatGPT sign-in confirmed") detail:nil state:RCSetupStepDone],
            [RCSetupStep stepWithTitle:RCL(@"Key for this iPhone created") detail:RCL(@"Held by ssh-agent") state:RCSetupStepDone],
            [RCSetupStep stepWithTitle:RCL(@"Pairing with the computer") detail:(_variant == 5 ? RCL(@"The code has expired. Show a new code on the computer and try again.") : nil) state:(_variant == 5 ? RCSetupStepFailed : RCSetupStepBusy)],
            [RCSetupStep stepWithTitle:RCL(@"Checking the connection") detail:nil state:RCSetupStepPending], nil];
        [self add:s inset:40 space:24];
        if (_variant == 5) { [self add:[self button:RCButtonStyleLargeGreen title:RCL(@"Scan Again") action:@selector(close)] inset:28 space:12]; [self add:[self button:RCButtonStyleLarge title:RCL(@"Enter Code") action:@selector(enterCode)] inset:28 space:10]; }
        return;
    }
    if (_variant == 8) {
        RCEmptyStateView *e = [self hero:@"check" title:[NSString stringWithFormat:RCL(@"%@ is paired"), RCCxComputer()] message:RCL(@"New tasks will run on this computer. You can choose another one in the title of the task list.")];
        e.primaryTitle = RCL(@"Done"); [e.primaryButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [self add:e inset:0 space:0]; return;
    }
    [self add:[self hero:@"devices" title:RCL(@"Pair a computer") message:RCL(@"The iPhone controls Codex running on your Mac or PC.")] inset:0 space:0];
    RCSetupStepsView *s = [[[RCSetupStepsView alloc] initWithFrame:CGRectZero] autorelease]; s.dimsPending = NO;
    s.steps = [NSArray arrayWithObjects:
        [RCSetupStep stepWithTitle:RCL(@"Open Codex on the computer") detail:RCL(@"Signed in to the same ChatGPT account.") state:RCSetupStepPending],
        [RCSetupStep stepWithTitle:RCL(@"Settings › Remote control") detail:nil state:RCSetupStepPending],
        [RCSetupStep stepWithTitle:RCL(@"Show the QR code") detail:RCL(@"A code like ABCD-EFGH is shown under it.") state:RCSetupStepPending], nil];
    [self add:s inset:40 space:26];
    [self add:[self button:RCButtonStyleLargeGreen title:RCL(@"Scan QR Code") action:@selector(scan)] inset:28 space:12];
    [self add:[self button:RCButtonStyleLarge title:RCL(@"Enter Code") action:@selector(enterCode)] inset:28 space:18];
    RCButton *ssh = [RCButton buttonWithStyle:RCButtonStylePill title:RCL(@"Connect over SSH…")]; [ssh sizeToFit];
    ssh.frame = CGRectMake(0, 0, ssh.frame.size.width + 24, 26); [ssh addTarget:self action:@selector(ssh) forControlEvents:UIControlEventTouchUpInside];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 26)] autorelease]; ssh.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin; ssh.center = CGPointMake(150, 13); [box addSubview:ssh];
    [self add:box inset:10 space:10];
}
- (void)codeChanged { self.navigationItem.rightBarButtonItem.enabled = _code.complete; }
- (void)next { [_code resignFirstResponder]; [self push:4]; }
- (void)push:(int)v { RCGalleryCxPairPage *p = [[[RCGalleryCxPairPage alloc] init] autorelease]; [p openVariant:[NSNumber numberWithInt:v]]; [self.navigationController pushViewController:p animated:YES]; }
- (void)scan { [self push:4]; }
- (void)enterCode { [self push:3]; }
- (void)ssh { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxSSHPage") alloc] init] autorelease] animated:YES]; }
- (void)openVariant:(NSNumber *)n {
    if ([n intValue] == 7 && self.isViewLoaded) { [self ssh]; return; }
    [super openVariant:n];
}
@end

@interface RCGalleryCxSSHPage : RCFormViewController <RCFormDelegate> @end
@implementation RCGalleryCxSSHPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = @"SSH"; self.delegate = self; } return self; }
- (RCFormRow *)field:(NSString *)t ph:(NSString *)ph { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowText title:t]; r.placeholder = ph; return r; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Connect") style:UIBarButtonItemStyleDone target:nil action:nil] autorelease];
    self.headerText = RCL(@"For a computer that Codex reaches over SSH: a server or a Mac with Remote Login turned on.");
    RCFormSection *host = [RCFormSection sectionWithTitle:RCL(@"Computer") rows:[NSArray arrayWithObjects:[self field:RCL(@"Host") ph:RCL(@"Host: 192.168.1.20")], [self field:RCL(@"Port") ph:RCL(@"Port: 22")], [self field:RCL(@"User") ph:RCL(@"User: oz")], nil]];
    RCFormRow *key = [RCFormRow rowWithKind:RCFormRowNote title:@"key"]; key.subtitle = @"ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAI… iphone5-codex";
    RCFormRow *copy = [RCFormRow rowWithKind:RCFormRowButton title:RCL(@"Copy Public Key")];
    RCFormSection *k = [RCFormSection sectionWithTitle:RCL(@"This iPhone's key") rows:[NSArray arrayWithObjects:key, copy, nil]];
    k.footer = RCL(@"Add the key to ~/.ssh/authorized_keys on the computer.");
    self.sections = [NSArray arrayWithObjects:host, k, nil];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row { RCGalleryHUD(self.view, RCL(@"Copied")); }
@end

#pragma mark - 5 · New task (Mail compose)

@interface RCGalleryCxComposePage : UIViewController <UIActionSheetDelegate> { UIScrollView *_scroll; NSMutableArray *_fields; UITextView *_text; NSString *_branch; }
@end
@implementation RCGalleryCxComposePage
- (id)init { if ((self = [super init])) { self.title = RCL(@"New Task"); _fields = [NSMutableArray new]; _branch = [RCL(@"main · new worktree") copy]; } return self; }
- (void)dealloc { [_scroll release]; [_fields release]; [_text release]; [_branch release]; [super dealloc]; }
- (RCComposeFieldView *)field:(NSString *)label value:(NSString *)v action:(SEL)a {
    RCComposeFieldView *f = [[[RCComposeFieldView alloc] initWithFrame:CGRectZero] autorelease]; f.label = label; f.value = v;
    if (a) [f addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:f]; [_fields addObject:f]; return f;
}
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [v addSubview:_scroll];
    self.view = v;
    RCComposeFieldView *where = [self field:RCL(@"Where:") value:RCCxComputer() action:@selector(where)]; where.lamp = RCLampOK;
    [self field:RCL(@"Project:") value:@"~/Projects/chatgpt-x" action:@selector(project)];
    [self field:RCL(@"Branch:") value:_branch action:@selector(branch)];
    [self field:RCL(@"Model:") value:RCL(@"GPT-5.5 · high") action:@selector(options)];
    [self field:RCL(@"Permissions:") value:RCL(@"Ask before risky commands") action:@selector(policy)];
    RCComposeFieldView *plan = [self field:RCL(@"Plan first") value:nil action:NULL]; plan.showsSwitch = YES;
    _text = [[UITextView alloc] initWithFrame:CGRectZero]; _text.backgroundColor = [UIColor clearColor]; _text.scrollEnabled = NO;
    _text.attributedText = [[[NSAttributedString alloc] initWithString:RCL(@"Pairing by QR fails on the iPhone 5. Read the device log, find the cause and fix it. Run the offline tests before finishing.") attributes:RCTextViewAttributes([UIFont systemFontOfSize:16], [RCTheme answerTextColor])] autorelease];
    [_scroll addSubview:_text];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Start") style:UIBarButtonItemStyleDone target:self action:@selector(start)] autorelease];
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    self.toolbarItems = [NSArray arrayWithObjects:RCCxGlyphItem(@"camera", nil, NULL, RCL(@"Take Photo")), RCCxGlyphItem(@"photo", nil, NULL, RCL(@"Choose Photo")), RCCxGlyphItem(@"file", self, @selector(project), RCL(@"Add a project file")), flex, nil];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:NO animated:a]; [RCTheme styleToolbar:self.navigationController.toolbar]; [self viewDidLayoutSubviews]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; if (!self.presentingViewController) [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    BOOL dark = [RCTheme isDark];
    self.view.backgroundColor = _scroll.backgroundColor = dark ? [RCTheme cardColor] : [UIColor whiteColor];
    CGFloat w = self.view.bounds.size.width, y = 0;
    for (RCComposeFieldView *f in _fields) { f.frame = CGRectMake(0, y, w, [RCComposeFieldView height]); y += [RCComposeFieldView height]; }
    CGFloat th = MAX(160, ceil([_text sizeThatFits:CGSizeMake(w - 8, 2000)].height));
    _text.frame = CGRectMake(4, y + 4, w - 8, th);
    _scroll.contentSize = CGSizeMake(w, y + th + 20);
}
- (void)close { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (void)start { RCGalleryHUD(self.view, RCL(@"Task started")); [self performSelector:@selector(close) withObject:nil afterDelay:.8]; }
- (void)where { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxWherePage") alloc] init] autorelease] animated:YES]; }
- (void)project { UIViewController *f = [[[NSClassFromString(@"RCGalleryCxFilesPage") alloc] init] autorelease]; [f performSelector:@selector(setPickerNumber:) withObject:[NSNumber numberWithInt:1]]; [self.navigationController pushViewController:f animated:YES]; }
- (void)options { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxOptionsPage") alloc] init] autorelease] animated:YES]; }
- (void)policy { UIViewController *o = [[[NSClassFromString(@"RCGalleryCxOptionsPage") alloc] init] autorelease]; [o performSelector:@selector(openVariant:) withObject:[NSNumber numberWithInt:3]]; [self.navigationController pushViewController:o animated:YES]; }
- (void)branch {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:RCL(@"Where should Codex make its changes?") delegate:self cancelButtonTitle:RCL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:RCL(@"New Branch in a Separate Worktree"), RCL(@"Current Branch (main)"), nil] autorelease];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i == s.cancelButtonIndex) return;
    [_branch release]; _branch = [(i == 0 ? RCL(@"main · new worktree") : RCL(@"main · in place")) copy];
    ((RCComposeFieldView *)[_fields objectAtIndex:2]).value = _branch;
}
@end

#pragma mark - 6 · Task (Messages history)

@interface RCGalleryCxTaskPage : RCGalleryCxStack <UIActionSheetDelegate, RCApprovalPartViewDelegate, RCPlanPartViewDelegate, RCRatingRowViewDelegate, RCFileChangesPartViewDelegate, RCClarifyPartViewDelegate, UIAlertViewDelegate> { RCTitleView *_titleView; NSString *_taskTitle; }
@end
@implementation RCGalleryCxTaskPage
- (id)init { if ((self = [super init])) { _taskTitle = [RCL(@"Fix QR pairing on iPhone 5") copy]; } return self; }
- (void)dealloc { [_titleView release]; [_taskTitle release]; [super dealloc]; }
- (void)setVariantNumber:(NSNumber *)n { _variant = [n intValue]; }
- (void)viewDidLoad {
    _titleView = [[RCTitleView alloc] initWithFrame:CGRectMake(0, 0, 200, 44)];
    self.navigationItem.titleView = _titleView;
    [super viewDidLoad];
}
- (RCTerminalPartView *)terminal:(NSString *)cmd lines:(NSArray *)lines running:(BOOL)run exit:(NSInteger)ex {
    RCTerminalPartView *t = [[[RCTerminalPartView alloc] initWithFrame:CGRectZero] autorelease];
    t.command = cmd; t.outputLines = lines; t.state = run ? RCTerminalRunning : RCTerminalFinished; t.exitCode = ex; t.duration = run ? -1 : 6.4; t.stopAvailable = run; t.delegate = self; return t;
}
- (RCAnswerCardView *)answer:(NSString *)text {
    RCAnswerCardView *a = [[[RCAnswerCardView alloc] initWithFrame:CGRectZero] autorelease];
    a.assistantName = @"Codex"; a.textMode = RCAnswerTextMarkdown; a.text = text; a.state = RCAnswerDone; a.actionBar.hidden = YES; return a;
}
- (RCTimelineNoteView *)note:(RCTimelineNoteStyle)st text:(NSString *)t lamp:(RCLampState)l { RCTimelineNoteView *n = [[[RCTimelineNoteView alloc] initWithStyle:st] autorelease]; n.text = t; n.lamp = l; return n; }
- (void)build {
    BOOL sub = _variant == 6, done = _variant == 5, running = _variant == 0;
    NSString *status = sub ? RCL(@"subagent · read only") : done ? RCL(@"done · chatgpt-x") : running ? RCL(@"running · chatgpt-x") : RCL(@"waits for you · chatgpt-x");
    [_titleView setTitle:(sub ? @"Explorer" : _taskTitle) subtitle:status lamp:(done ? RCLampOK : running ? RCLampBusy : sub ? RCLampOff : RCLampInfo) showsLamp:!sub caret:NO];
    self.navigationItem.rightBarButtonItem = sub ? nil : RCCxGlyphItem(@"more", self, @selector(more), RCL(@"Task actions"));
    if (sub) {
        [self pin:[self note:RCTimelineNoteCapsule text:[NSString stringWithFormat:RCL(@"Read only · a subagent of «%@»"), _taskTitle] lamp:RCLampInfo]];
        [self add:[self answer:RCL(@"Reading the relay code: **OR6CodexPairRelay.m** and the session in **OR6CodexSession.m**.")]];
        [self add:[self terminal:@"rg -n \"emittedAtMs\" ios/api/codex" lines:[NSArray arrayWithObject:@"(no matches)"] running:NO exit:1]];
        [self add:[self answer:RCL(@"The session rejects any message key it does not know. Live app-servers add **emittedAtMs** to notifications.")]];
        return;
    }
    RCGoalStripView *goal = [[[RCGoalStripView alloc] initWithFrame:CGRectZero] autorelease]; goal.goal = RCL(@"Pairing works on iPhone 5"); goal.budgetUsed = done ? .64 : .42;
    [self add:goal];
    RCChangesStripView *strip = [[[RCChangesStripView alloc] initWithFrame:CGRectZero] autorelease]; strip.fileCount = 4; strip.added = 337; strip.removed = 13;
    [strip addTarget:self action:@selector(changes) forControlEvents:UIControlEventTouchUpInside];
    [self add:strip];
    RCButton *earlier = [RCButton buttonWithStyle:RCButtonStylePill title:RCL(@"Load Earlier Events")]; [earlier sizeToFit];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 26)] autorelease]; earlier.frame = CGRectMake(0, 0, earlier.frame.size.width + 24, 26); earlier.center = CGPointMake(150, 13); earlier.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin; [box addSubview:earlier];
    [self add:box];
    RCUserMessageView *u = [[[RCUserMessageView alloc] initWithFrame:CGRectZero] autorelease]; u.text = RCL(@"Pairing by QR fails on the iPhone 5. Read the device log, find the cause and fix it."); [self add:u inset:10 space:0];
    [self add:[self answer:RCL(@"The server rejects the device key: it is **software_exportable**. I will keep the key in ssh-agent from OpenSSH and label it *os_protected_nonextractable*.")]];
    [self add:[self terminal:@"tests/codex-pair/run.sh" lines:[NSArray arrayWithObjects:@"CODEX_AGENT_OK assertions=35", @"CODEX_PAIR_OK assertions=118", @"CODEX_SESSION_OK assertions=33", nil] running:NO exit:0]];
    RCFileChangesPartView *files = [[[RCFileChangesPartView alloc] initWithFrame:CGRectZero] autorelease]; files.changes = RCCxChanges(); files.changesDelegate = self; [self add:files];
    RCTaskPartView *agents = [[[RCTaskPartView alloc] initWithGlyph:@"person" tile:RCTileTeal] autorelease];
    agents.title = RCL(@"Subagents"); agents.subtitle = RCL(@"2 of 3 finished"); agents.progress = -1;
    agents.rows = [NSArray arrayWithObjects:[RCTaskRow stepWithText:RCL(@"Explorer — reads the relay code") lamp:(done ? RCLampOK : RCLampBusy)], [RCTaskRow stepWithText:RCL(@"Tester — 5 test suites passed") lamp:RCLampOK], [RCTaskRow stepWithText:RCL(@"Reviewer — 1 remark") lamp:RCLampOK], nil];
    RCButton *open = [RCButton buttonWithStyle:RCButtonStylePill title:RCL(@"Open Explorer")]; [open addTarget:self action:@selector(subagent) forControlEvents:UIControlEventTouchUpInside];
    agents.footerButtons = [NSArray arrayWithObject:open]; [self add:agents];
    RCTaskPartView *mcp = [[[RCTaskPartView alloc] initWithGlyph:@"apps" tile:RCTilePurple] autorelease];
    mcp.title = @"github · create_pull_request"; mcp.subtitle = RCL(@"MCP tool"); mcp.progress = -1;
    mcp.rows = [NSArray arrayWithObjects:[RCTaskRow paramWithKey:RCL(@"branch") value:@"codex/qr-pairing"], [RCTaskRow stepWithText:RCL(@"Pull request #42 opened") lamp:RCLampOK], nil];
    [self add:mcp];
    [self add:[self note:RCTimelineNoteMeta text:RCL(@"hook pre-commit · clang-format · ok 0.4 s") lamp:RCLampOK] inset:16 space:4];
    [self add:[self note:RCTimelineNoteMeta text:RCL(@"hook pre-push · secrets scan · blocked 1 file") lamp:RCLampError] inset:16 space:10];
    [self add:[self note:RCTimelineNoteCapsule text:RCL(@"Connection restored · events loaded: 3") lamp:RCLampOK]];
    if (_variant == 3) {
        RCApprovalPartView *a = [[[RCApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
        a.detail = RCL(@"Run the offline tests · in ~/Projects/chatgpt-x"); a.command = @"tests/codex-pair/run.sh"; a.state = RCApprovalPending; a.approvalDelegate = self; [self add:a];
        RCApprovalPartView *net = [[[RCApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
        net.title = RCL(@"Codex asks for network access"); net.target = @"chatgpt.com"; net.targetGlyph = @"globe"; net.targetTile = RCTileBlue; net.allowTitle = RCL(@"Allow…");
        net.detail = RCL(@"Check the relay handshake"); net.command = @"curl -sI https://chatgpt.com/backend-api/codex/remote/control/client"; net.state = RCApprovalPending; net.approvalDelegate = self; [self add:net];
        RCClarifyPartView *ask = [[[RCClarifyPartView alloc] initWithFrame:CGRectMake(0, 0, 300, 200)] autorelease];
        ask.questions = [NSArray arrayWithObject:[RCClarifyQuestion questionWithText:RCL(@"Where should the device key live?") options:[NSArray arrayWithObjects:RCL(@"ssh-agent from OpenSSH"), RCL(@"Keychain of this app"), nil] multiple:NO]]; ask.delegate = self;
        [self add:ask];
    } else if (_variant == 4) {
        RCPlanPartView *plan = [[[RCPlanPartView alloc] initWithFrame:CGRectZero] autorelease];
        plan.steps = [NSArray arrayWithObjects:[RCPlanStep stepWithText:RCL(@"Map the Codex features of usefulness 3 and above") done:NO], [RCPlanStep stepWithText:RCL(@"Draw the task list, where-to-run and pairing screens") done:NO], [RCPlanStep stepWithText:RCL(@"Add the missing kit components") done:NO], [RCPlanStep stepWithText:RCL(@"Check every screen on the iPhone") done:NO], nil];
        plan.state = RCPlanProposed; plan.planDelegate = self; [self add:plan];
    } else if (done) {
        RCAnswerCardView *final = [self answer:RCL(@"Done. Pairing and the relay connect; the task list of the computer is shown. Tests pass on this Mac.")];
        RCChartPartView *chart = [[[RCChartPartView alloc] initWithFrame:CGRectZero] autorelease]; chart.title = RCL(@"Test time, s");
        chart.values = [NSArray arrayWithObjects:[NSArray arrayWithObjects:@"oauth", [NSNumber numberWithFloat:3.1], nil], [NSArray arrayWithObjects:@"agent", [NSNumber numberWithFloat:5.4], nil], [NSArray arrayWithObjects:@"pair", [NSNumber numberWithFloat:7.9], nil], [NSArray arrayWithObjects:@"session", [NSNumber numberWithFloat:4.2], nil], nil];
        final.partViews = [NSArray arrayWithObject:chart]; [self add:final];
        RCRatingRowView *rate = [[[RCRatingRowView alloc] initWithFrame:CGRectZero] autorelease]; rate.delegate = self; [self add:rate];
    } else {
        [self add:[self terminal:@"gmake phone" lines:[NSArray arrayWithObjects:@"==> Compiling OR6CodexPairRelay.m (armv7)…", @"==> Linking ChatGPTX…", nil] running:YES exit:0]];
        [self add:[self note:RCTimelineNoteActivity text:RCL(@"Codex is working…") lamp:RCLampBusy]];
    }
    RCComposerView *c = [[[RCComposerView alloc] initWithFrame:CGRectMake(0, 0, 320, 46)] autorelease];
    c.showsPlus = YES; c.stopAvailable = YES; c.placeholder = RCL(@"Reply to Codex"); c.streaming = running;
    if (_variant == 4) [c setModeChipTitle:RCL(@"Plan") glyph:@"sliders" color:RCChipPurple];
    [self setComposer:c];
}
- (void)more {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:nil delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:RCL(@"Rename"), RCL(@"Fork into a New Task"), RCL(@"Changes"), RCL(@"Commands (2)"), RCL(@"Project Files"), RCL(@"Task Settings"), RCL(@"Archive (action)"), RCL(@"Report a Problem"), nil] autorelease];
    s.cancelButtonIndex = [s addButtonWithTitle:RCL(@"Cancel")];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    NSArray *pages = [NSArray arrayWithObjects:@"", @"", @"RCGalleryCxChangesPage", @"RCGalleryCxCommandsPage", @"RCGalleryCxFilesPage", @"RCGalleryCxOptionsPage", @"", @"RCGalleryCxReportPage", nil];
    if (i == s.cancelButtonIndex || i < 0 || i >= (NSInteger)pages.count) return;
    if (i == 0) { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:RCL(@"Rename") message:nil delegate:self cancelButtonTitle:RCL(@"Cancel") otherButtonTitles:RCL(@"Save"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = _taskTitle; [a show]; return; }
    if (i == 1) { [self presentViewController:RCCxModal([[[RCGalleryCxComposePage alloc] init] autorelease]) animated:YES completion:nil]; return; }
    if (i == 6) { RCGalleryHUD(self.view, RCL(@"Archived")); return; }
    [self.navigationController pushViewController:[[[NSClassFromString([pages objectAtIndex:(NSUInteger)i]) alloc] init] autorelease] animated:YES];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i == 1 && [a textFieldAtIndex:0].text.length) { [_taskTitle release]; _taskTitle = [[a textFieldAtIndex:0].text copy]; [self reload]; } }
- (void)changes { [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxChangesPage") alloc] init] autorelease] animated:YES]; }
- (void)subagent { RCGalleryCxTaskPage *p = [[[RCGalleryCxTaskPage alloc] init] autorelease]; p->_variant = 6; [self.navigationController pushViewController:p animated:YES]; }
- (void)fileChangesPart:(RCFileChangesPartView *)part didSelectChange:(RCFileChange *)c { RCCxOpenDiff(self.navigationController, c, NO); }
- (void)approvalPartDidAllow:(RCApprovalPartView *)a {
    if (a.allowTitle.length) { UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:a.target delegate:nil cancelButtonTitle:RCL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:RCL(@"Only Now"), RCL(@"Always for This Domain"), nil] autorelease]; [s showInView:self.view]; }
    a.busy = YES; [self performSelector:@selector(allowed:) withObject:a afterDelay:.8];
}
- (void)allowed:(RCApprovalPartView *)a { a.busy = NO; a.state = RCApprovalAllowed; [self relayout]; }
- (void)approvalPartDidDeny:(RCApprovalPartView *)a { a.state = RCApprovalDenied; [self relayout]; }
- (void)planPartDidAccept:(RCPlanPartView *)p { p.busy = YES; [self performSelector:@selector(accepted:) withObject:p afterDelay:.8]; }
- (void)accepted:(RCPlanPartView *)p { p.busy = NO; p.state = RCPlanAccepted; [self relayout]; }
- (void)planPartDidAskToEdit:(RCPlanPartView *)p { [_composer becomeFirstResponder]; }
- (void)ratingRow:(RCRatingRowView *)row didRate:(NSInteger)r { row.rating = r; if (r < 0) [self.navigationController pushViewController:[[[NSClassFromString(@"RCGalleryCxReportPage") alloc] init] autorelease] animated:YES]; }
- (void)clarifyPart:(RCClarifyPartView *)part didFinishWithSelections:(NSArray *)s { RCGalleryHUD(self.view, RCL(@"Sent")); }
- (void)composerViewDidTapSend:(RCComposerView *)v { v.text = nil; RCGalleryHUD(self.view, RCL(@"Sent")); }
- (void)composerViewDidTapStop:(RCComposerView *)v { v.streaming = NO; RCGalleryHUD(self.view, RCL(@"Stopped")); }
@end

#pragma mark - 7 · Changes

@interface RCGalleryCxChangesPage : RCGalleryCxStack <RCFileChangesPartViewDelegate> { NSInteger _seg; }
@end
@implementation RCGalleryCxChangesPage
- (id)init { if ((self = [super init])) { self.title = RCL(@"Changes"); _seg = 1; } return self; }
- (void)build {
    BOOL review = _variant == 3;
    self.navigationItem.rightBarButtonItem = review ? nil : [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Review") style:UIBarButtonItemStyleBordered target:self action:@selector(review)] autorelease];
    RCSegmentedControl *seg = [[[RCSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:RCL(@"Last turn"), RCL(@"Unstaged"), RCL(@"Staged"), RCL(@"Branch"), nil] style:RCSegmentedLight] autorelease];
    seg.selectedSegmentIndex = _seg; seg.frame = CGRectMake(0, 0, 300, [RCSegmentedControl height]); [seg addTarget:self action:@selector(segment:) forControlEvents:UIControlEventValueChanged];
    [self pin:seg];
    RCStatsRowView *stats = [[[RCStatsRowView alloc] initWithFrame:CGRectZero] autorelease];
    stats.items = [NSArray arrayWithObjects:[RCStatItem itemWithValue:@"4" caption:RCL(@"files") tint:RCStatPlain], [RCStatItem itemWithValue:@"+337" caption:RCL(@"added") tint:RCStatAdded], [RCStatItem itemWithValue:@"−13" caption:RCL(@"removed") tint:RCStatRemoved], nil];
    [self add:stats];
    if (review) {
        RCTaskPartView *f = [[[RCTaskPartView alloc] initWithGlyph:@"flag" tile:RCTileYellow] autorelease];
        f.title = RCL(@"Review · 2 remarks"); f.subtitle = RCL(@"Codex reviewed the unstaged changes"); f.progress = -1;
        f.rows = [NSArray arrayWithObjects:[RCTaskRow stepWithText:RCL(@"P1 · OR6CodexPairRelay.m:14 — the stream id changes on every initialize") lamp:RCLampWarn], [RCTaskRow stepWithText:RCL(@"P2 · session.m:41 — the test leaves a temporary folder") lamp:RCLampInfo], nil];
        RCButton *fix = [RCButton buttonWithStyle:RCButtonStylePillGo title:RCL(@"Fix All")]; f.footerButtons = [NSArray arrayWithObject:fix];
        [self add:f];
    }
    RCFileChangesPartView *files = [[[RCFileChangesPartView alloc] initWithFrame:CGRectZero] autorelease]; files.changes = RCCxChanges(); files.changesDelegate = self; [self add:files];
}
- (void)segment:(RCSegmentedControl *)s { _seg = s.selectedSegmentIndex; }
- (void)review { RCGalleryCxChangesPage *p = [[[RCGalleryCxChangesPage alloc] init] autorelease]; p->_variant = 3; p.title = RCL(@"Review"); [self.navigationController pushViewController:p animated:YES]; }
- (void)fileChangesPart:(RCFileChangesPartView *)part didSelectChange:(RCFileChange *)c { RCCxOpenDiff(self.navigationController, c, _variant == 3); }
@end

#pragma mark - 8 · Commands

@interface RCGalleryCxCommandsPage : RCGalleryCxStack @end
@implementation RCGalleryCxCommandsPage
- (id)init { if ((self = [super init])) self.title = RCL(@"Commands"); return self; }
- (RCTerminalPartView *)t:(NSString *)cmd lines:(NSArray *)l run:(BOOL)run exit:(NSInteger)ex {
    RCTerminalPartView *t = [[[RCTerminalPartView alloc] initWithFrame:CGRectZero] autorelease]; t.command = cmd; t.outputLines = l; t.state = run ? RCTerminalRunning : RCTerminalFinished; t.exitCode = ex; t.duration = run ? -1 : 1.6; t.stopAvailable = run; t.delegate = self; return t;
}
- (void)build {
    [self caption:RCL(@"Running · 2")];
    [self add:[self t:@"gmake phone" lines:[NSArray arrayWithObjects:@"==> Compiling RCTaskCell.m (armv7)…", @"==> Compiling RCGalleryDemos10.m (armv7)…", nil] run:YES exit:0]];
    [self add:[self t:@"tail -f /var/log/syslog | grep CodexPair" lines:[NSArray arrayWithObject:@"[CodexPair] relay ← server_message seq=8"] run:YES exit:0]];
    [self caption:RCL(@"Finished")];
    [self add:[self t:@"tests/codex-pair/run.sh" lines:[NSArray arrayWithObject:@"CODEX_SESSION_OK assertions=33"] run:NO exit:0]];
    [self add:[self t:@"git push" lines:[NSArray arrayWithObject:@"rejected: non-fast-forward"] run:NO exit:1]];
}
@end

#pragma mark - 9 · Project files

@interface RCGalleryCxFilesPage : RCFormViewController <RCFormDelegate> { NSString *_dir; int _picker; }
@end
@implementation RCGalleryCxFilesPage
- (id)init { if ((self = [super init])) { _dir = [@"chatgpt-x" copy]; self.delegate = self; } return self; }
- (void)dealloc { [_dir release]; [super dealloc]; }
- (void)setPickerNumber:(NSNumber *)n { _picker = [n intValue]; }
- (RCFormRow *)item:(NSString *)name folder:(BOOL)folder value:(NSString *)v {
    RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:name]; r.glyph = folder ? @"folder" : @"file"; r.tile = folder ? RCTileBlue : RCTileGray; r.value = v; r.disclosure = folder || !_picker; r.enabled = folder || !_picker; r.userInfo = folder ? @"dir" : @"file"; return r;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _picker ? RCL(@"Choose Folder") : _dir;
    UISearchBar *s = [[[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease]; s.placeholder = RCL(@"Search files");
    self.headerView = s;
    self.sections = [NSArray arrayWithObjects:
        [RCFormSection sectionWithTitle:[@"~/Projects/" stringByAppendingString:_dir] rows:[NSArray arrayWithObjects:[self item:@"design" folder:YES value:nil], [self item:@"docs" folder:YES value:nil], [self item:@"ios" folder:YES value:nil], [self item:@"tests" folder:YES value:nil], [self item:@"AGENTS.md" folder:NO value:RCL(@"9 KB")], [self item:@"Makefile" folder:NO value:RCL(@"2 KB")], [self item:@"README.md" folder:NO value:RCL(@"14 KB")], nil]], nil];
    if (_picker) {
        UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
        self.toolbarItems = [NSArray arrayWithObjects:[[[UIBarButtonItem alloc] initWithTitle:RCL(@"New Folder") style:UIBarButtonItemStyleBordered target:self action:@selector(newFolder)] autorelease], flex, [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Choose") style:UIBarButtonItemStyleDone target:self action:@selector(choose)] autorelease], nil];
    }
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (_picker) { [self.navigationController setToolbarHidden:NO animated:a]; [RCTheme styleToolbar:self.navigationController.toolbar]; } }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; if (_picker && ![self.navigationController.viewControllers containsObject:self]) [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)newFolder { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:RCL(@"New Folder") message:nil delegate:nil cancelButtonTitle:RCL(@"Cancel") otherButtonTitles:RCL(@"Create"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a show]; }
- (void)choose { [self.navigationController popViewControllerAnimated:YES]; }
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if ([row.userInfo isEqual:@"dir"]) { RCGalleryCxFilesPage *p = [[[RCGalleryCxFilesPage alloc] init] autorelease]; [p->_dir release]; p->_dir = [row.title copy]; p->_picker = _picker; [self.navigationController pushViewController:p animated:YES]; return; }
    UIViewController *v = [[[NSClassFromString(@"RCGalleryCxFilePage") alloc] init] autorelease]; v.title = row.title; [self.navigationController pushViewController:v animated:YES];
}
- (void)openVariant:(NSNumber *)n { int v = [n intValue]; if (v == 4) { UIViewController *f = [[[NSClassFromString(@"RCGalleryCxFilePage") alloc] init] autorelease]; f.title = @"Makefile"; [self.navigationController pushViewController:f animated:NO]; return; } if (v == 3) { RCGalleryCxFilesPage *p = [[[RCGalleryCxFilesPage alloc] init] autorelease]; p->_picker = 1; [self.navigationController pushViewController:p animated:NO]; } }
@end

@interface RCGalleryCxFilePage : RCGalleryCxStack @end
@implementation RCGalleryCxFilePage
- (void)build {
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Add to Task") style:UIBarButtonItemStyleBordered target:self action:@selector(attach)] autorelease];
    RCCodeBlockView *c = [[[RCCodeBlockView alloc] initWithCode:@"phone:\n\t$(PYTHON) scripts/phone.py deploy $(PHONE_ARGS)\nphone-build:\n\t$(PYTHON) scripts/phone.py build $(PHONE_ARGS)\nphone-check:\n\t$(PYTHON) scripts/phone.py check $(PHONE_ARGS)" language:@"makefile"] autorelease];
    c.copyEnabled = YES; [self add:c];
}
- (void)attach { RCGalleryHUD(self.view, RCL(@"Added to the task")); }
@end

#pragma mark - 10 · Task settings

@interface RCGalleryCxOptionsPage : RCChecklistViewController <RCChecklistDelegate> { int _variant; }
@end
@implementation RCGalleryCxOptionsPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super initWithStyle:UITableViewStyleGrouped])) { self.delegate = self; [self bind]; } return self; }
- (RCChecklistRow *)r:(NSString *)t d:(NSString *)d on:(BOOL)on { return [RCChecklistRow rowWithTitle:t detail:d checked:on]; }
- (void)bind {
    if (_variant == 3) {
        self.title = RCL(@"Permissions");
        self.sections = [NSArray arrayWithObject:[RCChecklistSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:[self r:RCL(@"Read only") d:nil on:NO], [self r:RCL(@"Ask before risky commands") d:nil on:YES], [self r:RCL(@"Automatic in the project") d:nil on:NO], [self r:RCL(@"Full access") d:RCL(@"Turned off on this computer") on:NO], nil]]];
        self.footerText = RCL(@"Codex works in the project folder and asks before commands that change other files, use the network or cannot be undone.");
        return;
    }
    self.title = RCL(@"Task Settings");
    self.sections = [NSArray arrayWithObjects:
        [RCChecklistSection sectionWithTitle:RCL(@"Model") rows:[NSArray arrayWithObjects:[self r:@"GPT-5.5" d:RCL(@"Best for most tasks") on:YES], [self r:@"GPT-5.5-Codex" d:RCL(@"Long agentic work") on:NO], [self r:@"GPT-5.4-mini" d:RCL(@"Fast and light") on:NO], nil]],
        [RCChecklistSection sectionWithTitle:RCL(@"Reasoning") rows:[NSArray arrayWithObjects:[self r:RCL(@"Low") d:nil on:NO], [self r:RCL(@"Medium") d:nil on:NO], [self r:RCL(@"High") d:nil on:YES], [self r:RCL(@"Extra high") d:nil on:NO], nil]],
        [RCChecklistSection sectionWithTitle:RCL(@"Speed") rows:[NSArray arrayWithObjects:[self r:RCL(@"Standard") d:nil on:YES], [self r:RCL(@"Fast") d:RCL(@"Uses more of the limit") on:NO], nil]],
        [RCChecklistSection sectionWithTitle:RCL(@"Personality") rows:[NSArray arrayWithObjects:[self r:RCL(@"Pragmatic") d:nil on:YES], [self r:RCL(@"Friendly") d:nil on:NO], [self r:RCL(@"None") d:nil on:NO], nil]], nil];
    self.footerText = RCL(@"Only what the computer offers is listed.");
}
- (BOOL)checklist:(RCChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { RCChecklistRow *row = [[[self.sections objectAtIndex:s] rows] objectAtIndex:r]; return row.detail == nil || ![row.detail isEqual:RCL(@"Turned off on this computer")]; }
- (void)checklist:(RCChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {
    NSMutableArray *secs = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.sections.count; i++) {
        RCChecklistSection *sec = [self.sections objectAtIndex:i]; NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger j = 0; j < sec.rows.count; j++) { RCChecklistRow *o = [sec.rows objectAtIndex:j]; [rows addObject:[self r:o.title d:o.detail on:(i == s ? j == r : o.checked)]]; }
        [secs addObject:[RCChecklistSection sectionWithTitle:sec.title rows:rows]];
    }
    self.sections = secs;
}
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; [self bind]; }
@end

#pragma mark - 11 · Codex settings and profile

@interface RCGalleryCxProfileHeader : UIView { RCAccountHeaderView *_account; RCStatsRowView *_stats; RCChartPartView *_chart; RCButton *_share; }
@end
@implementation RCGalleryCxProfileHeader
- (id)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _account = [[RCAccountHeaderView alloc] initWithFrame:CGRectZero]; _account.name = @"Nikolai Solovev"; _account.email = RCL(@"Codex since March 2026"); _account.planTitle = @"Pro";
        _stats = [[RCStatsRowView alloc] initWithFrame:CGRectZero];
        _stats.items = [NSArray arrayWithObjects:[RCStatItem itemWithValue:@"128" caption:RCL(@"tasks") tint:RCStatPlain], [RCStatItem itemWithValue:@"9" caption:RCL(@"days in a row") tint:RCStatPlain], [RCStatItem itemWithValue:@"+12 480" caption:RCL(@"added") tint:RCStatAdded], [RCStatItem itemWithValue:@"−3 210" caption:RCL(@"removed") tint:RCStatRemoved], nil];
        _chart = [[RCChartPartView alloc] initWithFrame:CGRectZero]; _chart.title = RCL(@"Tokens this week, thousands");
        NSArray *days = [NSArray arrayWithObjects:RCL(@"Mo"), RCL(@"Tu"), RCL(@"We"), RCL(@"Th"), RCL(@"Fr"), RCL(@"Sa"), RCL(@"Su"), nil]; float v[7] = { 210, 340, 120, 480, 390, 60, 270 };
        NSMutableArray *vals = [NSMutableArray array]; for (int i = 0; i < 7; i++) [vals addObject:[NSArray arrayWithObjects:[days objectAtIndex:(NSUInteger)i], [NSNumber numberWithFloat:v[i]], nil]];
        _chart.values = vals;
        _share = [[RCButton buttonWithStyle:RCButtonStylePill title:RCL(@"Share Card")] retain];
        for (UIView *x in [NSArray arrayWithObjects:_account, _stats, _chart, _share, nil]) [self addSubview:x];
    }
    return self;
}
- (void)dealloc { [_account release]; [_stats release]; [_chart release]; [_share release]; [super dealloc]; }
- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 10, ah = [_account heightForWidth:w - 20], sh = [_stats heightForWidth:w - 20], ch = RCCxHeight(_chart, w - 20);
    if (apply) _account.frame = CGRectMake(10, y, w - 20, ah); y += ah + 8;
    if (apply) _stats.frame = CGRectMake(10, y, w - 20, sh); y += sh + 8;
    if (apply) _chart.frame = CGRectMake(10, y, w - 20, ch); y += ch + 10;
    if (apply) { [_share sizeToFit]; _share.frame = CGRectMake(floor((w - _share.frame.size.width - 24) / 2), y, _share.frame.size.width + 24, 26); }
    return y + 26 + 4;
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layout:w apply:NO]; }
- (void)layoutSubviews { [super layoutSubviews]; [self layout:self.bounds.size.width apply:YES]; }
@end

@interface RCGalleryCxProfilePage : RCFormViewController <RCFormDelegate> @end
@implementation RCGalleryCxProfilePage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = @"Codex"; self.delegate = self; } return self; }
- (RCFormRow *)v:(NSString *)t :(NSString *)val :(NSString *)key { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:t]; r.value = val; r.disclosure = YES; r.userInfo = key; return r; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.headerView = [[[RCGalleryCxProfileHeader alloc] initWithFrame:CGRectZero] autorelease];
    RCFormRow *pcs = [self v:RCL(@"Computers") :@"3" :@"RCGalleryCxWherePage"]; pcs.glyph = @"devices"; pcs.tile = RCTileGraphite;
    RCFormRow *cloud = [self v:RCL(@"Cloud Environments") :@"2" :@"RCGalleryCxWherePage"]; cloud.glyph = @"cloud"; cloud.tile = RCTileBlue;
    RCFormSection *where = [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:pcs, cloud, nil]];
    RCFormSection *defs = [RCFormSection sectionWithTitle:RCL(@"For new tasks") rows:[NSArray arrayWithObjects:[self v:RCL(@"Model") :RCL(@"GPT-5.5 · high") :@"RCGalleryCxOptionsPage"], [self v:RCL(@"Personality") :RCL(@"Pragmatic") :@"RCGalleryCxOptionsPage"], [self v:RCL(@"Permissions") :RCL(@"Ask") :@"policy"], nil]];
    RCFormRow *report = [RCFormRow rowWithKind:RCFormRowButton title:RCL(@"Report a Problem…")]; report.userInfo = @"RCGalleryCxReportPage";
    self.sections = [NSArray arrayWithObjects:where, defs, [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:report]], nil];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if ([row.userInfo isEqual:@"policy"]) { RCGalleryCxOptionsPage *o = [[[RCGalleryCxOptionsPage alloc] init] autorelease]; [o openVariant:[NSNumber numberWithInt:3]]; [self.navigationController pushViewController:o animated:YES]; return; }
    UIViewController *vc = [[[NSClassFromString(row.userInfo) alloc] init] autorelease];
    if ([vc isKindOfClass:[RCGalleryCxWherePage class]]) { [self presentViewController:RCCxModal(vc) animated:YES completion:nil]; return; }
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - 12 · Report a problem

@interface RCGalleryCxReportPage : RCFormViewController <RCFormDelegate> { NSUInteger _kind; BOOL _logs; }
@end
@implementation RCGalleryCxReportPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = RCL(@"Report a Problem"); self.delegate = self; _logs = YES; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:RCL(@"Send") style:UIBarButtonItemStyleDone target:self action:@selector(send)] autorelease];
    [self bind];
}
- (void)bind {
    NSArray *kinds = [NSArray arrayWithObjects:RCL(@"Wrong result"), RCL(@"Stopped or hung"), RCL(@"Too slow"), RCL(@"Something else"), nil];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < kinds.count; i++) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowCheck title:[kinds objectAtIndex:i]]; r.checked = i == _kind; r.userInfo = [NSNumber numberWithUnsignedInteger:i]; [rows addObject:r]; }
    RCFormRow *text = [RCFormRow rowWithKind:RCFormRowLongText title:RCL(@"What happened")]; text.placeholder = RCL(@"What happened");
    RCFormRow *logs = [RCFormRow rowWithKind:RCFormRowSwitch title:RCL(@"Attach Logs")]; logs.on = _logs;
    RCFormSection *l = [RCFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:logs]];
    l.footer = RCL(@"The task's logs go with the report. For a cloud task they can include file contents and command output.");
    self.sections = [NSArray arrayWithObjects:[RCFormSection sectionWithTitle:RCL(@"What went wrong?") rows:rows], [RCFormSection sectionWithTitle:RCL(@"Details") rows:[NSArray arrayWithObject:text]], l, nil];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row { _kind = [row.userInfo unsignedIntegerValue]; [self bind]; }
- (void)form:(RCFormViewController *)f didToggleRow:(RCFormRow *)row { _logs = row.on; }
- (void)send { [self endEditing]; RCGalleryHUD(self.view, RCL(@"Sent")); }
@end
