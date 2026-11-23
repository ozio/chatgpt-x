// Codex section screens in the iOS 6 design of docs/codex-ui.md, wired to the
// Codex backend: the task list (Mail inbox), where tasks run (Settings › Wi-Fi), a
// computer's details, adding a computer (Setup Assistant) and the new-task sheet
// (Mail compose). Secondary pages (folders, worktrees, MCP, recovery, SSH) stay in
// OR6ChatCodexForms.m. Only kit components; English OR6L strings with Russian in
// Client.strings.
#import "OR6ChatCodexScreens.h"
#import "OR6ChatCodexSeven.h"
#import "OR6ChatCodexPairUI.h"
#import "../../ui/RCFormViewController.h"
#import "../../ui/RCTheme.h"
#import "../../ui/RCGlyph.h"
#import "../../ui/RCButton.h"
#import "../../ui/RCHUD.h"
#import "../../ui/RCTitleView.h"
#import "../../ui/RCBannerView.h"
#import "../../ui/RCTaskCell.h"
#import "../../ui/RCListHeaderView.h"
#import "../../ui/RCEmptyStateView.h"
#import "../../ui/RCDeviceHeaderView.h"
#import "../../ui/RCComposeFieldView.h"
#import "../../ui/RCCodeEntryView.h"
#import "../../ui/RCSetupStepsView.h"
#import "../../ui/RCRefreshControl.h"
#import "../../ui/priority8/OR6Chat8Screens.h"
#import "../../localization/OR6Localization.h"
#import "../../api/codex/OR6CodexPolicy8.h"
#import "../../api/codex/OR6CodexAutomations.h"
#import "../../api/codex/pair/OR6CodexPairAgent.h"
#import "../../api/codex/pair/OR6CodexPairDebug.h"

static NSString *S(id x) { return [x isKindOfClass:NSString.class] ? x : @""; }
static BOOL On(id x) { return [x isKindOfClass:NSNumber.class] && [x boolValue]; }
static UIBarButtonItem *GlyphItem(NSString *glyph, id target, SEL action, NSString *label) {
    UIBarButtonItem *i = [[[UIBarButtonItem alloc] initWithImage:[RCGlyph imageNamed:glyph size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:target action:action] autorelease];
    i.accessibilityLabel = label; return i;
}
static UINavigationController *Sheet(UIViewController *vc) {
    UINavigationController *n = [[[UINavigationController alloc] initWithRootViewController:vc] autorelease];
    [RCTheme styleNavigationBar:n.navigationBar variant:RCBarVariantJade];
    return n;
}
// «01:04» today, «вчера», a weekday within a week, else «12 нояб.».
static NSString *When(id seconds) {
    if (![seconds isKindOfClass:NSNumber.class] || [seconds doubleValue] <= 0) return @"";
    NSDate *d = [NSDate dateWithTimeIntervalSince1970:[seconds doubleValue]];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *a = [cal components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:d], *b = [cal components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]];
    NSInteger days = [cal components:NSDayCalendarUnit fromDate:[cal dateFromComponents:a] toDate:[cal dateFromComponents:b] options:0].day;
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease];
    if (days <= 0) { f.timeStyle = NSDateFormatterShortStyle; f.dateStyle = NSDateFormatterNoStyle; return [f stringFromDate:d]; }
    if (days == 1) return OR6L(@"yesterday");
    if (days < 7) { f.dateFormat = @"EEE"; return [f stringFromDate:d]; }
    f.dateFormat = @"d MMM"; return [f stringFromDate:d];
}
// The service's ISO 8601 time («2026-11-17T17:01:12.345Z») as seconds, 0 when unreadable.
static NSTimeInterval ISOSeconds(id v) {
    if (![v isKindOfClass:NSString.class] || [v length] < 19) return 0;
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease];
    f.locale = [[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease]; f.timeZone = [NSTimeZone timeZoneWithAbbreviation:@"UTC"]; f.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss";
    return [[f dateFromString:[v substringToIndex:19]] timeIntervalSince1970];
}
static NSString *const OR6CodexLastConnection = @"OR6ChatCodexLastConnection";
static NSString *HostName(NSDictionary *p) { NSString *n = S(p[@"name"]); return n.length ? n : OR6L(@"Computer"); }
// «В сети · Codex 0.48 · macOS» / «Не в сети · был вчера» / «SSH · oz@host:22».
static NSString *HostLine(NSDictionary *p) {
    if ([p[@"type"] isEqual:@"relay"]) {
        NSMutableArray *a = [NSMutableArray array];
        if (p[@"online"]) [a addObject:On(p[@"online"]) ? (On(p[@"busy"]) ? OR6L(@"Online · busy") : OR6L(@"Online")) : OR6L(@"Offline")];
        if (S(p[@"app_server_version"]).length) [a addObject:[@"Codex " stringByAppendingString:p[@"app_server_version"]]];
        if (S(p[@"os"]).length) [a addObject:p[@"os"]];
        if (!a.count) [a addObject:OR6L(@"Paired computer")];
        return [a componentsJoinedByString:@" · "];
    }
    return [NSString stringWithFormat:@"SSH · %@@%@:%@", S(p[@"username"]), S(p[@"host"]), p[@"port"] ? p[@"port"] : @""];
}
static RCLampState HostLamp(NSDictionary *p) {
    if ([p[@"state"] isEqual:@"online"] || [p[@"state"] isEqual:@"selected"]) return RCLampOK;
    if ([p[@"state"] isEqual:@"connecting"]) return RCLampBusy;
    if (p[@"online"]) return On(p[@"online"]) ? RCLampOK : RCLampOff;
    return RCLampOff;
}

UIViewController *OR6ChatCodexWhere(id<OR6ChatCodexBackend> b);
@interface OR6CodexComputer : RCFormViewController <RCFormDelegate, UIActionSheetDelegate> { OR6ChatCodexModel *_model; NSDictionary *_profile; }
- (id)initBackend:(id<OR6ChatCodexBackend>)b profile:(NSDictionary *)p;
@end
UIViewController *OR6ChatCodexAddComputer(id<OR6ChatCodexBackend> b);
UIViewController *OR6ChatCodexCompose(id<OR6ChatCodexBackend> b);

#pragma mark - Projects, task states, schedules

