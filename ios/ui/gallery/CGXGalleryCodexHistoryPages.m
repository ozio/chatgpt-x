// Codex task history examples (design/uxui Codex preset “essentials”).
//  • CGXGalleryCodexPage — a task history built from kit parts: CGXChangesStripView,
//    CGXTimelineNoteView (reconnect capsule, «working»), CGXTerminalPartView (running with
//    Stop, finished 0, failed 1, stopped, collapsed/expanded tail), CGXFileChangesPartView,
//    CGXApprovalPartView (pending, sending, allowed, denied, network target), a Codex
//    question (CGXClarifyPartView) and the placeholder for an item the preset does not show.
//    Route chatgptxkit://page/Codex (open=3: diff, open=4: task list, open=5: device check).
//  • The task list and device check are CGXFormViewController screens (rows with lamps).
//  • CGXDiffViewController shows one file.
// Codex presets are independent of the chat scenarios; these pages are not gated.
#import "CGXGalleryPages.h"
#import "CGXFileChangesPartView.h"
#import "CGXTerminalPartView.h"
#import "CGXApprovalPartView.h"
#import "CGXTimelineNoteView.h"
#import "CGXDiffViewController.h"
#import "CGXFormViewController.h"
#import "CGXClarifyPartView.h"
#import "CGXPartPlaceholderView.h"
#import "CGXTheme.h"

static NSArray *CGXGalleryCodexChanges(void) {
    return [NSArray arrayWithObjects:
        [CGXFileChange changeWithPath:@"src/auth/link.js" kind:CGXFileChangeModified added:4 removed:2],
        [CGXFileChange changeWithPath:@"src/auth/link.test.js" kind:CGXFileChangeAdded added:5 removed:0],
        [CGXFileChange changeWithPath:@"src/auth/legacy-token.js" kind:CGXFileChangeDeleted added:0 removed:31], nil];
}

@interface CGXGalleryCodexListPage : CGXFormViewController <CGXFormDelegate> { BOOL _check; NSUInteger _step; }
- (id)initWithDeviceCheck:(BOOL)check;
@end

@implementation CGXGalleryCodexListPage
// The gallery route opens pages with -init.
- (id)init { return [self initWithDeviceCheck:NO]; }
- (id)initWithDeviceCheck:(BOOL)check {
    if ((self = [super init])) { _check = check; self.delegate = self; self.title = check ? @"Codex" : CGXKitL(@"Codex tasks"); [self bind]; }
    return self;
}
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; self.delegate = nil; [super dealloc]; }
- (CGXFormRow *)task:(NSString *)title project:(NSString *)project status:(NSString *)status lamp:(CGXLampState)lamp counts:(NSString *)counts {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:title];
    r.subtitle = [NSString stringWithFormat:@"%@ · %@", project, status]; r.showsLamp = YES; r.lamp = lamp; r.value = counts; r.disclosure = YES;
    r.identifier = @"chat.codex.task"; return r;
}
- (void)bind {
    if (_check) {
        self.headerText = CGXKitL(@"Codex runs commands and changes files in your projects. Confirm once that this iPhone belongs to your account. The device key stays in the iPhone keychain.");
        NSArray *titles = [NSArray arrayWithObjects:CGXKitL(@"Creating the device key"), CGXKitL(@"Signing the account request"), CGXKitL(@"The account confirmed this iPhone"), nil];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSUInteger i = 0; i < titles.count; i++) {
            CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:[titles objectAtIndex:i]]; r.showsLamp = YES;
            r.lamp = i < _step ? CGXLampOK : (i == _step && _step > 0 && _step < 3 ? CGXLampBusy : CGXLampOff); r.enabled = NO; [rows addObject:r];
        }
        CGXFormRow *go = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Check iPhone")]; go.enabled = _step == 0; go.identifier = @"chat.codex.check";
        CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
        CGXFormSection *b = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:go]];
        b.footer = CGXKitL(@"If the check fails, Codex stays closed; ordinary chats keep working.");
        self.sections = [NSArray arrayWithObjects:s, b, nil];
        return;
    }
    self.headerText = nil;
    CGXFormSection *wait = [CGXFormSection sectionWithTitle:CGXKitL(@"Waiting for you") rows:[NSArray arrayWithObjects:
        [self task:CGXKitL(@"Fix sign-in by link") project:@"shop-web" status:CGXKitL(@"Needs permission") lamp:CGXLampInfo counts:@"+9 −2"],
        [self task:CGXKitL(@"Add a dark theme to settings") project:@"shop-web" status:CGXKitL(@"Needs your answer") lamp:CGXLampInfo counts:nil], nil]];
    CGXFormSection *run = [CGXFormSection sectionWithTitle:CGXKitL(@"Running") rows:[NSArray arrayWithObject:
        [self task:CGXKitL(@"Update dependencies") project:@"shop-api" status:CGXKitL(@"running") lamp:CGXLampBusy counts:nil]]];
    CGXFormSection *done = [CGXFormSection sectionWithTitle:CGXKitL(@"Done") rows:[NSArray arrayWithObjects:
        [self task:CGXKitL(@"Speed up the CSS build") project:@"shop-web" status:CGXKitL(@"2 h ago") lamp:CGXLampOK counts:@"+14 −4"],
        [self task:CGXKitL(@"Tests for the date parser") project:@"shop-api" status:CGXKitL(@"stopped with an error") lamp:CGXLampError counts:nil], nil]];
    done.footer = CGXKitL(@"Codex works where your account started it. The iPhone shows progress and stops a task only where your decision is needed.");
    self.sections = [NSArray arrayWithObjects:wait, run, done, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    if (_check) { _step = 1; [self bind]; [self performSelector:@selector(advance) withObject:nil afterDelay:.9]; return; }
    CGXGalleryHUD(self.view, row.title);
}
- (void)advance { _step++; [self bind]; if (_step < 3) [self performSelector:@selector(advance) withObject:nil afterDelay:.9]; else CGXGalleryHUD(self.view, CGXKitL(@"iPhone confirmed")); }
@end

@interface CGXGalleryCodexPage : CGXGalleryPage <CGXTerminalPartViewDelegate, CGXFileChangesPartViewDelegate, CGXApprovalPartViewDelegate, CGXPartViewDelegate, CGXClarifyPartViewDelegate> { CGXTerminalPartView *_live; NSTimer *_timer; }
@end

@implementation CGXGalleryCodexPage
- (id)init { if ((self = [super init])) self.title = @"Codex"; return self; }
// The timer retains its target: keep self alive while invalidating (it may hold the last reference).
- (void)stopTimer { [[self retain] autorelease]; [_timer invalidate]; [_timer release]; _timer = nil; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [self stopTimer]; }
// Not -stopTimer: retaining and autoreleasing self during dealloc leaves a dead object in the pool
// (the route pops a page whose timer holds the last reference while a screen is pushed over it).
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_timer invalidate]; [_timer release]; _live.delegate = nil; [_live release]; [super dealloc]; }

