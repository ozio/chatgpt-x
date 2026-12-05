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
#import "CGXGalleryPages.h"
#import <objc/message.h>
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXButton.h"
#import "CGXTitleView.h"
#import "CGXBannerView.h"
#import "CGXTaskCell.h"
#import "CGXListHeaderView.h"
#import "CGXEmptyStateView.h"
#import "CGXComposeFieldView.h"
#import "CGXCodeEntryView.h"
#import "CGXSetupStepsView.h"
#import "CGXDeviceHeaderView.h"
#import "CGXFormViewController.h"
#import "CGXChecklistViewController.h"
#import "CGXSwipeToDelete.h"
#import "CGXRefreshControl.h"
#import "CGXSegmentedControl.h"
#import "CGXComposerView.h"
#import "CGXUserMessageView.h"
#import "CGXAnswerCardView.h"
#import "CGXTerminalPartView.h"
#import "CGXFileChangesPartView.h"
#import "CGXApprovalPartView.h"
#import "CGXPlanPartView.h"
#import "CGXTaskPartView.h"
#import "CGXTimelineNoteView.h"
#import "CGXClarifyPartView.h"
#import "CGXChartPartView.h"
#import "CGXGoalStripView.h"
#import "CGXRatingRowView.h"
#import "CGXStatsRowView.h"
#import "CGXAccountHeaderView.h"
#import "CGXCodeBlockView.h"
#import "CGXDiffViewController.h"

static NSString *CGXCxComputer(void) { return CGXKitL(@"MacBook Pro (Anna)"); }

static UIBarButtonItem *CGXCxGlyphItem(NSString *glyph, id target, SEL action, NSString *label) {
    UIBarButtonItem *i = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:glyph size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:target action:action] autorelease];
    i.accessibilityLabel = label; return i;
}
static UIViewController *CGXCxModal(UIViewController *vc) {
    UINavigationController *n = [[[UINavigationController alloc] initWithRootViewController:vc] autorelease];
    [CGXTheme styleNavigationBar:n.navigationBar variant:CGXBarVariantJade];
    return n;
}
static NSArray *CGXCxChanges(void) {
    return [NSArray arrayWithObjects:
        [CGXFileChange changeWithPath:@"ios/api/codex/pair/CGXCodexPairAgent.m" kind:CGXFileChangeAdded added:212 removed:0],
        [CGXFileChange changeWithPath:@"ios/api/codex/pair/CGXCodexPairRelay.m" kind:CGXFileChangeModified added:38 removed:9],
        [CGXFileChange changeWithPath:@"ios/api/codex/CGXCodexSession.m" kind:CGXFileChangeModified added:21 removed:4],
        [CGXFileChange changeWithPath:@"tests/codex-pair/session.m" kind:CGXFileChangeAdded added:66 removed:0], nil];
}
static void CGXCxOpenDiff(UINavigationController *nav, CGXFileChange *c, BOOL review) {
    CGXDiffViewController *d = [[[CGXDiffViewController alloc] init] autorelease];
    d.title = c.fileName; d.change = c; d.fixAvailable = review;
    CGXDiffHunk *h = [CGXDiffHunk hunkWithHeader:@"- (void)openRelay:" oldStart:118 newStart:118 lines:[NSArray arrayWithObjects:
        @"     CGXCodexPairDebugLog(@\"relay: opening WebSocket\");", @"-    _stream=[NSProcessInfo.processInfo.globallyUniqueString copy];",
        @"+    _stream=[CGXCodexPairStreamID() copy];", @"+    // lowercase RFC 4122, as the reference clients send", @"     _outSequence=0;", nil]];
    if (review) h.comments = [NSArray arrayWithObject:[CGXDiffComment commentAfterLine:2 text:CGXKitL(@"The stream id changes on every initialize; keep it for a resumed stream so the server can replay.")]];
    d.hunks = [NSArray arrayWithObject:h];
    [nav pushViewController:d animated:YES];
}

#pragma mark - Stack page (linen scroll, pinned strips on top, optional composer below)

@interface CGXGalleryCxStack : UIViewController <CGXComposerViewDelegate, CGXPartViewDelegate, CGXTerminalPartViewDelegate> {
@protected
    UIScrollView *_scroll; NSMutableArray *_items, *_tops; CGXComposerView *_composer; int _variant;
}
- (void)build;
- (void)add:(UIView *)v;                  // 10 pt side insets, 10 pt gap
- (void)add:(UIView *)v inset:(CGFloat)inset space:(CGFloat)space;
- (void)caption:(NSString *)t;
- (void)pin:(UIView *)v;                  // above the scroll, full width minus 10 pt insets
- (void)relayout;
@end

@implementation CGXGalleryCxStack
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; _composer.delegate = nil; [_scroll release]; [_items release]; [_tops release]; [_composer release]; [super dealloc]; }
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme contentBackgroundColor];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; [v addSubview:_scroll];
    _items = [NSMutableArray new]; _tops = [NSMutableArray new];
    self.view = v;
}
- (void)viewDidLoad { [super viewDidLoad]; [self reload]; [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reload) name:CGXThemeAppearanceDidChangeNotification object:nil]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (UIScrollView *)scrollView { return _scroll; }
- (void)viewDidUnload { [[NSNotificationCenter defaultCenter] removeObserver:self]; [super viewDidUnload]; }
- (void)reload {
    for (NSDictionary *d in _items) [[d objectForKey:@"v"] removeFromSuperview];
    for (UIView *t in _tops) [t removeFromSuperview];
    [_items removeAllObjects]; [_tops removeAllObjects];
    [_composer removeFromSuperview]; _composer.delegate = nil; [_composer release]; _composer = nil;
    self.view.backgroundColor = [CGXTheme contentBackgroundColor];
    [self build]; [self relayout];
}
- (void)build {}
- (void)add:(UIView *)v { [self add:v inset:10 space:10]; }
- (void)add:(UIView *)v inset:(CGFloat)inset space:(CGFloat)space {
    if ([v isKindOfClass:[CGXPartView class]]) ((CGXPartView *)v).delegate = self;
    [_scroll addSubview:v];
    [_items addObject:[NSDictionary dictionaryWithObjectsAndKeys:v, @"v", [NSNumber numberWithFloat:inset], @"i", [NSNumber numberWithFloat:space], @"s", nil]];
}
- (void)caption:(NSString *)t {
    UIView *h = [CGXTheme groupedHeaderViewWithTitle:t width:320];
    [self add:h inset:0 space:0];
}
- (void)pin:(UIView *)v { [self.view addSubview:v]; [_tops addObject:v]; }
- (void)setComposer:(CGXComposerView *)c { [_composer release]; _composer = [c retain]; _composer.delegate = self; [self.view addSubview:c]; }
static CGFloat CGXCxHeight(UIView *v, CGFloat w) {
    if ([v respondsToSelector:@selector(heightForWidth:)]) return ceil(((CGFloat (*)(id, SEL, CGFloat))objc_msgSend)(v, @selector(heightForWidth:), w));
    return v.frame.size.height;
}
- (void)relayout {
    CGFloat w = self.view.bounds.size.width, H = self.view.bounds.size.height, y = 0;
    for (UIView *t in _tops) { CGFloat h = CGXCxHeight(t, w - 20); t.frame = CGRectMake(10, y + 8, w - 20, h); y += h + 8; }
    if (_tops.count) y += 6;
    CGFloat ch = _composer ? CGXCxHeight(_composer, w) : 0;
    if (_composer) _composer.frame = CGRectMake(0, H - ch, w, ch);
    _scroll.frame = CGRectMake(0, y, w, H - y - ch);
    CGFloat sy = 10;
    for (NSDictionary *d in _items) {
        UIView *v = [d objectForKey:@"v"]; CGFloat inset = [[d objectForKey:@"i"] floatValue];
        CGFloat h = CGXCxHeight(v, w - inset * 2);
        v.frame = CGRectMake(inset, sy, w - inset * 2, h);
        sy += h + [[d objectForKey:@"s"] floatValue];
    }
    _scroll.contentSize = CGSizeMake(w, sy + 10);
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; [self relayout]; }
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self relayout]; }
- (void)terminalPartDidChangeHeight:(CGXTerminalPartView *)t { (void)t; [self relayout]; }
- (void)terminalPartDidTapStop:(CGXTerminalPartView *)t { t.state = CGXTerminalFinished; t.exitCode = 130; t.stopped = YES; t.duration = 4.2; }
- (void)composerView:(CGXComposerView *)v didChangeHeight:(CGFloat)h { (void)v; (void)h; [self relayout]; }
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; [self reload]; }
@end

#pragma mark - 1 · Tasks (Mail inbox)

@interface CGXGalleryCxTasksPage : UITableViewController <UISearchBarDelegate, CGXSwipeToDeleteDelegate, CGXChecklistDelegate> {
    NSMutableArray *_sections; int _variant; NSInteger _scope; CGXSwipeToDelete *_swipe; CGXRefreshControl *_refresh; CGXTitleView *_titleView;
}
@end

@implementation CGXGalleryCxTasksPage
- (id)init { if ((self = [super initWithStyle:UITableViewStylePlain])) { self.title = @"Codex"; _sections = [NSMutableArray new]; } return self; }
- (void)dealloc { [_swipe detach]; [_swipe release]; [_refresh release]; [_titleView release]; [_sections release]; [super dealloc]; }