// A task's state as the lists show it, and the line under its title.
static RCTaskState TaskState(NSDictionary *t, NSString **summary) {
    NSDictionary *st = [t[@"status"] isKindOfClass:NSDictionary.class] ? t[@"status"] : nil;
    NSArray *flags = [st[@"activeFlags"] isKindOfClass:NSArray.class] ? st[@"activeFlags"] : nil;
    NSString *preview = [S(t[@"preview"]) stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    if (summary) *summary = preview.length > 160 ? [preview substringToIndex:160] : preview;
    if ([st[@"type"] isEqual:@"active"]) {
        if ([flags containsObject:@"waitingOnApproval"]) { if (summary) *summary = OR6L(@"Waits for your permission"); return RCTaskAttention; }
        if ([flags containsObject:@"waitingOnUserInput"]) { if (summary) *summary = OR6L(@"Waits for your answer"); return RCTaskAttention; }
        return RCTaskRunning;
    }
    return [st[@"type"] isEqual:@"systemError"] ? RCTaskFailed : RCTaskIdle;
}
static NSString *TaskTitle(NSDictionary *t) {
    NSString *name = S(t[@"name"]).length ? t[@"name"] : S(t[@"preview"]).length ? t[@"preview"] : OR6L(@"Untitled");
    return [name stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}
// A run of a local automation: threadSource «automation» when the server reports it,
// otherwise the header ChatGPT.app puts before the prompt («Automation: <name>
// Automation ID: …»), which is the task's preview.
static BOOL AutomationRun(NSDictionary *t) { return [t[@"threadSource"] isEqual:@"automation"] || ([S(t[@"preview"]) hasPrefix:@"Automation: "] && [S(t[@"preview"]) rangeOfString:@"Automation ID: "].location != NSNotFound); }
// The Codex project a task belongs to, as in ChatGPT on the computer: the project whose
// root folder holds the task's folder (the deepest root; a project with fewer roots wins
// a tie). A task in its own worktree (~/.codex/worktrees/<id>/<repo>, automation runs)
// belongs to the project of the repository folder with that name.
static NSDictionary *ProjectOf(NSDictionary *t, NSArray *projects) {
    NSString *cwd = S(t[@"cwd"]); if (!cwd.length) return nil;
    NSDictionary *best = nil; NSUInteger length = 0, roots = NSUIntegerMax;
    for (NSDictionary *p in projects) for (NSString *root in p[@"roots"]) {
        NSString *r = [root hasSuffix:@"/"] && root.length > 1 ? [root substringToIndex:root.length - 1] : root;
        if (!([cwd isEqualToString:r] || [cwd hasPrefix:[r stringByAppendingString:@"/"]])) continue;
        if (r.length > length || (r.length == length && [p[@"roots"] count] < roots)) { best = p; length = r.length; roots = [p[@"roots"] count]; }
    }
    if (best) return best;
    NSRange w = [cwd rangeOfString:@"/.codex/worktrees/"];
    if (w.location == NSNotFound) return nil;
    NSArray *parts = [[cwd substringFromIndex:NSMaxRange(w)] pathComponents];
    if (parts.count < 2) return nil;
    for (NSDictionary *p in projects) for (NSString *root in p[@"roots"])
        if ([root.lastPathComponent isEqualToString:parts[1]] && [p[@"roots"] count] < roots) { best = p; roots = [p[@"roots"] count]; }
    return best;
}
static NSString *ClockText(NSInteger hour, NSInteger minute) {
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease]; c.hour = hour; c.minute = minute; c.year = 2001; c.month = 1; c.day = 1;
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.timeStyle = NSDateFormatterShortStyle; f.dateStyle = NSDateFormatterNoStyle;
    return [f stringFromDate:[[NSCalendar currentCalendar] dateFromComponents:c]];
}
// An automation's RRULE in words: «Каждую субботу в 10:00», «Каждый час в :40»,
// «По будням в 9:00», «Один раз: 14 нояб. в 11:00». Unusual rules fall back to
// «По расписанию».
static NSString *ScheduleText(NSString *rrule) {
    NSDictionary *r = OR6CodexParseRRule(rrule); if (!r) return OR6L(@"On a schedule");
    NSString *freq = r[@"FREQ"]; NSInteger interval = MAX(1, [r[@"INTERVAL"] integerValue]), count = [r[@"COUNT"] integerValue];
    NSArray *hours = r[@"BYHOUR"], *minutes = r[@"BYMINUTE"], *days = r[@"BYDAY"], *monthDays = r[@"BYMONTHDAY"], *months = r[@"BYMONTH"];
    NSInteger minute = minutes.count ? [minutes[0] integerValue] : 0;
    NSString *time = hours.count == 1 ? ClockText([hours[0] integerValue], minute) : nil, *text = nil;
    if ([freq isEqual:@"HOURLY"]) {
        text = interval > 1 ? [NSString stringWithFormat:OR6L(@"Every %ld hours"), (long)interval] : OR6L(@"Every hour");
        if (minutes.count) text = [text stringByAppendingFormat:@" %@", [NSString stringWithFormat:OR6L(@"at :%02ld"), (long)minute]];
        if (hours.count > 1) text = [text stringByAppendingFormat:@", %@", [NSString stringWithFormat:OR6L(@"%@–%@"), ClockText([hours[0] integerValue], 0), ClockText([[hours lastObject] integerValue], 0)]];
    } else if ([freq isEqual:@"DAILY"]) {
        text = interval > 1 ? [NSString stringWithFormat:OR6L(@"Every %ld days"), (long)interval] : OR6L(@"Every day");
    } else if ([freq isEqual:@"WEEKLY"]) {
        NSArray *codes = @[@"SU", @"MO", @"TU", @"WE", @"TH", @"FR", @"SA"];
        NSArray *every = @[OR6L(@"Every Sunday"), OR6L(@"Every Monday"), OR6L(@"Every Tuesday"), OR6L(@"Every Wednesday"), OR6L(@"Every Thursday"), OR6L(@"Every Friday"), OR6L(@"Every Saturday")];
        NSSet *weekdays = [NSSet setWithObjects:@"MO", @"TU", @"WE", @"TH", @"FR", nil];
        if (days.count == 1 && [codes indexOfObject:days[0]] != NSNotFound) text = every[[codes indexOfObject:days[0]]];
        else if (days.count == 5 && [[NSSet setWithArray:days] isEqualToSet:weekdays]) text = OR6L(@"On weekdays");
        else if (days.count) {
            NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; NSMutableArray *names = [NSMutableArray array];
            for (NSString *d in days) { NSUInteger i = [codes indexOfObject:d]; if (i != NSNotFound) [names addObject:f.shortWeekdaySymbols[i]]; }
            text = [names componentsJoinedByString:@", "];
        } else text = OR6L(@"Every week");
        if (interval > 1) text = [text stringByAppendingFormat:@" %@", [NSString stringWithFormat:OR6L(@"every %ld weeks"), (long)interval]];
    } else if ([freq isEqual:@"MONTHLY"] || [freq isEqual:@"YEARLY"]) {
        NSString *date = nil;
        if (monthDays.count == 1) {
            if (months.count == 1) {
                NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease]; c.year = 2001; c.month = [months[0] integerValue]; c.day = [monthDays[0] integerValue];
                NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.dateFormat = @"d MMM";
                date = [f stringFromDate:[[NSCalendar currentCalendar] dateFromComponents:c]];
            } else date = [NSString stringWithFormat:OR6L(@"day %ld"), (long)[monthDays[0] integerValue]];
        }
        if (count == 1 && date) text = [NSString stringWithFormat:OR6L(@"Once: %@"), date];
        else if ([freq isEqual:@"MONTHLY"]) text = date ? [NSString stringWithFormat:OR6L(@"Monthly, %@"), date] : OR6L(@"Every month");
        else text = date ? [NSString stringWithFormat:OR6L(@"Yearly, %@"), date] : OR6L(@"Every year");
    } else return OR6L(@"On a schedule");
    if (time) text = [text stringByAppendingFormat:@" %@", [NSString stringWithFormat:OR6L(@"at %@"), time]];
    if (count > 1) text = [text stringByAppendingFormat:@" · %@", [NSString stringWithFormat:OR6L(@"%ld times"), (long)count]];
    return text;
}
// The empty states of the section: connection changed, no computer, not connected.
static RCEmptyStateView *CodexEmpty(id target, OR6ChatCodexModel *model, NSDictionary *host, BOOL cloud, BOOL ready, BOOL connecting, BOOL listed) {
    RCEmptyStateView *empty = nil;
    if (model.stale) {
        empty = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease]; empty.glyph = @"devices";
        empty.title = OR6L(@"Codex connection changed"); empty.message = OR6ChatCodexError(model.error);
        empty.primaryTitle = OR6L(@"Open Again"); [empty.primaryButton addTarget:target action:@selector(rebind) forControlEvents:UIControlEventTouchUpInside];
    } else if (!host && !cloud) {
        if (!listed && model.busy) return nil;
        empty = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease]; empty.glyph = @"devices";
        empty.title = OR6L(@"Connect a computer");
        empty.message = OR6L(@"Codex works on your Mac or PC, or in a cloud environment. The iPhone follows the tasks, answers Codex and starts new ones.");
        empty.primaryTitle = OR6L(@"Connect Computer"); empty.secondaryTitle = OR6L(@"Computer or Cloud");
        [empty.primaryButton addTarget:target action:@selector(add) forControlEvents:UIControlEventTouchUpInside];
        [empty.secondaryButton addTarget:target action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
    } else if (!ready && !cloud) {
        empty = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease]; empty.glyph = @"devices";
        empty.title = HostName(host);
        empty.message = connecting ? OR6L(@"Connecting…") : model.error ? OR6ChatCodexError(model.error) : OR6L(@"Not connected. Codex must be open on the computer.");
        empty.primaryTitle = connecting ? OR6L(@"Connecting…") : OR6L(@"Connect"); empty.primaryButton.enabled = !connecting;
        empty.secondaryTitle = OR6L(@"Other Computer");
        [empty.primaryButton addTarget:target action:@selector(connect) forControlEvents:UIControlEventTouchUpInside];
        [empty.secondaryButton addTarget:target action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
    }
    return empty;
}
static UILabel *StatusLabel(NSString *text) {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(0, 0, 170, 30)] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 2; l.font = [UIFont boldSystemFontOfSize:11]; l.textColor = [UIColor whiteColor];
    l.shadowColor = [UIColor colorWithWhite:0 alpha:.45]; l.shadowOffset = CGSizeMake(0, -1);
    l.text = text; l.accessibilityLabel = [text stringByReplacingOccurrencesOfString:@"\n" withString:@", "];
    return l;
}
static NSString *UpdatedText(NSDate *d) {
    if (!d) return @"";
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.timeStyle = NSDateFormatterShortStyle; f.dateStyle = NSDateFormatterNoStyle;
    return [NSString stringWithFormat:OR6L(@"Updated at %@"), [f stringFromDate:d]];
}

#pragma mark - Task lists (Mail mailbox)

// One list screen for every mailbox of the root:
//   project   the tasks of one Codex project (its roots and its worktree runs);
//   waiting   tasks that wait for an answer or a permission;   running  the running ones;
//   none      tasks outside every project;   all  every task, searchable;   archive.
// project/waiting/running/none filter the latest 100 tasks on the phone; «Show more»
// reads the next 100.
@interface OR6CodexTasks : UITableViewController <UISearchBarDelegate> {
    OR6ChatCodexModel *_model; NSMutableArray *_items, *_sections; NSString *_cursor, *_search, *_kind; NSDictionary *_project; NSArray *_projects; BOOL _connecting, _sortCreated;
    RCRefreshControl *_refresh; UISearchBar *_searchBar; NSDate *_updated; BOOL _list;
}
- (id)initBackend:(id<OR6ChatCodexBackend>)b kind:(NSString *)kind project:(NSDictionary *)project projects:(NSArray *)projects;
@end

@implementation OR6CodexTasks
- (id)initBackend:(id<OR6ChatCodexBackend>)b kind:(NSString *)kind project:(NSDictionary *)project projects:(NSArray *)projects {
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; _items = [NSMutableArray new]; _sections = [NSMutableArray new];
        _kind = [kind copy]; _project = [project retain]; _projects = [projects copy];
        NSDictionary *titles = @{@"waiting": OR6L(@"Waiting for you"), @"running": OR6L(@"Running"), @"none": OR6L(@"No Project"), @"all": OR6L(@"All Tasks"), @"archive": OR6L(@"Archive")};
        self.title = project ? S(project[@"name"]) : titles[kind];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:OR6ChatCodexModelChanged object:_model];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(render) name:RCThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; _searchBar.delegate = nil; [_model cancel]; [_model release]; [_items release]; [_sections release]; [_cursor release]; [_search release]; [_kind release]; [_project release]; [_projects release]; [_refresh release]; [_searchBar release]; [_updated release]; [super dealloc]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.accessibilityIdentifier = [@"chat.codex.list." stringByAppendingString:_kind];
    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    _searchBar.placeholder = _project ? [NSString stringWithFormat:OR6L(@"Search in %@"), S(_project[@"name"])] : OR6L(@"Search tasks"); _searchBar.delegate = self;
    [_searchBar sizeToFit];
    _refresh = [[RCRefreshControl alloc] init]; [_refresh addTarget:self action:@selector(reload) forControlEvents:UIControlEventValueChanged];
    self.refreshControl = _refresh;
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (_model.stale && [_model sameAccount]) [_model rebind];
    [self load];
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)changed:(NSNotification *)n { if (self.isViewLoaded) [self render]; }

- (NSDictionary *)connections { return _model.data[@"connections"]; }
- (NSDictionary *)selectedHost { for (NSDictionary *p in [self connections][@"data"]) if (On(p[@"selected"])) return p; return nil; }
- (BOOL)cloud { return On([self connections][@"cloud"]); }
- (BOOL)ready { return [_model.data[@"status"][@"state"] isEqual:@"ready"]; }
- (BOOL)filtered { return [@[@"project", @"waiting", @"running", @"none"] containsObject:_kind]; }

