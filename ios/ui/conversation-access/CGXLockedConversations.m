// Locked conversations use an in-memory access grant tied to the current account.
// PINs are bound to one operation by the trusted host. Protected content is read-only,
// and reconciliation checks the result of a write using its original operation ID.
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXMutationFeedback.h"
#import "../../api/CGXAPISchema.h"
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "CGXLockedConversations.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXPINViewController.h"
#import "CGXReportViewController.h"
#import "CGXSourcesSheet.h"
#import "CGXGlyph.h"
#import "CGXHUD.h"

static NSString *ResetText(NSString *reset) {
    return [reset isEqual:@"in_progress"] ? CGXL(@"The PIN is being reset: locked chats are being deleted. Check again later.")
         : [reset isEqual:@"failed"] ? CGXL(@"The last PIN reset did not finish. Locked chats may still exist.")
         : CGXL(@"The state of the PIN reset is unknown. Check again later.");
}

#pragma mark - Read-only conversation

@interface CGXLockedConversationController : UIViewController <CGXChatModelDelegate, CGXReportViewControllerDelegate> {
    CGXAPICore *_core; NSString *_projectId, *_conversationId, *_chatTitle; CGXScopedOperation *_read, *_memory;
    CGXReportViewController *_report; CGXFormViewController *_state; BOOL _started;
}
- (id)initWithCore:(CGXAPICore *)core project:(NSString *)projectId conversation:(NSString *)conversationId title:(NSString *)title;
@property (nonatomic, copy) void (^unlocked)(void);
- (void)wipe;
@end

@implementation CGXLockedConversationController
@synthesize unlocked = _unlocked;
- (id)initWithCore:(CGXAPICore *)core project:(NSString *)p conversation:(NSString *)c title:(NSString *)t {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _core = [core retain]; _projectId = [p copy]; _conversationId = [c copy]; _chatTitle = [t copy]; self.title = CGXL(@"Locked chat");
        _read = [[CGXScopedOperation alloc] initWithCore:core]; _read.delegate = self; _memory = [[CGXScopedOperation alloc] initWithCore:core]; _memory.delegate = self;
    }
    return self;
}
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:UIScreen.mainScreen.applicationFrame] autorelease]; v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.view = v;
    _state = [[CGXFormViewController alloc] init]; _state.tableView.accessibilityIdentifier = @"chat.locked.chat"; [self embed:_state];
}
- (void)embed:(UIViewController *)c {
    for (UIViewController *o in [[self.childViewControllers copy] autorelease]) { [o willMoveToParentViewController:nil]; [o.view removeFromSuperview]; [o removeFromParentViewController]; }
    [self addChildViewController:c]; c.view.frame = self.view.bounds; c.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [self.view addSubview:c.view]; [c didMoveToParentViewController:self];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_started) { _started = YES; [self load]; } }