- (CGXTerminalPartView *)terminal:(NSString *)cmd lines:(NSArray *)lines state:(CGXTerminalState)st exit:(NSInteger)ex {
    CGXTerminalPartView *t = [[[CGXTerminalPartView alloc] initWithFrame:CGRectZero] autorelease];
    t.command = cmd; t.outputLines = lines; t.state = st; t.exitCode = ex; t.duration = st == CGXTerminalFinished ? 2.1 : -1; t.delegate = self; return t;
}
- (CGXApprovalPartView *)approval:(CGXApprovalState)st {
    CGXApprovalPartView *a = [[[CGXApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
    a.detail = CGXKitL(@"Run the sign-in module tests · in ~/src/shop-web"); a.command = @"npm test -- src/auth"; a.state = st; a.approvalDelegate = self; a.delegate = self; return a;
}

- (void)build {
    [self stopTimer];
    [self addCaption:CGXKitL(@"Above the history")];
    CGXChangesStripView *strip = [[[CGXChangesStripView alloc] initWithFrame:CGRectZero] autorelease]; strip.fileCount = 3; strip.added = 9; strip.removed = 33;
    [strip addTarget:self action:@selector(openDiff) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:strip height:38];
    [self addCaption:CGXKitL(@"Commands")];
    [_live release]; _live = [[self terminal:@"npm outdated --long" lines:[NSArray arrayWithObjects:@"Package   Current  Wanted", @"fastify   4.26.1   4.26.2", nil] state:CGXTerminalRunning exit:0] retain]; _live.stopAvailable = YES;
    [self addInsetView:_live height:-1]; [self addSpace:10];
    _timer = [[NSTimer scheduledTimerWithTimeInterval:1.2 target:self selector:@selector(tick) userInfo:nil repeats:YES] retain];
    CGXTerminalPartView *ok = [self terminal:@"npm test -- src/auth" lines:[NSArray arrayWithObjects:@"PASS src/auth/link.test.js", CGXKitL(@"  ✓ an expired link is refused (4 ms)"), @"Tests: 6 passed, 6 total", nil] state:CGXTerminalFinished exit:0];
    [self addInsetView:ok height:-1]; [self addSpace:10];
    NSMutableArray *many = [NSMutableArray array]; for (int i = 1; i <= 14; i++) [many addObject:[NSString stringWithFormat:@"tests/test_dates.py::test_case_%02d %@", i, i == 9 ? @"FAILED" : @"PASSED"]];
    [many addObject:@"1 failed, 13 passed in 0.84s"];
    CGXTerminalPartView *bad = [self terminal:@"pytest tests/test_dates.py -v" lines:many state:CGXTerminalFinished exit:1];
    [self addInsetView:bad height:-1]; [self addSpace:10];
    [self addNote:CGXKitL(@"Tap the output to show up to the last 200 lines.")];
    CGXTerminalPartView *stopped = [self terminal:@"npm run build" lines:[NSArray arrayWithObject:@"building 41/148…"] state:CGXTerminalFinished exit:130]; stopped.stopped = YES;
    [self addInsetView:stopped height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"Changed files")];
    CGXFileChangesPartView *files = [[[CGXFileChangesPartView alloc] initWithFrame:CGRectZero] autorelease]; files.changes = CGXGalleryCodexChanges(); files.changesDelegate = self; files.delegate = self;
    [self addInsetView:files height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"Permission")];
    CGXApprovalPartView *p = [self approval:CGXApprovalPending]; [self addInsetView:p height:-1]; [self addSpace:10];
    CGXApprovalPartView *net = [self approval:CGXApprovalPending];
    net.title = CGXKitL(@"Codex asks for network access"); net.target = @"registry.npmjs.org"; net.targetGlyph = @"globe"; net.targetTile = CGXTileBlue;
    net.detail = CGXKitL(@"Download the updated packages"); net.command = @"npm update fastify pg zod";
    [self addInsetView:net height:-1]; [self addSpace:10];
    [self addNote:CGXKitL(@"Without network approvals, network access is an ordinary permission; with them, «Only now» / «Always for the domain».")];
    CGXApprovalPartView *sending = [self approval:CGXApprovalPending]; sending.busy = YES; [self addInsetView:sending height:-1]; [self addSpace:10];
    CGXApprovalPartView *allowed = [self approval:CGXApprovalAllowed]; [self addInsetView:allowed height:-1]; [self addSpace:10];
    CGXApprovalPartView *denied = [self approval:CGXApprovalDenied]; [self addInsetView:denied height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"Codex asks")];
    CGXClarifyPartView *ask = [[[CGXClarifyPartView alloc] initWithFrame:CGRectMake(0, 0, 300, 200)] autorelease];
    CGXClarifyQuestion *q = [CGXClarifyQuestion questionWithText:CGXKitL(@"How should the dark theme turn on?") options:[NSArray arrayWithObjects:CGXKitL(@"Like the system"), CGXKitL(@"Only manually"), CGXKitL(@"System + manual choice"), nil] multiple:NO];
    ask.questions = [NSArray arrayWithObject:q]; ask.delegate = self; [self addInsetView:ask height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"History notes")];
    CGXTimelineNoteView *gap = [[[CGXTimelineNoteView alloc] initWithStyle:CGXTimelineNoteCapsule] autorelease]; gap.lamp = CGXLampOK; gap.text = CGXKitL(@"Connection restored · events loaded: 3");
    [self addInsetView:gap height:-1]; [self addSpace:10];
    CGXTimelineNoteView *work = [[[CGXTimelineNoteView alloc] initWithStyle:CGXTimelineNoteActivity] autorelease]; work.text = CGXKitL(@"Codex is working…");
    [self addInsetView:work height:-1]; [self addSpace:10];
    CGXPartPlaceholderView *ph = [[[CGXPartPlaceholderView alloc] initWithGlyph:@"sliders" tile:CGXTileGreen title:CGXKitL(@"Work plan") text:CGXKitL(@"This task item is not shown on iPhone yet — it is saved in the task.")] autorelease];
    [self addInsetView:ph height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"Screens")];
    CGXButton *list = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Task list")]; [list addTarget:self action:@selector(openList) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:list height:44];
    [self addSpace:10];
    CGXButton *check = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Device check")]; [check addTarget:self action:@selector(openCheck) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:check height:44];
    [self addSpace:10];
    CGXButton *diff = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Diff of one file")]; [diff addTarget:self action:@selector(openDiff) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:diff height:44];
    [self addSpace:20];
}

- (void)tick {
    if (!_live || _live.state != CGXTerminalRunning) { [self stopTimer]; return; }
    NSArray *more = [NSArray arrayWithObjects:@"pg        8.11.3   8.11.5", @"zod       3.22.4   3.22.6", nil];
    if (_live.outputLines.count < 4) { _live.outputLines = [_live.outputLines arrayByAddingObject:[more objectAtIndex:_live.outputLines.count - 2]]; return; }
    _live.state = CGXTerminalFinished; _live.exitCode = 0; _live.duration = 2.8;
}
- (void)terminalPartDidTapStop:(CGXTerminalPartView *)t { [self stopTimer]; t.state = CGXTerminalFinished; t.exitCode = 130; t.stopped = YES; t.duration = 1.2; }
- (void)terminalPartDidChangeHeight:(CGXTerminalPartView *)t { (void)t; [self relayout]; }
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self relayout]; }
- (void)fileChangesPart:(CGXFileChangesPartView *)part didSelectChange:(CGXFileChange *)c { (void)part; [self openDiffFor:c]; }
- (void)approvalPartDidAllow:(CGXApprovalPartView *)a { a.busy = YES; [self performSelector:@selector(resolve:) withObject:a afterDelay:.8]; }
- (void)resolve:(CGXApprovalPartView *)a { a.state = CGXApprovalAllowed; }
- (void)approvalPartDidDeny:(CGXApprovalPartView *)a { a.state = CGXApprovalDenied; }
- (void)clarifyPart:(CGXClarifyPartView *)part didFinishWithSelections:(NSArray *)s { (void)part; CGXGalleryAlert(CGXKitL(@"Answers"), [s description]); }