- (void)load {
    [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        if (e || (![self selectedHost] && ![self cloud])) { [self render]; return; }
        [_model call:@"codex.home.get" parameters:@{} slot:@"status" mutation:NO completion:^(NSDictionary *s, NSError *err) {
            if (!err && [self ready]) [self tasks:NO]; else if (!err && [self selectedHost] && !_connecting && !_model.error) [self connect];
        }];
    }];
    [self render];
}
- (void)reload { [self load]; }
- (void)connect {
    if (_connecting || _model.stale) return;
    _connecting = YES; [self render];
    [_model call:@"codex.session.connect" parameters:@{} slot:@"connected" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        _connecting = NO;
        if (e) { [self render]; return; }
        [_model call:@"codex.home.get" parameters:@{} slot:@"status" mutation:NO completion:^(NSDictionary *s, NSError *err) { if (!err) [self tasks:NO]; }];
    }];
}
- (BOOL)keeps:(NSDictionary *)t {
    if ([_kind isEqual:@"project"]) return [ProjectOf(t, _projects)[@"id"] isEqual:_project[@"id"]];
    if ([_kind isEqual:@"none"]) return !ProjectOf(t, _projects);
    RCTaskState st = TaskState(t, NULL);
    if ([_kind isEqual:@"waiting"]) return st == RCTaskAttention;
    if ([_kind isEqual:@"running"]) return st == RCTaskRunning;
    return YES;
}
- (void)tasks:(BOOL)more {
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:@{@"limit": [self filtered] ? @100 : @30, @"sortKey": _sortCreated ? @"created_at" : @"updated_at", @"sortDirection": @"desc"}];
    if ([_kind isEqual:@"archive"]) p[@"archived"] = @YES;
    if (_search.length) p[@"searchTerm"] = _search;
    if (more && _cursor) p[@"cursor"] = _cursor;
    [_model call:@"codex.tasks.list" parameters:p slot:@"tasks" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        [_refresh endRefreshing];
        if (e) return;
        if (!more) [_items removeAllObjects];
        for (id t in r[@"data"]) if ([t isKindOfClass:NSDictionary.class] && _items.count < 256 && [self keeps:t]) [_items addObject:t];
        [_cursor release]; _cursor = [r[@"nextCursor"] isKindOfClass:NSString.class] ? [r[@"nextCursor"] copy] : nil;
        [_updated release]; _updated = [[NSDate date] retain];
        [self render];
    }];
}

// Mail-like sections: waiting for you, running, today, earlier.
- (void)group {
    [_sections removeAllObjects];
    NSMutableArray *wait = [NSMutableArray array], *run = [NSMutableArray array], *today = [NSMutableArray array], *earlier = [NSMutableArray array];
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDate *midnight = [cal dateFromComponents:[cal components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]]];
    BOOL archive = [_kind isEqual:@"archive"];
    for (NSDictionary *t in _items) {
        RCTaskState st = TaskState(t, NULL);
        if (!archive && st == RCTaskAttention) { [wait addObject:t]; continue; }
        if (!archive && st == RCTaskRunning) { [run addObject:t]; continue; }
        [([t[@"updatedAt"] doubleValue] >= [midnight timeIntervalSince1970] ? today : earlier) addObject:t];
    }
    NSArray *titles = @[OR6L(@"Waiting for you"), OR6L(@"Running"), OR6L(@"Today"), OR6L(@"Earlier")], *lists = @[wait, run, today, earlier];
    for (NSUInteger i = 0; i < lists.count; i++) if ([lists[i] count]) [_sections addObject:@[titles[i], lists[i]]];
}

- (void)render {
    if (!self.isViewLoaded) return;
    BOOL dark = [RCTheme isDark];
    NSDictionary *host = [self selectedHost]; BOOL cloud = [self cloud], ready = [self ready];
    self.navigationItem.rightBarButtonItem = ready ? GlyphItem(@"compose", self, @selector(compose), OR6L(@"New task")) : nil;
    self.tableView.backgroundColor = dark ? [RCTheme cardColor] : [UIColor whiteColor];
    self.tableView.separatorColor = RCHex(dark ? 0x2c3d35 : 0xdde3df);
    RCEmptyStateView *empty = CodexEmpty(self, _model, host, cloud, ready, _connecting, [self connections] != nil);
    if (empty || (!ready && !cloud)) {
        UIView *bg = [[[UIView alloc] initWithFrame:self.tableView.bounds] autorelease]; bg.backgroundColor = [RCTheme contentBackgroundColor];
        if (empty) { CGFloat w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320; empty.frame = CGRectMake(0, 10, w, [empty heightForWidth:w]); empty.autoresizingMask = UIViewAutoresizingFlexibleWidth; [bg addSubview:empty]; }
        else { UIActivityIndicatorView *s = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray] autorelease]; s.center = CGPointMake(160, 120); s.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin; [s startAnimating]; [bg addSubview:s]; }
        self.tableView.backgroundView = bg; self.tableView.tableHeaderView = nil; self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        _list = NO; [_sections removeAllObjects]; [self.tableView reloadData];
        [self.navigationController setToolbarHidden:YES animated:NO];
        return;
    }
    _list = YES; self.tableView.backgroundView = nil; self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    CGFloat w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320, y = 0;
    UIView *head = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    if (_model.error || _model.uncertain) {
        NSString *text = _model.uncertain ? OR6L(@"An operation has no confirmed result. Check it in Recovery before repeating it.") : OR6ChatCodexError(_model.error);
        RCBannerView *b = [[[RCBannerView alloc] initWithKind:RCBannerError text:text actionTitle:(_model.uncertain ? OR6L(@"Recovery") : OR6L(@"Retry"))] autorelease];
        [b.actionButton addTarget:self action:(_model.uncertain ? @selector(recovery) : @selector(reload)) forControlEvents:UIControlEventTouchUpInside];
        CGFloat bh = [b heightForWidth:w]; b.frame = CGRectMake(0, 0, w, bh); [head addSubview:b]; y = bh;
    }
    _searchBar.frame = CGRectMake(0, y, w, _searchBar.frame.size.height); [head addSubview:_searchBar]; y += _searchBar.frame.size.height;
    head.frame = CGRectMake(0, 0, w, y); self.tableView.tableHeaderView = head;
    [self group];
    [self.tableView reloadData];
    [self toolbar];
}
- (void)toolbar {
    if (self.navigationController.topViewController != self) return;
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    NSString *text = _model.busy ? OR6L(@"Updating…") : _updated ? [NSString stringWithFormat:@"%@\n%@", UpdatedText(_updated), [NSString stringWithFormat:OR6L(@"Tasks: %lu"), (unsigned long)_items.count]] : @"";
    self.toolbarItems = @[GlyphItem(@"sliders", self, @selector(sort), OR6L(@"Sort")), flex, [[[UIBarButtonItem alloc] initWithCustomView:StatusLabel(text)] autorelease], flex, GlyphItem(@"more", self, @selector(more), OR6L(@"More"))];
    [self.navigationController setToolbarHidden:NO animated:NO];
    [RCTheme styleToolbar:self.navigationController.toolbar];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { if (!_list) return 0; return (NSInteger)_sections.count + (_cursor ? 1 : 0) + (_sections.count || _cursor ? 0 : 1); }
- (BOOL)isMore:(NSInteger)s { return _cursor && s == (NSInteger)_sections.count; }
- (BOOL)isNone:(NSInteger)s { return !_sections.count && !_cursor && s == 0; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return ([self isMore:s] || [self isNone:s]) ? 1 : (NSInteger)[_sections[(NSUInteger)s][1] count]; }
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    if ([self isMore:s] || [self isNone:s]) return nil;
    RCListHeaderView *h = [[[RCListHeaderView alloc] initWithFrame:CGRectMake(0, 0, t.bounds.size.width, [RCListHeaderView height])] autorelease];
    h.title = _sections[(NSUInteger)s][0]; h.detail = [NSString stringWithFormat:@"%lu", (unsigned long)[_sections[(NSUInteger)s][1] count]]; return h;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { return ([self isMore:s] || [self isNone:s]) ? 0 : [RCListHeaderView height]; }
- (NSDictionary *)taskAt:(NSIndexPath *)p { return _sections[(NSUInteger)p.section][1][(NSUInteger)p.row]; }
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p {
    if ([self isMore:p.section] || [self isNone:p.section]) return 54;
    NSDictionary *task = [self taskAt:p]; NSString *summary = nil; RCTaskState st = TaskState(task, &summary);
    return [RCTaskCell heightForSummary:(AutomationRun(task) && st == RCTaskIdle ? nil : summary) width:t.bounds.size.width];
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    if ([self isMore:p.section] || [self isNone:p.section]) {
        UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"more"]; if (!c) c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"more"] autorelease];
        BOOL none = [self isNone:p.section];
        c.textLabel.text = none ? (_model.busy ? OR6L(@"Loading…") : [_kind isEqual:@"archive"] ? OR6L(@"No archived tasks.") : OR6L(@"No tasks here.")) : _model.busy ? OR6L(@"Loading…") : OR6L(@"Show more");
        c.textLabel.textAlignment = NSTextAlignmentCenter; c.textLabel.font = [UIFont boldSystemFontOfSize:15];
        c.textLabel.textColor = none ? [RCTheme answerSecondaryColor] : [RCTheme attentionInkColor]; c.backgroundColor = t.backgroundColor;
        c.selectionStyle = none ? UITableViewCellSelectionStyleNone : UITableViewCellSelectionStyleGray;
        c.accessibilityIdentifier = none ? @"chat.codex.tasks.empty" : @"chat.codex.tasks.more";
        return c;
    }
    RCTaskCell *c = (RCTaskCell *)[t dequeueReusableCellWithIdentifier:[RCTaskCell reuseIdentifier]];
    if (!c) c = [[[RCTaskCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:[RCTaskCell reuseIdentifier]] autorelease];
    NSDictionary *task = [self taskAt:p]; NSString *summary = nil; RCTaskState st = TaskState(task, &summary);
    c.summary = AutomationRun(task) && st == RCTaskIdle ? nil : summary; c.taskTitle = TaskTitle(task);
    // Second line: the project (inside a project only the branch) or «Automation» for a run.
    NSString *branch = [task[@"gitInfo"] isKindOfClass:NSDictionary.class] ? S(task[@"gitInfo"][@"branch"]) : @"";
    NSString *where = _project ? @"" : S(ProjectOf(task, _projects)[@"name"]);
    if (!_project && !where.length) where = S(task[@"cwd"]).lastPathComponent;
    NSString *what = AutomationRun(task) ? OR6L(@"Automation") : branch;
    c.project = where.length && what.length ? [NSString stringWithFormat:@"%@ · %@", where, what] : where.length ? where : what;
    c.time = When(task[@"updatedAt"]); c.added = -1; c.removed = -1; c.state = st; c.archived = [_kind isEqual:@"archive"];
    c.accessibilityIdentifier = @"chat.codex.task";
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    if (_model.stale || [self isNone:p.section]) return;
    if ([self isMore:p.section]) { if (!_model.busy) [self tasks:YES]; return; }
    NSDictionary *task = [self taskAt:p];
    [self.navigationController pushViewController:OR6ChatCodexTask(_model.backend, task[@"id"], S(task[@"name"])) animated:YES];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)bar { [bar resignFirstResponder]; [_search release]; _search = [bar.text copy]; [self tasks:NO]; }
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text { if (!text.length && _search.length) { [_search release]; _search = nil; [self tasks:NO]; } }

