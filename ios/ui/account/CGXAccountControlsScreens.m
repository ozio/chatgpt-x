#import "../account/CGXBrowserHandoff.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXMutationFeedback.h"
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../account-privacy/CGXAccountAppAccessController.h"
#import "../account-sessions/CGXAccountDevicesController.h"
// Account settings screens: «Answers» (preferences.advanced.get / set…), «Saved memories» from the Memory screen
// (memories.*), and from Privacy «Apps with access», «Precise location», «Export data» and
// «Delete account». Values are what the service reports. A switch exists only when its write
// is callable AND the trusted host bound the eligibility policy for the current account; otherwise the
// state is read-only with an honest note. Every write is an explicit tap (destructive ones confirmed
// with purpose-specific wording), one operation ID, the contract's reconcile, never an automatic resend.
// Export and deletion additionally need the host's one-use account authorization; without it the
// screen says so and offers the first-party page — nothing is ever claimed as done.
#import "../common/CGXActionSheet.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXAccountControlPresentation.h"
#import "CGXHUD.h"

static NSString *OnOffUnknown(id v) { return [v isEqual:@YES] ? CGXL(@"On") : [v isEqual:@NO] ? CGXL(@"Off") : CGXL(@"Unknown"); }
static NSString *PolicyNote(void) { return CGXL(@"Shown for reference. You can change this in the web version."); }
static NSDictionary *Dict(id v) { return [v isKindOfClass:NSDictionary.class] ? v : nil; }
static NSArray *Items(NSDictionary *d) { return [d[@"items"] isKindOfClass:NSArray.class] ? d[@"items"] : @[]; }
static UIView *HUDView(UIViewController *c) { return c.view.window ?: c.view; }

// Loading / error (+ its own «Read again») of one secondary read; YES when a state row was added.
static BOOL State(CGXAccountFeatureForm *f, CGXScopedOperation *c, NSMutableArray *rows, NSString *info, NSString *ident) {
    if (c.busy) { [rows addObject:[f note:CGXL(@"Loading…")]]; return YES; }
    if (!c.error) return NO;
    [rows addObject:[f note:CGXOperationErrorText(c.error)]];
    if (CGXCanRetryRead(c.error)) [rows addObject:[f button:CGXL(@"Read again") info:info identifier:[ident stringByAppendingString:@".retry"]]];
    return YES;
}

#pragma mark - Answers (automatic web search, image creation)

