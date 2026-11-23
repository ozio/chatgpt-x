#import "../settings/CGXFeatureSettingsMenu.h"
#import "../common/CGXSettingsFormController.h"
#import "../tasks/CGXTaskListController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../gpts/CGXGPTCatalogController.h"
#import "../conversation-access/CGXLockedConversations.h"
#import "../common/CGXActionSheet.h"
#import "CGXAccountFeatureForm.h"
#import "CGXGlyph.h"
#import "CGXHUD.h"

static id<CGXAccountFeatureHost> gHost;
void CGXSetAccountFeatureHost(id<CGXAccountFeatureHost> host) { gHost = host; }
id<CGXAccountFeatureHost> CGXCurrentAccountFeatureHost(void) { return gHost; }
BOOL CGXAccountFeatureAvailable(CGXAPICore *core, NSString *op) { return CGXCanPerformOperation(core, op); }
BOOL CGXAccountFeaturesAvailable(CGXAPICore *core, NSArray *ops) { if (!ops.count) return NO; for (NSString *op in ops) if (!CGXAccountFeatureAvailable(core, op)) return NO; return YES; }
BOOL CGXPolicyBound(NSString *policy) { return [gHost respondsToSelector:@selector(chatPolicyBound:)] && [gHost chatPolicyBound:policy]; }
BOOL CGXPolicyWritable(NSString *op, NSString *policy) {
    return [gHost respondsToSelector:@selector(chatPrepareOperation:completion:)] || [gHost respondsToSelector:@selector(chatPrepareOperation:error:)] || CGXPolicyBound(policy);
}
@interface CGXPrepareTask : NSObject <CGXAPITask> { @public id<CGXAPITask> inner; BOOL cancelled; }
@end
@implementation CGXPrepareTask
- (void)cancel { cancelled = YES; [inner cancel]; }
- (void)dealloc { [inner release]; [super dealloc]; }
@end
id<CGXAPITask> CGXPrepare(NSString *op, NSString *policy, void (^ready)(NSError *)) {
    CGXPrepareTask *t = [[[CGXPrepareTask alloc] init] autorelease]; void (^go)(NSError *) = [[ready copy] autorelease];
    id<CGXAccountFeatureHost> h = gHost;
    if ([h respondsToSelector:@selector(chatPrepareOperation:completion:)]) {
        __block BOOL once = NO;
        id<CGXAPITask> inner = [h chatPrepareOperation:op completion:^(NSError *e) { if (once || t->cancelled) return; once = YES; if (go) go(e); }];
        t->inner = [(id)inner retain]; return t;
    }
    NSError *e = nil;
    if ([h respondsToSelector:@selector(chatPrepareOperation:error:)]) { if (![h chatPrepareOperation:op error:&e] && !e) e = CGXAPIError(@"capability_unverified", @"none"); }
    else if (!CGXPolicyBound(policy)) e = CGXAPIError(@"capability_unverified", @"none");
    if (go) go(e);
    return t;
}

NSString *CGXText(id v, NSString *fallback) { return [v isKindOfClass:NSString.class] && [v length] ? v : fallback; }

NSString *CGXRelativeDate(id v) {
    NSDate *d = CGXParseDate(v); // the timestamp's own zone (Z / ±hh:mm, fractions); malformed or zoneless: unknown
    if (!d) return nil;
    NSDateFormatter *out = [[[NSDateFormatter alloc] init] autorelease];
    NSCalendar *cal = [NSCalendar currentCalendar]; NSUInteger u = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    BOOL today = [[cal components:u fromDate:d] isEqual:[cal components:u fromDate:[NSDate date]]];
    out.dateStyle = today ? NSDateFormatterNoStyle : NSDateFormatterMediumStyle; out.timeStyle = NSDateFormatterShortStyle;
    return [out stringFromDate:d];
}
void CGXConfirm(UIView *view, NSString *title, NSString *confirm, BOOL destructive, void (^confirmed)(void)) {
    void (^c)(void) = [[confirmed copy] autorelease];
    CGXShowActionSheet(view, title, destructive ? @[] : @[confirm], destructive ? confirm : nil, ^(NSInteger i, NSString *t) { (void)t; if ((destructive ? i == -2 : i == 0) && c) c(); });
}
void CGXSay(UIView *view, NSString *text) { if (!text.length) return; [CGXHUD showText:text kind:CGXHUDTextOnly inView:view seconds:2]; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, text); }