- (void)rebind { [_model rebind]; [self load]; }
- (void)where { [self presentViewController:Sheet(OR6ChatCodexWhere(_model.backend)) animated:YES completion:nil]; }
- (void)add { [self presentViewController:Sheet(OR6ChatCodexAddComputer(_model.backend)) animated:YES completion:nil]; }
- (void)compose {
    // A new task from a project starts in the project's first folder.
    NSString *root = [_project[@"roots"] count] ? _project[@"roots"][0] : nil;
    if (root) [[NSUserDefaults standardUserDefaults] setObject:root forKey:@"OR6ChatCodexLastProject"];
    [self presentViewController:Sheet(OR6ChatCodexCompose(_model.backend)) animated:YES completion:nil];
}
- (void)recovery { [self.navigationController pushViewController:OR6ChatCodexForm(_model.backend, @"recovery", @{}, nil) animated:YES]; }
- (void)sort {
    OR6Chat8ShowSheet(self.view, OR6L(@"Sort"), @[OR6L(@"By last update"), OR6L(@"By creation")], nil, ^(NSInteger i, NSString *t) {
        if (i < 0) return; _sortCreated = i == 1; [self tasks:NO];
    });
}
- (void)more {
    NSMutableArray *titles = [NSMutableArray arrayWithObjects:OR6L(@"Where to Run"), OR6L(@"Recovery"), nil];
    OR6Chat8ShowSheet(self.view, OR6L(@"Codex"), titles, nil, ^(NSInteger i, NSString *t) {
        if ([t isEqual:OR6L(@"Where to Run")]) [self where];
        else if ([t isEqual:OR6L(@"Recovery")]) [self recovery];
    });
}
@end

#pragma mark - Automations (ChatGPT on the computer runs them)

static NSString *AutomationProject(NSDictionary *a, NSArray *projects) {
    for (NSString *cwd in a[@"cwds"]) { NSDictionary *p = ProjectOf(@{@"cwd": cwd}, projects); if (p) return S(p[@"name"]); return cwd.lastPathComponent; }
    return nil;
}
static RCFormRow *AutomationRow(NSDictionary *a, NSArray *projects) {
    BOOL active = [a[@"status"] isEqual:@"ACTIVE"], heartbeat = [a[@"kind"] isEqual:@"heartbeat"];
    RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:S(a[@"name"])];
    NSString *where = heartbeat ? OR6L(@"in a task") : AutomationProject(a, projects);
    r.subtitle = where.length ? [NSString stringWithFormat:@"%@ · %@", ScheduleText(a[@"rrule"]), where] : ScheduleText(a[@"rrule"]);
    r.glyph = heartbeat ? @"bell" : @"clock"; r.tile = active ? RCTilePurple : RCTileGray;
    r.disclosure = YES; r.userInfo = a;
    r.identifier = [@"chat.codex.automation." stringByAppendingString:S(a[@"id"])];
    return r;
}

@interface OR6CodexAutomationDetail : RCFormViewController <RCFormDelegate> { OR6ChatCodexModel *_model; NSDictionary *_automation; NSArray *_projects, *_runs; BOOL _loaded; }
- (id)initBackend:(id<OR6ChatCodexBackend>)b automation:(NSDictionary *)a projects:(NSArray *)projects;
@end
@implementation OR6CodexAutomationDetail
- (id)initBackend:(id<OR6ChatCodexBackend>)b automation:(NSDictionary *)a projects:(NSArray *)projects {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; _automation = [a retain]; _projects = [projects copy];
        self.title = OR6L(@"Automation"); self.delegate = self;
    }
    return self;
}
- (void)dealloc { self.delegate = nil; [_model cancel]; [_model release]; [_automation release]; [_projects release]; [_runs release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.codex.automation"; [self render]; [self runs]; }
// Runs of a cron automation are tasks it started: threadSource «automation» and its name.
- (void)runs {
    if ([_automation[@"kind"] isEqual:@"heartbeat"]) { _loaded = YES; [self render]; return; }
    [_model call:@"codex.tasks.list" parameters:@{@"limit": @100, @"sortKey": @"updated_at", @"sortDirection": @"desc"} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
        NSMutableArray *a = [NSMutableArray array]; NSUInteger named = 0, marked = 0;
        // A run carries the automation's name; threadSource «automation» when the server reports it.
        if (!e) for (NSDictionary *t in r[@"data"]) {
            if (![t isKindOfClass:NSDictionary.class] || ![S(t[@"name"]) isEqualToString:S(_automation[@"name"])]) continue;
            named++; if (AutomationRun(t)) marked++;
            if (AutomationRun(t) && a.count < 20) [a addObject:t];
        }
        OR6CodexPairDebugLog([NSString stringWithFormat:@"automation runs: listed=%lu named=%lu runs=%lu shown=%lu", (unsigned long)[r[@"data"] count], (unsigned long)named, (unsigned long)marked, (unsigned long)a.count]);
        [_runs release]; _runs = [a copy]; _loaded = YES; [self render];
    }];
}
- (void)render {
    if (!self.isViewLoaded) return;
    NSDictionary *a = _automation; BOOL active = [a[@"status"] isEqual:@"ACTIVE"], heartbeat = [a[@"kind"] isEqual:@"heartbeat"];
    RCDeviceHeaderView *h = [[[RCDeviceHeaderView alloc] initWithFrame:CGRectMake(0, 0, 320, 10)] autorelease];
    h.glyph = heartbeat ? @"bell" : @"clock"; h.tile = active ? RCTilePurple : RCTileGray; h.name = S(a[@"name"]);
    h.status = [NSString stringWithFormat:@"%@ · %@", active ? OR6L(@"Automation is on") : OR6L(@"Automation is paused"), ScheduleText(a[@"rrule"])]; h.lamp = active ? RCLampOK : RCLampOff;
    self.headerView = h;
    NSMutableArray *rows = [NSMutableArray array];
    RCFormRow *what = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Each Run")]; what.value = heartbeat ? OR6L(@"Continues a task") : OR6L(@"Starts a new task"); [rows addObject:what];
    NSString *project = AutomationProject(a, _projects);
    if (project.length) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Project")]; r.value = project; [rows addObject:r]; }
    if (!heartbeat) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Working Copy")]; r.value = [a[@"execution_environment"] isEqual:@"worktree"] ? OR6L(@"Separate worktree") : OR6L(@"Project folder"); [rows addObject:r]; }
    if (S(a[@"model"]).length) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Model")]; r.value = S(a[@"reasoning_effort"]).length ? [NSString stringWithFormat:@"%@ · %@", a[@"model"], a[@"reasoning_effort"]] : a[@"model"]; [rows addObject:r]; }
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[RCFormSection sectionWithTitle:OR6L(@"Schedule") rows:rows]];
    if (S(a[@"prompt"]).length) { RCFormRow *note = [RCFormRow rowWithKind:RCFormRowNote title:@""]; note.subtitle = a[@"prompt"]; [sections addObject:[RCFormSection sectionWithTitle:OR6L(@"Instructions") rows:@[note]]]; }
    NSMutableArray *runs = [NSMutableArray array];
    if (heartbeat && S(a[@"target_thread_id"]).length) {
        RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Open the Task")]; r.glyph = @"terminal"; r.tile = RCTileDark; r.disclosure = YES; r.userInfo = @{@"id": a[@"target_thread_id"], @"name": @""}; r.identifier = @"chat.codex.automation.task"; [runs addObject:r];
    }
    for (NSDictionary *t in _runs) {
        NSString *summary = nil; RCTaskState st = TaskState(t, &summary);
        NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.dateStyle = NSDateFormatterMediumStyle; f.timeStyle = NSDateFormatterShortStyle;
        RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:[t[@"updatedAt"] doubleValue]]]];
        r.subtitle = st == RCTaskIdle ? nil : summary; r.disclosure = YES; r.userInfo = t; r.identifier = @"chat.codex.automation.run";
        if (st != RCTaskIdle) { r.showsLamp = YES; r.lamp = st == RCTaskAttention ? RCLampInfo : st == RCTaskRunning ? RCLampBusy : RCLampError; }
        [runs addObject:r];
    }
    if (!heartbeat && !runs.count) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowNote title:@""]; r.subtitle = _loaded ? OR6L(@"No recent runs.") : OR6L(@"Loading…"); [runs addObject:r]; }
    RCFormSection *last = [RCFormSection sectionWithTitle:heartbeat ? OR6L(@"Task") : OR6L(@"Recent Runs") rows:runs];
    last.footer = OR6L(@"ChatGPT on the computer runs this automation. Change it there.");
    [sections addObject:last];
    self.sections = sections;
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    NSDictionary *t = row.userInfo; if (![t isKindOfClass:NSDictionary.class] || !S(t[@"id"]).length) return;
    [self.navigationController pushViewController:OR6ChatCodexTask(_model.backend, t[@"id"], S(t[@"name"])) animated:YES];
}
@end

@interface OR6CodexAutomationList : RCFormViewController <RCFormDelegate> { OR6ChatCodexModel *_model; NSArray *_projects, *_initial; }
- (id)initBackend:(id<OR6ChatCodexBackend>)b automations:(NSArray *)a projects:(NSArray *)projects;
@end
@implementation OR6CodexAutomationList
- (id)initBackend:(id<OR6ChatCodexBackend>)b automations:(NSArray *)a projects:(NSArray *)projects {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; _projects = [projects copy];
        _initial = [a copy];
        self.title = OR6L(@"Automations"); self.delegate = self;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(render) name:OR6ChatCodexModelChanged object:_model];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; self.delegate = nil; [_model cancel]; [_model release]; [_projects release]; [_initial release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.codex.automations"; [self render]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [_model call:@"codex.automations.list" parameters:@{} slot:@"automations" mutation:NO completion:nil]; }
- (void)render {
    if (!self.isViewLoaded) return;
    NSArray *all = _model.data[@"automations"][@"data"] ?: _initial;
    NSMutableArray *on = [NSMutableArray array], *off = [NSMutableArray array];
    for (NSDictionary *a in all) [([a[@"status"] isEqual:@"ACTIVE"] ? on : off) addObject:AutomationRow(a, _projects)];
    NSMutableArray *sections = [NSMutableArray array];
    if (on.count) [sections addObject:[RCFormSection sectionWithTitle:OR6L(@"Turned On") rows:on]];
    if (off.count) [sections addObject:[RCFormSection sectionWithTitle:OR6L(@"Paused") rows:off]];
    if (!sections.count) { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowNote title:@""]; r.subtitle = all ? OR6L(@"No automations on this computer.") : OR6L(@"Loading…"); [sections addObject:[RCFormSection sectionWithTitle:nil rows:@[r]]]; }
    [(RCFormSection *)sections.lastObject setFooter:OR6L(@"ChatGPT on the computer runs automations: new tasks on a schedule or reminders in a task. Create and change them there.")];
    self.busy = _model.busy && !all;
    self.sections = sections;
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class]) return;
    [self.navigationController pushViewController:[[[OR6CodexAutomationDetail alloc] initBackend:_model.backend automation:row.userInfo projects:_projects] autorelease] animated:YES];
}
@end