- (void)load { [_read perform:@"locked.conversations.get" parameters:@{@"projectId": _projectId, @"conversationId": _conversationId}]; [self renderState]; }
- (void)renderState {
    NSMutableArray *rows = [NSMutableArray array];
    if (_read.busy || (!_read.error && !_read.result)) [rows addObject:[CGXFormRow rowWithKind:CGXFormRowNote title:CGXL(@"Loading…")]];
    else if (_read.error) {
        [rows addObject:[CGXFormRow rowWithKind:CGXFormRowNote title:CGXOperationErrorText(_read.error)]];
        if (CGXCanRetryRead(_read.error)) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Read again")]; r.identifier = @"chat.locked.chat.retry"; r.userInfo = @"retry"; [rows addObject:r]; _state.delegate = (id)self; }
    } else [rows addObject:[CGXFormRow rowWithKind:CGXFormRowNote title:CGXL(@"This chat arrived in an unknown format.")]];
    _state.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row { (void)f; if ([row.userInfo isEqual:@"retry"]) [self load]; }
- (void)showConversation:(NSDictionary *)c {
    NSDictionary *t = CGXLockedTranscript(c); NSUInteger n = [t[@"messages"] unsignedIntegerValue];
    NSString *md = [t[@"markdown"] length] ? t[@"markdown"] : [NSString stringWithFormat:@"_%@_", CGXL(@"This chat has no messages.")];
    if (!_report) { _report = [[CGXReportViewController alloc] initWithTitle:CGXText(c[@"title"], _chatTitle) markdown:md]; _report.delegate = self; }
    else { _report.reportTitle = CGXText(c[@"title"], _chatTitle); _report.markdown = md; }
    _report.savePDFAvailable = NO; _report.shareAvailable = NO; // protected content is never exported or shared from here
    NSMutableArray *sources = [NSMutableArray array];
    for (NSDictionary *s in t[@"sources"]) { NSURL *u = [NSURL URLWithString:s[@"url"]]; if (u) [sources addObject:[CGXSourceItem sourceWithTitle:s[@"title"] host:s[@"host"] URL:u]]; }
    _report.sources = sources;
    [self renderMeta:n];
    [self embed:_report];
    if (CGXAccountFeatureAvailable(_core, @"locked.conversations.unlock")) {
        UIBarButtonItem *b = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:@"more" size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:self action:@selector(actions)] autorelease];
        b.accessibilityLabel = CGXL(@"Chat actions"); self.navigationItem.rightBarButtonItem = b; // target: this viewer, alive as long as its bar
    }
    if (CGXAccountFeatureAvailable(_core, @"locked.memory") && !_memory.result && !_memory.busy) [_memory perform:@"locked.memory" parameters:@{@"projectId": _projectId, @"conversationId": _conversationId}];
}
- (void)renderMeta:(NSUInteger)n {
    NSString *meta = [NSString stringWithFormat:CGXL(@"Locked chat · read only · %lu messages"), (unsigned long)n];
    NSDictionary *m = _memory.result;
    if (!_memory.error && [m[@"locked"] isEqual:@YES] && [m[@"newMessagesContributeToMemory"] isEqual:@NO] && [m[@"projectId"] isEqual:_projectId])
        meta = [meta stringByAppendingFormat:@" · %@", CGXL(@"not added to memory")];
    _report.meta = meta;
}
- (void)chatModelDidChange:(id)m {
    if (!self.navigationController && !self.parentViewController) return;
    if (m == _read && !_read.busy) {
        NSDictionary *c = _read.result;
        if (!_read.error && [c[@"id"] isEqual:_conversationId] && [c[@"messages"] isKindOfClass:NSArray.class]) [self showConversation:c];
        else { if (_read.error && [_read.error.userInfo[@"code"] isEqual:@"access_denied"]) { [self.navigationController popViewControllerAnimated:YES]; return; } [self embed:_state]; [self renderState]; }
        return;
    }
    if (m == _memory && !_memory.busy && _report) [self renderMeta:[CGXLockedTranscript(_read.result)[@"messages"] unsignedIntegerValue]];
}
- (void)report:(CGXReportViewController *)r didSelectSource:(CGXSourceItem *)s { (void)r; NSString *sch = s.URL.scheme.lowercaseString; if ([sch isEqual:@"https"] || [sch isEqual:@"http"]) [UIApplication.sharedApplication openURL:s.URL]; }
- (void)actions {
    if (!CGXAccountFeatureAvailable(_core, @"locked.conversations.unlock")) return;
    void (^done)(void) = [[_unlocked copy] autorelease]; UINavigationController *nc = self.navigationController; NSString *cid = _conversationId, *pid = _projectId; CGXAPICore *core = _core; UIViewController *me = self;
    CGXShowActionSheet(self.view.window ?: self.view, CGXL(@"Remove protection? The chat returns to the chat list and search, and follows your usual memory settings again."), @[CGXL(@"Remove protection")], nil, ^(NSInteger n, NSString *t) {
        (void)t; if (n != 0) return;
        CGXRunMutationWithFeedback(nc.view.window, core, @"locked.conversations.unlock", @{@"projectId": pid, @"conversationId": cid}, [@"locked.conversations.unlock:" stringByAppendingString:cid], @"locked.reconcile", CGXL(@"The chat is back in the list."),
                         ^(NSDictionary *r) { (void)r; if (done) done(); if (nc.topViewController == me) [nc popViewControllerAnimated:YES]; });
    });
}
- (void)wipe { [_read cancel]; [_read reset]; [_memory cancel]; [_memory reset]; _report.markdown = @""; _report.sources = @[]; } // protected text leaves memory with the screen
- (void)dealloc {
    _read.delegate = nil; _memory.delegate = nil; [_read cancel]; [_memory cancel]; _report.delegate = nil; _state.delegate = nil;
    [_read release]; [_memory release]; [_report release]; [_state release]; [_core release]; [_projectId release]; [_conversationId release]; [_chatTitle release]; [_unlocked release]; [super dealloc];
}
@end

#pragma mark - PIN flow (status → keypad → grant) shared by the list, lock and settings

typedef enum { CGXLockedPurposeList = 0, CGXLockedPurposeLock, CGXLockedPurposeSettings } CGXLockedPurpose;