@interface CGXAnswersScreen : CGXAccountFeatureForm
@end
@implementation CGXAnswersScreen
- (void)load { [_read perform:@"preferences.advanced.get" parameters:@{}]; [self render]; }
- (BOOL)writable:(NSString *)key op:(NSString *)op policy:(NSString *)policy locked:(BOOL)locked state:(NSDictionary *)s {
    return CGXAccountFeatureAvailable(_core, op) && CGXPolicyWritable(op, policy) && !locked && [s[key] isKindOfClass:NSNumber.class] && CGXSettingRequest(s, YES);
}
- (CGXFormRow *)row:(NSString *)title subtitle:(NSString *)sub key:(NSString *)key op:(NSString *)op policy:(NSString *)policy locked:(BOOL)locked state:(NSDictionary *)s {
    NSString *ident = [@"chat.answers." stringByAppendingString:key]; CGXFormRow *r;
    if ([self writable:key op:op policy:policy locked:locked state:s]) { r = [CGXFormRow rowWithKind:CGXFormRowSwitch title:title]; r.on = [s[key] boolValue]; r.userInfo = op; r.identifier = ident; }
    else r = [self value:title value:(locked ? [NSString stringWithFormat:CGXL(@"%@ · locked"), OnOffUnknown(s[key])] : OnOffUnknown(s[key])) info:nil identifier:ident];
    r.subtitle = sub; return r;
}
- (void)render {
    NSDictionary *s = Dict(_read.result); NSMutableArray *rows = [NSMutableArray array]; CGXFormSection *sec;
    if (s) {
        BOOL imageLocked = [s[@"imageCreationLocked"] isEqual:@YES];
        [rows addObject:[self row:CGXL(@"Search the web automatically") subtitle:CGXL(@"ChatGPT decides when an answer needs a fresh search.") key:@"autoWebSearch" op:@"preferences.setAutoWebSearch" policy:@"webSearch" locked:NO state:s]];
        [rows addObject:[self row:CGXL(@"Create images") subtitle:nil key:@"imageCreation" op:@"preferences.setImageCreation" policy:@"imageCreation" locked:imageLocked state:s]];
        sec = [CGXFormSection sectionWithTitle:nil rows:rows];
        BOOL web = [self writable:@"autoWebSearch" op:@"preferences.setAutoWebSearch" policy:@"webSearch" locked:NO state:s];
        BOOL image = [self writable:@"imageCreation" op:@"preferences.setImageCreation" policy:@"imageCreation" locked:imageLocked state:s];
        BOOL callable = CGXAccountFeatureAvailable(_core, @"preferences.setAutoWebSearch") || CGXAccountFeatureAvailable(_core, @"preferences.setImageCreation");
        NSMutableArray *foot = [NSMutableArray arrayWithObject:CGXL(@"ChatGPT uses these tools when an answer needs them.")];
        if (imageLocked) [foot addObject:CGXL(@"Image creation is locked for this account.")];
        if (!web || (!image && !imageLocked)) [foot addObject:(callable ? PolicyNote() : CGXWriteAvailableOnWebNote())];
        sec.footer = [foot componentsJoinedByString:@" "];
    } else { [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.answers"]; sec = [CGXFormSection sectionWithTitle:nil rows:rows]; }
    self.sections = @[sec];
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; NSString *op = row.userInfo; NSDictionary *p = CGXSettingRequest(Dict(_read.result), row.on); [self render]; // the switch shows the service value until the write is read back
    if (![op isKindOfClass:NSString.class] || !p) return;
    // The host binds the observed source policy right before the write (root HOST-CONTRACT); a refusal sends nothing.
    CGXPrepare(op, [op isEqual:@"preferences.setImageCreation"] ? @"imageCreation" : @"webSearch", ^(NSError *e) {
        if (e) { CGXSay(HUDView(self), CGXOperationErrorText(e)); [self render]; return; }
        CGXRunMutationWithFeedback(HUDView(self), _core, op, p, [op stringByAppendingString:@":account"], @"preferences.reconcile", CGXL(@"Saved."), ^(NSDictionary *r) { (void)r; [self load]; });
    });
}
@end

#pragma mark - Saved memories (server search, delete, priority, capacity, automatic management)

@interface CGXMemoriesScreen : CGXAccountFeatureForm { CGXScopedOperation *_capacity, *_management, *_search; NSString *_query, *_searched; }
@end
@implementation CGXMemoriesScreen
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) { _capacity = [self call]; _management = [self call]; _search = [self call]; } // owned by the form
    return self;
}
- (BOOL)serverSearch { return CGXAccountFeatureAvailable(_core, @"memories.search"); }
- (NSString *)currentQuery { return CGXMemorySearchQuery(_query); }
- (void)readList { [_read perform:@"memories.list" parameters:@{}]; }
- (void)readCapacity { if (CGXAccountFeatureAvailable(_core, @"memories.capacity")) [_capacity perform:@"memories.capacity" parameters:@{}]; }
- (void)readManagement { if (CGXAccountFeatureAvailable(_core, @"memories.management.get")) [_management perform:@"memories.management.get" parameters:@{}]; }
- (void)runSearch {
    NSString *q = [self currentQuery]; if (!q || ![self serverSearch]) return;
    [_searched release]; _searched = [q copy];
    [_search perform:@"memories.search" parameters:@{@"query": q}]; [self render];
}
- (void)scheduleSearch {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil];
    NSString *q = [self currentQuery];
    if (q && [self serverSearch] && !([q isEqual:_searched] && (_search.busy || _search.result))) [self performSelector:@selector(runSearch) withObject:nil afterDelay:0.6]; // one read after typing pauses
}
- (void)load { [self readList]; [self readCapacity]; [self readManagement]; if ([self currentQuery]) [self runSearch]; [self render]; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; [self scheduleSearch]; }
- (void)viewWillDisappear:(BOOL)a { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil]; [super viewWillDisappear:a]; }