- (void)openDiff { [self openDiffFor:[CGXGalleryCodexChanges() objectAtIndex:0]]; }
- (void)openDiffFor:(CGXFileChange *)c {
    CGXDiffViewController *d = [[[CGXDiffViewController alloc] init] autorelease];
    d.title = c.fileName; d.change = c;
    d.hunks = [NSArray arrayWithObjects:
        [CGXDiffHunk hunkWithHeader:@"function verifyLink(token)" oldStart:12 newStart:12 lines:[NSArray arrayWithObjects:
            @" export function verifyLink(token) {", @"-  const data = jwt.decode(token);", @"-  if (data.exp < Date.now()) return null;",
            @"+  const data = jwt.verify(token, SECRET, {", @"+    algorithms: [\"HS256\"],", @"+    clockTolerance: 30", @"+  });",
            @"   return findUser(data.sub);", @" }", nil]],
        [CGXDiffHunk hunkWithHeader:@"module.exports" oldStart:58 newStart:61 lines:[NSArray arrayWithObjects:@" module.exports = {", @"-  verifyLink", @"+  verifyLink,", @"+  SECRET_TTL", @" };", nil]], nil];
    [self.navigationController pushViewController:d animated:YES];
}
- (void)openList { [self.navigationController pushViewController:[[[CGXGalleryCodexListPage alloc] initWithDeviceCheck:NO] autorelease] animated:YES]; }
- (void)openCheck { [self.navigationController pushViewController:[[[CGXGalleryCodexListPage alloc] initWithDeviceCheck:YES] autorelease] animated:YES]; }
- (void)openVariant:(NSNumber *)n { int v = [n intValue]; if (v == 3) [self openDiff]; else if (v == 4) [self openList]; else if (v == 5) [self openCheck]; }
@end

// Codex plan and review examples (design/uxui Codex preset “connected”).
//  • CGXGalleryCodexPlanPage — plan (proposed, sending, running, finished), network access
//    with «Разрешить…» → «Только сейчас / Всегда для домена», an MCP tool call
//    (CGXTaskPartView), the yellow review strip; screens: diff with review notes and
//    «Исправить», connections and «Добавить компьютер…», SSH, model and where to run.
//    Route chatgptxkit://page/CodexPlan, old route CodexTwo (open=3 review diff, 4 connections, 5 SSH, 6 model, 7 where).
//  • Connections, SSH and model are kit forms/checklists (CGXFormViewController,
//    CGXChecklistViewController); pairing choices and the host key use stock sheets/alerts.
#import "CGXPlanPartView.h"
#import "CGXTaskPartView.h"
#import "CGXChecklistViewController.h"

@interface CGXGalleryCodexFormPage : CGXFormViewController <CGXFormDelegate, UIActionSheetDelegate, UIAlertViewDelegate> { BOOL _ssh; }
- (id)initSSH:(BOOL)ssh;
@end
@implementation CGXGalleryCodexFormPage
// The gallery route opens pages with -init.
- (id)init { return [self initSSH:NO]; }
- (id)initSSH:(BOOL)ssh {
    if ((self = [super init])) {
        _ssh = ssh; self.delegate = self; self.title = ssh ? @"SSH" : CGXKitL(@"Connections");
        if (ssh) self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Connect") style:UIBarButtonItemStyleDone target:self action:@selector(connect)] autorelease];
        [self bind];
    }
    return self;
}
- (void)dealloc { self.delegate = nil; [super dealloc]; }
- (CGXFormRow *)host:(NSString *)name via:(NSString *)via lamp:(CGXLampState)lamp glyph:(NSString *)glyph tile:(CGXTileColor)tile value:(NSString *)value {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:name]; r.subtitle = via; r.showsLamp = lamp != CGXLampOff; r.lamp = lamp; r.glyph = glyph; r.tile = tile; r.value = value; r.disclosure = YES; r.identifier = @"chat.codex.connection"; return r;
}
- (void)bind {
    if (_ssh) {
        CGXFormRow *h = [CGXFormRow rowWithKind:CGXFormRowText title:CGXKitL(@"Host")]; h.placeholder = CGXKitL(@"Host: 192.168.1.30"); h.identifier = @"chat.codex.ssh.host";
        CGXFormRow *p = [CGXFormRow rowWithKind:CGXFormRowText title:CGXKitL(@"Port")]; p.placeholder = CGXKitL(@"Port: 22"); p.identifier = @"chat.codex.ssh.port";
        CGXFormRow *u = [CGXFormRow rowWithKind:CGXFormRowText title:CGXKitL(@"Login")]; u.placeholder = CGXKitL(@"Login: alex"); u.identifier = @"chat.codex.ssh.user";
        CGXFormRow *k = [CGXFormRow rowWithKind:CGXFormRowNote title:@"ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK7q…x2Lw chatgptx@iphone"];
        CGXFormRow *c = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Copy public key")]; c.identifier = @"chat.codex.ssh.copy";
        CGXFormSection *s1 = [CGXFormSection sectionWithTitle:CGXKitL(@"Computer") rows:[NSArray arrayWithObjects:h, p, u, nil]];
        CGXFormSection *s2 = [CGXFormSection sectionWithTitle:CGXKitL(@"iPhone key") rows:[NSArray arrayWithObjects:k, c, nil]];
        s2.footer = CGXKitL(@"Add the public key to ~/.ssh/authorized_keys on the computer. The private key never leaves this iPhone.");
        self.sections = [NSArray arrayWithObjects:s1, s2, nil];
        return;
    }
    CGXFormRow *add = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Add a computer…")]; add.identifier = @"chat.codex.connection.add";
    CGXFormSection *pcs = [CGXFormSection sectionWithTitle:CGXKitL(@"Computers") rows:[NSArray arrayWithObjects:
        [self host:@"MacBook Pro" via:CGXKitL(@"Connected · SSH · 192.168.1.20") lamp:CGXLampOK glyph:@"devices" tile:CGXTileDark value:CGXKitL(@"in use")],
        [self host:CGXKitL(@"Office iMac") via:CGXKitL(@"Offline · seen yesterday at 19:40") lamp:CGXLampOff glyph:@"devices" tile:CGXTileGray value:nil], add, nil]];
    CGXFormSection *cloud = [CGXFormSection sectionWithTitle:CGXKitL(@"Cloud") rows:[NSArray arrayWithObjects:
        [self host:@"shop-web" via:@"github.com/acme/shop-web" lamp:CGXLampOff glyph:@"cloud" tile:CGXTileBlue value:nil],
        [self host:@"shop-api" via:@"github.com/acme/shop-api" lamp:CGXLampOff glyph:@"cloud" tile:CGXTileBlue value:nil], nil]];
    cloud.footer = CGXKitL(@"A cloud environment clones the repository and runs the task without your computer.");
    self.sections = [NSArray arrayWithObjects:pcs, cloud, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    if ([row.identifier isEqualToString:@"chat.codex.connection.add"]) {
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"How to connect the computer? Codex must be open on it.") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Scan QR code"), CGXKitL(@"Enter code"), CGXKitL(@"Manually over SSH"), nil] autorelease];
        [s showInView:self.view]; return;
    }
    if ([row.identifier isEqualToString:@"chat.codex.ssh.copy"]) { CGXGalleryHUD(self.view, CGXKitL(@"Copied")); return; }
    CGXGalleryHUD(self.view, row.title);
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i == s.cancelButtonIndex) return;
    if (i == 1) { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Pairing code") message:CGXKitL(@"The code is shown in Codex on the computer: Settings › Mobile device.") delegate:nil cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Connect"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a show]; }
    else if (i == 2) [self.navigationController pushViewController:[[[CGXGalleryCodexFormPage alloc] initSSH:YES] autorelease] animated:YES];
    else CGXGalleryHUD(self.view, CGXKitL(@"Scan QR code"));
}
- (void)connect {
    [self endEditing];
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Unknown server key") message:[NSString stringWithFormat:@"%@\n\nED25519 SHA256:9f2c…a71e", CGXKitL(@"First connection to this computer. Compare the fingerprint with ssh-keygen -lf on the computer.")] delegate:self cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Trust"), nil] autorelease];
    [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i != a.cancelButtonIndex) { self.busy = YES; [self performSelector:@selector(connected) withObject:nil afterDelay:1.2]; } }