@interface CGXAccountFeatureForm () { NSMutableArray *_owned; }
@end
@implementation CGXAccountFeatureForm
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super init])) { _core = [core retain]; _nav = nav; self.title = title; self.delegate = self; _read = [[CGXScopedOperation alloc] initWithCore:core]; _read.delegate = self; _owned = [NSMutableArray new]; }
    return self;
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [self load]; } [self render]; }
- (void)load {}
- (void)render {}
- (void)chatModelDidChange:(id)m { (void)m; [self render]; }
- (CGXFormRow *)note:(NSString *)t { return [CGXFormRow rowWithKind:CGXFormRowNote title:t]; }
- (CGXFormRow *)button:(NSString *)t info:(id)info identifier:(NSString *)i { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowButton title:t]; r.userInfo = info; r.identifier = i; return r; }
- (CGXFormRow *)value:(NSString *)t value:(NSString *)v info:(id)info identifier:(NSString *)i {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.value = v; r.userInfo = info; r.identifier = i; r.disclosure = info != nil; r.enabled = info != nil; return r;
}
- (BOOL)addStateOf:(CGXScopedOperation *)c to:(NSMutableArray *)rows empty:(NSString *)empty hasItems:(BOOL)has identifier:(NSString *)ident {
    if (c.busy) { [rows addObject:[self note:CGXL(@"Loading…")]]; return YES; }
    if (c.error) {
        [rows addObject:[self note:CGXOperationErrorText(c.error)]];
        if (CGXCanRetryRead(c.error)) [rows addObject:[self button:CGXL(@"Read again") info:@"retry" identifier:[ident stringByAppendingString:@".retry"]]];
        return YES;
    }
    if (!has && empty && c.result) { [rows addObject:[self note:empty]]; return YES; }
    return NO;
}
- (BOOL)addStateOfPager:(CGXOperationPager *)p to:(NSMutableArray *)rows empty:(NSString *)empty identifier:(NSString *)ident {
    if (p.busy) { [rows addObject:[self note:CGXL(@"Loading…")]]; return YES; }
    if (p.error) {
        [rows addObject:[self note:CGXOperationErrorText(p.error)]];
        if (p.retryAvailable) [rows addObject:[self button:CGXL(@"Read again") info:@{@"pager": p, @"action": @"retry"} identifier:[ident stringByAppendingString:@".retry"]]];
        return YES;
    }
    if (p.hasMore) { [rows addObject:[self button:CGXL(@"Show more") info:@{@"pager": p, @"action": @"more"} identifier:[ident stringByAppendingString:@".more"]]]; return YES; }
    if (p.loaded && !p.items.count && empty) { [rows addObject:[self note:empty]]; return YES; }
    return NO;
}
- (CGXOperationPager *)pager:(NSString *)op parameters:(NSDictionary *)p tokenKey:(NSString *)tk nextKey:(NSString *)nk idKey:(NSString *)ik {
    CGXOperationPager *g = [[[CGXOperationPager alloc] initWithCore:_core operation:op parameters:p tokenKey:tk nextKey:nk idKey:ik] autorelease];
    g.delegate = self; [_owned addObject:g]; return g;
}
- (CGXScopedOperation *)call { CGXScopedOperation *c = [[[CGXScopedOperation alloc] initWithCore:_core] autorelease]; c.delegate = self; [_owned addObject:c]; return c; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; id i = row.userInfo;
    if ([i isEqual:@"retry"]) { [self load]; return; }
    if ([i isKindOfClass:NSDictionary.class] && [i[@"pager"] isKindOfClass:CGXOperationPager.class]) {
        CGXOperationPager *p = i[@"pager"]; if ([i[@"action"] isEqual:@"retry"]) [p retry]; else [p loadMore]; [self render];
    }
}
- (void)dealloc {
    for (id o in _owned) { [o setDelegate:nil]; [o cancel]; } [_owned release];
    _read.delegate = nil; [_read cancel]; [_read release]; [_core release]; [super dealloc];
}
@end