@interface CGXLockedConversationsController : UIViewController <CGXPINViewControllerDelegate, CGXFormDelegate, CGXChatModelDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXLockedPurpose _purpose; NSString *_target, *_targetTitle;
    CGXScopedOperation *_status, *_verify; CGXJournaledMutation *_pinWrite; CGXOperationPager *_list;
    CGXFormViewController *_form; CGXPINViewController *_pin; UIViewController *_shown;
    NSString *_phase, *_projectId, *_currentPIN, *_resetAuthorization, *_notice; BOOL _started, _wrongPIN, _lockDone; NSUInteger _life;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav purpose:(CGXLockedPurpose)purpose target:(NSString *)conversationId title:(NSString *)title;
@end

@implementation CGXLockedConversationsController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav purpose:(CGXLockedPurpose)purpose target:(NSString *)cid title:(NSString *)title {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _core = [core retain]; _nav = nav; _purpose = purpose; _target = [cid copy]; _targetTitle = [title copy];
        self.title = purpose == CGXLockedPurposeLock ? CGXL(@"Lock chat") : CGXL(@"Locked chats");
        _status = [[CGXScopedOperation alloc] initWithCore:core]; _status.delegate = self;
        _verify = [[CGXScopedOperation alloc] initWithCore:core]; _verify.delegate = self;
        _phase = [@"status" retain];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(background:) name:UIApplicationDidEnterBackgroundNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(foreground:) name:UIApplicationWillEnterForegroundNotification object:nil];
    }
    return self;
}
- (void)foreground:(NSNotification *)n { (void)n; if (!_started && self.view.window) { _started = YES; [self readStatus]; } } // the status read again after the background wiped the grant
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.view = v;
    _form = [[CGXFormViewController alloc] init]; _form.delegate = self; _form.tableView.accessibilityIdentifier = _purpose == CGXLockedPurposeSettings ? @"chat.locked_settings.table" : @"chat.locked.table";
    [self show:_form];
}
- (void)show:(UIViewController *)c {
    if (_shown == c) return;
    if (_shown) { [_shown willMoveToParentViewController:nil]; [_shown.view removeFromSuperview]; [_shown removeFromParentViewController]; }
    _shown = c; [self addChildViewController:c]; c.view.frame = self.view.bounds;
    c.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:c.view]; [c didMoveToParentViewController:self];
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_started) { _started = YES; [self readStatus]; } [self render]; }
- (void)setPhase:(NSString *)p { [_phase release]; _phase = [p copy]; }
- (void)setNotice:(NSString *)n { [_notice release]; _notice = [n copy]; }
- (UIView *)hud { return self.view.window ?: self.view; }

#pragma mark Server status

- (void)readStatus { [self setPhase:@"status"]; [self show:_form]; [_status perform:@"locked.status" parameters:@{}]; [self render]; }
- (NSDictionary *)statusResult { return [_status.result isKindOfClass:NSDictionary.class] ? _status.result : nil; }
- (void)statusArrived {
    NSDictionary *s = [self statusResult]; if (!s) { [self render]; return; }
    BOOL hasPIN = [s[@"hasPIN"] isEqual:@YES]; NSString *reset = CGXText(s[@"resetStatus"], nil);
    NSUInteger wait = [s[@"retryAfterSeconds"] isKindOfClass:NSNumber.class] ? [s[@"retryAfterSeconds"] unsignedIntegerValue] : 0;
    if (_purpose == CGXLockedPurposeSettings || reset || !hasPIN) { [self setPhase:@"info"]; [self show:_form]; [self render]; return; }
    [self setPhase:@"pin"]; [self showPIN:CGXPINModeUnlock title:nil];
    if (wait) [_pin lockForSeconds:wait]; // the server's lockout, never a counted guess (privacy.locked_retry_limits)
    else if (_wrongPIN) [_pin showError:CGXL(@"Wrong PIN")];
    _wrongPIN = NO;
}
- (void)showPIN:(CGXPINMode)mode title:(NSString *)title {
    if (!_pin || _pin.mode != mode) { _pin.delegate = nil; [_pin release]; _pin = [[CGXPINViewController alloc] initWithMode:mode]; _pin.delegate = self; _pin.showsCancel = NO; }
    _pin.titleText = title;
    _pin.message = [_phase isEqual:@"change-current"] ? CGXL(@"Enter your current PIN.") : [_phase isEqual:@"change-new"] ? CGXL(@"Choose a new PIN.")
                 : _purpose == CGXLockedPurposeLock ? [NSString stringWithFormat:CGXL(@"Enter your PIN to lock «%@»."), CGXText(_targetTitle, CGXL(@"this chat"))]
                 : mode == CGXPINModeUnlock ? CGXL(@"Locked chats are hidden from the chat list and search.") : nil;
    [_pin reset]; [self show:_pin];
}

#pragma mark Keypad → trusted host → one operation