- (void)connected { self.busy = NO; CGXGalleryHUD(self.view, CGXKitL(@"Connected")); }
@end

@interface CGXGalleryCodexChecklistPage : CGXChecklistViewController <CGXChecklistDelegate> { BOOL _where; NSUInteger _sel[3]; }
- (id)initWhere:(BOOL)where;
@end
@implementation CGXGalleryCodexChecklistPage
// The gallery route opens pages with -init.
- (id)init { return [self initWhere:NO]; }
- (id)initWhere:(BOOL)where { if ((self = [super init])) { _where = where; _sel[1] = 1; self.delegate = self; self.title = where ? CGXKitL(@"Where to run") : CGXKitL(@"Model"); [self bind]; } return self; }
- (void)dealloc { self.delegate = nil; [super dealloc]; }
- (CGXChecklistRow *)row:(NSString *)t detail:(NSString *)d section:(NSUInteger)s index:(NSUInteger)i { return [CGXChecklistRow rowWithTitle:t detail:d checked:_sel[s] == i]; }
- (void)bind {
    if (_where) {
        self.sections = [NSArray arrayWithObjects:
            [CGXChecklistSection sectionWithTitle:CGXKitL(@"Computers") rows:[NSArray arrayWithObjects:[self row:@"MacBook Pro" detail:CGXKitL(@"Connected · SSH") section:0 index:0], [self row:CGXKitL(@"Office iMac") detail:CGXKitL(@"Offline") section:0 index:1], nil]],
            [CGXChecklistSection sectionWithTitle:CGXKitL(@"Cloud") rows:[NSArray arrayWithObjects:[self row:@"shop-web" detail:@"github.com/acme/shop-web" section:0 index:2], [self row:@"shop-api" detail:@"github.com/acme/shop-api" section:0 index:3], nil]], nil];
        self.footerText = CGXKitL(@"An offline computer continues its tasks when it comes back.");
        return;
    }
    self.sections = [NSArray arrayWithObjects:
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Model") rows:[NSArray arrayWithObjects:[self row:@"GPT-5.5-Codex" detail:CGXKitL(@"For code, default") section:0 index:0], [self row:@"GPT-5.5" detail:CGXKitL(@"General, for analysis and text") section:0 index:1], [self row:@"GPT-5.5 mini" detail:CGXKitL(@"Fast and economical") section:0 index:2], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Reasoning depth") rows:[NSArray arrayWithObjects:[self row:CGXKitL(@"Low") detail:nil section:1 index:0], [self row:CGXKitL(@"Medium") detail:nil section:1 index:1], [self row:CGXKitL(@"High") detail:nil section:1 index:2], nil]],
        [CGXChecklistSection sectionWithTitle:CGXKitL(@"Speed") rows:[NSArray arrayWithObjects:[self row:CGXKitL(@"Standard") detail:nil section:2 index:0], [self row:CGXKitL(@"Fast") detail:CGXKitL(@"Answers sooner, uses the limit faster") section:2 index:1], nil]], nil];
    self.footerText = CGXKitL(@"The list comes from the account; models it does not offer are not shown.");
}
- (void)checklist:(CGXChecklistViewController *)c didSelectRow:(NSUInteger)row inSection:(NSUInteger)section {
    (void)c;
    if (_where) { _sel[0] = section * 2 + row; } else _sel[section] = row;
    [self bind];
}
@end