- (CGXFormRow *)rowFor:(NSDictionary *)m {
    NSString *text = CGXText(m[@"content"], nil); if (!text) return nil;
    BOOL del = CGXAccountFeatureAvailable(_core, @"memories.delete") && CGXMemoryDeleteRequest(m), prio = CGXAccountFeatureAvailable(_core, @"memories.prioritize") && CGXMemoryPrioritizeRequest(m);
    CGXFormRow *r;
    if (del || prio) {
        r = [CGXFormRow rowWithKind:CGXFormRowValue title:text]; r.disclosure = YES; r.userInfo = m;
        NSMutableArray *sub = [NSMutableArray array];
        if (CGXMemoryIsPriority(m)) [sub addObject:CGXL(@"Priority")];
        NSString *when = CGXRelativeDate(m[@"updatedAt"]) ?: CGXRelativeDate(m[@"createdAt"]); if (when) [sub addObject:when];
        r.subtitle = sub.count ? [sub componentsJoinedByString:@" · "] : nil;
    } else r = [self note:(CGXMemoryIsPriority(m) ? [NSString stringWithFormat:CGXL(@"%@ · priority"), text] : text)]; // read-only: the whole text
    r.identifier = @"chat.memories.row"; return r;
}
- (CGXFormSection *)capacitySection {
    if (!CGXAccountFeatureAvailable(_core, @"memories.capacity")) return nil;
    NSMutableArray *rows = [NSMutableArray array];
    if (!State(self, _capacity, rows, @"capacity.retry", @"chat.memories.capacity") && _capacity.result) {
        NSDictionary *c = Dict(_capacity.result); CGXFormRow *r = [self value:(CGXMemoryCapacityText(c) ?: CGXL(@"The service does not report how full memory is.")) value:nil info:nil identifier:@"chat.memories.capacity"];
        if (CGXMemoryAlmostFull(c)) r.subtitle = CGXL(@"Memory is almost full. Delete what ChatGPT no longer needs to remember.");
        [rows addObject:r];
    }
    return rows.count ? [CGXFormSection sectionWithTitle:nil rows:rows] : nil;
}
- (CGXFormSection *)listSection {
    NSDictionary *list = Dict(_read.result); NSArray *all = Items(list); NSString *q = [self currentQuery];
    NSArray *shown = all; BOOL server = q && [self serverSearch], authoritative = NO;
    if (server && [_searched isEqual:q] && !_search.busy && !_search.error && Dict(_search.result)) { shown = Items(Dict(_search.result)); authoritative = YES; }
    else if (q) shown = CGXMemoryFilter(all, q); // instant feedback over the list already read
    NSMutableArray *rows = [NSMutableArray array]; BOOL actions = NO;
    for (NSDictionary *m in shown) { CGXFormRow *r = [m isKindOfClass:NSDictionary.class] ? [self rowFor:m] : nil; if (r) { [rows addObject:r]; actions |= r.userInfo != nil; } }
    BOOL has = rows.count > 0;
    if (server && !authoritative) {
        if (_search.error && [_searched isEqual:q]) {
            [rows addObject:[self note:CGXOperationErrorText(_search.error)]];
            if (CGXCanRetryRead(_search.error)) [rows addObject:[self button:CGXL(@"Search again") info:@"search.retry" identifier:@"chat.memories.search.retry"]];
        } else [rows addObject:[self note:CGXL(@"Searching…")]];
    } else if (authoritative) { if (!has) [rows addObject:[self note:CGXL(@"Nothing found.")]]; }
    else [self addStateOf:_read to:rows empty:(q ? CGXL(@"Nothing found.") : CGXL(@"ChatGPT has not saved any memories yet.")) hasItems:has identifier:@"chat.memories"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:(q ? CGXL(@"Search results") : nil) rows:rows];
    if (has) {
        BOOL del = CGXAccountFeatureAvailable(_core, @"memories.delete"), prio = CGXAccountFeatureAvailable(_core, @"memories.prioritize");
        s.footer = !actions ? CGXWriteAvailableOnWebNote() : (del && prio) ? CGXL(@"Tap a memory to delete it or keep it a priority.") : del ? CGXL(@"Tap a memory to delete it.") : CGXL(@"Tap a memory to keep it a priority.");
    }
    return s;
}
- (CGXFormSection *)managementSection {
    if (!CGXAccountFeatureAvailable(_core, @"memories.management.get")) return nil;
    NSMutableArray *rows = [NSMutableArray array]; NSDictionary *m = Dict(_management.result); CGXFormSection *s;
    if (State(self, _management, rows, @"management.retry", @"chat.memories.auto") || !m) return rows.count ? [CGXFormSection sectionWithTitle:nil rows:rows] : nil;
    BOOL callable = CGXAccountFeatureAvailable(_core, @"memories.management.update"), write = callable && CGXPolicyWritable(@"memories.management.update", @"automaticMemoryManagement") && [m[@"automaticallyManaged"] isKindOfClass:NSNumber.class] && CGXSettingRequest(m, YES);
    CGXFormRow *r;
    if (write) { r = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Manage memories automatically")]; r.on = [m[@"automaticallyManaged"] boolValue]; r.userInfo = @"management"; }
    else r = [self value:CGXL(@"Manage memories automatically") value:OnOffUnknown(m[@"automaticallyManaged"]) info:nil identifier:nil];
    r.identifier = @"chat.memories.auto"; [rows addObject:r];
    s = [CGXFormSection sectionWithTitle:nil rows:rows];
    s.footer = write ? CGXL(@"When memory is full, ChatGPT keeps the most relevant memories in use. Priority memories stay in use.") : callable ? PolicyNote() : CGXWriteAvailableOnWebNote();
    return s;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; NSDictionary *list = Dict(_read.result); NSString *q = [self currentQuery];
    CGXFormSection *c = [self capacitySection]; if (c) [sections addObject:c];
    if ([self serverSearch] || Items(list).count > 8 || _query.length) {
        CGXFormRow *f = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Search")]; f.text = _query; f.placeholder = CGXL(@"Search memories"); f.maxLength = 1000; f.identifier = @"chat.memories.search";
        if (Items(list).count || _query.length) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[f]]];
    }
    [sections addObject:[self listSection]];
    CGXFormSection *m = [self managementSection]; if (m) [sections addObject:m];
    if (!q && CGXAccountFeatureAvailable(_core, @"memories.deleteAll") && CGXMemoryDeleteAllRequest(list)) {
        CGXFormRow *all = [self button:CGXL(@"Delete all memories") info:@"deleteAll" identifier:@"chat.memories.delete_all"]; all.destructive = YES;
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[all]]];
    }
    self.sections = sections;
}
- (void)written:(NSDictionary *)r { (void)r; [self readList]; [self readCapacity]; if ([self currentQuery]) [self runSearch]; [self render]; } // read back after a confirmed write
- (void)deleteMemory:(NSDictionary *)m {
    NSDictionary *p = CGXMemoryDeleteRequest(m); if (!p) return;
    CGXConfirm(HUDView(self), CGXL(@"Delete this memory? ChatGPT will no longer use it. This cannot be undone."), CGXL(@"Delete memory"), YES, ^{
        CGXRunMutationWithFeedback(HUDView(self), _core, @"memories.delete", p, [@"memories.delete:" stringByAppendingString:p[@"memoryId"]], @"memories.reconcile", CGXL(@"Memory deleted."), ^(NSDictionary *r) { [self written:r]; });
    });
}
- (void)prioritize:(NSDictionary *)m {
    NSDictionary *p = CGXMemoryPrioritizeRequest(m); if (!p) return;
    CGXRunMutationWithFeedback(HUDView(self), _core, @"memories.prioritize", p, [@"memories.prioritize:" stringByAppendingString:p[@"memoryId"]], @"memories.reconcile", CGXL(@"This memory is now a priority."), ^(NSDictionary *r) { [self written:r]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"retry"]) { [self readList]; [self render]; return; }
    if ([i isEqual:@"capacity.retry"]) { [self readCapacity]; [self render]; return; }
    if ([i isEqual:@"management.retry"]) { [self readManagement]; [self render]; return; }
    if ([i isEqual:@"search.retry"]) { [self runSearch]; return; }
    if ([i isEqual:@"deleteAll"]) {
        NSDictionary *p = CGXMemoryDeleteAllRequest(Dict(_read.result)); if (!p) return;
        CGXConfirm(HUDView(self), CGXL(@"Delete all saved memories? ChatGPT will forget everything it has saved about you. This cannot be undone."), CGXL(@"Delete all memories"), YES, ^{
            CGXRunMutationWithFeedback(HUDView(self), _core, @"memories.deleteAll", p, @"memories.deleteAll:all", @"memories.reconcile", CGXL(@"All memories deleted."), ^(NSDictionary *r) { [self written:r]; });
        });
        return;
    }
    if (![i isKindOfClass:NSDictionary.class]) { [super form:f didSelectRow:row]; return; }
    NSDictionary *m = i; NSString *text = CGXText(m[@"content"], @"");
    BOOL del = CGXAccountFeatureAvailable(_core, @"memories.delete") && CGXMemoryDeleteRequest(m), prio = CGXAccountFeatureAvailable(_core, @"memories.prioritize") && CGXMemoryPrioritizeRequest(m);
    if (text.length > 300) text = [[text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:300].location] stringByAppendingString:@"…"];
    CGXShowActionSheet(HUDView(self), text, prio ? @[CGXL(@"Keep this memory a priority")] : @[], del ? CGXL(@"Delete") : nil, ^(NSInteger index, NSString *t) {
        (void)t; if (index == -2) [self deleteMemory:m]; else if (index == 0) [self prioritize:m];
    });
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; NSDictionary *p = [row.userInfo isEqual:@"management"] ? CGXSettingRequest(Dict(_management.result), row.on) : nil; [self render];
    if (!p) return;
    CGXPrepare(@"memories.management.update", @"automaticMemoryManagement", ^(NSError *e) {
        if (e) { CGXSay(HUDView(self), CGXOperationErrorText(e)); [self render]; return; }
        CGXRunMutationWithFeedback(HUDView(self), _core, @"memories.management.update", p, @"memories.management.update:account", @"memories.reconcile", CGXL(@"Saved."), ^(NSDictionary *r) { (void)r; [self readManagement]; [self render]; });
    });
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; [_query release]; _query = [row.text copy];
    if (![self currentQuery]) { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(runSearch) object:nil]; [_search cancel]; [_search reset]; [_searched release]; _searched = nil; }
    else [self scheduleSearch];
    [self render];
}
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_query release]; [_searched release]; [super dealloc]; }
@end