- (BOOL)bind:(NSDictionary *)secrets op:(NSString *)op error:(NSError **)e {
    id<CGXAccountFeatureHost> host = CGXCurrentAccountFeatureHost();
    if (!host) { if (e) *e = CGXAPIError(@"capability_unverified", @"none"); return NO; }
    return [host chatBindLockedSecrets:secrets operationId:op error:e];
}
- (BOOL)pinController:(CGXPINViewController *)c checkPIN:(NSString *)pin {
    if ([_phase isEqual:@"change-current"]) { // kept in memory only until the new PIN is chosen
        [_currentPIN release]; _currentPIN = [pin copy]; [self setPhase:@"change-new"]; [self showPIN:CGXPINModeSet title:nil]; return YES;
    }
    NSString *op = CGXNewOperationID(); NSError *e = nil;
    if (![self bind:@{@"pin": pin} op:op error:&e]) { [c showError:CGXOperationErrorText(e)]; return YES; }
    c.checking = YES;
    if (![_verify perform:@"locked.pin.verify" parameters:@{@"operationId": op}]) [c showError:CGXL(@"This function is not available in this build.")];
    return YES; // the service answers; -verifyArrived ends "Checking…"
}
- (void)pinController:(CGXPINViewController *)c didSetPIN:(NSString *)pin {
    BOOL change = [_phase isEqual:@"change-new"]; NSString *op = CGXNewOperationID(); NSError *e = nil;
    NSString *write = change ? @"locked.pin.change" : @"locked.pin.create";
    if (CGXIntentIsUnresolved([write stringByAppendingString:@":account"]) || [_pinWrite.phase isEqual:@"uncertain"]) { // never bind or send again while an earlier attempt is unknown
        [_currentPIN release]; _currentPIN = nil; [self setNotice:CGXL(@"An earlier attempt has an unknown result. It is not sent again; check it first.")]; [self show:_form]; [self setPhase:@"info"]; [self render]; return;
    }
    NSDictionary *secrets = change ? @{@"current_pin": _currentPIN ?: @"", @"new_pin": pin} : @{@"pin": pin, @"pin_confirmation": pin};
    [_currentPIN release]; _currentPIN = nil; // the host holds it for this one operation now
    if (![self bind:secrets op:op error:&e]) { [c showError:CGXOperationErrorText(e)]; return; }
    c.checking = YES;
    if (!_pinWrite) { _pinWrite = [[CGXJournaledMutation alloc] initWithCore:_core reconcile:@"locked.reconcile"]; _pinWrite.delegate = self; }
    // The secrets are bound to exactly this operation ID, so the write runs with it (6A journals it, sends once, never replays).
    if (![_pinWrite perform:write parameters:@{} intent:[write stringByAppendingString:@":account"] operationId:op]) { c.checking = NO; [self pinWriteEnded]; }
}
- (void)pinWriteEnded {
    NSString *p = _pinWrite.phase; if ([p isEqual:@"running"] || [p isEqual:@"reconciling"]) return;
    _pin.checking = NO; BOOL change = [_pinWrite.operation isEqual:@"locked.pin.change"];
    if ([p isEqual:@"done"] && [_pinWrite.receipt[@"operationId"] isEqual:_pinWrite.operationId] && _pinWrite.receipt[@"completed"]) { // a read-only reconcile answered
        [self setNotice:[_pinWrite.receipt[@"completed"] isEqual:@YES] ? (change ? CGXL(@"The PIN was changed.") : CGXL(@"The PIN was created.")) : CGXL(@"The result is still unknown. Nothing was sent again.")]; [self readStatus]; return;
    }
    if ([p isEqual:@"done"]) {
        CGXSay([self hud], change ? CGXL(@"The PIN was changed.") : CGXL(@"The PIN was created."));
        NSDictionary *st = [_pinWrite.receipt[@"status"] isKindOfClass:NSDictionary.class] ? _pinWrite.receipt[@"status"] : nil;
        if (!change && [_pinWrite.receipt[@"accessGranted"] isEqual:@YES] && CGXText(st[@"projectId"], nil) && _purpose != CGXLockedPurposeSettings) { [self granted:st[@"projectId"]]; return; }
    } else if ([p isEqual:@"uncertain"]) [self setNotice:CGXL(@"The result is unknown. It is not sent again; the PIN state below is read from the service.")]; // «Check» (locked.reconcile) is offered below
    else [self setNotice:_pinWrite.error ? CGXOperationErrorText(_pinWrite.error) : CGXL(@"The PIN was not changed.")];
    [self readStatus]; // whatever happened, the server status says whether a PIN exists now (read-only)
}
- (void)verifyArrived {
    if (_verify.busy) return;
    if (!_verify.error && [_verify.result[@"accessGranted"] isEqual:@YES]) {
        NSDictionary *st = [_verify.result[@"status"] isKindOfClass:NSDictionary.class] ? _verify.result[@"status"] : nil;
        NSString *project = CGXText(st[@"projectId"], CGXText([self statusResult][@"projectId"], nil));
        if (!project) { [_pin showError:CGXL(@"This action is not possible in the current state.")]; return; }
        _pin.checking = NO; [self granted:project]; return;
    }
    NSString *code = _verify.error.userInfo[@"code"];
    if ([code isEqual:@"access_denied"] || [code isEqual:@"rate_limited"] || (!_verify.error && [_verify.result[@"accessGranted"] isEqual:@NO])) { _wrongPIN = ![code isEqual:@"rate_limited"]; [_status perform:@"locked.status" parameters:@{}]; return; }
    [_pin showError:_verify.error ? CGXOperationErrorText(_verify.error) : CGXL(@"This action is not possible in the current state.")];
}
- (void)granted:(NSString *)project {
    if (!project) return;
    [_projectId release]; _projectId = [project copy];
    if (_purpose == CGXLockedPurposeLock) { [self setPhase:@"lock"]; [self show:_form]; [self render]; [self confirmLock]; return; }
    [self setPhase:@"list"]; [self show:_form];
    _list.delegate = nil; [_list release]; _list = [[CGXOperationPager alloc] initWithCore:_core operation:@"locked.conversations.list" parameters:@{@"projectId": project, @"limit": @20} tokenKey:@"cursor" nextKey:@"nextCursor" idKey:@"id"];
    _list.delegate = self; [_list reload]; [self render];
}