+ (NSDictionary *)task:(NSString *)title time:(NSString *)time project:(NSString *)project summary:(NSString *)summary added:(NSInteger)a removed:(NSInteger)r state:(CGXTaskState)s {
    return [NSDictionary dictionaryWithObjectsAndKeys:title, @"title", time, @"time", project, @"project", summary, @"summary", [NSNumber numberWithInteger:a], @"a", [NSNumber numberWithInteger:r], @"r", [NSNumber numberWithInt:s], @"s", nil];
}
- (void)fill {
    [_sections removeAllObjects];
    _swipe.title = _scope == 2 ? CGXKitL(@"Restore") : CGXKitL(@"Archive (action)");
    Class C = [self class];
    if (_scope == 2) {
        [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Archive (tab)"), [NSMutableArray arrayWithObjects:
            [C task:CGXKitL(@"Try the stock UIWebView for Reflect") time:CGXKitL(@"Nov 12") project:@"chatgpt-x · main" summary:CGXKitL(@"Done · 3 files changed") added:48 removed:12 state:CGXTaskIdle],
            [C task:CGXKitL(@"Check the iPhone 4 launch") time:CGXKitL(@"Nov 9") project:@"chatgpt-x · launch-fix" summary:CGXKitL(@"Stopped by you") added:-1 removed:-1 state:CGXTaskIdle], nil], nil]];
        return;
    }
    if (_scope == 1) {
        [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Today"), [NSMutableArray arrayWithObjects:
            [C task:CGXKitL(@"Make the drawer sections configurable") time:@"21:40" project:@"chatgpt-x · main" summary:CGXKitL(@"Done · 5 files changed, tests passed") added:184 removed:31 state:CGXTaskIdle], nil], nil]];
        [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Earlier"), [NSMutableArray arrayWithObjects:
            [C task:CGXKitL(@"Release notes for 1.0.1") time:CGXKitL(@"Mon") project:@"chatgpt-x · main" summary:CGXKitL(@"Done · README updated") added:12 removed:3 state:CGXTaskIdle],
            [C task:CGXKitL(@"Tests for the date parser") time:CGXKitL(@"Sun") project:@"enpass-toolkit · main" summary:CGXKitL(@"Failed: 1 of 14 tests fails, see the last command") added:-1 removed:-1 state:CGXTaskFailed], nil], nil]];
        return;
    }
    [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Waiting for you"), [NSMutableArray arrayWithObjects:
        [C task:CGXKitL(@"Fix QR pairing on iPhone 5") time:@"01:04" project:@"chatgpt-x · main" summary:CGXKitL(@"Asks to run: tests/codex-pair/run.sh") added:120 removed:8 state:CGXTaskAttention],
        [C task:CGXKitL(@"Design the Codex section") time:@"00:52" project:@"chatgpt-x · codex-ui" summary:CGXKitL(@"Plan is ready: 6 steps. Run it?") added:-1 removed:-1 state:CGXTaskAttention], nil], nil]];
    [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Running"), [NSMutableArray arrayWithObjects:
        [C task:CGXKitL(@"Update the kit gallery screenshots") time:@"00:47" project:@"chatgpt-x · main" summary:CGXKitL(@"Running: gmake package (2 min)") added:-1 removed:-1 state:CGXTaskRunning], nil], nil]];
    [_sections addObject:[NSArray arrayWithObjects:CGXKitL(@"Today"), [NSMutableArray arrayWithObjects:
        [C task:CGXKitL(@"Make the drawer sections configurable") time:@"21:40" project:@"chatgpt-x · main" summary:CGXKitL(@"Done · 5 files changed, tests passed") added:184 removed:31 state:CGXTaskIdle],
        [C task:CGXKitL(@"Collect the release notes") time:@"18:05" project:@"code · main" summary:CGXKitL(@"Done · report in RELEASE.md") added:96 removed:0 state:CGXTaskIdle], nil], nil]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _titleView = [[CGXTitleView alloc] initWithFrame:CGRectMake(0, 0, [CGXTitleView defaultWidth], 44)];
    [_titleView addTarget:self action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.titleView = _titleView;
    self.navigationItem.rightBarButtonItem = CGXCxGlyphItem(@"compose", self, @selector(compose), CGXKitL(@"New task"));
    self.tableView.rowHeight = 80;
    _swipe = [[CGXSwipeToDelete alloc] initWithTableView:self.tableView]; _swipe.delegate = self;
    _refresh = [[CGXRefreshControl alloc] init]; self.refreshControl = _refresh; [_refresh addTarget:self action:@selector(refreshed) forControlEvents:UIControlEventValueChanged];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(render) name:CGXThemeAppearanceDidChangeNotification object:nil];
    [self fill]; [self render];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(0, 0, 170, 30)] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 2; l.font = [UIFont boldSystemFontOfSize:11]; l.textColor = [UIColor whiteColor];
    l.shadowColor = [UIColor colorWithWhite:0 alpha:.45]; l.shadowOffset = CGSizeMake(0, -1);
    l.text = _variant == 4 ? CGXKitL(@"No connection to the computer") : [NSString stringWithFormat:@"%@\n%@", CGXKitL(@"Updated at 01:04"), CGXKitL(@"5 tasks")];
    self.toolbarItems = [NSArray arrayWithObjects:CGXCxGlyphItem(@"sliders", self, @selector(filter), CGXKitL(@"Filter")), flex, [[[UIBarButtonItem alloc] initWithCustomView:l] autorelease], flex, CGXCxGlyphItem(@"gear", self, @selector(settings), CGXKitL(@"Codex settings")), nil];
    [self.navigationController setToolbarHidden:_variant == 3 animated:a];
    [CGXTheme styleToolbar:self.navigationController.toolbar];
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }

- (void)render {
    BOOL dark = [CGXTheme isDark];
    [_titleView setTitle:@"Codex" subtitle:(_variant == 3 ? CGXKitL(@"No computer") : CGXCxComputer()) lamp:(_variant == 4 ? CGXLampWarn : CGXLampOK) showsLamp:(_variant != 3) caret:YES];
    self.tableView.backgroundColor = dark ? [CGXTheme cardColor] : [UIColor whiteColor];
    self.tableView.separatorColor = CGXHex(dark ? 0x2c3d35 : 0xdde3df);
    if (_variant == 3) {
        UIView *bg = [[[UIView alloc] initWithFrame:self.tableView.bounds] autorelease]; bg.backgroundColor = [CGXTheme contentBackgroundColor];
        CGXEmptyStateView *e = [[[CGXEmptyStateView alloc] initWithFrame:CGRectZero] autorelease];
        e.glyph = @"devices"; e.title = CGXKitL(@"Connect a computer");
        e.message = CGXKitL(@"Codex works on your Mac or PC, or in a cloud environment. The iPhone follows the tasks, answers Codex and starts new ones.");
        e.primaryTitle = CGXKitL(@"Connect Computer"); e.secondaryTitle = CGXKitL(@"Cloud Environments");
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
        CGXBannerView *b = [[[CGXBannerView alloc] initWithKind:CGXBannerWarning text:[NSString stringWithFormat:CGXKitL(@"No connection to %@. The list was saved at 00:58."), CGXCxComputer()] actionTitle:CGXKitL(@"Retry")] autorelease];
        CGFloat bh = [b heightForWidth:w]; b.frame = CGRectMake(0, 0, w, bh); [head addSubview:b]; y = bh;
    }
    UISearchBar *s = [[[UISearchBar alloc] initWithFrame:CGRectMake(0, y, w, 44)] autorelease];
    s.placeholder = CGXKitL(@"Search tasks"); s.scopeButtonTitles = [NSArray arrayWithObjects:CGXKitL(@"Active"), CGXKitL(@"Done"), CGXKitL(@"Archive (tab)"), nil];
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
    CGXListHeaderView *h = [[[CGXListHeaderView alloc] initWithFrame:CGRectMake(0, 0, t.bounds.size.width, [CGXListHeaderView height])] autorelease];
    h.title = [[_sections objectAtIndex:(NSUInteger)s] objectAtIndex:0]; h.detail = [NSString stringWithFormat:@"%lu", (unsigned long)[self rows:s].count]; return h;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return [CGXListHeaderView height]; }