#pragma mark - Precise location (account setting; no GPS is read)

@interface CGXLocationScreen : CGXAccountFeatureForm
@end
@implementation CGXLocationScreen
- (void)load { [_read perform:@"privacy.locationControls.get" parameters:@{}]; [self render]; }
- (void)render {
    NSDictionary *s = Dict(_read.result); NSMutableArray *rows = [NSMutableArray array]; CGXFormSection *sec;
    if (s) {
        BOOL locked = [s[@"locked"] isEqual:@YES] || CGXText(s[@"restrictedReason"], nil), callable = CGXAccountFeatureAvailable(_core, @"privacy.locationControls.update");
        BOOL write = callable && CGXPolicyWritable(@"privacy.locationControls.update", @"location") && !locked && [s[@"preciseLocationAllowed"] isKindOfClass:NSNumber.class] && CGXSettingRequest(s, YES);
        if (write) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Precise location")]; r.on = [s[@"preciseLocationAllowed"] boolValue]; r.userInfo = @"location"; r.identifier = @"chat.location.precise"; [rows addObject:r]; }
        else [rows addObject:[self value:CGXL(@"Precise location") value:(locked ? [NSString stringWithFormat:CGXL(@"%@ · locked"), OnOffUnknown(s[@"preciseLocationAllowed"])] : OnOffUnknown(s[@"preciseLocationAllowed"])) info:nil identifier:@"chat.location.precise"]];
        sec = [CGXFormSection sectionWithTitle:nil rows:rows];
        NSMutableArray *foot = [NSMutableArray array];
        if (CGXText(s[@"restrictedReason"], nil)) [foot addObject:s[@"restrictedReason"]]; // the service's own explanation
        else if (!write && !locked) [foot addObject:(callable ? PolicyNote() : CGXWriteAvailableOnWebNote())];
        [foot addObject:CGXL(@"This is an account setting of the service. ChatGPT X never reads the iPhone's location.")];
        sec.footer = [foot componentsJoinedByString:@" "];
    } else { [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.location"]; sec = [CGXFormSection sectionWithTitle:nil rows:rows]; }
    self.sections = @[sec];
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; NSDictionary *p = [row.userInfo isEqual:@"location"] ? CGXSettingRequest(Dict(_read.result), row.on) : nil; [self render];
    if (!p) return;
    CGXPrepare(@"privacy.locationControls.update", @"location", ^(NSError *e) {
        if (e) { CGXSay(HUDView(self), CGXOperationErrorText(e)); [self render]; return; }
        CGXRunMutationWithFeedback(HUDView(self), _core, @"privacy.locationControls.update", p, @"privacy.locationControls.update:account", @"privacy.locationControls.reconcile", CGXL(@"Saved."), ^(NSDictionary *r) { (void)r; [self load]; });
    });
}
@end

#pragma mark - Export data / Delete account (one-use account authorization from the host)

@interface CGXAccountRequestScreen : CGXAccountFeatureForm { NSString *_command, *_typed; CGXJournaledMutation *_write; CGXScopedOperation *_status; BOOL _web; }
- (id)initWithCore:(CGXAPICore *)core command:(NSString *)command;
@end
// The export/delete write outlives its screen: leaving never cancels it (a cancel would make it unknown),
// and a reopened screen adopts it, so its operation ID stays checkable (privacy.operationStatus).
static NSMutableDictionary *gAccountWrites; // intent → CGXJournaledMutation, this session only
void CGXAccountForgetSession(void) { for (CGXJournaledMutation *w in gAccountWrites.allValues) w.delegate = nil; [gAccountWrites removeAllObjects]; }
@implementation CGXAccountRequestScreen
- (id)initWithCore:(CGXAPICore *)core command:(NSString *)command {
    BOOL del = [command isEqual:@"privacy.deleteAccount"];
    if ((self = [super initWithCore:core navigator:nil title:(del ? CGXL(@"Delete account") : CGXL(@"Export data"))])) {
        _command = [command copy]; _status = [self call];
        _write = [gAccountWrites[[self intent]] retain]; _write.delegate = self;
    }
    return self;
}
- (BOOL)isDelete { return [_command isEqual:@"privacy.deleteAccount"]; }
- (NSString *)intent { return [_command stringByAppendingString:@":account"]; }
- (NSString *)area { return [self isDelete] ? @"chat.delete_account" : @"chat.export"; }
- (NSString *)phase { return _write.phase ?: @"idle"; }
- (NSDictionary *)receipt { return [[self phase] isEqual:@"done"] ? Dict(_write.receipt) : nil; }
- (id)action { NSDictionary *s = Dict(_status.result), *r = Dict(s[@"receipt"]) ?: [self receipt]; return CGXAccountActionText(r[@"actionRequired"]) ? r[@"actionRequired"] : nil; }
- (BOOL)canStart {
    NSString *p = [self phase]; NSDictionary *r = [self receipt];
    return CGXAccountFeatureAvailable(_core, _command) && ([p isEqual:@"idle"] || [p isEqual:@"failed"] || [r[@"state"] isEqual:@"rejected"]);
}
- (void)load {}
- (void)chatModelDidChange:(id)m {
    self.busy = [[self phase] isEqual:@"running"];
    if (m == _status && CGXAccountStatusSettled(Dict(_status.result), _write.operationId)) CGXForgetUnresolvedIntent([self intent]); // proven outcome
    [super chatModelDidChange:m];
}
- (CGXFormSection *)introSection {
    NSArray *rows = [self isDelete]
        ? @[[self note:CGXL(@"Deleting your ChatGPT account is permanent and cannot be undone. Your chats, memories and settings are removed with it.")],
            [self note:CGXL(@"A subscription bought through the App Store must be cancelled separately.")]]
        : @[[self note:CGXL(@"ChatGPT prepares a copy of your account data and sends a download link to the e-mail address of your account. Preparing it can take a while.")]];
    return [CGXFormSection sectionWithTitle:nil rows:rows];
}
- (CGXFormSection *)actionSection {
    if (![self canStart]) return nil;
    NSString *a = [self area]; NSMutableArray *rows = [NSMutableArray array]; CGXFormSection *s;
    if ([self isDelete]) {
        CGXFormRow *t = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Type DELETE to confirm")]; t.text = _typed; t.placeholder = CGXL(@"Type DELETE to confirm"); t.maxLength = 32; t.identifier = [a stringByAppendingString:@".confirmation"];
        CGXFormRow *b = [self button:CGXL(@"Delete account") info:@"start" identifier:[a stringByAppendingString:@".delete"]]; b.destructive = YES; b.enabled = CGXDeleteConfirmationValid(_typed);
        [rows addObject:t]; [rows addObject:b];
        s = [CGXFormSection sectionWithTitle:nil rows:rows]; s.footer = CGXL(@"Type the word DELETE in capital letters.");
    } else s = [CGXFormSection sectionWithTitle:nil rows:@[[self button:CGXL(@"Request export") info:@"start" identifier:[a stringByAppendingString:@".request"]]]];
    return s;
}
- (CGXFormSection *)resultSection {
    NSString *p = [self phase], *a = [self area]; NSMutableArray *rows = [NSMutableArray array];
    BOOL status = CGXAccountFeatureAvailable(_core, @"privacy.operationStatus") && _write.operationId, check = NO;
    if ([p isEqual:@"running"]) [rows addObject:[self note:CGXL(@"Sending the request…")]];
    else if ([p isEqual:@"done"]) {
        NSDictionary *r = [self receipt]; [rows addObject:[self note:CGXAccountReceiptText(r, _command)]];
        check = ![r[@"verified"] isEqual:@YES] && ![r[@"state"] isEqual:@"rejected"];
    } else if ([p isEqual:@"uncertain"]) { [rows addObject:[self note:CGXL(@"The connection ended before the service confirmed the request. It is not sent again.")]]; check = YES; }
    else if (([p isEqual:@"failed"] || [p isEqual:@"blocked"]) && _write.error) [rows addObject:[self note:CGXOperationErrorText(_write.error)]];
    if (status && check) {
        if (_status.busy) [rows addObject:[self note:CGXL(@"Checking…")]];
        else if (_status.error) [rows addObject:[self note:CGXOperationErrorText(_status.error)]];
        else if (Dict(_status.result)) [rows addObject:[self note:(CGXAccountStatusText(Dict(_status.result)) ?: CGXL(@"The result of the request is not known yet."))]];
        if (!_status.busy && (!_status.error || CGXCanRetryRead(_status.error))) [rows addObject:[self button:CGXL(@"Check status") info:@"status" identifier:[a stringByAppendingString:@".status"]]];
    }
    return rows.count ? [CGXFormSection sectionWithTitle:nil rows:rows] : nil;
}
- (CGXFormSection *)webSection {
    id action = [self action]; if (!_web && !action) return nil;
    NSMutableArray *rows = [NSMutableArray array]; NSString *a = [self area];
    if (_web) [rows addObject:[self note:CGXL(@"ChatGPT X cannot confirm your recent sign-in for this request. Continue on the web.")]];
    if ([action isEqual:@"reauthenticate"] && CGXCanPerformOperation(_core, @"security.reauthenticate"))
        [rows addObject:[self button:CGXL(@"Sign in again on the web") info:@{@"handoff": @"security.reauthenticate"} identifier:[a stringByAppendingString:@".reauthenticate"]]];
    if (CGXCanPerformOperation(_core, @"privacy.requestsHelp")) [rows addObject:[self button:CGXL(@"Continue on the web") info:@{@"handoff": @"privacy.requestsHelp"} identifier:[a stringByAppendingString:@".web"]]];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    s.footer = rows.count > (_web ? 1 : 0) ? CGXL(@"These pages open in Safari. Requests made there are not tracked in ChatGPT X.") : CGXL(@"Open chatgpt.com in a browser to continue.");
    return s;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[self introSection]];
    CGXFormSection *result = [self resultSection], *web = [self webSection], *action = [self actionSection];
    if (result) [sections addObject:result];
    if (web) [sections addObject:web];
    if (action) [sections addObject:action];
    self.sections = sections;
}
- (void)start {
    NSDictionary *p = [self isDelete] ? CGXDeleteAccountRequest(_typed) : CGXExportRequest();
    if (!p || ![self canStart]) return;
    if (CGXIntentIsUnresolved([self intent])) { CGXSay(HUDView(self), CGXL(@"The previous request has an unknown result. It is not sent again.")); return; }
    // One-use private account authorization bound by the host to exactly this operation ID; ChatGPT X never sees it.
    NSString *opId = CGXNewOperationID(); id<CGXAccountFeatureHost> host = CGXCurrentAccountFeatureHost(); NSError *e = nil;
    BOOL bound = [host respondsToSelector:@selector(chatBindAccountAuthorizationForOperation:command:error:)] && [host chatBindAccountAuthorizationForOperation:opId command:_command error:&e];
    _web = !bound; [_status reset];
    if (bound) {
        if (!_write) { _write = [[CGXJournaledMutation alloc] initWithCore:_core reconcile:nil]; _write.delegate = self; if (!gAccountWrites) gAccountWrites = [NSMutableDictionary new]; gAccountWrites[[self intent]] = _write; } // status is read separately (privacy.operationStatus)
        if (![_write perform:_command parameters:p intent:[self intent] operationId:opId]) CGXSay(HUDView(self), CGXL(@"This change cannot be sent now."));
    }
    self.busy = [[self phase] isEqual:@"running"]; [self render];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"start"]) {
        if ([self isDelete]) {
            if (!CGXDeleteConfirmationValid(_typed)) { CGXSay(HUDView(self), CGXL(@"Type DELETE to confirm")); return; }
            [self endEditing];
            CGXConfirm(HUDView(self), CGXL(@"Delete your ChatGPT account permanently? Your chats, memories and settings will be removed. This cannot be undone."), CGXL(@"Delete account"), YES, ^{ [self start]; });
        } else CGXConfirm(HUDView(self), CGXL(@"Request a copy of your ChatGPT data? A download link will be sent to the e-mail address of your account."), CGXL(@"Request export"), NO, ^{ [self start]; });
        return;
    }
    if ([i isEqual:@"status"]) { if (_write.operationId) [_status perform:@"privacy.operationStatus" parameters:@{@"operationId": _write.operationId}]; [self render]; return; }
    if ([i isKindOfClass:NSDictionary.class] && [i[@"handoff"] isKindOfClass:NSString.class]) { CGXOpenBrowserHandoff(self, _core, i[@"handoff"]); return; }
    [super form:f didSelectRow:row];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row { (void)f; [_typed release]; _typed = [row.text copy]; [self render]; }