#pragma mark Lock a regular chat (locked.conversations.lock)

- (void)confirmLock {
    if (!_projectId || !_target || _lockDone) return;
    NSString *pid = [[_projectId copy] autorelease], *cid = [[_target copy] autorelease]; id<CGXChatNavigator> nav = _nav; UINavigationController *nc = self.navigationController;
    CGXShowActionSheet([self hud], [NSString stringWithFormat:CGXL(@"Lock «%@»? It moves to Locked chats, is hidden from the chat list and search, and new messages in it are not added to memory."), CGXText(_targetTitle, CGXL(@"this chat"))],
                      @[CGXL(@"Lock chat")], nil, ^(NSInteger n, NSString *t) {
        (void)t; if (n != 0) { [self render]; return; }
        CGXRunMutationWithFeedback(nc.view.window, _core, @"locked.conversations.lock", @{@"projectId": pid, @"conversationId": cid}, [@"locked.conversations.lock:" stringByAppendingString:cid], @"locked.reconcile", CGXL(@"The chat is locked."), ^(NSDictionary *r) {
            (void)r; _lockDone = YES; [nav chatConversation:cid changed:@"locked"]; NSUInteger at = [nc.viewControllers indexOfObject:self]; if (at != NSNotFound && at > 0) [nc popToViewController:nc.viewControllers[at - 1] animated:YES];
        });
    });
}

#pragma mark PIN reset (challenge → first-party reauthentication → reset)