- (NSDictionary *)taskAt:(NSIndexPath *)p { return [[self rows:p.section] objectAtIndex:(NSUInteger)p.row]; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p { return [CGXTaskCell heightForSummary:[[self taskAt:p] objectForKey:@"summary"] width:t.bounds.size.width]; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    CGXTaskCell *c = (CGXTaskCell *)[t dequeueReusableCellWithIdentifier:[CGXTaskCell reuseIdentifier]];
    if (!c) c = [[[CGXTaskCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:[CGXTaskCell reuseIdentifier]] autorelease];
    NSDictionary *d = [self taskAt:p];
    c.taskTitle = [d objectForKey:@"title"]; c.time = [d objectForKey:@"time"]; c.project = [d objectForKey:@"project"]; c.summary = [d objectForKey:@"summary"];
    c.added = [[d objectForKey:@"a"] integerValue]; c.removed = [[d objectForKey:@"r"] integerValue]; c.state = (CGXTaskState)[[d objectForKey:@"s"] intValue];
    c.archived = _scope == 2; c.accessibilityIdentifier = @"chat.codex.task";
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    CGXTaskState s = (CGXTaskState)[[[self taskAt:p] objectForKey:@"s"] intValue];
    UIViewController *vc = [[[NSClassFromString(@"CGXGalleryCxTaskPage") alloc] init] autorelease];
    int v = s == CGXTaskAttention ? (p.row == 0 ? 3 : 4) : s == CGXTaskRunning ? 0 : 5;
    [vc performSelector:@selector(setVariantNumber:) withObject:[NSNumber numberWithInt:v]];
    [self.navigationController pushViewController:vc animated:YES];
}
- (BOOL)swipeToDelete:(CGXSwipeToDelete *)s canDeleteRowAtIndexPath:(NSIndexPath *)p { return YES; }
- (void)swipeToDelete:(CGXSwipeToDelete *)s deleteRowAtIndexPath:(NSIndexPath *)p {
    [[self rows:p.section] removeObjectAtIndex:(NSUInteger)p.row];
    [self.tableView deleteRowsAtIndexPaths:[NSArray arrayWithObject:p] withRowAnimation:UITableViewRowAnimationFade];
    CGXGalleryHUD(self.view, _scope == 2 ? CGXKitL(@"Restored") : CGXKitL(@"Archived"));
}
- (void)refreshed { [_refresh performSelector:@selector(endRefreshing) withObject:nil afterDelay:1.2]; }
- (void)where { [self presentViewController:CGXCxModal([[[NSClassFromString(@"CGXGalleryCxWherePage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)compose { [self presentViewController:CGXCxModal([[[NSClassFromString(@"CGXGalleryCxComposePage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)pair { [self presentViewController:CGXCxModal([[[NSClassFromString(@"CGXGalleryCxPairPage") alloc] init] autorelease]) animated:YES completion:nil]; }
- (void)settings { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxProfilePage") alloc] init] autorelease] animated:YES]; }
- (void)filter {
    CGXChecklistViewController *c = [[[CGXChecklistViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
    c.title = CGXKitL(@"Show"); c.delegate = self;
    c.sections = [NSArray arrayWithObjects:
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Project") rows:[NSArray arrayWithObjects:[CGXChecklistRow rowWithTitle:CGXKitL(@"All projects") detail:nil checked:YES], [CGXChecklistRow rowWithTitle:@"chatgpt-x" detail:@"~/Projects/chatgpt-x" checked:NO], [CGXChecklistRow rowWithTitle:@"code" detail:@"~/Projects/code" checked:NO], [CGXChecklistRow rowWithTitle:@"enpass-toolkit" detail:@"~/Projects/enpass-toolkit" checked:NO], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Order") rows:[NSArray arrayWithObjects:[CGXChecklistRow rowWithTitle:CGXKitL(@"Waiting first") detail:nil checked:YES], [CGXChecklistRow rowWithTitle:CGXKitL(@"Newest first") detail:nil checked:NO], [CGXChecklistRow rowWithTitle:CGXKitL(@"By project") detail:nil checked:NO], nil]], nil];
    [self.navigationController pushViewController:c animated:YES];
}
- (BOOL)checklist:(CGXChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { return YES; }
- (void)checklist:(CGXChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {
    NSMutableArray *secs = [NSMutableArray array];
    for (NSUInteger i = 0; i < c.sections.count; i++) {
        CGXChecklistSection *sec = [c.sections objectAtIndex:i]; NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger j = 0; j < sec.rows.count; j++) { CGXChecklistRow *o = [sec.rows objectAtIndex:j]; [rows addObject:[CGXChecklistRow rowWithTitle:o.title detail:o.detail checked:(i == s ? j == r : o.checked)]]; }
        [secs addObject:[CGXChecklistSection sectionWithTitle:sec.title rows:rows]];
    }
    c.sections = secs;
}
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; if (_variant == 5) _scope = 2; [self fill]; [self viewWillAppear:NO]; [self render]; }
@end

#pragma mark - 2 · Where to run (Settings › Wi-Fi)

@interface CGXGalleryCxWherePage : CGXFormViewController <CGXFormDelegate, CGXChecklistDelegate> { NSUInteger _sel; BOOL _searching; }
@end
@implementation CGXGalleryCxWherePage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = CGXKitL(@"Where to Run"); self.delegate = self; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)] autorelease];
    [self bind];
}
- (void)done { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (CGXFormRow *)place:(NSString *)title sub:(NSString *)sub lamp:(CGXLampState)lamp index:(NSUInteger)i {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:title]; r.subtitle = sub; r.leadingCheck = YES; r.checked = i == _sel; r.detailButton = YES;
    r.showsLamp = lamp != CGXLampOff; r.lamp = lamp; r.userInfo = [NSNumber numberWithUnsignedInteger:i]; r.identifier = @"chat.codex.where"; return r;
}
- (void)bind {
    CGXFormRow *other = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Other Computer…")]; other.leadingCheck = YES; other.disclosure = YES; other.userInfo = @"pair";
    CGXFormSection *pcs = [CGXFormSection sectionWithTitle:CGXKitL(@"Computers") rows:[NSArray arrayWithObjects:
        [self place:CGXCxComputer() sub:CGXKitL(@"Online · Codex 0.48 · via ChatGPT") lamp:CGXLampOK index:0],
        [self place:@"dev-server" sub:CGXKitL(@"Online · SSH 192.168.1.20") lamp:CGXLampOK index:1],
        [self place:CGXKitL(@"Mac mini (office)") sub:CGXKitL(@"Offline · seen yesterday at 19:12") lamp:CGXLampOff index:2], other, nil]];
    pcs.busy = _searching;
    CGXFormSection *cloud = [CGXFormSection sectionWithTitle:CGXKitL(@"Cloud") rows:[NSArray arrayWithObjects:
        [self place:@"chatgpt-x" sub:CGXKitL(@"openrevive/chatgpt-x · Ubuntu 24.04") lamp:CGXLampOff index:3],
        [self place:@"code" sub:CGXKitL(@"openrevive/code · Ubuntu 24.04") lamp:CGXLampOff index:4], nil]];
    cloud.footer = CGXKitL(@"Codex must be open on the computer. New cloud environments are created in Codex on the computer or on chatgpt.com.");
    self.sections = [NSArray arrayWithObjects:pcs, cloud, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"pair"]) { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxPairPage") alloc] init] autorelease] animated:YES]; return; }
    _sel = [row.userInfo unsignedIntegerValue]; [self bind];
}
- (void)form:(CGXFormViewController *)f didTapDetailOfRow:(CGXFormRow *)row {
    NSUInteger i = [row.userInfo unsignedIntegerValue];
    if (i >= 3) {
        CGXChecklistViewController *c = [[[CGXChecklistViewController alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
        c.title = row.title; c.delegate = self; c.busy = YES; [c performSelector:@selector(setBusy:) withObject:nil afterDelay:1.5];
        c.sections = [NSArray arrayWithObject:[CGXChecklistSection sectionWithTitle:CGXKitL(@"Computers for cloud tasks") rows:[NSArray arrayWithObjects:[CGXChecklistRow rowWithTitle:CGXKitL(@"Any available") detail:CGXKitL(@"Codex picks a free machine") checked:YES], [CGXChecklistRow rowWithTitle:@"cx-runner-2" detail:CGXKitL(@"4 cores · 16 GB · free") checked:NO], [CGXChecklistRow rowWithTitle:@"cx-runner-5" detail:CGXKitL(@"8 cores · 32 GB · busy") checked:NO], nil]]];
        c.footerText = CGXKitL(@"The list refreshes when you open it.");
        [self.navigationController pushViewController:c animated:YES]; return;
    }
    UIViewController *vc = [[[NSClassFromString(@"CGXGalleryCxComputerPage") alloc] init] autorelease];
    [self.navigationController pushViewController:vc animated:YES];
}
- (BOOL)checklist:(CGXChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { return YES; }
- (void)checklist:(CGXChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {}
- (void)openVariant:(NSNumber *)n { _searching = [n intValue] == 3; [self bind]; }
@end

#pragma mark - 3 · Computer (Wi-Fi network details)

@interface CGXGalleryCxComputerPage : CGXFormViewController <CGXFormDelegate, UIActionSheetDelegate, UIAlertViewDelegate> { NSString *_name; BOOL _use; }
@end
@implementation CGXGalleryCxComputerPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { _name = [CGXCxComputer() copy]; _use = YES; self.title = CGXKitL(@"Computer"); self.delegate = self; } return self; }
- (void)dealloc { [_name release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; [self bind]; }
- (CGXFormRow *)value:(NSString *)t :(NSString *)v { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.value = v; return r; }
- (void)bind {
    CGXDeviceHeaderView *h = [[[CGXDeviceHeaderView alloc] initWithFrame:CGRectZero] autorelease];
    h.glyph = @"devices"; h.tile = CGXTileGraphite; h.name = _name; h.status = _use ? CGXKitL(@"Online · via ChatGPT") : CGXKitL(@"Paired · not used for tasks"); h.lamp = _use ? CGXLampOK : CGXLampOff;
    self.headerView = h;
    CGXFormRow *name = [self value:CGXKitL(@"Name") :_name]; name.disclosure = YES; name.userInfo = @"name";
    CGXFormSection *info = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:name, [self value:CGXKitL(@"System") :@"macOS 15.1"], [self value:@"Codex" :@"0.48.0"], [self value:CGXKitL(@"Connection") :CGXKitL(@"ChatGPT · QR")], [self value:CGXKitL(@"Last contact") :CGXKitL(@"today, 01:04")], nil]];
    CGXFormRow *use = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXKitL(@"Use for Tasks")]; use.on = _use;
    CGXFormSection *u = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:use]];
    u.footer = CGXKitL(@"When off, the computer stays paired but is not offered for new tasks.");
    CGXFormRow *key = [CGXFormRow rowWithKind:CGXFormRowNote title:CGXKitL(@"This iPhone's key")];
    key.subtitle = CGXKitL(@"The key is held by ssh-agent (OpenSSH from Cydia) and never leaves it. After the iPhone restarts, pair the computer again.");
    CGXFormSection *k = [CGXFormSection sectionWithTitle:CGXKitL(@"This iPhone's key") rows:[NSArray arrayWithObject:key]];
    CGXFormRow *forget = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Forget This Computer")]; forget.destructive = YES; forget.userInfo = @"forget";
    self.sections = [NSArray arrayWithObjects:info, u, k, [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:forget]], nil];
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { _use = row.on; [self bind]; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"forget"]) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Tasks on this computer stay on it. To use it from the iPhone again, pair it again.") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:CGXKitL(@"Forget This Computer") otherButtonTitles:nil] autorelease];
        [s showInView:self.view]; return;
    }
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Computer name") message:CGXKitL(@"Shown only on this iPhone.") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Save"), nil] autorelease];
    a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = _name; [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i == 1 && [a textFieldAtIndex:0].text.length) { [_name release]; _name = [[a textFieldAtIndex:0].text copy]; [self bind]; } }
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i { if (i == s.destructiveButtonIndex) [self.navigationController popViewControllerAnimated:YES]; }
@end