- (void)dealloc { if (_write.delegate == (id)self) _write.delegate = nil; [_write release]; [_command release]; [_typed release]; [super dealloc]; } // gAccountWrites keeps a running write: it finishes on its own (no cancel, no resend)
@end

#pragma mark - Entries

NSArray *CGXAccountRows(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(core, @"preferences.advanced.get")) [e addObject:@{@"key": @"answers", @"title": CGXL(@"Answers"), @"glyph": @"chart", @"tile": @(CGXTileTeal)}];
    if (CGXAccountFeatureAvailable(core, @"account.sessions.list")) [e addObject:@{@"key": @"devices", @"title": CGXL(@"Devices and sessions"), @"glyph": @"devices", @"tile": @(CGXTileGray)}];
    return e;
}
NSArray *CGXAccountMemoryEntries(CGXAPICore *core) {
    // Entries never read anything: the capacity is shown inside the screen.
    return CGXAccountFeatureAvailable(core, @"memories.list") ? @[@{@"key": @"memories", @"title": CGXL(@"Saved memories"), @"glyph": @"brain", @"identifier": @"chat.memory.saved"}] : @[];
}
NSArray *CGXAccountPrivacyEntries(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(core, @"privacy.appsAccess.list")) [e addObject:@{@"key": @"apps_access", @"title": CGXL(@"Apps with access"), @"glyph": @"apps", @"identifier": @"chat.privacy.apps_access"}];
    if (CGXAccountFeatureAvailable(core, @"privacy.locationControls.get")) [e addObject:@{@"key": @"location", @"title": CGXL(@"Precise location"), @"glyph": @"location", @"identifier": @"chat.privacy.location"}];
    if (CGXAccountFeatureAvailable(core, @"privacy.exportData")) [e addObject:@{@"key": @"export", @"title": CGXL(@"Export data"), @"glyph": @"mail", @"identifier": @"chat.privacy.export"}];
    if (CGXAccountFeatureAvailable(core, @"privacy.deleteAccount")) [e addObject:@{@"key": @"delete_account", @"title": CGXL(@"Delete account"), @"glyph": @"trash", @"identifier": @"chat.privacy.delete_account"}];
    return e;
}
UIViewController *CGXCreateAccount(CGXAPICore *core, NSString *key) {
    if ([key isEqual:@"export"] || [key isEqual:@"delete_account"])
        return [[[CGXAccountRequestScreen alloc] initWithCore:core command:([key isEqual:@"export"] ? @"privacy.exportData" : @"privacy.deleteAccount")] autorelease];
    if ([key isEqual:@"devices"]) return CGXCreateAccountDevicesScreen(core);
    if ([key isEqual:@"apps_access"]) return CGXCreateAccountAppAccessScreen(core);
    Class c = [key isEqual:@"answers"] ? CGXAnswersScreen.class : [key isEqual:@"memories"] ? CGXMemoriesScreen.class
            : [key isEqual:@"location"] ? CGXLocationScreen.class : nil;
    NSString *title = [key isEqual:@"answers"] ? CGXL(@"Answers") : [key isEqual:@"memories"] ? CGXL(@"Saved memories")
            : CGXL(@"Precise location");
    return c ? [[[c alloc] initWithCore:core navigator:nil title:title] autorelease] : nil;
}