#pragma mark - All projects

// Every Codex project of the computer in the order the user keeps them in ChatGPT.
@interface OR6CodexProjectList : RCFormViewController <RCFormDelegate> { id<OR6ChatCodexBackend> _backend; NSArray *_projects; }
- (id)initBackend:(id<OR6ChatCodexBackend>)b projects:(NSArray *)projects;
@end
@implementation OR6CodexProjectList
- (id)initBackend:(id<OR6ChatCodexBackend>)b projects:(NSArray *)projects {
    if ((self = [super init])) { _backend = [b retain]; _projects = [projects copy]; self.title = OR6L(@"Projects"); self.delegate = self; }
    return self;
}
- (void)dealloc { self.delegate = nil; [_backend release]; [_projects release]; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.accessibilityIdentifier = @"chat.codex.projects";
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *p in _projects) {
        RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:S(p[@"name"])];
        NSMutableArray *folders = [NSMutableArray array];
        for (NSString *root in p[@"roots"]) { NSArray *c = root.pathComponents; [folders addObject:c.count > 3 && [c[1] isEqual:@"Users"] ? [@"~/" stringByAppendingString:[[c subarrayWithRange:NSMakeRange(3, c.count - 3)] componentsJoinedByString:@"/"]] : root]; }
        r.subtitle = [folders componentsJoinedByString:@", "]; r.glyph = @"folder"; r.tile = RCTileTeal; r.disclosure = YES; r.userInfo = p;
        r.identifier = @"chat.codex.projects.project"; [rows addObject:r];
    }
    self.sections = @[[RCFormSection sectionWithTitle:nil rows:rows]];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    [self.navigationController pushViewController:[[[OR6CodexTasks alloc] initBackend:_backend kind:@"project" project:row.userInfo projects:_projects] autorelease] animated:YES];
}
@end

#pragma mark - Codex (Mail mailboxes)

// The section root, like Mail's mailboxes on iOS 6: what needs you and what runs, the
// computer's Codex projects that have recent tasks (the folder tile, the newest task,
// how many, a lamp for waiting/running), then automations, tasks outside projects, all
// tasks and the archive. Where tasks run is the title; the toolbar shows the update time.
@interface OR6CodexHome : RCFormViewController <RCFormDelegate> {
    OR6ChatCodexModel *_model; RCTitleView *_titleView; NSDate *_updated; BOOL _connecting, _names, _restored, _automationsAsked;
}
@end
@implementation OR6CodexHome
- (id)initBackend:(id<OR6ChatCodexBackend>)b {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; self.delegate = self;
        self.title = OR6L(@"Codex");
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:OR6ChatCodexModelChanged object:_model];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; self.delegate = nil; [_model cancel]; [_model release]; [_titleView release]; [_updated release]; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.accessibilityIdentifier = @"chat.codex.home";
    _titleView = [[RCTitleView alloc] initWithFrame:CGRectMake(0, 0, 200, 44)];
    [_titleView addTarget:self action:@selector(where) forControlEvents:UIControlEventTouchUpInside];
    _titleView.accessibilityIdentifier = @"chat.codex.where";
    self.navigationItem.titleView = _titleView;
    self.navigationItem.backBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:OR6L(@"Codex") style:UIBarButtonItemStyleBordered target:nil action:nil] autorelease];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (_model.stale && [_model sameAccount]) [_model rebind];
    [self load];
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self.navigationController setToolbarHidden:YES animated:a]; }
- (void)changed:(NSNotification *)n { if (self.isViewLoaded) [self render]; }

- (NSDictionary *)connections { return _model.data[@"connections"]; }
- (NSDictionary *)selectedHost { for (NSDictionary *p in [self connections][@"data"]) if (On(p[@"selected"])) return p; return nil; }
- (BOOL)cloud { return On([self connections][@"cloud"]); }
- (BOOL)ready { return [_model.data[@"status"][@"state"] isEqual:@"ready"]; }
- (NSArray *)tasks { return _model.data[@"tasks"][@"data"]; }
- (NSArray *)projects { return _model.data[@"projects"][@"data"]; }
- (NSArray *)automations { return _model.data[@"automations"][@"data"]; }

- (void)load {
    [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        if (!e && ![self selectedHost] && ![self cloud] && !_restored) {
            // Use the computer chosen last time (the choice itself lives only in memory).
            _restored = YES; NSString *last = [[NSUserDefaults standardUserDefaults] stringForKey:OR6CodexLastConnection];
            for (NSDictionary *p in [self connections][@"data"]) if (last && [p[@"id"] isEqual:last]) {
                [_model call:@"ui.connections.select" parameters:@{@"id": last} slot:nil mutation:NO completion:^(NSDictionary *x, NSError *err) { if (!err) [self load]; else [self render]; }];
                return;
            }
        }
        if (e || (![self selectedHost] && ![self cloud])) { [self render]; return; }
        [_model call:@"codex.home.get" parameters:@{} slot:@"status" mutation:NO completion:^(NSDictionary *s, NSError *err) {
            if (!err && [self ready]) [self refreshData]; else if (!err && [self selectedHost] && !_connecting && !_model.error) [self connect];
        }];
    }];
    [self render];
}
- (void)reload { _automationsAsked = NO; [self load]; }
- (void)connect {
    if (_connecting || _model.stale) return;
    _connecting = YES; [self render];
    [_model call:@"codex.session.connect" parameters:@{} slot:@"connected" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        _connecting = NO;
        if (e) { [self render]; return; }
        [_model call:@"codex.home.get" parameters:@{} slot:@"status" mutation:NO completion:^(NSDictionary *s, NSError *err) { if (!err) [self refreshData]; }];
    }];
}
// One after another on the relay: the latest 100 tasks, the projects, then (once per
// visit) the automation files.
- (void)refreshData {
    [_model call:@"codex.tasks.list" parameters:@{@"limit": @100, @"sortKey": @"updated_at", @"sortDirection": @"desc"} slot:@"tasks" mutation:NO completion:^(NSDictionary *r, NSError *e) {
        if (e) return;
        [_updated release]; _updated = [[NSDate date] retain];
        if ([self cloud]) { [self render]; return; }
        [_model call:@"codex.projects.list" parameters:@{} slot:@"projects" mutation:NO completion:^(NSDictionary *x, NSError *err) {
            [self names];
            if (_automationsAsked) return;
            _automationsAsked = YES;
            [_model call:@"codex.automations.list" parameters:@{} slot:@"automations" mutation:NO completion:nil];
        }];
    }];
}
// Once per screen, after a connection made the remote-control token fresh: ask the
// service for the paired computers' names, online state and versions.
- (void)names {
    NSDictionary *host = [self selectedHost];
    if (_names || ![host[@"type"] isEqual:@"relay"]) return;
    _names = YES;
    [_model call:@"codex.pair.environments" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
        if (!e) [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:nil];
    }];
}