#pragma mark - 4 · Add a computer (Setup Assistant)

@interface CGXGalleryCxPairPage : CGXGalleryCxStack { CGXCodeEntryView *_code; }
@end
@implementation CGXGalleryCxPairPage
- (id)init { if ((self = [super init])) self.title = CGXKitL(@"Add Computer"); return self; }
- (void)dealloc { [_code release]; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.navigationController.viewControllers.count == 1) self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
}
- (void)close { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (CGXEmptyStateView *)hero:(NSString *)glyph title:(NSString *)t message:(NSString *)m {
    CGXEmptyStateView *e = [[[CGXEmptyStateView alloc] initWithFrame:CGRectZero] autorelease]; e.glyph = glyph; e.title = t; e.message = m; return e;
}
- (CGXButton *)button:(CGXButtonStyle)st title:(NSString *)t action:(SEL)a { CGXButton *b = [CGXButton buttonWithStyle:st title:t]; b.frame = CGRectMake(0, 0, 300, 44); [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside]; return b; }
- (void)build {
    self.navigationItem.rightBarButtonItem = nil; [_code release]; _code = nil;
    if (_variant == 6) {
        CGXEmptyStateView *e = [self hero:@"key" title:CGXKitL(@"OpenSSH is needed") message:CGXKitL(@"Codex keeps this iPhone's key in ssh-agent from the OpenSSH package, so the key cannot be copied out of the app. Install OpenSSH in Cydia, then come back here.")];
        e.primaryTitle = CGXKitL(@"Install in Cydia"); e.secondaryTitle = CGXKitL(@"Not Now");
        [e.secondaryButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [self add:e inset:0 space:0]; return;
    }
    if (_variant == 3) {
        self.title = CGXKitL(@"Enter Code");
        UIBarButtonItem *next = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Next") style:UIBarButtonItemStyleDone target:self action:@selector(next)] autorelease];
        next.enabled = NO; self.navigationItem.rightBarButtonItem = next;
        [self add:[self hero:nil title:CGXKitL(@"Code from the computer") message:CGXKitL(@"Type the code shown under the QR code in Codex on the computer.")] inset:0 space:0];
        _code = [[CGXCodeEntryView alloc] initWithFrame:CGRectZero]; [_code addTarget:self action:@selector(codeChanged) forControlEvents:UIControlEventValueChanged];
        [self add:_code inset:10 space:10];
        [_code performSelector:@selector(becomeFirstResponder) withObject:nil afterDelay:.5];
        return;
    }
    if (_variant == 4 || _variant == 5) {
        self.title = CGXKitL(@"Pairing");
        [self add:[self hero:@"devices" title:CGXCxComputer() message:nil] inset:0 space:0];
        CGXSetupStepsView *s = [[[CGXSetupStepsView alloc] initWithFrame:CGRectZero] autorelease];
        s.steps = [NSArray arrayWithObjects:
            [CGXSetupStep stepWithTitle:CGXKitL(@"ChatGPT sign-in confirmed") detail:nil state:CGXSetupStepDone],
            [CGXSetupStep stepWithTitle:CGXKitL(@"Key for this iPhone created") detail:CGXKitL(@"Held by ssh-agent") state:CGXSetupStepDone],
            [CGXSetupStep stepWithTitle:CGXKitL(@"Pairing with the computer") detail:(_variant == 5 ? CGXKitL(@"The code has expired. Show a new code on the computer and try again.") : nil) state:(_variant == 5 ? CGXSetupStepFailed : CGXSetupStepBusy)],
            [CGXSetupStep stepWithTitle:CGXKitL(@"Checking the connection") detail:nil state:CGXSetupStepPending], nil];
        [self add:s inset:40 space:24];
        if (_variant == 5) { [self add:[self button:CGXButtonStyleLargeGreen title:CGXKitL(@"Scan Again") action:@selector(close)] inset:28 space:12]; [self add:[self button:CGXButtonStyleLarge title:CGXKitL(@"Enter Code") action:@selector(enterCode)] inset:28 space:10]; }
        return;
    }
    if (_variant == 8) {
        CGXEmptyStateView *e = [self hero:@"check" title:[NSString stringWithFormat:CGXKitL(@"%@ is paired"), CGXCxComputer()] message:CGXKitL(@"New tasks will run on this computer. You can choose another one in the title of the task list.")];
        e.primaryTitle = CGXKitL(@"Done"); [e.primaryButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [self add:e inset:0 space:0]; return;
    }
    [self add:[self hero:@"devices" title:CGXKitL(@"Pair a computer") message:CGXKitL(@"The iPhone controls Codex running on your Mac or PC.")] inset:0 space:0];
    CGXSetupStepsView *s = [[[CGXSetupStepsView alloc] initWithFrame:CGRectZero] autorelease]; s.dimsPending = NO;
    s.steps = [NSArray arrayWithObjects:
        [CGXSetupStep stepWithTitle:CGXKitL(@"Open Codex on the computer") detail:CGXKitL(@"Signed in to the same ChatGPT account.") state:CGXSetupStepPending],
        [CGXSetupStep stepWithTitle:CGXKitL(@"Settings › Remote control") detail:nil state:CGXSetupStepPending],
        [CGXSetupStep stepWithTitle:CGXKitL(@"Show the QR code") detail:CGXKitL(@"A code like ABCD-EFGH is shown under it.") state:CGXSetupStepPending], nil];
    [self add:s inset:40 space:26];
    [self add:[self button:CGXButtonStyleLargeGreen title:CGXKitL(@"Scan QR Code") action:@selector(scan)] inset:28 space:12];
    [self add:[self button:CGXButtonStyleLarge title:CGXKitL(@"Enter Code") action:@selector(enterCode)] inset:28 space:18];
    CGXButton *ssh = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Connect over SSH…")]; [ssh sizeToFit];
    ssh.frame = CGRectMake(0, 0, ssh.frame.size.width + 24, 26); [ssh addTarget:self action:@selector(ssh) forControlEvents:UIControlEventTouchUpInside];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 26)] autorelease]; ssh.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin; ssh.center = CGPointMake(150, 13); [box addSubview:ssh];
    [self add:box inset:10 space:10];
}
- (void)codeChanged { self.navigationItem.rightBarButtonItem.enabled = _code.complete; }
- (void)next { [_code resignFirstResponder]; [self push:4]; }
- (void)push:(int)v { CGXGalleryCxPairPage *p = [[[CGXGalleryCxPairPage alloc] init] autorelease]; [p openVariant:[NSNumber numberWithInt:v]]; [self.navigationController pushViewController:p animated:YES]; }
- (void)scan { [self push:4]; }
- (void)enterCode { [self push:3]; }
- (void)ssh { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxSSHPage") alloc] init] autorelease] animated:YES]; }
- (void)openVariant:(NSNumber *)n {
    if ([n intValue] == 7 && self.isViewLoaded) { [self ssh]; return; }
    [super openVariant:n];
}
@end

@interface CGXGalleryCxSSHPage : CGXFormViewController <CGXFormDelegate> @end
@implementation CGXGalleryCxSSHPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = @"SSH"; self.delegate = self; } return self; }
- (CGXFormRow *)field:(NSString *)t ph:(NSString *)ph { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowText title:t]; r.placeholder = ph; return r; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Connect") style:UIBarButtonItemStyleDone target:nil action:nil] autorelease];
    self.headerText = CGXKitL(@"For a computer that Codex reaches over SSH: a server or a Mac with Remote Login turned on.");
    CGXFormSection *host = [CGXFormSection sectionWithTitle:CGXKitL(@"Computer") rows:[NSArray arrayWithObjects:[self field:CGXKitL(@"Host") ph:CGXKitL(@"Host: 192.168.1.20")], [self field:CGXKitL(@"Port") ph:CGXKitL(@"Port: 22")], [self field:CGXKitL(@"User") ph:CGXKitL(@"User: oz")], nil]];
    CGXFormRow *key = [CGXFormRow rowWithKind:CGXFormRowNote title:@"key"]; key.subtitle = @"ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAI… iphone5-codex";
    CGXFormRow *copy = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Copy Public Key")];
    CGXFormSection *k = [CGXFormSection sectionWithTitle:CGXKitL(@"This iPhone's key") rows:[NSArray arrayWithObjects:key, copy, nil]];
    k.footer = CGXKitL(@"Add the key to ~/.ssh/authorized_keys on the computer.");
    self.sections = [NSArray arrayWithObjects:host, k, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row { CGXGalleryHUD(self.view, CGXKitL(@"Copied")); }
@end

#pragma mark - 5 · New task (Mail compose)

@interface CGXGalleryCxComposePage : UIViewController <UIActionSheetDelegate> { UIScrollView *_scroll; NSMutableArray *_fields; UITextView *_text; NSString *_branch; }
@end
@implementation CGXGalleryCxComposePage
- (id)init { if ((self = [super init])) { self.title = CGXKitL(@"New Task"); _fields = [NSMutableArray new]; _branch = [CGXKitL(@"main · new worktree") copy]; } return self; }
- (void)dealloc { [_scroll release]; [_fields release]; [_text release]; [_branch release]; [super dealloc]; }
- (CGXComposeFieldView *)field:(NSString *)label value:(NSString *)v action:(SEL)a {
    CGXComposeFieldView *f = [[[CGXComposeFieldView alloc] initWithFrame:CGRectZero] autorelease]; f.label = label; f.value = v;
    if (a) [f addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:f]; [_fields addObject:f]; return f;
}
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [v addSubview:_scroll];
    self.view = v;
    CGXComposeFieldView *where = [self field:CGXKitL(@"Where:") value:CGXCxComputer() action:@selector(where)]; where.lamp = CGXLampOK;
    [self field:CGXKitL(@"Project:") value:@"~/Projects/chatgpt-x" action:@selector(project)];
    [self field:CGXKitL(@"Branch:") value:_branch action:@selector(branch)];
    [self field:CGXKitL(@"Model:") value:CGXKitL(@"GPT-5.5 · high") action:@selector(options)];
    [self field:CGXKitL(@"Permissions:") value:CGXKitL(@"Ask before risky commands") action:@selector(policy)];
    CGXComposeFieldView *plan = [self field:CGXKitL(@"Plan first") value:nil action:NULL]; plan.showsSwitch = YES;
    _text = [[UITextView alloc] initWithFrame:CGRectZero]; _text.backgroundColor = [UIColor clearColor]; _text.scrollEnabled = NO;
    _text.attributedText = [[[NSAttributedString alloc] initWithString:CGXKitL(@"Pairing by QR fails on the iPhone 5. Read the device log, find the cause and fix it. Run the offline tests before finishing.") attributes:CGXTextViewAttributes([UIFont systemFontOfSize:16], [CGXTheme answerTextColor])] autorelease];
    [_scroll addSubview:_text];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Start") style:UIBarButtonItemStyleDone target:self action:@selector(start)] autorelease];
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    self.toolbarItems = [NSArray arrayWithObjects:CGXCxGlyphItem(@"camera", nil, NULL, CGXKitL(@"Take Photo")), CGXCxGlyphItem(@"photo", nil, NULL, CGXKitL(@"Choose Photo")), CGXCxGlyphItem(@"file", self, @selector(project), CGXKitL(@"Add a project file")), flex, nil];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:NO animated:a]; [CGXTheme styleToolbar:self.navigationController.toolbar]; [self viewDidLayoutSubviews]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; if (!self.presentingViewController) [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    BOOL dark = [CGXTheme isDark];
    self.view.backgroundColor = _scroll.backgroundColor = dark ? [CGXTheme cardColor] : [UIColor whiteColor];
    CGFloat w = self.view.bounds.size.width, y = 0;
    for (CGXComposeFieldView *f in _fields) { f.frame = CGRectMake(0, y, w, [CGXComposeFieldView height]); y += [CGXComposeFieldView height]; }
    CGFloat th = MAX(160, ceil([_text sizeThatFits:CGSizeMake(w - 8, 2000)].height));
    _text.frame = CGRectMake(4, y + 4, w - 8, th);
    _scroll.contentSize = CGSizeMake(w, y + th + 20);
}
- (void)close { if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (void)start { CGXGalleryHUD(self.view, CGXKitL(@"Task started")); [self performSelector:@selector(close) withObject:nil afterDelay:.8]; }
- (void)where { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxWherePage") alloc] init] autorelease] animated:YES]; }
- (void)project { UIViewController *f = [[[NSClassFromString(@"CGXGalleryCxFilesPage") alloc] init] autorelease]; [f performSelector:@selector(setPickerNumber:) withObject:[NSNumber numberWithInt:1]]; [self.navigationController pushViewController:f animated:YES]; }
- (void)options { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxOptionsPage") alloc] init] autorelease] animated:YES]; }
- (void)policy { UIViewController *o = [[[NSClassFromString(@"CGXGalleryCxOptionsPage") alloc] init] autorelease]; [o performSelector:@selector(openVariant:) withObject:[NSNumber numberWithInt:3]]; [self.navigationController pushViewController:o animated:YES]; }
- (void)branch {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Where should Codex make its changes?") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"New Branch in a Separate Worktree"), CGXKitL(@"Current Branch (main)"), nil] autorelease];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i == s.cancelButtonIndex) return;
    [_branch release]; _branch = [(i == 0 ? CGXKitL(@"main · new worktree") : CGXKitL(@"main · in place")) copy];
    ((CGXComposeFieldView *)[_fields objectAtIndex:2]).value = _branch;
}
@end

#pragma mark - 6 · Task (Messages history)

@interface CGXGalleryCxTaskPage : CGXGalleryCxStack <UIActionSheetDelegate, CGXApprovalPartViewDelegate, CGXPlanPartViewDelegate, CGXRatingRowViewDelegate, CGXFileChangesPartViewDelegate, CGXClarifyPartViewDelegate, UIAlertViewDelegate> { CGXTitleView *_titleView; NSString *_taskTitle; }
@end
@implementation CGXGalleryCxTaskPage
- (id)init { if ((self = [super init])) { _taskTitle = [CGXKitL(@"Fix QR pairing on iPhone 5") copy]; } return self; }
- (void)dealloc { [_titleView release]; [_taskTitle release]; [super dealloc]; }
- (void)setVariantNumber:(NSNumber *)n { _variant = [n intValue]; }
- (void)viewDidLoad {
    _titleView = [[CGXTitleView alloc] initWithFrame:CGRectMake(0, 0, [CGXTitleView defaultWidth], 44)];
    self.navigationItem.titleView = _titleView;
    [super viewDidLoad];
}
- (CGXTerminalPartView *)terminal:(NSString *)cmd lines:(NSArray *)lines running:(BOOL)run exit:(NSInteger)ex {
    CGXTerminalPartView *t = [[[CGXTerminalPartView alloc] initWithFrame:CGRectZero] autorelease];
    t.command = cmd; t.outputLines = lines; t.state = run ? CGXTerminalRunning : CGXTerminalFinished; t.exitCode = ex; t.duration = run ? -1 : 6.4; t.stopAvailable = run; t.delegate = self; return t;
}
- (CGXAnswerCardView *)answer:(NSString *)text {
    CGXAnswerCardView *a = [[[CGXAnswerCardView alloc] initWithFrame:CGRectZero] autorelease];
    a.assistantName = @"Codex"; a.textMode = CGXAnswerTextMarkdown; a.text = text; a.state = CGXAnswerDone; a.actionBar.hidden = YES; return a;
}
- (CGXTimelineNoteView *)note:(CGXTimelineNoteStyle)st text:(NSString *)t lamp:(CGXLampState)l { CGXTimelineNoteView *n = [[[CGXTimelineNoteView alloc] initWithStyle:st] autorelease]; n.text = t; n.lamp = l; return n; }
- (void)build {
    BOOL sub = _variant == 6, done = _variant == 5, running = _variant == 0;
    NSString *status = sub ? CGXKitL(@"subagent · read only") : done ? CGXKitL(@"done · chatgpt-x") : running ? CGXKitL(@"running · chatgpt-x") : CGXKitL(@"waits for you · chatgpt-x");
    [_titleView setTitle:(sub ? @"Explorer" : _taskTitle) subtitle:status lamp:(done ? CGXLampOK : running ? CGXLampBusy : sub ? CGXLampOff : CGXLampInfo) showsLamp:!sub caret:NO];
    self.navigationItem.rightBarButtonItem = sub ? nil : CGXCxGlyphItem(@"more", self, @selector(more), CGXKitL(@"Task actions"));
    if (sub) {
        [self pin:[self note:CGXTimelineNoteCapsule text:[NSString stringWithFormat:CGXKitL(@"Read only · a subagent of «%@»"), _taskTitle] lamp:CGXLampInfo]];
        [self add:[self answer:CGXKitL(@"Reading the relay code: **CGXCodexPairRelay.m** and the session in **CGXCodexSession.m**.")]];
        [self add:[self terminal:@"rg -n \"emittedAtMs\" ios/api/codex" lines:[NSArray arrayWithObject:@"(no matches)"] running:NO exit:1]];
        [self add:[self answer:CGXKitL(@"The session rejects any message key it does not know. Live app-servers add **emittedAtMs** to notifications.")]];
        return;
    }
    CGXGoalStripView *goal = [[[CGXGoalStripView alloc] initWithFrame:CGRectZero] autorelease]; goal.goal = CGXKitL(@"Pairing works on iPhone 5"); goal.budgetUsed = done ? .64 : .42;
    [self add:goal];
    CGXChangesStripView *strip = [[[CGXChangesStripView alloc] initWithFrame:CGRectZero] autorelease]; strip.fileCount = 4; strip.added = 337; strip.removed = 13;
    [strip addTarget:self action:@selector(changes) forControlEvents:UIControlEventTouchUpInside];
    [self add:strip];
    CGXButton *earlier = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Load Earlier Events")]; [earlier sizeToFit];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 26)] autorelease]; earlier.frame = CGRectMake(0, 0, earlier.frame.size.width + 24, 26); earlier.center = CGPointMake(150, 13); earlier.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin; [box addSubview:earlier];
    [self add:box];
    CGXUserMessageView *u = [[[CGXUserMessageView alloc] initWithFrame:CGRectZero] autorelease]; u.text = CGXKitL(@"Pairing by QR fails on the iPhone 5. Read the device log, find the cause and fix it."); [self add:u inset:10 space:0];
    [self add:[self answer:CGXKitL(@"The server rejects the device key: it is **software_exportable**. I will keep the key in ssh-agent from OpenSSH and label it *os_protected_nonextractable*.")]];
    [self add:[self terminal:@"tests/codex-pair/run.sh" lines:[NSArray arrayWithObjects:@"CODEX_AGENT_OK assertions=35", @"CODEX_PAIR_OK assertions=118", @"CODEX_SESSION_OK assertions=33", nil] running:NO exit:0]];
    CGXFileChangesPartView *files = [[[CGXFileChangesPartView alloc] initWithFrame:CGRectZero] autorelease]; files.changes = CGXCxChanges(); files.changesDelegate = self; [self add:files];
    CGXTaskPartView *agents = [[[CGXTaskPartView alloc] initWithGlyph:@"person" tile:CGXTileTeal] autorelease];
    agents.title = CGXKitL(@"Subagents"); agents.subtitle = CGXKitL(@"2 of 3 finished"); agents.progress = -1;
    agents.rows = [NSArray arrayWithObjects:[CGXTaskRow stepWithText:CGXKitL(@"Explorer — reads the relay code") lamp:(done ? CGXLampOK : CGXLampBusy)], [CGXTaskRow stepWithText:CGXKitL(@"Tester — 5 test suites passed") lamp:CGXLampOK], [CGXTaskRow stepWithText:CGXKitL(@"Reviewer — 1 remark") lamp:CGXLampOK], nil];
    CGXButton *open = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Open Explorer")]; [open addTarget:self action:@selector(subagent) forControlEvents:UIControlEventTouchUpInside];
    agents.footerButtons = [NSArray arrayWithObject:open]; [self add:agents];
    CGXTaskPartView *mcp = [[[CGXTaskPartView alloc] initWithGlyph:@"apps" tile:CGXTilePurple] autorelease];
    mcp.title = @"github · create_pull_request"; mcp.subtitle = CGXKitL(@"MCP tool"); mcp.progress = -1;
    mcp.rows = [NSArray arrayWithObjects:[CGXTaskRow paramWithKey:CGXKitL(@"branch") value:@"codex/qr-pairing"], [CGXTaskRow stepWithText:CGXKitL(@"Pull request #42 opened") lamp:CGXLampOK], nil];
    [self add:mcp];
    [self add:[self note:CGXTimelineNoteMeta text:CGXKitL(@"hook pre-commit · clang-format · ok 0.4 s") lamp:CGXLampOK] inset:16 space:4];
    [self add:[self note:CGXTimelineNoteMeta text:CGXKitL(@"hook pre-push · secrets scan · blocked 1 file") lamp:CGXLampError] inset:16 space:10];
    [self add:[self note:CGXTimelineNoteCapsule text:CGXKitL(@"Connection restored · events loaded: 3") lamp:CGXLampOK]];
    if (_variant == 3) {
        CGXApprovalPartView *a = [[[CGXApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
        a.detail = CGXKitL(@"Run the offline tests · in ~/Projects/chatgpt-x"); a.command = @"tests/codex-pair/run.sh"; a.state = CGXApprovalPending; a.approvalDelegate = self; [self add:a];
        CGXApprovalPartView *net = [[[CGXApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
        net.title = CGXKitL(@"Codex asks for network access"); net.target = @"chatgpt.com"; net.targetGlyph = @"globe"; net.targetTile = CGXTileBlue; net.allowTitle = CGXKitL(@"Allow…");
        net.detail = CGXKitL(@"Check the relay handshake"); net.command = @"curl -sI https://chatgpt.com/backend-api/codex/remote/control/client"; net.state = CGXApprovalPending; net.approvalDelegate = self; [self add:net];
        CGXClarifyPartView *ask = [[[CGXClarifyPartView alloc] initWithFrame:CGRectMake(0, 0, 300, 200)] autorelease];
        ask.questions = [NSArray arrayWithObject:[CGXClarifyQuestion questionWithText:CGXKitL(@"Where should the device key live?") options:[NSArray arrayWithObjects:CGXKitL(@"ssh-agent from OpenSSH"), CGXKitL(@"Keychain of this app"), nil] multiple:NO]]; ask.delegate = self;
        [self add:ask];
    } else if (_variant == 4) {
        CGXPlanPartView *plan = [[[CGXPlanPartView alloc] initWithFrame:CGRectZero] autorelease];
        plan.steps = [NSArray arrayWithObjects:[CGXPlanStep stepWithText:CGXKitL(@"Map the Codex features of usefulness 3 and above") done:NO], [CGXPlanStep stepWithText:CGXKitL(@"Draw the task list, where-to-run and pairing screens") done:NO], [CGXPlanStep stepWithText:CGXKitL(@"Add the missing kit components") done:NO], [CGXPlanStep stepWithText:CGXKitL(@"Check every screen on the iPhone") done:NO], nil];
        plan.state = CGXPlanProposed; plan.planDelegate = self; [self add:plan];
    } else if (done) {
        CGXAnswerCardView *final = [self answer:CGXKitL(@"Done. Pairing and the relay connect; the task list of the computer is shown. Tests pass on this Mac.")];
        CGXChartPartView *chart = [[[CGXChartPartView alloc] initWithFrame:CGRectZero] autorelease]; chart.title = CGXKitL(@"Test time, s");
        chart.values = [NSArray arrayWithObjects:[NSArray arrayWithObjects:@"oauth", [NSNumber numberWithFloat:3.1], nil], [NSArray arrayWithObjects:@"agent", [NSNumber numberWithFloat:5.4], nil], [NSArray arrayWithObjects:@"pair", [NSNumber numberWithFloat:7.9], nil], [NSArray arrayWithObjects:@"session", [NSNumber numberWithFloat:4.2], nil], nil];
        final.partViews = [NSArray arrayWithObject:chart]; [self add:final];
        CGXRatingRowView *rate = [[[CGXRatingRowView alloc] initWithFrame:CGRectZero] autorelease]; rate.delegate = self; [self add:rate];
    } else {
        [self add:[self terminal:@"gmake phone" lines:[NSArray arrayWithObjects:@"==> Compiling CGXCodexPairRelay.m (armv7)…", @"==> Linking ChatGPTX…", nil] running:YES exit:0]];
        [self add:[self note:CGXTimelineNoteActivity text:CGXKitL(@"Codex is working…") lamp:CGXLampBusy]];
    }
    CGXComposerView *c = [[[CGXComposerView alloc] initWithFrame:CGRectMake(0, 0, 320, 46)] autorelease];
    c.showsPlus = YES; c.stopAvailable = YES; c.placeholder = CGXKitL(@"Reply to Codex"); c.streaming = running;
    if (_variant == 4) [c setModeChipTitle:CGXKitL(@"Plan") glyph:@"sliders" color:CGXChipPurple];
    [self setComposer:c];
}
- (void)more {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:nil delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Rename"), CGXKitL(@"Fork into a New Task"), CGXKitL(@"Changes"), CGXKitL(@"Commands (2)"), CGXKitL(@"Project Files"), CGXKitL(@"Task Settings"), CGXKitL(@"Archive (action)"), CGXKitL(@"Report a Problem"), nil] autorelease];
    s.cancelButtonIndex = [s addButtonWithTitle:CGXKitL(@"Cancel")];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    NSArray *pages = [NSArray arrayWithObjects:@"", @"", @"CGXGalleryCxChangesPage", @"CGXGalleryCxCommandsPage", @"CGXGalleryCxFilesPage", @"CGXGalleryCxOptionsPage", @"", @"CGXGalleryCxReportPage", nil];
    if (i == s.cancelButtonIndex || i < 0 || i >= (NSInteger)pages.count) return;
    if (i == 0) { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Rename") message:nil delegate:self cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Save"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = _taskTitle; [a show]; return; }
    if (i == 1) { [self presentViewController:CGXCxModal([[[CGXGalleryCxComposePage alloc] init] autorelease]) animated:YES completion:nil]; return; }
    if (i == 6) { CGXGalleryHUD(self.view, CGXKitL(@"Archived")); return; }
    [self.navigationController pushViewController:[[[NSClassFromString([pages objectAtIndex:(NSUInteger)i]) alloc] init] autorelease] animated:YES];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i == 1 && [a textFieldAtIndex:0].text.length) { [_taskTitle release]; _taskTitle = [[a textFieldAtIndex:0].text copy]; [self reload]; } }
- (void)changes { [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxChangesPage") alloc] init] autorelease] animated:YES]; }
- (void)subagent { CGXGalleryCxTaskPage *p = [[[CGXGalleryCxTaskPage alloc] init] autorelease]; p->_variant = 6; [self.navigationController pushViewController:p animated:YES]; }
- (void)fileChangesPart:(CGXFileChangesPartView *)part didSelectChange:(CGXFileChange *)c { CGXCxOpenDiff(self.navigationController, c, NO); }
- (void)approvalPartDidAllow:(CGXApprovalPartView *)a {
    if (a.allowTitle.length) { UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:a.target delegate:nil cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Only Now"), CGXKitL(@"Always for This Domain"), nil] autorelease]; [s showInView:self.view]; }
    a.busy = YES; [self performSelector:@selector(allowed:) withObject:a afterDelay:.8];
}
- (void)allowed:(CGXApprovalPartView *)a { a.busy = NO; a.state = CGXApprovalAllowed; [self relayout]; }
- (void)approvalPartDidDeny:(CGXApprovalPartView *)a { a.state = CGXApprovalDenied; [self relayout]; }
- (void)planPartDidAccept:(CGXPlanPartView *)p { p.busy = YES; [self performSelector:@selector(accepted:) withObject:p afterDelay:.8]; }
- (void)accepted:(CGXPlanPartView *)p { p.busy = NO; p.state = CGXPlanAccepted; [self relayout]; }
- (void)planPartDidAskToEdit:(CGXPlanPartView *)p { [_composer becomeFirstResponder]; }
- (void)ratingRow:(CGXRatingRowView *)row didRate:(NSInteger)r { row.rating = r; if (r < 0) [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCxReportPage") alloc] init] autorelease] animated:YES]; }
- (void)clarifyPart:(CGXClarifyPartView *)part didFinishWithSelections:(NSArray *)s { CGXGalleryHUD(self.view, CGXKitL(@"Sent")); }
- (void)composerViewDidTapSend:(CGXComposerView *)v { v.text = nil; CGXGalleryHUD(self.view, CGXKitL(@"Sent")); }
- (void)composerViewDidTapStop:(CGXComposerView *)v { v.streaming = NO; CGXGalleryHUD(self.view, CGXKitL(@"Stopped")); }
@end

#pragma mark - 7 · Changes

@interface CGXGalleryCxChangesPage : CGXGalleryCxStack <CGXFileChangesPartViewDelegate> { NSInteger _seg; }
@end
@implementation CGXGalleryCxChangesPage
- (id)init { if ((self = [super init])) { self.title = CGXKitL(@"Changes"); _seg = 1; } return self; }
- (void)build {
    BOOL review = _variant == 3;
    self.navigationItem.rightBarButtonItem = review ? nil : [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Review") style:UIBarButtonItemStyleBordered target:self action:@selector(review)] autorelease];
    CGXSegmentedControl *seg = [[[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Last turn"), CGXKitL(@"Unstaged"), CGXKitL(@"Staged"), CGXKitL(@"Branch"), nil] style:CGXSegmentedLight] autorelease];
    seg.selectedSegmentIndex = _seg; seg.frame = CGRectMake(0, 0, 300, [CGXSegmentedControl height]); [seg addTarget:self action:@selector(segment:) forControlEvents:UIControlEventValueChanged];
    [self pin:seg];
    CGXStatsRowView *stats = [[[CGXStatsRowView alloc] initWithFrame:CGRectZero] autorelease];
    stats.items = [NSArray arrayWithObjects:[CGXStatItem itemWithValue:@"4" caption:CGXKitL(@"files") tint:CGXStatPlain], [CGXStatItem itemWithValue:@"+337" caption:CGXKitL(@"added") tint:CGXStatAdded], [CGXStatItem itemWithValue:@"−13" caption:CGXKitL(@"removed") tint:CGXStatRemoved], nil];
    [self add:stats];
    if (review) {
        CGXTaskPartView *f = [[[CGXTaskPartView alloc] initWithGlyph:@"flag" tile:CGXTileYellow] autorelease];
        f.title = CGXKitL(@"Review · 2 remarks"); f.subtitle = CGXKitL(@"Codex reviewed the unstaged changes"); f.progress = -1;
        f.rows = [NSArray arrayWithObjects:[CGXTaskRow stepWithText:CGXKitL(@"P1 · CGXCodexPairRelay.m:14 — the stream id changes on every initialize") lamp:CGXLampWarn], [CGXTaskRow stepWithText:CGXKitL(@"P2 · session.m:41 — the test leaves a temporary folder") lamp:CGXLampInfo], nil];
        CGXButton *fix = [CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Fix All")]; f.footerButtons = [NSArray arrayWithObject:fix];
        [self add:f];
    }
    CGXFileChangesPartView *files = [[[CGXFileChangesPartView alloc] initWithFrame:CGRectZero] autorelease]; files.changes = CGXCxChanges(); files.changesDelegate = self; [self add:files];
}
- (void)segment:(CGXSegmentedControl *)s { _seg = s.selectedSegmentIndex; }
- (void)review { CGXGalleryCxChangesPage *p = [[[CGXGalleryCxChangesPage alloc] init] autorelease]; p->_variant = 3; p.title = CGXKitL(@"Review"); [self.navigationController pushViewController:p animated:YES]; }
- (void)fileChangesPart:(CGXFileChangesPartView *)part didSelectChange:(CGXFileChange *)c { CGXCxOpenDiff(self.navigationController, c, _variant == 3); }
@end

#pragma mark - 8 · Commands

@interface CGXGalleryCxCommandsPage : CGXGalleryCxStack @end
@implementation CGXGalleryCxCommandsPage
- (id)init { if ((self = [super init])) self.title = CGXKitL(@"Commands"); return self; }
- (CGXTerminalPartView *)t:(NSString *)cmd lines:(NSArray *)l run:(BOOL)run exit:(NSInteger)ex {
    CGXTerminalPartView *t = [[[CGXTerminalPartView alloc] initWithFrame:CGRectZero] autorelease]; t.command = cmd; t.outputLines = l; t.state = run ? CGXTerminalRunning : CGXTerminalFinished; t.exitCode = ex; t.duration = run ? -1 : 1.6; t.stopAvailable = run; t.delegate = self; return t;
}
- (void)build {
    [self caption:CGXKitL(@"Running · 2")];
    [self add:[self t:@"gmake phone" lines:[NSArray arrayWithObjects:@"==> Compiling CGXTaskCell.m (armv7)…", @"==> Compiling CGXGalleryCodexSectionPages.m (armv7)…", nil] run:YES exit:0]];
    [self add:[self t:@"tail -f /var/log/syslog | grep CodexPair" lines:[NSArray arrayWithObject:@"[CodexPair] relay ← server_message seq=8"] run:YES exit:0]];
    [self caption:CGXKitL(@"Finished")];
    [self add:[self t:@"tests/codex-pair/run.sh" lines:[NSArray arrayWithObject:@"CODEX_SESSION_OK assertions=33"] run:NO exit:0]];
    [self add:[self t:@"git push" lines:[NSArray arrayWithObject:@"rejected: non-fast-forward"] run:NO exit:1]];
}
@end

#pragma mark - 9 · Project files

@interface CGXGalleryCxFilesPage : CGXFormViewController <CGXFormDelegate> { NSString *_dir; int _picker; }
@end
@implementation CGXGalleryCxFilesPage
- (id)init { if ((self = [super init])) { _dir = [@"chatgpt-x" copy]; self.delegate = self; } return self; }
- (void)dealloc { [_dir release]; [super dealloc]; }
- (void)setPickerNumber:(NSNumber *)n { _picker = [n intValue]; }
- (CGXFormRow *)item:(NSString *)name folder:(BOOL)folder value:(NSString *)v {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:name]; r.glyph = folder ? @"folder" : @"file"; r.tile = folder ? CGXTileBlue : CGXTileGray; r.value = v; r.disclosure = folder || !_picker; r.enabled = folder || !_picker; r.userInfo = folder ? @"dir" : @"file"; return r;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _picker ? CGXKitL(@"Choose Folder") : _dir;
    UISearchBar *s = [[[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)] autorelease]; s.placeholder = CGXKitL(@"Search files");
    self.headerView = s;
    self.sections = [NSArray arrayWithObjects:
        [CGXFormSection sectionWithTitle:[@"~/Projects/" stringByAppendingString:_dir] rows:[NSArray arrayWithObjects:[self item:@"design" folder:YES value:nil], [self item:@"docs" folder:YES value:nil], [self item:@"ios" folder:YES value:nil], [self item:@"tests" folder:YES value:nil], [self item:@"AGENTS.md" folder:NO value:CGXKitL(@"9 KB")], [self item:@"Makefile" folder:NO value:CGXKitL(@"2 KB")], [self item:@"README.md" folder:NO value:CGXKitL(@"14 KB")], nil]], nil];
    if (_picker) {
        UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
        self.toolbarItems = [NSArray arrayWithObjects:[[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"New Folder") style:UIBarButtonItemStyleBordered target:self action:@selector(newFolder)] autorelease], flex, [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Choose") style:UIBarButtonItemStyleDone target:self action:@selector(choose)] autorelease], nil];
    }
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (_picker) { [self.navigationController setToolbarHidden:NO animated:a]; [CGXTheme styleToolbar:self.navigationController.toolbar]; } }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; if (_picker && ![self.navigationController.viewControllers containsObject:self]) [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)newFolder { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"New Folder") message:nil delegate:nil cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Create"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a show]; }
- (void)choose { [self.navigationController popViewControllerAnimated:YES]; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"dir"]) { CGXGalleryCxFilesPage *p = [[[CGXGalleryCxFilesPage alloc] init] autorelease]; [p->_dir release]; p->_dir = [row.title copy]; p->_picker = _picker; [self.navigationController pushViewController:p animated:YES]; return; }
    UIViewController *v = [[[NSClassFromString(@"CGXGalleryCxFilePage") alloc] init] autorelease]; v.title = row.title; [self.navigationController pushViewController:v animated:YES];
}
- (void)openVariant:(NSNumber *)n { int v = [n intValue]; if (v == 4) { UIViewController *f = [[[NSClassFromString(@"CGXGalleryCxFilePage") alloc] init] autorelease]; f.title = @"Makefile"; [self.navigationController pushViewController:f animated:NO]; return; } if (v == 3) { CGXGalleryCxFilesPage *p = [[[CGXGalleryCxFilesPage alloc] init] autorelease]; p->_picker = 1; [self.navigationController pushViewController:p animated:NO]; } }
@end

@interface CGXGalleryCxFilePage : CGXGalleryCxStack @end
@implementation CGXGalleryCxFilePage
- (void)build {
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Add to Task") style:UIBarButtonItemStyleBordered target:self action:@selector(attach)] autorelease];
    CGXCodeBlockView *c = [[[CGXCodeBlockView alloc] initWithCode:@"phone:\n\t$(PYTHON) scripts/phone.py deploy $(PHONE_ARGS)\nphone-build:\n\t$(PYTHON) scripts/phone.py build $(PHONE_ARGS)\nphone-check:\n\t$(PYTHON) scripts/phone.py check $(PHONE_ARGS)" language:@"makefile"] autorelease];
    c.copyEnabled = YES; [self add:c];
}
- (void)attach { CGXGalleryHUD(self.view, CGXKitL(@"Added to the task")); }
@end

#pragma mark - 10 · Task settings

@interface CGXGalleryCxOptionsPage : CGXChecklistViewController <CGXChecklistDelegate> { int _variant; }
@end
@implementation CGXGalleryCxOptionsPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super initWithStyle:UITableViewStyleGrouped])) { self.delegate = self; [self bind]; } return self; }
- (CGXChecklistRow *)r:(NSString *)t d:(NSString *)d on:(BOOL)on { return [CGXChecklistRow rowWithTitle:t detail:d checked:on]; }
- (void)bind {
    if (_variant == 3) {
        self.title = CGXKitL(@"Permissions");
        self.sections = [NSArray arrayWithObject:[CGXChecklistSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:[self r:CGXKitL(@"Read only") d:nil on:NO], [self r:CGXKitL(@"Ask before risky commands") d:nil on:YES], [self r:CGXKitL(@"Automatic in the project") d:nil on:NO], [self r:CGXKitL(@"Full access") d:CGXKitL(@"Turned off on this computer") on:NO], nil]]];
        self.footerText = CGXKitL(@"Codex works in the project folder and asks before commands that change other files, use the network or cannot be undone.");
        return;
    }
    self.title = CGXKitL(@"Task Settings");
    self.sections = [NSArray arrayWithObjects:
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Model") rows:[NSArray arrayWithObjects:[self r:@"GPT-5.5" d:CGXKitL(@"Best for most tasks") on:YES], [self r:@"GPT-5.5-Codex" d:CGXKitL(@"Long agentic work") on:NO], [self r:@"GPT-5.4-mini" d:CGXKitL(@"Fast and light") on:NO], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Reasoning") rows:[NSArray arrayWithObjects:[self r:CGXKitL(@"Low") d:nil on:NO], [self r:CGXKitL(@"Medium") d:nil on:NO], [self r:CGXKitL(@"High") d:nil on:YES], [self r:CGXKitL(@"Extra high") d:nil on:NO], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Speed") rows:[NSArray arrayWithObjects:[self r:CGXKitL(@"Standard") d:nil on:YES], [self r:CGXKitL(@"Fast") d:CGXKitL(@"Uses more of the limit") on:NO], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Personality") rows:[NSArray arrayWithObjects:[self r:CGXKitL(@"Pragmatic") d:nil on:YES], [self r:CGXKitL(@"Friendly") d:nil on:NO], [self r:CGXKitL(@"None") d:nil on:NO], nil]], nil];
    self.footerText = CGXKitL(@"Only what the computer offers is listed.");
}
- (BOOL)checklist:(CGXChecklistViewController *)c shouldSelectRow:(NSUInteger)r inSection:(NSUInteger)s { CGXChecklistRow *row = [[[self.sections objectAtIndex:s] rows] objectAtIndex:r]; return row.detail == nil || ![row.detail isEqual:CGXKitL(@"Turned off on this computer")]; }
- (void)checklist:(CGXChecklistViewController *)c didSelectRow:(NSUInteger)r inSection:(NSUInteger)s {
    NSMutableArray *secs = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.sections.count; i++) {
        CGXChecklistSection *sec = [self.sections objectAtIndex:i]; NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger j = 0; j < sec.rows.count; j++) { CGXChecklistRow *o = [sec.rows objectAtIndex:j]; [rows addObject:[self r:o.title d:o.detail on:(i == s ? j == r : o.checked)]]; }
        [secs addObject:[CGXChecklistSection sectionWithTitle:sec.title rows:rows]];
    }
    self.sections = secs;
}
- (void)openVariant:(NSNumber *)n { _variant = [n intValue]; [self bind]; }
@end

#pragma mark - 11 · Codex settings and profile

@interface CGXGalleryCxProfileHeader : UIView { CGXAccountHeaderView *_account; CGXStatsRowView *_stats; CGXChartPartView *_chart; CGXButton *_share; }
@end
@implementation CGXGalleryCxProfileHeader
- (id)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _account = [[CGXAccountHeaderView alloc] initWithFrame:CGRectZero]; _account.name = CGXKitL(@"Anna Smirnova"); _account.email = CGXKitL(@"Codex since March 2026"); _account.planTitle = @"Pro";
        _stats = [[CGXStatsRowView alloc] initWithFrame:CGRectZero];
        _stats.items = [NSArray arrayWithObjects:[CGXStatItem itemWithValue:@"128" caption:CGXKitL(@"tasks") tint:CGXStatPlain], [CGXStatItem itemWithValue:@"9" caption:CGXKitL(@"days in a row") tint:CGXStatPlain], [CGXStatItem itemWithValue:@"+12 480" caption:CGXKitL(@"added") tint:CGXStatAdded], [CGXStatItem itemWithValue:@"−3 210" caption:CGXKitL(@"removed") tint:CGXStatRemoved], nil];
        _chart = [[CGXChartPartView alloc] initWithFrame:CGRectZero]; _chart.title = CGXKitL(@"Tokens this week, thousands");
        NSArray *days = [NSArray arrayWithObjects:CGXKitL(@"Mo"), CGXKitL(@"Tu"), CGXKitL(@"We"), CGXKitL(@"Th"), CGXKitL(@"Fr"), CGXKitL(@"Sa"), CGXKitL(@"Su"), nil]; float v[7] = { 210, 340, 120, 480, 390, 60, 270 };
        NSMutableArray *vals = [NSMutableArray array]; for (int i = 0; i < 7; i++) [vals addObject:[NSArray arrayWithObjects:[days objectAtIndex:(NSUInteger)i], [NSNumber numberWithFloat:v[i]], nil]];
        _chart.values = vals;
        _share = [[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Share Card")] retain];
        for (UIView *x in [NSArray arrayWithObjects:_account, _stats, _chart, _share, nil]) [self addSubview:x];
    }
    return self;
}
- (void)dealloc { [_account release]; [_stats release]; [_chart release]; [_share release]; [super dealloc]; }
- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 10, ah = [_account heightForWidth:w - 20], sh = [_stats heightForWidth:w - 20], ch = CGXCxHeight(_chart, w - 20);
    if (apply) _account.frame = CGRectMake(10, y, w - 20, ah); y += ah + 8;
    if (apply) _stats.frame = CGRectMake(10, y, w - 20, sh); y += sh + 8;
    if (apply) _chart.frame = CGRectMake(10, y, w - 20, ch); y += ch + 10;
    if (apply) { [_share sizeToFit]; _share.frame = CGRectMake(floor((w - _share.frame.size.width - 24) / 2), y, _share.frame.size.width + 24, 26); }
    return y + 26 + 4;
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layout:w apply:NO]; }
- (void)layoutSubviews { [super layoutSubviews]; [self layout:self.bounds.size.width apply:YES]; }
@end

@interface CGXGalleryCxProfilePage : CGXFormViewController <CGXFormDelegate> @end
@implementation CGXGalleryCxProfilePage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = @"Codex"; self.delegate = self; } return self; }
- (CGXFormRow *)v:(NSString *)t :(NSString *)val :(NSString *)key { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.value = val; r.disclosure = YES; r.userInfo = key; return r; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.headerView = [[[CGXGalleryCxProfileHeader alloc] initWithFrame:CGRectZero] autorelease];
    CGXFormRow *pcs = [self v:CGXKitL(@"Computers") :@"3" :@"CGXGalleryCxWherePage"]; pcs.glyph = @"devices"; pcs.tile = CGXTileGraphite;
    CGXFormRow *cloud = [self v:CGXKitL(@"Cloud Environments") :@"2" :@"CGXGalleryCxWherePage"]; cloud.glyph = @"cloud"; cloud.tile = CGXTileBlue;
    CGXFormSection *where = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObjects:pcs, cloud, nil]];
    CGXFormSection *defs = [CGXFormSection sectionWithTitle:CGXKitL(@"For new tasks") rows:[NSArray arrayWithObjects:[self v:CGXKitL(@"Model") :CGXKitL(@"GPT-5.5 · high") :@"CGXGalleryCxOptionsPage"], [self v:CGXKitL(@"Personality") :CGXKitL(@"Pragmatic") :@"CGXGalleryCxOptionsPage"], [self v:CGXKitL(@"Permissions") :CGXKitL(@"Ask") :@"policy"], nil]];
    CGXFormRow *report = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Report a Problem…")]; report.userInfo = @"CGXGalleryCxReportPage";
    self.sections = [NSArray arrayWithObjects:where, defs, [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:report]], nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"policy"]) { CGXGalleryCxOptionsPage *o = [[[CGXGalleryCxOptionsPage alloc] init] autorelease]; [o openVariant:[NSNumber numberWithInt:3]]; [self.navigationController pushViewController:o animated:YES]; return; }
    UIViewController *vc = [[[NSClassFromString(row.userInfo) alloc] init] autorelease];
    if ([vc isKindOfClass:[CGXGalleryCxWherePage class]]) { [self presentViewController:CGXCxModal(vc) animated:YES completion:nil]; return; }
    [self.navigationController pushViewController:vc animated:YES];
}
@end