@interface CGXGalleryCodexPlanPage : CGXGalleryPage <CGXPlanPartViewDelegate, CGXApprovalPartViewDelegate, CGXPartViewDelegate, UIActionSheetDelegate, CGXDiffViewControllerDelegate> { CGXApprovalPartView *_net; }
@end
@implementation CGXGalleryCodexPlanPage
- (id)init { if ((self = [super init])) self.title = CGXKitL(@"Codex: plan and review"); return self; }
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_net release]; [super dealloc]; }
- (NSArray *)steps:(NSUInteger)done {
    NSArray *t = [NSArray arrayWithObjects:CGXKitL(@"Find where the code does this"), CGXKitL(@"Make the change and update the tests"), CGXKitL(@"Run the tests and show the diff"), nil];
    NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < t.count; i++) [a addObject:[CGXPlanStep stepWithText:[t objectAtIndex:i] done:i < done]]; return a;
}
- (CGXPlanPartView *)plan:(CGXPlanState)st done:(NSUInteger)d busy:(BOOL)b {
    CGXPlanPartView *p = [[[CGXPlanPartView alloc] initWithFrame:CGRectZero] autorelease]; p.steps = [self steps:d]; p.state = st; p.busy = b; p.planDelegate = self; p.delegate = self; return p;
}
- (void)build {
    [self addCaption:CGXKitL(@"Plan")];
    CGXPlanPartView *p = [self plan:CGXPlanProposed done:0 busy:NO]; [self addInsetView:p height:-1]; [self addSpace:10];
    CGXPlanPartView *pb = [self plan:CGXPlanProposed done:0 busy:YES]; [self addInsetView:pb height:-1]; [self addSpace:10];
    CGXPlanPartView *pr = [self plan:CGXPlanAccepted done:1 busy:NO]; [self addInsetView:pr height:-1]; [self addSpace:10];
    CGXPlanPartView *pf = [self plan:CGXPlanFinished done:3 busy:NO]; [self addInsetView:pf height:-1]; [self addSpace:10];
    [self addNote:CGXKitL(@"Without plan mode, a plan is a placeholder saved in the task.")];
    [self addCaption:CGXKitL(@"Network access")];
    [_net release]; _net = [[CGXApprovalPartView alloc] initWithFrame:CGRectZero];
    _net.title = CGXKitL(@"Codex asks for network access"); _net.target = @"registry.npmjs.org"; _net.targetGlyph = @"globe"; _net.targetTile = CGXTileBlue;
    _net.detail = CGXKitL(@"Download the updated packages"); _net.command = @"npm update fastify pg zod"; _net.allowTitle = CGXKitL(@"Allow…"); _net.approvalDelegate = self; _net.delegate = self;
    [self addInsetView:_net height:-1]; [self addSpace:10];
    CGXApprovalPartView *always = [[[CGXApprovalPartView alloc] initWithFrame:CGRectZero] autorelease];
    always.target = @"registry.npmjs.org"; always.targetGlyph = @"globe"; always.targetTile = CGXTileBlue; always.detail = CGXKitL(@"Download the updated packages");
    always.state = CGXApprovalAllowed; always.resolvedText = CGXKitL(@"Always allowed for registry.npmjs.org");
    [self addInsetView:always height:-1]; [self addSpace:10];
    [self addCaption:CGXKitL(@"External tool (MCP)")];
    CGXTaskPartView *mcp = [[[CGXTaskPartView alloc] initWithGlyph:@"apps" tile:CGXTilePurple] autorelease];
    mcp.title = @"github · create_issue"; mcp.subtitle = CGXKitL(@"title: «Reset the CSS cache when browserslist changes»");
    mcp.rows = [NSArray arrayWithObject:[CGXTaskRow stepWithText:CGXKitL(@"Created issue #212") lamp:CGXLampOK]];
    [self addInsetView:mcp height:-1]; [self addSpace:10];
    CGXTaskPartView *mcpRun = [[[CGXTaskPartView alloc] initWithGlyph:@"apps" tile:CGXTilePurple] autorelease];
    mcpRun.title = @"linear · search_issues"; mcpRun.subtitle = CGXKitL(@"query: «css build»");
    mcpRun.rows = [NSArray arrayWithObject:[CGXTaskRow stepWithText:CGXKitL(@"Running…") lamp:CGXLampBusy]];
    [self addInsetView:mcpRun height:-1]; [self addSpace:10];
    [self addNote:CGXKitL(@"A tool's access request uses the ordinary permission card with the server tile.")];
    [self addCaption:CGXKitL(@"Review")];
    CGXChangesStripView *rv = [[[CGXChangesStripView alloc] initWithFrame:CGRectZero] autorelease]; rv.review = YES; rv.reviewCount = 1;
    [rv addTarget:self action:@selector(openReview) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:rv height:38]; [self addSpace:10];
    [self addCaption:CGXKitL(@"Screens")];
    NSArray *b = [NSArray arrayWithObjects:CGXKitL(@"Diff with review notes"), CGXKitL(@"Connections"), @"SSH", CGXKitL(@"Model"), CGXKitL(@"Where to run"), nil];
    for (NSUInteger i = 0; i < b.count; i++) { CGXButton *x = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:[b objectAtIndex:i]]; x.tag = (NSInteger)i + 3; [x addTarget:self action:@selector(tapScreen:) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:x height:44]; [self addSpace:10]; }
    [self addSpace:10];
}
- (void)tapScreen:(UIButton *)b { [self openVariant:[NSNumber numberWithInt:(int)b.tag]]; }
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self relayout]; }
- (void)planPartDidAccept:(CGXPlanPartView *)p { p.busy = YES; [self performSelector:@selector(accepted:) withObject:p afterDelay:.8]; }
- (void)accepted:(CGXPlanPartView *)p { p.state = CGXPlanAccepted; NSArray *s = p.steps; [(CGXPlanStep *)[s objectAtIndex:0] setDone:YES]; p.steps = s; }
- (void)planPartDidAskToEdit:(CGXPlanPartView *)p { (void)p; CGXGalleryHUD(self.view, CGXKitL(@"Plan: write what to change")); }
- (void)approvalPartDidAllow:(CGXApprovalPartView *)a {
    (void)a;
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Access to registry.npmjs.org for this task") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Only now"), CGXKitL(@"Always for registry.npmjs.org"), nil] autorelease];
    [s showInView:self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i == s.cancelButtonIndex) return;
    _net.busy = YES; _net.resolvedText = i == 1 ? CGXKitL(@"Always allowed for registry.npmjs.org") : nil;
    [self performSelector:@selector(netAllowed) withObject:nil afterDelay:.8];
}
- (void)netAllowed { _net.state = CGXApprovalAllowed; }
- (void)approvalPartDidDeny:(CGXApprovalPartView *)a { a.state = CGXApprovalDenied; }
- (void)openReview {
    CGXDiffViewController *d = [[[CGXDiffViewController alloc] init] autorelease];
    CGXFileChange *c = [CGXFileChange changeWithPath:@"build/css.js" kind:CGXFileChangeModified added:6 removed:3]; d.title = c.fileName; d.change = c; d.fixAvailable = YES; d.delegate = self;
    CGXDiffHunk *h = [CGXDiffHunk hunkWithHeader:@"async function buildCss()" oldStart:30 newStart:30 lines:[NSArray arrayWithObjects:
        @" async function buildCss() {", @"-  const files = await glob(\"src/**/*.css\");", @"-  for (const f of files) await compile(f);",
        @"+  const files = await glob(\"src/**/*.css\");", @"+  const stale = files.filter(cache.changed);", @"+  await Promise.all(stale.map(compile));", @"+  cache.save();", @" }", nil]];
    h.comments = [NSArray arrayWithObject:[CGXDiffComment commentAfterLine:5 text:CGXKitL(@"The cache is not reset when browserslist changes: after a browser update the CSS stays old.")]];
    d.hunks = [NSArray arrayWithObject:h];
    [self.navigationController pushViewController:d animated:YES];
}
- (void)diffController:(CGXDiffViewController *)d didTapFixComment:(CGXDiffComment *)c { (void)c; CGXGalleryHUD(d.view, CGXKitL(@"Sent to the task")); }
- (void)openVariant:(NSNumber *)n {
    int v = [n intValue];
    if (v == 3) [self openReview];
    else if (v == 4) [self.navigationController pushViewController:[[[CGXGalleryCodexFormPage alloc] initSSH:NO] autorelease] animated:YES];
    else if (v == 5) [self.navigationController pushViewController:[[[CGXGalleryCodexFormPage alloc] initSSH:YES] autorelease] animated:YES];
    else if (v == 6) [self.navigationController pushViewController:[[[CGXGalleryCodexChecklistPage alloc] initWhere:NO] autorelease] animated:YES];
    else if (v == 7) [self.navigationController pushViewController:[[[CGXGalleryCodexChecklistPage alloc] initWhere:YES] autorelease] animated:YES];
}
@end