- (RCFormRow *)mailbox:(NSString *)title glyph:(NSString *)glyph tile:(RCTileColor)tile count:(NSUInteger)n action:(NSString *)action {
    RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:title];
    r.glyph = glyph; r.tile = tile; r.value = n ? [NSString stringWithFormat:@"%lu", (unsigned long)n] : nil; r.disclosure = YES;
    r.userInfo = @{@"open": action}; r.identifier = [@"chat.codex.home." stringByAppendingString:action];
    return r;
}
- (void)render {
    if (!self.isViewLoaded) return;
    NSDictionary *host = [self selectedHost]; BOOL cloud = [self cloud], ready = [self ready];
    NSString *where = cloud ? OR6L(@"Cloud") : host ? HostName(host) : OR6L(@"No computer");
    RCLampState lamp = (ready || cloud) ? RCLampOK : _connecting ? RCLampBusy : host ? RCLampWarn : RCLampOff;
    [_titleView setTitle:OR6L(@"Codex") subtitle:where lamp:lamp showsLamp:(host != nil || cloud) caret:YES];
    _titleView.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", OR6L(@"Codex"), where];
    self.navigationItem.rightBarButtonItem = ready ? GlyphItem(@"compose", self, @selector(compose), OR6L(@"New task")) : nil;

    RCEmptyStateView *empty = CodexEmpty(self, _model, host, cloud, ready, _connecting, [self connections] != nil);
    if (empty || (!ready && !cloud) || ![self tasks]) {
        self.headerView = empty; self.busy = !empty; self.sections = @[];
        [self.navigationController setToolbarHidden:YES animated:NO];
        return;
    }
    self.busy = NO;
    if (_model.error || _model.uncertain) {
        NSString *text = _model.uncertain ? OR6L(@"An operation has no confirmed result. Check it in Recovery before repeating it.") : OR6ChatCodexError(_model.error);
        RCBannerView *b = [[[RCBannerView alloc] initWithKind:RCBannerError text:text actionTitle:(_model.uncertain ? OR6L(@"Recovery") : OR6L(@"Retry"))] autorelease];
        [b.actionButton addTarget:self action:(_model.uncertain ? @selector(recovery) : @selector(reload)) forControlEvents:UIControlEventTouchUpInside];
        b.frame = CGRectMake(0, 0, 320, [b heightForWidth:320]); self.headerView = b;
    } else self.headerView = nil;

    NSArray *tasks = [self tasks], *projects = [self projects];
    NSUInteger waiting = 0, running = 0, loose = 0;
    NSMutableDictionary *byProject = [NSMutableDictionary dictionary];
    for (NSDictionary *t in tasks) {
        RCTaskState st = TaskState(t, NULL); if (st == RCTaskAttention) waiting++; else if (st == RCTaskRunning) running++;
        NSDictionary *p = ProjectOf(t, projects);
        if (!p) { loose++; continue; }
        NSMutableArray *a = byProject[p[@"id"]]; if (!a) { a = [NSMutableArray array]; byProject[p[@"id"]] = a; } [a addObject:t];
    }
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *now = [NSMutableArray array];
    if (waiting) { RCFormRow *r = [self mailbox:OR6L(@"Waiting for you") glyph:@"bell" tile:RCTileBlue count:waiting action:@"waiting"]; r.showsLamp = YES; r.lamp = RCLampInfo; [now addObject:r]; }
    if (running) { RCFormRow *r = [self mailbox:OR6L(@"Running") glyph:@"play" tile:RCTileOrange count:running action:@"running"]; r.showsLamp = YES; r.lamp = RCLampBusy; [now addObject:r]; }
    if (now.count) [sections addObject:[RCFormSection sectionWithTitle:nil rows:now]];

    // Projects with recent tasks, newest first (tasks arrive newest first).
    NSMutableArray *rows = [NSMutableArray array], *seen = [NSMutableArray array];
    for (NSDictionary *t in tasks) {
        NSDictionary *p = ProjectOf(t, projects); if (!p || [seen containsObject:p[@"id"]]) continue; [seen addObject:p[@"id"]];
        NSArray *own = byProject[p[@"id"]]; NSUInteger w = 0, run = 0; for (NSDictionary *x in own) { RCTaskState st = TaskState(x, NULL); if (st == RCTaskAttention) w++; else if (st == RCTaskRunning) run++; }
        RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:S(p[@"name"])];
        r.subtitle = TaskTitle(own[0]); r.glyph = @"folder"; r.tile = RCTileTeal; r.disclosure = YES;
        r.value = [NSString stringWithFormat:@"%lu", (unsigned long)own.count];
        if (w || run) { r.showsLamp = YES; r.lamp = w ? RCLampInfo : RCLampBusy; }
        r.userInfo = @{@"open": @"project", @"project": p}; r.identifier = @"chat.codex.home.project";
        [rows addObject:r];
    }
    if (projects.count > rows.count) { RCFormRow *all = [self mailbox:OR6L(@"All Projects") glyph:@"folder" tile:RCTileGray count:projects.count action:@"projects"]; [rows addObject:all]; }
    if (rows.count) [sections addObject:[RCFormSection sectionWithTitle:OR6L(@"Projects") rows:rows]];

    NSMutableArray *more = [NSMutableArray array];
    if (!cloud) {
        NSArray *automations = [self automations]; NSUInteger on = 0; for (NSDictionary *a in automations) if ([a[@"status"] isEqual:@"ACTIVE"]) on++;
        RCFormRow *r = [self mailbox:OR6L(@"Automations") glyph:@"clock" tile:RCTilePurple count:0 action:@"automations"];
        r.value = automations ? (automations.count ? [NSString stringWithFormat:OR6L(@"%lu on"), (unsigned long)on] : nil) : nil; r.busy = !automations && _automationsAsked && _model.busy;
        [more addObject:r];
    }
    if (loose && projects) [more addObject:[self mailbox:OR6L(@"No Project") glyph:@"folder" tile:RCTileGray count:loose action:@"none"]];
    [more addObject:[self mailbox:OR6L(@"All Tasks") glyph:@"search" tile:RCTileDark count:0 action:@"all"]];
    [more addObject:[self mailbox:OR6L(@"Archive") glyph:@"archive" tile:RCTileGray count:0 action:@"archive"]];
    [sections addObject:[RCFormSection sectionWithTitle:nil rows:more]];
    self.sections = sections;
    [self toolbar];
}
- (void)toolbar {
    if (self.navigationController.topViewController != self) return;
    UIBarButtonItem *flex = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil] autorelease];
    NSString *text = _model.busy ? OR6L(@"Updating…") : UpdatedText(_updated);
    self.toolbarItems = @[GlyphItem(@"regen", self, @selector(reload), OR6L(@"Refresh")), flex, [[[UIBarButtonItem alloc] initWithCustomView:StatusLabel(text)] autorelease], flex, GlyphItem(@"more", self, @selector(more), OR6L(@"More"))];
    [self.navigationController setToolbarHidden:NO animated:NO];
    [RCTheme styleToolbar:self.navigationController.toolbar];
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    NSDictionary *info = row.userInfo; NSString *open = info[@"open"]; if (!open || _model.stale) return;
    UIViewController *next = nil;
    if ([open isEqual:@"automations"]) next = [[[OR6CodexAutomationList alloc] initBackend:_model.backend automations:[self automations] projects:[self projects]] autorelease];
    else if ([open isEqual:@"projects"]) next = [[[OR6CodexProjectList alloc] initBackend:_model.backend projects:[self projects]] autorelease];
    else next = [[[OR6CodexTasks alloc] initBackend:_model.backend kind:open project:info[@"project"] projects:[self projects]] autorelease];
    [self.navigationController pushViewController:next animated:YES];
}

- (void)rebind { [_model rebind]; [self load]; }
- (void)where { [self presentViewController:Sheet(OR6ChatCodexWhere(_model.backend)) animated:YES completion:nil]; }
- (void)add { [self presentViewController:Sheet(OR6ChatCodexAddComputer(_model.backend)) animated:YES completion:nil]; }
- (void)compose { [self presentViewController:Sheet(OR6ChatCodexCompose(_model.backend)) animated:YES completion:nil]; }
- (void)recovery { [self.navigationController pushViewController:OR6ChatCodexForm(_model.backend, @"recovery", @{}, nil) animated:YES]; }
- (void)more {
    NSMutableArray *titles = [NSMutableArray arrayWithObjects:OR6L(@"Where to Run"), OR6L(@"Add Computer"), OR6L(@"Recovery"), nil];
    if ([self ready] && ![self cloud]) [titles addObject:OR6L(@"Disconnect")];
    OR6Chat8ShowSheet(self.view, OR6L(@"Codex"), titles, nil, ^(NSInteger i, NSString *t) {
        if ([t isEqual:OR6L(@"Where to Run")]) [self where];
        else if ([t isEqual:OR6L(@"Add Computer")]) [self add];
        else if ([t isEqual:OR6L(@"Recovery")]) [self recovery];
        else if ([t isEqual:OR6L(@"Disconnect")]) [_model call:@"codex.session.disconnect" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) { [_model call:@"codex.home.get" parameters:@{} slot:@"status" mutation:NO completion:nil]; }];
    });
}
@end

#pragma mark - Where to run (Settings › Wi-Fi)

@interface OR6CodexWhere : RCFormViewController <RCFormDelegate> { OR6ChatCodexModel *_model; BOOL _refreshing; }
@end

@implementation OR6CodexWhere
- (id)initBackend:(id<OR6ChatCodexBackend>)b {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; self.title = OR6L(@"Where to Run"); self.delegate = self;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:OR6ChatCodexModelChanged object:_model];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; self.delegate = nil; [_model cancel]; [_model release]; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.codex.connections";
    if (self.navigationController.viewControllers.count == 1) self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)] autorelease];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (_model.stale && [_model sameAccount]) [_model rebind];
    [self.navigationController setToolbarHidden:YES animated:a];
    [self list];
    // Names, online state and versions come from the service's list of paired computers.
    [_model call:@"codex.pair.status" parameters:@{} slot:@"pair" mutation:NO completion:^(NSDictionary *s, NSError *e) {
        if (e || ![s[@"hasClient"] boolValue] || ![s[@"tokenCurrent"] boolValue]) return;
        _refreshing = YES; [self render];
        [_model call:@"codex.pair.environments" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *err) { _refreshing = NO; [self list]; }];
    }];
    [_model call:@"ui.environment.get" parameters:@{} slot:@"environment" mutation:NO completion:nil];
}
- (void)close { if (self.navigationController.viewControllers.count == 1) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (void)list { [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:nil]; }
- (void)changed:(NSNotification *)n { if (self.isViewLoaded) [self render]; }
- (RCFormRow *)hostRow:(NSDictionary *)p {
    RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:HostName(p)];
    r.subtitle = HostLine(p); r.leadingCheck = YES; r.checked = On(p[@"selected"]); r.detailButton = YES;
    r.showsLamp = YES; r.lamp = HostLamp(p); r.userInfo = @{@"profile": p}; r.identifier = @"chat.codex.connection";
    return r;
}
- (void)render {
    if (!self.isViewLoaded) return;
    self.busy = _model.busy && !_refreshing;
    NSDictionary *d = _model.data; NSMutableArray *sections = [NSMutableArray array], *rows = [NSMutableArray array];
    if (_model.stale) { RCFormRow *n = [RCFormRow rowWithKind:RCFormRowNote title:OR6ChatCodexError(_model.error)]; self.sections = @[[RCFormSection sectionWithTitle:nil rows:@[n]]]; return; }
    for (NSDictionary *p in d[@"connections"][@"data"]) [rows addObject:[self hostRow:p]];
    RCFormRow *other = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Other Computer…")]; other.leadingCheck = YES; other.disclosure = YES; other.userInfo = @"add"; other.identifier = @"chat.codex.connection.add";
    [rows addObject:other];
    RCFormSection *pcs = [RCFormSection sectionWithTitle:OR6L(@"Computers") rows:rows]; pcs.busy = _refreshing;
    if (_model.error) pcs.footer = OR6ChatCodexError(_model.error);
    [sections addObject:pcs];
    BOOL cloud = On(d[@"connections"][@"cloud"]);
    rows = [NSMutableArray array];
    RCFormRow *c = [RCFormRow rowWithKind:RCFormRowValue title:OR6L(@"Codex Cloud")];
    NSString *env = S(d[@"environment"][@"environment"][@"name"]);
    c.subtitle = cloud && env.length ? env : OR6L(@"Runs tasks in a cloud environment");
    c.leadingCheck = YES; c.checked = cloud; c.detailButton = cloud; c.userInfo = @"cloud"; c.identifier = @"chat.codex.cloud";
    [rows addObject:c];
    RCFormSection *cs = [RCFormSection sectionWithTitle:OR6L(@"Cloud") rows:rows];
    cs.footer = OR6L(@"Codex must be open on the computer. New cloud environments are created in Codex on the computer or on chatgpt.com.");
    [sections addObject:cs];
    self.sections = sections;
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if (_model.busy || _model.stale) return;
    id a = row.userInfo;
    if ([a isEqual:@"add"]) { [self.navigationController pushViewController:OR6ChatCodexAddComputer(_model.backend) animated:YES]; return; }
    if ([a isEqual:@"cloud"]) {
        [_model call:@"ui.cloud.select" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
            if (e) return;
            [_model call:@"codex.session.connect" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *s, NSError *err) { if (!err) [self.navigationController pushViewController:OR6ChatCodexForm(_model.backend, @"connections", @{}, nil) animated:YES]; }];
        }];
        return;
    }
    NSDictionary *p = a[@"profile"]; if (!p) return;
    if (On(p[@"selected"])) { [self close]; return; }
    [_model call:@"ui.connections.select" parameters:@{@"id": p[@"id"]} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
        if (e) return;
        [[NSUserDefaults standardUserDefaults] setObject:p[@"id"] forKey:OR6CodexLastConnection];
        // Connect right away, so the task list opens on a working computer.
        [_model call:@"codex.session.connect" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *s, NSError *err) { [self close]; }];
    }];
}
- (void)form:(RCFormViewController *)f didTapDetailOfRow:(RCFormRow *)row {
    if ([row.userInfo isEqual:@"cloud"]) { [self.navigationController pushViewController:OR6ChatCodexForm(_model.backend, @"connections", @{}, nil) animated:YES]; return; }
    NSDictionary *p = row.userInfo[@"profile"]; if (!p) return;
    [self.navigationController pushViewController:[[[OR6CodexComputer alloc] initBackend:_model.backend profile:p] autorelease] animated:YES];
}
@end