#pragma mark - 12 · Report a problem

@interface CGXGalleryCxReportPage : CGXFormViewController <CGXFormDelegate> { NSUInteger _kind; BOOL _logs; }
@end
@implementation CGXGalleryCxReportPage
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (id)init { if ((self = [super init])) { self.title = CGXKitL(@"Report a Problem"); self.delegate = self; _logs = YES; } return self; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Send") style:UIBarButtonItemStyleDone target:self action:@selector(send)] autorelease];
    [self bind];
}
- (void)bind {
    NSArray *kinds = [NSArray arrayWithObjects:CGXKitL(@"Wrong result"), CGXKitL(@"Stopped or hung"), CGXKitL(@"Too slow"), CGXKitL(@"Something else"), nil];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < kinds.count; i++) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:[kinds objectAtIndex:i]]; r.checked = i == _kind; r.userInfo = [NSNumber numberWithUnsignedInteger:i]; [rows addObject:r]; }
    CGXFormRow *text = [CGXFormRow rowWithKind:CGXFormRowLongText title:CGXKitL(@"What happened")]; text.placeholder = CGXKitL(@"What happened");
    CGXFormRow *logs = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXKitL(@"Attach Logs")]; logs.on = _logs;
    CGXFormSection *l = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:logs]];
    l.footer = CGXKitL(@"The task's logs go with the report. For a cloud task they can include file contents and command output.");
    self.sections = [NSArray arrayWithObjects:[CGXFormSection sectionWithTitle:CGXKitL(@"What went wrong?") rows:rows], [CGXFormSection sectionWithTitle:CGXKitL(@"Details") rows:[NSArray arrayWithObject:text]], l, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row { _kind = [row.userInfo unsignedIntegerValue]; [self bind]; }
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { _logs = row.on; }
- (void)send { [self endEditing]; CGXGalleryHUD(self.view, CGXKitL(@"Sent")); }
@end