- (BOOL)resetAvailable { id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost(); return [CGXPINResetRoute([h respondsToSelector:@selector(chatBeginPINReset:completion:)], CGXAccountFeaturesAvailable(_core, @[@"locked.pin.resetChallenge", @"locked.pin.reset"])) isEqual:@"native"]; }
// No proven native reauthentication: the real first-party account PIN page; nothing is sent from the app (completed:false).
- (void)openResetPage {
    CGXShowActionSheet([self hud], CGXL(@"Reset the PIN on the ChatGPT website? There you confirm with your password, and every locked chat is deleted. ChatGPT X sends nothing and cannot see the result until you check again."), @[CGXL(@"Open in Safari")], nil, ^(NSInteger n, NSString *t) {
        (void)t; if (n != 0) return;
        if ([UIApplication.sharedApplication openURL:CGXPINSettingsURL()]) { [self setNotice:CGXL(@"Continue in Safari. Nothing was reset in ChatGPT X; tap Check again when you return.")]; [self render]; }
    });
}
- (void)startReset {
    CGXShowActionSheet([self hud], CGXL(@"Reset the PIN? All locked chats are deleted for good. You confirm it on the ChatGPT website with your account password first."), @[], CGXL(@"Delete locked chats and reset"), ^(NSInteger n, NSString *t) {
        (void)t; if (n != -2) return;
        CGXRunMutationWithFeedback([self hud], _core, @"locked.pin.resetChallenge", @{}, @"locked.pin.resetChallenge:account", @"locked.reconcile", CGXL(@"Confirm on the website."), ^(NSDictionary *auth) {
            if (!CGXIsUUIDString(auth[@"authorizationId"]) || ![auth[@"completed"] isEqual:@NO]) { [self setNotice:CGXL(@"This action is not possible in the current state.")]; [self render]; return; }
            id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost(); NSString *authorization = auth[@"authorizationId"];
            BOOL opened = [h respondsToSelector:@selector(chatBeginPINReset:completion:)] && [h chatBeginPINReset:auth completion:^(BOOL accepted, NSError *e) {
                if (!accepted) { [self setNotice:e ? CGXOperationErrorText(e) : CGXL(@"The confirmation on the website was not completed. Nothing was reset.")]; [self render]; return; }
                [_resetAuthorization release]; _resetAuthorization = [authorization copy];
                if (!self.view.window) { [_resetAuthorization release]; _resetAuthorization = nil; return; } // the screen is gone: nothing destructive runs unseen
                CGXShowActionSheet([self hud], CGXL(@"Your sign-in is confirmed. Delete every locked chat and reset the PIN now?"), @[], CGXL(@"Delete locked chats and reset"), ^(NSInteger k, NSString *x) {
                    (void)x; if (k == -2 && self.view.window) [self finishReset]; else { [_resetAuthorization release]; _resetAuthorization = nil; [self setNotice:CGXL(@"Nothing was reset.")]; [self render]; }
                });
            }];
            if (!opened) { [self setNotice:CGXL(@"The website could not be opened. Nothing was reset.")]; [self render]; }
        });
    });
}
- (void)finishReset {
    if (!_resetAuthorization) return; NSString *a = [[_resetAuthorization retain] autorelease]; [_resetAuthorization release]; _resetAuthorization = nil;
    CGXRunMutationWithFeedback([self hud], _core, @"locked.pin.reset", @{@"authorizationId": a, @"confirmDeleteLockedChats": @YES}, [@"locked.pin.reset:" stringByAppendingString:a], @"locked.reconcile", CGXL(@"The PIN reset has started."), ^(NSDictionary *r) {
        NSString *reset = CGXText(r[@"resetStatus"], nil); [self setNotice:reset ? ResetText(reset) : CGXL(@"The PIN was reset. Locked chats were deleted.")]; [self readStatus];
    });
}

#pragma mark Rendering