#pragma mark - Computer (Wi-Fi network details)

@implementation OR6CodexComputer
- (id)initBackend:(id<OR6ChatCodexBackend>)b profile:(NSDictionary *)p {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; _profile = [p copy]; self.title = OR6L(@"Computer"); self.delegate = self;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:OR6ChatCodexModelChanged object:_model];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; self.delegate = nil; [_model cancel]; [_model release]; [_profile release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.codex.computer"; [self render]; }
- (void)changed:(NSNotification *)n {
    // Re-read this computer from the list after a rename.
    for (NSDictionary *p in _model.data[@"connections"][@"data"]) if ([p[@"id"] isEqual:_profile[@"id"]]) { [_profile release]; _profile = [p copy]; }
    if (self.isViewLoaded) [self render];
}
- (RCFormRow *)value:(NSString *)t :(NSString *)v { RCFormRow *r = [RCFormRow rowWithKind:RCFormRowValue title:t]; r.value = v; return r; }
- (void)render {
    if (!self.isViewLoaded) return;
    self.busy = _model.busy;
    BOOL relay = [_profile[@"type"] isEqual:@"relay"];
    RCDeviceHeaderView *h = [[[RCDeviceHeaderView alloc] initWithFrame:CGRectZero] autorelease];
    h.glyph = @"devices"; h.tile = RCTileGraphite; h.name = HostName(_profile); h.lamp = HostLamp(_profile);
    h.status = relay ? (On(_profile[@"online"]) ? OR6L(@"Online · through ChatGPT") : _profile[@"online"] ? OR6L(@"Offline") : OR6L(@"Paired computer")) : @"SSH";
    self.headerView = h;
    NSMutableArray *rows = [NSMutableArray array];
    if (relay) {
        RCFormRow *name = [self value:OR6L(@"Name") :HostName(_profile)]; name.disclosure = YES; name.userInfo = @"rename"; name.identifier = @"chat.codex.computer.name"; [rows addObject:name];
        if (S(_profile[@"serverName"]).length) [rows addObject:[self value:OR6L(@"Name on the computer") :_profile[@"serverName"]]];
        NSString *system = [[@[S(_profile[@"os"]), S(_profile[@"arch"])] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" · "];
        if (system.length) [rows addObject:[self value:OR6L(@"System") :system]];
        if (S(_profile[@"app_server_version"]).length) [rows addObject:[self value:@"Codex" :_profile[@"app_server_version"]]];
        [rows addObject:[self value:OR6L(@"Connection") :OR6L(@"Through ChatGPT")]];
        NSTimeInterval seen = ISOSeconds(_profile[@"last_seen_at"]);
        if (seen > 0) { NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.timeStyle = NSDateFormatterShortStyle; f.dateStyle = NSDateFormatterNoStyle;
            NSString *day = When(@(seen)), *time = [f stringFromDate:[NSDate dateWithTimeIntervalSince1970:seen]];
            [rows addObject:[self value:OR6L(@"Last contact") :[day isEqual:time] ? [NSString stringWithFormat:OR6L(@"today, %@"), time] : [NSString stringWithFormat:@"%@, %@", day, time]]]; }
    } else {
        [rows addObject:[self value:OR6L(@"Name") :HostName(_profile)]];
        [rows addObject:[self value:OR6L(@"Host") :S(_profile[@"host"])]];
        [rows addObject:[self value:OR6L(@"Login") :S(_profile[@"username"])]];
        [rows addObject:[self value:OR6L(@"Connection") :@"SSH"]];
    }
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[RCFormSection sectionWithTitle:nil rows:rows]];
    if (relay) {
        RCFormRow *key = [RCFormRow rowWithKind:RCFormRowNote title:OR6L(@"The key is held by ssh-agent (OpenSSH from Cydia) and never leaves it. After the iPhone restarts, pair the computer again.")];
        [sections addObject:[RCFormSection sectionWithTitle:OR6L(@"This iPhone's key") rows:@[key]]];
    }
    if (!On(_profile[@"selected"])) { RCFormRow *use = [RCFormRow rowWithKind:RCFormRowButton title:OR6L(@"Use This Computer")]; use.userInfo = @"use"; use.identifier = @"chat.codex.computer.use"; [sections addObject:[RCFormSection sectionWithTitle:nil rows:@[use]]]; }
    RCFormRow *forget = [RCFormRow rowWithKind:RCFormRowButton title:OR6L(@"Forget This Computer")]; forget.destructive = YES; forget.userInfo = @"forget"; forget.identifier = @"chat.codex.computer.forget";
    [sections addObject:[RCFormSection sectionWithTitle:nil rows:@[forget]]];
    self.sections = sections;
}
- (void)form:(RCFormViewController *)f didSelectRow:(RCFormRow *)row {
    if (_model.busy || _model.stale) return;
    if ([row.userInfo isEqual:@"rename"]) {
        OR6ChatCodexAlert(OR6L(@"Computer name"), OR6L(@"Shown only on this iPhone. Leave empty to use the computer's own name."), OR6L(@"Save"), YES, ^(NSString *name) {
            [_model call:@"codex.pair.rename-host" parameters:@{@"environmentId": S(_profile[@"environmentId"]), @"name": name ? name : @""} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
                if (!e) [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:nil];
            }];
        });
        return;
    }
    if ([row.userInfo isEqual:@"use"]) {
        [_model call:@"ui.connections.select" parameters:@{@"id": _profile[@"id"]} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) {
            if (e) return;
            [[NSUserDefaults standardUserDefaults] setObject:_profile[@"id"] forKey:OR6CodexLastConnection];
            [_model call:@"codex.session.connect" parameters:@{} slot:nil mutation:NO completion:^(NSDictionary *s, NSError *err) { [self.navigationController popViewControllerAnimated:YES]; }];
        }];
        return;
    }
    if ([row.userInfo isEqual:@"forget"]) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:OR6L(@"Tasks on this computer stay on it. To use it from the iPhone again, pair it again.") delegate:self cancelButtonTitle:OR6L(@"Cancel") destructiveButtonTitle:OR6L(@"Forget This Computer") otherButtonTitles:nil] autorelease];
        [s showInView:self.view];
    }
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i != s.destructiveButtonIndex) return;
    [_model call:@"ui.connections.remove" parameters:@{@"id": _profile[@"id"]} slot:nil mutation:NO completion:^(NSDictionary *r, NSError *e) { if (!e) [self.navigationController popViewControllerAnimated:YES]; }];
}
@end

#pragma mark - Add a computer (Setup Assistant)

@interface OR6CodexAddComputer : UIViewController { id<OR6ChatCodexBackend> _backend; UIScrollView *_scroll; NSMutableArray *_views; RCCodeEntryView *_code; BOOL _codeMode; }
@end

@implementation OR6CodexAddComputer
- (id)initBackend:(id<OR6ChatCodexBackend>)b code:(BOOL)code { if ((self = [super init])) { _backend = [b retain]; _codeMode = code; _views = [NSMutableArray new]; self.title = code ? OR6L(@"Enter Code") : OR6L(@"Add Computer"); } return self; }
- (void)dealloc { [_backend release]; [_scroll release]; [_views release]; [_code release]; [super dealloc]; }
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [v addSubview:_scroll];
    self.view = v;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.navigationController.viewControllers.count == 1) self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
    [self build];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self.navigationController setToolbarHidden:YES animated:a]; if (!_codeMode) [self build]; }
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (_codeMode) [_code becomeFirstResponder]; }
- (void)close { if (self.presentingViewController || self.navigationController.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil]; else [self.navigationController popViewControllerAnimated:YES]; }
- (RCButton *)button:(RCButtonStyle)st title:(NSString *)t action:(SEL)a identifier:(NSString *)i { RCButton *b = [RCButton buttonWithStyle:st title:t]; [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside]; b.accessibilityIdentifier = i; return b; }
- (void)build {
    for (UIView *v in _views) [v removeFromSuperview];
    [_views removeAllObjects];
    self.view.backgroundColor = [RCTheme contentBackgroundColor];
    RCEmptyStateView *hero = [[[RCEmptyStateView alloc] initWithFrame:CGRectZero] autorelease];
    if (_codeMode) {
        hero.title = OR6L(@"Code from the computer"); hero.message = OR6L(@"Type the code shown under the QR code in Codex on the computer.");
        [_views addObject:hero];
        [_code release]; _code = [[RCCodeEntryView alloc] initWithFrame:CGRectZero]; [_code addTarget:self action:@selector(codeChanged) forControlEvents:UIControlEventValueChanged];
        _code.accessibilityIdentifier = @"chat.codex.pair.code"; [_views addObject:_code];
        UIBarButtonItem *next = [[[UIBarButtonItem alloc] initWithTitle:OR6L(@"Next") style:UIBarButtonItemStyleDone target:self action:@selector(next)] autorelease];
        next.enabled = NO; self.navigationItem.rightBarButtonItem = next;
    } else if (!OR6CodexPairAgentInstalled()) {
        hero.glyph = @"key"; hero.title = OR6L(@"OpenSSH is needed");
        hero.message = OR6L(@"Codex keeps this iPhone's key in ssh-agent from the OpenSSH package, so the key cannot be copied out of the app. Install OpenSSH in Cydia, then come back here.");
        hero.primaryTitle = OR6L(@"Install in Cydia"); hero.secondaryTitle = OR6L(@"Connect over SSH…");
        [hero.primaryButton addTarget:self action:@selector(cydia) forControlEvents:UIControlEventTouchUpInside];
        [hero.secondaryButton addTarget:self action:@selector(ssh) forControlEvents:UIControlEventTouchUpInside];
        [_views addObject:hero];
    } else {
        hero.glyph = @"devices"; hero.title = OR6L(@"Pair a computer"); hero.message = OR6L(@"The iPhone controls Codex running on your Mac or PC.");
        [_views addObject:hero];
        RCSetupStepsView *steps = [[[RCSetupStepsView alloc] initWithFrame:CGRectZero] autorelease]; steps.dimsPending = NO;
        steps.steps = @[[RCSetupStep stepWithTitle:OR6L(@"Open ChatGPT on the computer") detail:OR6L(@"Signed in to the same ChatGPT account.") state:RCSetupStepPending],
                        [RCSetupStep stepWithTitle:OR6L(@"Settings › Connections › Control this Mac or PC") detail:nil state:RCSetupStepPending],
                        [RCSetupStep stepWithTitle:OR6L(@"Press Add") detail:OR6L(@"A QR code appears, with a code like ABCD-EFGH under it.") state:RCSetupStepPending]];
        [_views addObject:steps];
        [_views addObject:[self button:RCButtonStyleLargeGreen title:OR6L(@"Scan QR Code") action:@selector(scan) identifier:@"chat.codex.pair.scan"]];
        [_views addObject:[self button:RCButtonStyleLarge title:OR6L(@"Enter Code") action:@selector(enterCode) identifier:@"chat.codex.pair.enter"]];
        RCButton *ssh = [self button:RCButtonStylePill title:OR6L(@"Connect over SSH…") action:@selector(ssh) identifier:@"chat.codex.pair.ssh"];
        [_views addObject:ssh];
    }
    for (UIView *v in _views) [_scroll addSubview:v];
    [self.view setNeedsLayout];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, y = 0;
    for (UIView *v in _views) {
        CGFloat inset = 28, h = 44, gap = 12;
        if ([v isKindOfClass:RCEmptyStateView.class]) { inset = 0; h = [(RCEmptyStateView *)v heightForWidth:w]; gap = 0; }
        else if ([v isKindOfClass:RCSetupStepsView.class]) { inset = 40; h = [(RCSetupStepsView *)v heightForWidth:w - 80]; gap = 26; }
        else if ([v isKindOfClass:RCCodeEntryView.class]) { inset = 10; h = 52; }
        else if ([v isKindOfClass:RCButton.class] && ((RCButton *)v).style == RCButtonStylePill) { [v sizeToFit]; CGFloat bw = v.frame.size.width + 24; v.frame = CGRectMake(floor((w - bw) / 2), y + 6, bw, 26); y += 40; continue; }
        v.frame = CGRectMake(inset, y, w - inset * 2, h); y += h + gap;
    }
    _scroll.contentSize = CGSizeMake(w, y + 20);
}
- (void)codeChanged { self.navigationItem.rightBarButtonItem.enabled = _code.complete; }
- (void)next {
    if (!_code.complete) return;
    NSString *c = _code.code, *code = c.length == 8 ? [NSString stringWithFormat:@"%@-%@", [c substringToIndex:4], [c substringFromIndex:4]] : c;
    [_code resignFirstResponder];
    [self.navigationController pushViewController:OR6ChatCodexPairScreen(_backend, code, NO) animated:YES];
}
- (void)scan { [self.navigationController pushViewController:OR6ChatCodexPairScreen(_backend, nil, YES) animated:YES]; }
- (void)enterCode { [self.navigationController pushViewController:[[[OR6CodexAddComputer alloc] initBackend:_backend code:YES] autorelease] animated:YES]; }
- (void)ssh { [self.navigationController pushViewController:OR6ChatCodexForm(_backend, @"ssh", @{}, nil) animated:YES]; }
- (void)cydia { [UIApplication.sharedApplication openURL:[NSURL URLWithString:OR6CodexPairAgentCydiaURL]]; }
@end