// Codex goals and settings examples (design/uxui Codex preset “full”).
//  • CGXGalleryCodexGoalPage — goal and budget (CGXGoalStripView), subagents
//    (CGXTaskPartView), hooks (CGXTimelineNoteView Meta), a chart in the result
//    (CGXChartPartView), rating (CGXRatingRowView), task menu (rename / fork / files /
//    archive), worktree choice; screens: Codex settings (profile + CGXStatsRowView,
//    permissions, answer style, lock with CGXPINViewController, report), task list with
//    «Архив» segment and swipe «В архив», project files and a file, computer snapshot
//    (CGXImageViewerController), cloud machine choice.
//    Route chatgptxkit://page/CodexGoal, old route CodexThree (open=3 settings, 4 tasks, 5 files, 6 screen,
//    7 lock, 8 permissions, 9 machine).
#import "CGXGoalStripView.h"
#import "CGXRatingRowView.h"
#import "CGXStatsRowView.h"
#import "CGXAccountHeaderView.h"
#import "CGXChartPartView.h"
#import "CGXPINViewController.h"
#import "CGXImageViewerController.h"
#import "CGXSegmentedControl.h"
#import "CGXSwipeToDelete.h"

@interface CGXGalleryCodexSettingsPage : CGXFormViewController <CGXFormDelegate, CGXPINViewControllerDelegate> { BOOL _lock; }
@end
@implementation CGXGalleryCodexSettingsPage
- (id)init { if ((self = [super init])) { self.delegate = self; self.title = CGXKitL(@"Settings"); [self bind]; } return self; }
- (void)dealloc { self.delegate = nil; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat w = self.tableView.bounds.size.width ?: 320;
    UIView *h = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 10)] autorelease];
    CGXAccountHeaderView *acc = [[[CGXAccountHeaderView alloc] initWithFrame:CGRectZero] autorelease]; acc.name = CGXKitL(@"Alexey Smirnov"); acc.email = @"alexey@example.com";
    CGFloat ah = [acc heightForWidth:w]; acc.frame = CGRectMake(0, 0, w, ah); acc.autoresizingMask = UIViewAutoresizingFlexibleWidth; [h addSubview:acc];
    CGXStatsRowView *st = [[[CGXStatsRowView alloc] initWithFrame:CGRectMake(0, ah, w, 46)] autorelease]; st.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    st.items = [NSArray arrayWithObjects:[CGXStatItem itemWithValue:@"14" caption:CGXKitL(@"tasks this week") tint:CGXStatPlain], [CGXStatItem itemWithValue:@"+2318" caption:CGXKitL(@"lines added") tint:CGXStatAdded], [CGXStatItem itemWithValue:@"−611" caption:CGXKitL(@"lines removed") tint:CGXStatRemoved], nil];
    [h addSubview:st]; h.frame = CGRectMake(0, 0, w, ah + 46);
    self.tableView.tableHeaderView = h;
}
- (void)bind {
    CGXFormRow *pol = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Permissions")]; pol.value = CGXKitL(@"In the project"); pol.glyph = @"shield"; pol.tile = CGXTileGreen; pol.disclosure = YES; pol.identifier = @"chat.codex.policy";
    CGXFormRow *sty = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Answer style")]; sty.value = CGXKitL(@"Ordinary"); sty.glyph = @"text"; sty.tile = CGXTileGray; sty.disclosure = YES; sty.identifier = @"chat.codex.style";
    CGXFormRow *lock = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXKitL(@"Passcode lock")]; lock.on = _lock; lock.identifier = @"chat.codex.lock";
    CGXFormRow *rep = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Report a problem")]; rep.identifier = @"chat.codex.report";
    CGXFormSection *w = [CGXFormSection sectionWithTitle:CGXKitL(@"Work") rows:[NSArray arrayWithObjects:pol, sty, nil]];
    CGXFormSection *l = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:lock]]; l.footer = CGXKitL(@"The passcode is asked when you open Codex. It does not lock ordinary chats.");
    CGXFormSection *r = [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:rep]]; r.footer = CGXKitL(@"The report includes the task ID. Project code and files are not sent.");
    self.sections = [NSArray arrayWithObjects:w, l, r, nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    if ([row.identifier isEqualToString:@"chat.codex.policy"]) [self.navigationController pushViewController:[[[NSClassFromString(@"CGXGalleryCodexPolicyPage") alloc] init] autorelease] animated:YES];
    else CGXGalleryHUD(self.view, row.title);
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f;
    if (!row.on) { _lock = NO; [self bind]; return; }
    CGXPINViewController *pin = [[[CGXPINViewController alloc] initWithMode:CGXPINModeSet] autorelease]; pin.title = @"Codex"; pin.message = CGXKitL(@"Codex passcode"); pin.delegate = self;
    [self presentViewController:[[[UINavigationController alloc] initWithRootViewController:pin] autorelease] animated:YES completion:nil];
}
- (BOOL)pinController:(CGXPINViewController *)c checkPIN:(NSString *)p { (void)c; (void)p; return YES; }
- (void)pinController:(CGXPINViewController *)c didSetPIN:(NSString *)p { (void)p; _lock = YES; [self bind]; [c dismissViewControllerAnimated:YES completion:nil]; }
- (void)pinControllerDidCancel:(CGXPINViewController *)c { [self bind]; [c dismissViewControllerAnimated:YES completion:nil]; }
@end

@interface CGXGalleryCodexPolicyPage : CGXChecklistViewController <CGXChecklistDelegate> { NSUInteger _sel; }
@end
@implementation CGXGalleryCodexPolicyPage
- (id)init { if ((self = [super init])) { _sel = 1; self.delegate = self; self.title = CGXKitL(@"Permissions"); [self bind]; } return self; }
- (void)dealloc { self.delegate = nil; [super dealloc]; }
- (void)bind {
    NSArray *t = [NSArray arrayWithObjects:CGXKitL(@"Always ask"), CGXKitL(@"Free inside the project"), CGXKitL(@"Full access"), nil];
    NSArray *d = [NSArray arrayWithObjects:CGXKitL(@"Before every command"), CGXKitL(@"Network and outside — ask"), CGXKitL(@"Only on a separate machine"), nil];
    self.footerText = [[NSArray arrayWithObjects:CGXKitL(@"Codex asks before every command and change."), CGXKitL(@"Reading, edits and commands in the project folder go without questions. Network and anything outside the project ask first."), CGXKitL(@"Codex never asks. Use only on a separate machine."), nil] objectAtIndex:_sel];
    NSMutableArray *rows = [NSMutableArray array]; for (NSUInteger i = 0; i < t.count; i++) [rows addObject:[CGXChecklistRow rowWithTitle:[t objectAtIndex:i] detail:[d objectAtIndex:i] checked:i == _sel]];
    self.sections = [NSArray arrayWithObject:[CGXChecklistSection sectionWithTitle:CGXKitL(@"Commands") rows:rows]];
}
- (void)checklist:(CGXChecklistViewController *)c didSelectRow:(NSUInteger)row inSection:(NSUInteger)s { (void)c; (void)s; _sel = row; [self bind]; }
@end