- (void)chatModelDidChange:(id)m {
    if (m == _status && !_status.busy && [_phase isEqual:@"pin"] && _status.error) { [_pin showError:CGXOperationErrorText(_status.error)]; return; }
    if (m == _status && !_status.busy && !_status.error) { [self statusArrived]; return; }
    if (m == _verify) { [self verifyArrived]; return; }
    if (m == _pinWrite) { [self pinWriteEnded]; return; }
    if (m == _list && !_list.busy && _list.error && [_list.error.userInfo[@"code"] isEqual:@"access_denied"]) { [self forget]; [self readStatus]; return; } // the grant expired: PIN again
    [self render];
}
- (CGXFormRow *)note:(NSString *)t { return [CGXFormRow rowWithKind:CGXFormRowNote title:t]; }
- (CGXFormRow *)button:(NSString *)t info:(id)i identifier:(NSString *)ident { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowButton title:t]; r.userInfo = i; r.identifier = ident; return r; }
- (void)render {
    if (![self isViewLoaded]) return;
    NSMutableArray *sections = [NSMutableArray array];
    if (_notice) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self note:_notice]]]];
    if ([_phase isEqual:@"status"] || [_phase isEqual:@"pin"] || [_phase isEqual:@"lock"]) {
        NSMutableArray *rows = [NSMutableArray array];
        if ([_phase isEqual:@"lock"]) [rows addObject:[self note:_lockDone ? CGXL(@"The chat is locked.") : CGXL(@"Confirm to lock the chat.")]];
        else if (_status.busy || !_status.error) [rows addObject:[self note:CGXL(@"Loading…")]];
        else { [rows addObject:[self note:CGXOperationErrorText(_status.error)]]; if (CGXCanRetryRead(_status.error)) [rows addObject:[self button:CGXL(@"Read again") info:@"status" identifier:@"chat.locked.retry"]]; }
        if ([_phase isEqual:@"lock"] && !_lockDone) [rows addObject:[self button:CGXL(@"Lock chat") info:@"lock" identifier:@"chat.lock.confirm"]];
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    } else if ([_phase isEqual:@"info"]) {
        NSDictionary *s = [self statusResult]; NSString *reset = CGXText(s[@"resetStatus"], nil); BOOL hasPIN = [s[@"hasPIN"] isEqual:@YES];
        NSMutableArray *rows = [NSMutableArray array];
        if (_purpose == CGXLockedPurposeSettings) {
            [rows addObject:[CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"PIN")]]; ((CGXFormRow *)rows.lastObject).value = hasPIN ? CGXL(@"Set") : CGXL(@"Not set"); ((CGXFormRow *)rows.lastObject).identifier = @"chat.locked_settings.pin"; ((CGXFormRow *)rows.lastObject).enabled = NO;
            NSUInteger wait = [s[@"retryAfterSeconds"] unsignedIntegerValue];
            if (wait) [rows addObject:[self note:[NSString stringWithFormat:CGXL(@"Too many wrong PINs. The service allows a new try in %lu min."), (unsigned long)((wait + 59) / 60)]]];
        }
        if (reset) [rows addObject:[self note:ResetText(reset)]];
        else if (!hasPIN && _purpose != CGXLockedPurposeSettings) [rows addObject:[self note:(_purpose == CGXLockedPurposeLock ? CGXL(@"Create a PIN first. Locked chats open only with it.") : CGXL(@"No locked chats. Locked chats are not set up for this account."))]];
        if (!reset && !hasPIN && CGXAccountFeatureAvailable(_core, @"locked.pin.create")) [rows addObject:[self button:CGXL(@"Create a PIN") info:@"create" identifier:@"chat.locked.create"]];
        if (!reset && hasPIN && _purpose == CGXLockedPurposeSettings && CGXAccountFeatureAvailable(_core, @"locked.pin.change")) [rows addObject:[self button:CGXL(@"Change PIN") info:@"change" identifier:@"chat.locked_settings.change"]];
        if (reset) [rows addObject:[self button:CGXL(@"Check again") info:@"status" identifier:@"chat.locked.recheck"]];
        if ([_pinWrite.phase isEqual:@"uncertain"] && CGXAccountFeatureAvailable(_core, @"locked.reconcile")) [rows addObject:[self button:CGXL(@"Check the PIN change") info:@"pin-check" identifier:@"chat.locked.pin_check"]];
        CGXFormSection *main = [CGXFormSection sectionWithTitle:nil rows:rows];
        if (_purpose == CGXLockedPurposeSettings) main.footer = CGXL(@"A 4-digit PIN protects locked chats on the service. ChatGPT X never stores it.");
        [sections addObject:main];
        if (_purpose == CGXLockedPurposeSettings && hasPIN && !reset) {
            if ([self resetAvailable]) { CGXFormRow *r = [self button:CGXL(@"Forgot PIN…") info:@"reset" identifier:@"chat.locked_settings.reset"]; r.destructive = YES; CGXFormSection *x = [CGXFormSection sectionWithTitle:nil rows:@[r]]; x.footer = CGXL(@"Resetting the PIN deletes every locked chat."); [sections addObject:x]; }
            else { CGXFormRow *r = [self button:CGXL(@"Forgot PIN… (on the website)") info:@"reset-web" identifier:@"chat.locked_settings.reset_web"]; CGXFormSection *x = [CGXFormSection sectionWithTitle:nil rows:@[r, [self button:CGXL(@"Check again") info:@"status" identifier:@"chat.locked_settings.recheck"]]]; x.footer = CGXL(@"A forgotten PIN is reset on the ChatGPT website. It deletes every locked chat."); [sections addObject:x]; }
        }
    } else {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *i in _list.items) {
            CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(i[@"title"], CGXL(@"Untitled"))];
            r.glyph = @"lock"; r.tile = CGXTileGraphite; r.disclosure = YES; r.userInfo = i; r.identifier = @"chat.locked.row"; [rows addObject:r];
        }
        if (_list.busy) [rows addObject:[self note:CGXL(@"Loading…")]];
        else if (_list.error) { [rows addObject:[self note:CGXOperationErrorText(_list.error)]]; if (_list.retryAvailable) [rows addObject:[self button:CGXL(@"Read again") info:@"retry-list" identifier:@"chat.locked.list.retry"]]; }
        else if (_list.hasMore) [rows addObject:[self button:CGXL(@"Show more") info:@"more" identifier:@"chat.locked.more"]];
        else if (!_list.items.count) [rows addObject:[self note:CGXL(@"No locked chats.")]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
        if (_list.items.count) s.footer = CGXL(@"While a chat is locked, ChatGPT does not add to memory from it. A chat unlocked again follows your usual settings.");
        [sections addObject:s];
    }
    _form.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; id i = row.userInfo;
    if ([i isEqual:@"status"]) { [self setNotice:nil]; [self readStatus]; return; }
    if ([i isEqual:@"create"]) { [self setNotice:nil]; [self setPhase:@"create"]; [self showPIN:CGXPINModeSet title:nil]; return; }
    if ([i isEqual:@"change"]) { [self setNotice:nil]; [self setPhase:@"change-current"]; [self showPIN:CGXPINModeUnlock title:nil]; return; }
    if ([i isEqual:@"reset"]) { [self setNotice:nil]; [self startReset]; return; }
    if ([i isEqual:@"reset-web"]) { [self openResetPage]; return; }
    if ([i isEqual:@"pin-check"]) { if ([_pinWrite reconcile]) [self setNotice:CGXL(@"Checking…")]; [self render]; return; }
    if ([i isEqual:@"lock"]) { [self confirmLock]; return; }
    if ([i isEqual:@"more"]) { [_list loadMore]; [self render]; return; }
    if ([i isEqual:@"retry-list"]) { [_list retry]; [self render]; return; }
    if (![i isKindOfClass:NSDictionary.class] || !_projectId) return;
    CGXLockedConversationController *c = [[[CGXLockedConversationController alloc] initWithCore:_core project:_projectId conversation:i[@"id"] title:CGXText(i[@"title"], CGXL(@"Untitled"))] autorelease];
    NSString *cid = i[@"id"]; id<CGXChatNavigator> nav = _nav; CGXOperationPager *list = _list;
    c.unlocked = ^{ [list removeItemWithId:cid]; [nav chatConversation:cid changed:@"unarchived"]; };
    [self.navigationController pushViewController:c animated:YES];
}