#pragma mark - New task (Mail compose)

@interface OR6CodexCompose : UIViewController <UITextViewDelegate> {
    OR6ChatCodexModel *_model; UIScrollView *_scroll; NSMutableArray *_fields; UITextView *_text; UILabel *_placeholder; NSString *_cwd;
}
@end

@implementation OR6CodexCompose
- (id)initBackend:(id<OR6ChatCodexBackend>)b {
    if ((self = [super init])) {
        _model = [[OR6ChatCodexModel alloc] initWithBackend:b]; _fields = [NSMutableArray new]; self.title = OR6L(@"New task");
        _cwd = [[[NSUserDefaults standardUserDefaults] stringForKey:@"OR6ChatCodexLastProject"] copy];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:OR6ChatCodexModelChanged object:_model];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; _text.delegate = nil; [_model cancel]; [_model release]; [_scroll release]; [_fields release]; [_text release]; [_placeholder release]; [_cwd release]; [super dealloc]; }
- (RCComposeFieldView *)field:(NSString *)label action:(SEL)a identifier:(NSString *)i {
    RCComposeFieldView *f = [[[RCComposeFieldView alloc] initWithFrame:CGRectZero] autorelease]; f.label = label; f.accessibilityIdentifier = i;
    if (a) [f addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:f]; [_fields addObject:f]; return f;
}
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.alwaysBounceVertical = YES; _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [v addSubview:_scroll];
    self.view = v;
    [self field:OR6L(@"Where:") action:@selector(where) identifier:@"chat.codex.new.where"];
    [self field:OR6L(@"Project:") action:@selector(project) identifier:@"chat.codex.new.project"];
    _text = [[UITextView alloc] initWithFrame:CGRectZero]; _text.backgroundColor = [UIColor clearColor]; _text.delegate = self; _text.scrollEnabled = NO;
    _text.font = RCTextViewFont([UIFont systemFontOfSize:16]); _text.accessibilityLabel = OR6L(@"Task"); _text.accessibilityIdentifier = @"chat.codex.new.text";
    [_scroll addSubview:_text];
    _placeholder = [[UILabel alloc] initWithFrame:CGRectZero]; _placeholder.backgroundColor = [UIColor clearColor]; _placeholder.font = [UIFont systemFontOfSize:16]; _placeholder.text = OR6L(@"What should Codex do?");
    [_scroll addSubview:_placeholder];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)] autorelease];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:OR6L(@"Start") style:UIBarButtonItemStyleDone target:self action:@selector(start)] autorelease];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (_model.stale && [_model sameAccount]) [_model rebind];
    [self.navigationController setToolbarHidden:YES animated:a];
    [_model call:@"ui.connections.list" parameters:@{} slot:@"connections" mutation:NO completion:nil];
    [_model call:@"ui.environment.get" parameters:@{} slot:@"environment" mutation:NO completion:nil];
    [self render];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (!_text.attributedText.length) [_text becomeFirstResponder]; }
- (void)changed:(NSNotification *)n { if (self.isViewLoaded) [self render]; }
- (BOOL)cloud { return On(_model.data[@"connections"][@"cloud"]); }
- (void)render {
    BOOL dark = [RCTheme isDark], cloud = [self cloud];
    self.view.backgroundColor = _scroll.backgroundColor = dark ? [RCTheme cardColor] : [UIColor whiteColor];
    NSDictionary *host = nil; for (NSDictionary *p in _model.data[@"connections"][@"data"]) if (On(p[@"selected"])) host = p;
    RCComposeFieldView *where = _fields[0], *project = _fields[1];
    where.value = cloud ? S(_model.data[@"environment"][@"environment"][@"name"]).length ? _model.data[@"environment"][@"environment"][@"name"] : OR6L(@"Cloud") : host ? HostName(host) : nil;
    where.placeholder = OR6L(@"Choose"); where.lamp = host || cloud ? RCLampOK : RCLampOff;
    project.hidden = cloud; project.value = _cwd; project.placeholder = OR6L(@"Choose a folder");
    _text.textColor = [RCTheme answerTextColor]; _placeholder.textColor = [RCTheme answerSecondaryColor];
    _placeholder.hidden = _text.attributedText.length > 0;
    self.navigationItem.rightBarButtonItem.enabled = !_model.busy && !_model.stale && _text.attributedText.string.length && (cloud || OR6CodexPath(_cwd));
    [self.view setNeedsLayout];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, y = 0;
    for (RCComposeFieldView *f in _fields) { if (f.hidden) continue; f.frame = CGRectMake(0, y, w, [RCComposeFieldView height]); y += [RCComposeFieldView height]; }
    CGFloat th = MAX(200, ceil([_text sizeThatFits:CGSizeMake(w - 8, 4000)].height));
    _text.frame = CGRectMake(4, y + 4, w - 8, th);
    _placeholder.frame = CGRectMake(12, y + 12, w - 24, 20);
    _scroll.contentSize = CGSizeMake(w, y + th + 20);
}
- (void)keyboard:(NSNotification *)n {
    CGRect k = [self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat bottom = MAX(0, self.view.bounds.size.height - k.origin.y);
    _scroll.contentInset = _scroll.scrollIndicatorInsets = UIEdgeInsetsMake(0, 0, bottom, 0);
}
- (void)textViewDidChange:(UITextView *)v { [self render]; }
- (void)close { [_text resignFirstResponder]; [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)where { [self.navigationController pushViewController:OR6ChatCodexWhere(_model.backend) animated:YES]; }
- (void)project {
    [self.navigationController pushViewController:OR6ChatCodexForm(_model.backend, @"workspace", @{@"path": OR6CodexPath(_cwd) ? _cwd : @"/"}, ^(NSDictionary *r) {
        if (!OR6CodexPath(r[@"path"])) return;
        [_cwd release]; _cwd = [r[@"path"] copy]; [[NSUserDefaults standardUserDefaults] setObject:_cwd forKey:@"OR6ChatCodexLastProject"];
        [self.navigationController popToViewController:self animated:YES]; [self render];
    }) animated:YES];
}
- (void)start {
    NSString *text = _text.attributedText.string; BOOL cloud = [self cloud];
    if (!text.length || _model.busy || _model.stale) return;
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObject:text forKey:@"text"];
    if (cloud) { id token = _model.data[@"environment"][@"selectionToken"]; if (!token) { [self where]; return; } p[@"selectionToken"] = token; }
    else { if (!OR6CodexPath(_cwd)) { [self project]; return; } p[@"cwd"] = _cwd; }
    [_text resignFirstResponder];
    UIViewController *presenter = self.presentingViewController;
    [_model call:cloud ? @"codex.cloud.tasks.create" : @"codex.tasks.create" parameters:p slot:@"created" mutation:YES completion:^(NSDictionary *r, NSError *e) {
        if (e) { [RCHUD showText:OR6ChatCodexError(e) kind:RCHUDTextOnly inView:self.view seconds:2.5]; return; }
        NSString *thread = r[@"thread"][@"id"];
        [presenter dismissViewControllerAnimated:YES completion:nil];
        if (!OR6CodexID(thread)) return;
        UINavigationController *nav = [presenter isKindOfClass:UINavigationController.class] ? (UINavigationController *)presenter : presenter.navigationController;
        [nav pushViewController:OR6ChatCodexTask(_model.backend, thread, S(r[@"thread"][@"name"])) animated:YES];
    }];
}
@end

UIViewController *OR6ChatCodexHome(id<OR6ChatCodexBackend> b) { return [[[OR6CodexHome alloc] initBackend:b] autorelease]; }
UIViewController *OR6ChatCodexWhere(id<OR6ChatCodexBackend> b) { return [[[OR6CodexWhere alloc] initBackend:b] autorelease]; }
UIViewController *OR6ChatCodexAddComputer(id<OR6ChatCodexBackend> b) { return [[[OR6CodexAddComputer alloc] initBackend:b code:NO] autorelease]; }
UIViewController *OR6ChatCodexCompose(id<OR6ChatCodexBackend> b) { return [[[OR6CodexCompose alloc] initBackend:b] autorelease]; }