@interface CGXGalleryCodexTasksPage : CGXFormViewController <CGXFormDelegate, CGXSwipeToDeleteDelegate> { CGXSwipeToDelete *_swipe; CGXSegmentedControl *_seg; NSMutableArray *_archived; }
@end
@implementation CGXGalleryCodexTasksPage
- (id)init { if ((self = [super init])) { self.delegate = self; self.title = CGXKitL(@"Codex tasks"); _archived = [[NSMutableArray alloc] initWithObjects:CGXKitL(@"Rename the auth module"), nil]; } return self; }
- (void)dealloc { [_swipe detach]; [_swipe release]; [_seg release]; [_archived release]; self.delegate = nil; [super dealloc]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    _seg = [[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Active"), CGXKitL(@"Done"), CGXKitL(@"Archive (tab)"), nil] style:CGXSegmentedLight];
    _seg.selectedSegmentIndex = 1; [_seg addTarget:self action:@selector(bind) forControlEvents:UIControlEventValueChanged];
    CGFloat w = self.tableView.bounds.size.width ?: 320; UIView *h = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 50)] autorelease]; _seg.frame = CGRectMake(9, 12, w - 18, 30); _seg.autoresizingMask = UIViewAutoresizingFlexibleWidth; [h addSubview:_seg]; self.tableView.tableHeaderView = h;
    _swipe = [[CGXSwipeToDelete alloc] initWithTableView:self.tableView]; _swipe.title = CGXKitL(@"Archive (action)"); _swipe.delegate = self;
    [self bind];
}
- (void)bind {
    if (!_seg) return;
    NSMutableArray *rows = [NSMutableArray array];
    NSArray *src = _seg.selectedSegmentIndex == 2 ? _archived : (_seg.selectedSegmentIndex == 1 ? [NSArray arrayWithObjects:CGXKitL(@"Speed up the CSS build"), CGXKitL(@"Tests for the date parser"), nil] : [NSArray arrayWithObject:CGXKitL(@"Update dependencies")]);
    for (NSString *t in src) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.subtitle = @"shop-web"; r.showsLamp = YES; r.lamp = _seg.selectedSegmentIndex == 0 ? CGXLampBusy : CGXLampOK; r.disclosure = YES; [rows addObject:r]; }
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    s.footer = _seg.selectedSegmentIndex == 2 ? CGXKitL(@"Archived tasks keep their history; «Restore» in the task menu.") : CGXKitL(@"Swipe a task left to archive it; hold it for the menu.");
    [_swipe hideAnimated:NO];
    self.sections = [NSArray arrayWithObject:s];
}
- (void)swipeToDelete:(CGXSwipeToDelete *)s deleteRowAtIndexPath:(NSIndexPath *)ip {
    (void)s; CGXFormRow *r = [[[self.sections objectAtIndex:0] rows] objectAtIndex:(NSUInteger)ip.row];
    [_archived addObject:r.title]; CGXGalleryHUD(self.view, CGXKitL(@"Archived")); [self bind];
}
- (BOOL)swipeToDelete:(CGXSwipeToDelete *)s canDeleteRowAtIndexPath:(NSIndexPath *)ip { (void)s; (void)ip; return _seg.selectedSegmentIndex != 2; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row { (void)f; CGXGalleryHUD(self.view, row.title); }
@end

@interface CGXGalleryCodexFilesPage : CGXFormViewController <CGXFormDelegate> { NSString *_dir; }
- (id)initWithDirectory:(NSString *)dir;
@end
@implementation CGXGalleryCodexFilesPage
// The gallery route opens pages with -init.
- (id)init { return [self initWithDirectory:@""]; }
- (id)initWithDirectory:(NSString *)dir {
    if ((self = [super init])) {
        _dir = [dir copy]; self.delegate = self; self.title = dir.length ? [dir lastPathComponent] : @"shop-web";
        NSDictionary *tree = [NSDictionary dictionaryWithObjectsAndKeys:[NSArray arrayWithObjects:@"src/", @"build/", @"package.json", @"README.md", nil], @"", [NSArray arrayWithObjects:@"auth/", @"routes/", @"index.js", nil], @"src", [NSArray arrayWithObjects:@"link.js", @"link.test.js", nil], @"src/auth", [NSArray arrayWithObjects:@"css.js", @"cache.js", nil], @"build", nil];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *n in [tree objectForKey:_dir] ? [tree objectForKey:_dir] : [NSArray arrayWithObject:@"index.js"]) {
            BOOL d = [n hasSuffix:@"/"];
            CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:d ? [n substringToIndex:n.length - 1] : n]; r.glyph = d ? @"folder" : @"file"; r.tile = d ? CGXTileBlue : CGXTileGray; r.disclosure = YES; r.userInfo = [NSNumber numberWithBool:d]; [rows addObject:r];
        }
        self.sections = [NSArray arrayWithObject:[CGXFormSection sectionWithTitle:[@"~/src/shop-web/" stringByAppendingString:_dir] rows:rows]];
    }
    return self;
}
- (void)dealloc { [_dir release]; self.delegate = nil; [super dealloc]; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    NSString *p = _dir.length ? [_dir stringByAppendingPathComponent:row.title] : row.title;
    if ([row.userInfo boolValue]) { [self.navigationController pushViewController:[[[CGXGalleryCodexFilesPage alloc] initWithDirectory:p] autorelease] animated:YES]; return; }
    CGXGalleryPage *v = [[[NSClassFromString(@"CGXGalleryCodexFileViewPage") alloc] init] autorelease]; v.title = row.title;
    [self.navigationController pushViewController:v animated:YES];
}
@end

@interface CGXGalleryCodexFileViewPage : CGXGalleryPage @end
@implementation CGXGalleryCodexFileViewPage
- (void)build {
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Mention") style:UIBarButtonItemStyleBordered target:self action:@selector(mention)] autorelease];
    CGXCodeBlockView *c = [[[CGXCodeBlockView alloc] initWithCode:@"export function verifyLink(token) {\n  const data = jwt.verify(token, SECRET, {\n    algorithms: [\"HS256\"],\n    clockTolerance: 30\n  });\n  return findUser(data.sub);\n}" language:@"javascript"] autorelease];
    c.copyEnabled = YES; [self addSpace:8]; [self addInsetView:c height:[c heightForWidth:300]];
    [self addNote:CGXKitL(@"«Mention» adds the file to the task's next message.")];
}
- (void)mention { CGXGalleryHUD(self.view, CGXKitL(@"File mentioned")); }
@end