#pragma mark Lifecycle: the grant and protected content never outlive the screen

- (void)forget {
    _life++; [_status cancel]; [_verify cancel]; [_list cancel]; _list.delegate = nil; [_list release]; _list = nil; [_projectId release]; _projectId = nil;
    if ([_pinWrite.phase isEqual:@"running"] || [_pinWrite.phase isEqual:@"reconciling"]) { _pinWrite.delegate = nil; [_pinWrite autorelease]; _pinWrite = nil; } // its late reply must not reopen the list (an interrupted write stays latched, never resent)
    _pin.checking = NO;
    [_currentPIN release]; _currentPIN = nil; [_resetAuthorization release]; _resetAuthorization = nil;
    for (UIViewController *v in self.navigationController.viewControllers) if ([v isKindOfClass:CGXLockedConversationController.class]) [(CGXLockedConversationController *)v wipe];
    [CGXCurrentAccountFeatureHost() chatClearLockedAccess];
}
- (void)background:(NSNotification *)n {
    (void)n; if (!self.navigationController) return;
    // Hide protected titles and text before iOS takes the app-switcher snapshot.
    [self forget];
    if ([self.navigationController.viewControllers containsObject:self]) [self.navigationController popToViewController:self animated:NO];
    _started = NO; [self setPhase:@"status"]; [self show:_form]; [self render];
}
- (void)viewDidAppear:(BOOL)a { [super viewDidAppear:a]; if (!_started) { _started = YES; [self readStatus]; } }
- (void)didMoveToParentViewController:(UIViewController *)p { [super didMoveToParentViewController:p]; if (!p) [self forget]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; if (self.isMovingFromParentViewController) [self forget]; }
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self]; [self forget];
    _status.delegate = nil; _verify.delegate = nil; _pinWrite.delegate = nil; _pin.delegate = nil; _form.delegate = nil;
    [_status release]; [_verify release]; [_pinWrite release]; [_pin release]; [_form release];
    [_core release]; [_phase release]; [_target release]; [_targetTitle release]; [_notice release]; [super dealloc];
}
@end

UIViewController *CGXCreateLockedConversations(CGXAPICore *core, id<CGXChatNavigator> nav) { return [[[CGXLockedConversationsController alloc] initWithCore:core navigator:nav purpose:CGXLockedPurposeList target:nil title:nil] autorelease]; }
UIViewController *CGXCreateLockedConversationSettings(CGXAPICore *core) { return CGXAccountFeatureAvailable(core, @"locked.status") ? [[[CGXLockedConversationsController alloc] initWithCore:core navigator:nil purpose:CGXLockedPurposeSettings target:nil title:nil] autorelease] : nil; }
UIViewController *CGXCreateLockConversation(CGXAPICore *core, NSString *cid, NSString *title, id<CGXChatNavigator> nav) {
    if (!CGXIsUUIDString(cid) || !CGXAccountFeaturesAvailable(core, @[@"locked.status", @"locked.pin.verify", @"locked.conversations.lock"])) return nil;
    return [[[CGXLockedConversationsController alloc] initWithCore:core navigator:nav purpose:CGXLockedPurposeLock target:cid title:title] autorelease];
}
NSArray *CGXLockedConversationPrivacyEntries(CGXAPICore *core) {
    return CGXAccountFeatureAvailable(core, @"locked.status") // the web PIN reset is always offered, native writes when granted
        ? @[@{@"key": @"locked_settings", @"title": CGXL(@"Locked chats"), @"identifier": @"chat.privacy.locked"}] : @[];
}