#pragma mark - Entry points (each part implements its own; this file only composes them)

NSArray *CGXAccountRows(CGXAPICore *core);                                           // CGXAccountControlsScreens.m
UIViewController *CGXCreateAccount(CGXAPICore *core, NSString *key);                 // CGXAccountControlsScreens.m
NSArray *CGXAccountMemoryEntries(CGXAPICore *core);                                  // CGXAccountControlsScreens.m
NSArray *CGXAccountPrivacyEntries(CGXAPICore *core);                                 // CGXAccountControlsScreens.m
NSArray *CGXSettingsRows(CGXAPICore *core);                                          // CGXSettings.m
UIViewController *CGXCreateSettings(CGXAPICore *core, NSString *key);                // CGXSettings.m
NSArray *CGXSettingsPrivacyEntries(CGXAPICore *core);                                // CGXSettings.m

NSArray *CGXDrawerEntries(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(core, @"gpts.explore")) [e addObject:@{@"key": @"gpts", @"title": CGXL(@"GPT"), @"glyph": @"gpt", @"identifier": @"chat.drawer.gpts"}];
    if (CGXAccountFeatureAvailable(core, @"tasks.list")) [e addObject:@{@"key": @"tasks", @"title": CGXL(@"Tasks"), @"glyph": @"clock", @"identifier": @"chat.drawer.tasks"}];
    if (CGXAccountFeatureAvailable(core, @"locked.status") && CGXAccountFeatureAvailable(core, @"locked.pin.verify") && CGXAccountFeatureAvailable(core, @"locked.conversations.list"))
        [e addObject:@{@"key": @"locked", @"title": CGXL(@"Locked chats"), @"glyph": @"lock", @"identifier": @"chat.drawer.locked"}];
    return e;
}
BOOL CGXIsDrawerKey(id key) { return [@[@"gpts", @"tasks", @"locked"] containsObject:key ?: @""]; }
UIViewController *CGXCreateDrawerScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> nav) {
    if ([key isEqual:@"locked"]) return CGXCreateLockedConversations(core, nav);
    if ([key isEqual:@"gpts"]) return CGXCreateGPTCatalog(core, nav);
    if ([key isEqual:@"tasks"]) return CGXCreateTasksScreen(core, nav);
    return nil;
}
NSArray *CGXAccountEntries(CGXAPICore *core) { return [CGXAccountRows(core) arrayByAddingObjectsFromArray:CGXSettingsRows(core)]; }
NSArray *CGXMemoryEntries(CGXAPICore *core) { return CGXAccountMemoryEntries(core); }
NSArray *CGXPrivacyEntries(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray arrayWithArray:CGXAccountPrivacyEntries(core)];
    [e addObjectsFromArray:CGXSettingsPrivacyEntries(core)]; [e addObjectsFromArray:CGXLockedConversationPrivacyEntries(core)];
    return e;
}
UIViewController *CGXCreateAccountFeatureScreen(CGXAPICore *core, NSString *key) {
    if (![key isKindOfClass:NSString.class]) return nil;
    if ([key isEqual:@"locked_settings"]) return CGXCreateLockedConversationSettings(core);
    return CGXCreateAccount(core, key) ?: CGXCreateSettings(core, key);
}