@interface CGXGalleryCodexGoalPage : CGXGalleryPage <CGXRatingRowViewDelegate, UIActionSheetDelegate, UIAlertViewDelegate, CGXPartViewDelegate> { CGXRatingRowView *_rate; }
@end
@implementation CGXGalleryCodexGoalPage
- (id)init { if ((self = [super init])) self.title = CGXKitL(@"Codex: goals and settings"); return self; }
- (void)dealloc { _rate.delegate = nil; [_rate release]; [super dealloc]; }
- (CGXGoalStripView *)goal:(CGFloat)used { CGXGoalStripView *g = [[[CGXGoalStripView alloc] initWithFrame:CGRectZero] autorelease]; g.goal = CGXKitL(@"CSS build faster than 2 s"); g.budgetUsed = used; return g; }
- (CGXTimelineNoteView *)hook:(NSString *)t lamp:(CGXLampState)l { CGXTimelineNoteView *h = [[[CGXTimelineNoteView alloc] initWithStyle:CGXTimelineNoteMeta] autorelease]; h.lamp = l; h.text = t; return h; }
- (void)build {
    [self addCaption:CGXKitL(@"Goal and budget")];
    [self addInsetView:[self goal:.35] height:-1]; [self addSpace:8];
    [self addInsetView:[self goal:.92] height:-1]; [self addSpace:8];
    [self addInsetView:[self goal:1] height:-1]; [self addSpace:6];
    [self addCaption:CGXKitL(@"Subagents")];
    CGXTaskPartView *sub = [[[CGXTaskPartView alloc] initWithGlyph:@"person" tile:CGXTileTeal] autorelease]; sub.title = CGXKitL(@"Subagents · 3"); sub.subtitle = CGXKitL(@"Working on parts of the task");
    sub.rows = [NSArray arrayWithObjects:[CGXTaskRow stepWithText:CGXKitL(@"Build timing — 9.1 s → 1.6 s") lamp:CGXLampOK], [CGXTaskRow stepWithText:CGXKitL(@"CSS comparison — identical") lamp:CGXLampOK], [CGXTaskRow stepWithText:CGXKitL(@"Browser check — running") lamp:CGXLampBusy], nil];
    [self addInsetView:sub height:-1]; [self addSpace:6];
    [self addCaption:CGXKitL(@"Hooks")];
    [self addInsetView:[self hook:CGXKitL(@"hook pre-run · working copy check · passed · 0.4 s") lamp:CGXLampOK] height:-1];
    [self addInsetView:[self hook:CGXKitL(@"hook post-run · linter · stopped the task: 2 flake8 errors · 1.2 s") lamp:CGXLampError] height:-1]; [self addSpace:6];
    [self addCaption:CGXKitL(@"Result with a chart")];
    CGXChartPartView *ch = [[[CGXChartPartView alloc] initWithFrame:CGRectZero] autorelease]; ch.title = CGXKitL(@"Build time, s");
    ch.values = [NSArray arrayWithObjects:[NSArray arrayWithObjects:CGXKitL(@"before"), [NSNumber numberWithDouble:9.1], nil], [NSArray arrayWithObjects:CGXKitL(@"after"), [NSNumber numberWithDouble:1.6], nil], nil];
    ch.delegate = self; [self addInsetView:ch height:-1]; [self addSpace:6];
    [self addCaption:CGXKitL(@"Rating")];
    [_rate release]; _rate = [[CGXRatingRowView alloc] initWithFrame:CGRectZero]; _rate.delegate = self; [self addInsetView:_rate height:36];
    [self addCaption:CGXKitL(@"Task actions")];
    NSArray *b = [NSArray arrayWithObjects:CGXKitL(@"Task menu"), CGXKitL(@"Branch for a new task"), CGXKitL(@"Codex settings"), CGXKitL(@"Tasks and archive"), CGXKitL(@"Project files"), CGXKitL(@"Computer screen"), CGXKitL(@"Codex passcode"), CGXKitL(@"Cloud machine"), nil];
    int tags[] = {1, 2, 3, 4, 5, 6, 7, 9};
    for (NSUInteger i = 0; i < b.count; i++) { CGXButton *x = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:[b objectAtIndex:i]]; x.tag = tags[i]; [x addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:x height:44]; [self addSpace:10]; }
    [self addNote:CGXKitL(@"Attachments and dictation use the chat's «+» sheet and CGXDictationView in the task composer.")];
    [self addSpace:10];
}
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self relayout]; }
- (void)ratingRow:(CGXRatingRowView *)row didRate:(NSInteger)r { row.rating = r; CGXGalleryHUD(self.view, r > 0 ? CGXKitL(@"Thanks") : CGXKitL(@"Report a problem")); }
- (void)tap:(UIButton *)b {
    if (b.tag == 1) { UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Speed up the CSS build") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Rename"), CGXKitL(@"Fork"), CGXKitL(@"Project files"), CGXKitL(@"Archive (action)"), nil] autorelease]; s.tag = 1; [s showInView:self.view]; return; }
    if (b.tag == 2) { UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Where to make the changes") delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"New branch in a separate worktree"), CGXKitL(@"Current branch main"), nil] autorelease]; s.tag = 2; [s showInView:self.view]; return; }
    [self openVariant:[NSNumber numberWithInt:(int)b.tag]];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (i == s.cancelButtonIndex) return;
    if (s.tag == 1 && i == 0) { UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Task name") message:nil delegate:self cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Save"), nil] autorelease]; a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = CGXKitL(@"Speed up the CSS build"); [a show]; return; }
    if (s.tag == 1 && i == 2) { [self openVariant:[NSNumber numberWithInt:5]]; return; }
    CGXGalleryHUD(self.view, [s buttonTitleAtIndex:i]);
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i != a.cancelButtonIndex) CGXGalleryHUD(self.view, CGXKitL(@"Renamed")); }
- (UIImage *)screenImage {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(480, 300), YES, 1);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, 480, 300), [NSArray arrayWithObjects:CGXHex(0x4c7fa8), CGXHex(0x9cc0d8), nil], nil);
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .75).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, 480, 16));
    CGContextSetFillColorWithColor(ctx, CGXHex(0x1b2b24).CGColor); CGContextFillRect(ctx, CGRectMake(40, 50, 380, 200));
    CGContextSetFillColorWithColor(ctx, CGXHex(0x9fe0a9).CGColor);
    [@"$ codex resume\n> Speed up the CSS build\n  npm run css  1.6s" drawInRect:CGRectMake(52, 62, 360, 180) withFont:[UIFont fontWithName:@"Courier" size:14]];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext(); return img;
}
- (void)openVariant:(NSNumber *)n {
    int v = [n intValue]; UIViewController *vc = nil;
    if (v == 3) vc = [[[CGXGalleryCodexSettingsPage alloc] init] autorelease];
    else if (v == 4) vc = [[[CGXGalleryCodexTasksPage alloc] init] autorelease];
    else if (v == 5) vc = [[[CGXGalleryCodexFilesPage alloc] initWithDirectory:@""] autorelease];
    else if (v == 8) vc = [[[CGXGalleryCodexPolicyPage alloc] init] autorelease];
    else if (v == 9) { CGXChecklistViewController *c = [[[CGXChecklistViewController alloc] init] autorelease]; c.title = CGXKitL(@"Computer");
        c.sections = [NSArray arrayWithObject:[CGXChecklistSection sectionWithTitle:@"shop-web" rows:[NSArray arrayWithObjects:[CGXChecklistRow rowWithTitle:CGXKitL(@"Standard") detail:CGXKitL(@"4 cores") checked:YES], [CGXChecklistRow rowWithTitle:CGXKitL(@"Large") detail:CGXKitL(@"16 cores") checked:NO], nil]]]; vc = c; }
    else if (v == 6) { [self presentViewController:[CGXImageViewerController navigationControllerWithImage:[self screenImage] caption:CGXKitL(@"MacBook Pro · snapshot") delegate:nil] animated:YES completion:nil]; return; }
    else if (v == 7) { CGXPINViewController *p = [[[CGXPINViewController alloc] initWithMode:CGXPINModeUnlock] autorelease]; p.titleText = CGXKitL(@"Codex passcode"); p.title = @"Codex"; [self presentViewController:[[[UINavigationController alloc] initWithRootViewController:p] autorelease] animated:YES completion:nil]; return; }
    if (vc) [self.navigationController pushViewController:vc animated:YES];
}
@end
