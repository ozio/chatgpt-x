#import "../voice-settings/CGXVoiceSettings.h"
#import "../common/CGXMutationFeedback.h"
#import "../../api/CGXAPISchema.h"
#import "../../core/CGXContent.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../conversation-access/CGXLockedConversations.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../models/CGXModelCatalog.h"
#import "CGXConversationFeatureActions.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXTaskPartView.h"
#import "CGXButton.h"
#import "CGXComposerView.h"
#import "CGXActivitySheet.h"
#import "CGXHUD.h"
#import "CGXTheme.h"

UIViewController *CGXCreateVoiceSession(CGXAPICore *core, NSString *conversationId); // CGXSettings.m (nil without a host-bound session)

static NSMutableDictionary *gGPTChats; // conversationId → GPT (this session only)
void CGXAccountForgetSession(void); // CGXAccountControlsScreens.m
void CGXForgetSession(void) { [gGPTChats removeAllObjects]; CGXAccountForgetSession(); }
static BOOL RealId(id i) { return CGXIsUUIDString(i); }
static NSString *Trim(NSString *s) { return [s isKindOfClass:NSString.class] ? [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @""; }

#pragma mark - Report (conversations.reportReasons → reason tree → details → conversations.report)

@interface CGXReportScreen : CGXAccountFeatureForm { NSString *_conversationId, *_parentId; NSDictionary *_reasons, *_reason; NSMutableDictionary *_values; NSString *_details, *_problem; BOOL _consent; }
- (id)initWithCore:(CGXAPICore *)core conversation:(NSString *)cid reasons:(NSDictionary *)reasons parent:(NSString *)parent reason:(NSDictionary *)reason;
@end
@implementation CGXReportScreen
- (id)initWithCore:(CGXAPICore *)core conversation:(NSString *)cid reasons:(NSDictionary *)reasons parent:(NSString *)parent reason:(NSDictionary *)reason {
    if ((self = [super initWithCore:core navigator:nil title:(reason ? CGXText(reason[@"label"], CGXL(@"Report")) : CGXL(@"Report"))])) {
        _conversationId = [cid copy]; _reasons = [reasons copy]; _parentId = [parent copy]; _reason = [reason copy]; _values = [NSMutableDictionary new];
        self.tableView.accessibilityIdentifier = @"chat.report.table";
    }
    return self;
}
- (NSDictionary *)reasons { return _reasons ?: ([_read.result[@"catalogId"] isKindOfClass:NSString.class] ? _read.result : nil); }
- (void)load { if (!_reasons) [_read perform:@"conversations.reportReasons" parameters:@{}]; [self render]; }
- (void)render {
    NSDictionary *reasons = [self reasons]; NSMutableArray *sections = [NSMutableArray array];
    if (!reasons) { NSMutableArray *rows = [NSMutableArray array]; if (![self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.report"]) [rows addObject:[self note:CGXL(@"Loading…")]]; self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; return; }
    if (!_reason) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *r in CGXReportChildren(reasons, _parentId)) { CGXFormRow *row = [CGXFormRow rowWithKind:CGXFormRowValue title:r[@"label"]]; row.disclosure = YES; row.userInfo = @{@"reason": r}; row.identifier = @"chat.report.reason"; [rows addObject:row]; }
        if (!rows.count) [rows addObject:[self note:CGXL(@"The service offered no reasons.")]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:(_parentId ? nil : CGXL(@"Why are you reporting this chat?")) rows:rows];
        [sections addObject:s]; self.sections = sections; return;
    }
    NSMutableArray *fields = [NSMutableArray array];
    if ([_reason[@"hasDetails"] isEqual:@YES]) { CGXFormRow *d = [CGXFormRow rowWithKind:CGXFormRowLongText title:CGXL(@"Details")]; d.text = _details; d.placeholder = CGXL(@"What happened? (optional)"); d.maxLength = 4000; d.identifier = @"chat.report.details"; d.userInfo = @"details"; [fields addObject:d]; }
    for (NSDictionary *f in [_reason[@"additionalFields"] isKindOfClass:NSArray.class] ? _reason[@"additionalFields"] : @[]) {
        if (![f isKindOfClass:NSDictionary.class] || ![f[@"id"] isKindOfClass:NSString.class]) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:[f[@"type"] isEqual:@"multi_line_text"] ? CGXFormRowLongText : CGXFormRowText title:CGXText(f[@"placeholder"], f[@"id"])];
        r.placeholder = [f[@"required"] isEqual:@YES] ? CGXText(f[@"placeholder"], @"") : [NSString stringWithFormat:CGXL(@"%@ (optional)"), CGXText(f[@"placeholder"], @"")];
        r.text = _values[f[@"id"]]; r.maxLength = 4000; r.userInfo = @{@"field": f[@"id"]}; r.identifier = @"chat.report.field"; [fields addObject:r];
    }
    if (fields.count) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:fields]];
    CGXFormRow *consent = [CGXFormRow rowWithKind:CGXFormRowCheck title:CGXL(@"Send this conversation with the report")]; consent.checked = _consent; consent.userInfo = @"consent"; consent.identifier = @"chat.report.consent";
    CGXFormSection *c = [CGXFormSection sectionWithTitle:nil rows:@[consent]]; c.footer = CGXL(@"OpenAI reviews the report together with this conversation. Nothing is sent until you tap Send report."); [sections addObject:c];
    NSMutableArray *act = [NSMutableArray array];
    if ([_reason[@"linkURL"] isKindOfClass:NSString.class]) [act addObject:[self button:CGXL(@"More about this reason") info:@"link" identifier:@"chat.report.link"]];
    if ([_reason[@"canSubmit"] isEqual:@YES] && CGXAccountFeatureAvailable(_core, @"conversations.report")) { CGXFormRow *send = [self button:CGXL(@"Send report") info:@"send" identifier:@"chat.report.send"]; send.enabled = _consent; [act addObject:send]; }
    else [act addObject:[self note:CGXL(@"This reason cannot be sent from ChatGPT X.")]];
    CGXFormSection *a = [CGXFormSection sectionWithTitle:nil rows:act]; a.footer = _problem; [sections addObject:a];
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; if ([row.userInfo isEqual:@"details"]) { [_details release]; _details = [row.text copy]; }
    else if ([row.userInfo isKindOfClass:NSDictionary.class] && row.userInfo[@"field"]) _values[row.userInfo[@"field"]] = row.text ?: @"";
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo; NSDictionary *reasons = [self reasons];
    if ([i isKindOfClass:NSDictionary.class] && i[@"reason"]) {
        NSDictionary *r = i[@"reason"]; BOOL children = CGXReportChildren(reasons, r[@"id"]).count > 0;
        CGXReportScreen *next = [[[CGXReportScreen alloc] initWithCore:_core conversation:_conversationId reasons:reasons parent:(children ? r[@"id"] : nil) reason:(children ? nil : r)] autorelease];
        if (children) next.title = r[@"label"];
        [self.navigationController pushViewController:next animated:YES]; return;
    }
    if ([i isEqual:@"consent"]) { _consent = !_consent; [self render]; return; }
    if ([i isEqual:@"link"]) { NSURL *u = [NSURL URLWithString:_reason[@"linkURL"]]; if ([u.scheme.lowercaseString isEqual:@"https"]) [UIApplication.sharedApplication openURL:u]; return; }
    if ([i isEqual:@"send"]) {
        [self endEditing]; NSString *problem = nil;
        NSDictionary *p = _consent ? CGXReportRequest(_conversationId, reasons, _reason, _details, _values, &problem) : nil;
        if (!_consent) problem = CGXL(@"Allow sending this conversation with the report first.");
        [_problem release]; _problem = [problem copy]; if (!p) { [self render]; return; }
        UINavigationController *nc = self.navigationController; UIViewController *root = nil;
        for (UIViewController *v in nc.viewControllers) if ([v isKindOfClass:CGXReportScreen.class]) { NSUInteger k = [nc.viewControllers indexOfObject:v]; root = k ? nc.viewControllers[k - 1] : nil; break; }
        CGXRunMutationWithFeedback(self.view.window, _core, @"conversations.report", p, [@"conversations.report:" stringByAppendingString:_conversationId], @"locked.reconcile", CGXL(@"Report sent."), ^(NSDictionary *r) { (void)r; if (root && [nc.viewControllers containsObject:root]) [nc popToViewController:root animated:YES]; });
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_conversationId release]; [_parentId release]; [_reasons release]; [_reason release]; [_values release]; [_details release]; [_problem release]; [super dealloc]; }
@end

#pragma mark - Memory used in an answer (memories.citations → feedback / correction)

@interface CGXCitationsScreen : CGXAccountFeatureForm <UIAlertViewDelegate> { NSString *_conversationId, *_messageId; NSDictionary *_target; UIAlertView *_alert; }
- (id)initWithCore:(CGXAPICore *)core conversation:(NSString *)cid message:(NSString *)mid;
// The answer text carries a memory marker: the model says it used memory even when
// the message metadata names no entry, so the empty state must not deny it.
@property (nonatomic) BOOL marked;
@end
@implementation CGXCitationsScreen
@synthesize marked = _marked;
- (id)initWithCore:(CGXAPICore *)core conversation:(NSString *)cid message:(NSString *)mid {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Memory used")])) { _conversationId = [cid copy]; _messageId = [mid copy]; self.tableView.accessibilityIdentifier = @"chat.citations.table"; }
    return self;
}
- (void)load { [_read perform:@"memories.citations" parameters:@{@"conversationId": _conversationId, @"messageId": _messageId}]; [self render]; }
- (NSDictionary *)page { NSDictionary *r = _read.result; return [r[@"messageId"] isEqual:_messageId] && [r[@"conversationId"] isEqual:_conversationId] ? r : nil; }
- (BOOL)canRate:(NSDictionary *)c { return [c[@"canFeedback"] isEqual:@YES] && CGXText([self page][@"revision"], nil) && (CGXAccountFeatureAvailable(_core, @"memories.feedback") || CGXAccountFeatureAvailable(_core, @"memories.correctCitation")); }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; NSDictionary *page = [self page];
    NSDictionary *kinds = @{@"user_instructions": CGXL(@"Your instructions"), @"user_memory": CGXL(@"Saved memory"), @"general_memory": CGXL(@"Memory"), @"past_conversation": CGXL(@"Earlier chat")};
    for (NSDictionary *c in [page[@"items"] isKindOfClass:NSArray.class] ? page[@"items"] : @[]) {
        if (![c isKindOfClass:NSDictionary.class] || !CGXText(c[@"id"], nil)) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(c[@"title"], CGXL(@"Untitled"))];
        NSString *rating = [c[@"feedback"] isEqual:@"positive"] ? CGXL(@"Rated helpful") : [c[@"feedback"] isEqual:@"negative"] ? CGXL(@"Rated not helpful") : nil;
        r.subtitle = [[NSArray arrayWithObjects:(kinds[c[@"kind"]] ?: CGXL(@"Memory")), (CGXText(c[@"snippet"], nil) ?: @""), nil] componentsJoinedByString:@" · "];
        r.value = rating; r.glyph = [c[@"kind"] isEqual:@"past_conversation"] ? @"compose" : @"brain"; r.tile = CGXTilePurple; r.identifier = @"chat.citations.row";
        BOOL rate = [self canRate:c]; r.enabled = rate; r.disclosure = rate; r.userInfo = rate ? c : nil; [rows addObject:r];
    }
    [self addStateOf:_read to:rows empty:_marked ? CGXL(@"This answer used your saved memory, but ChatGPT did not say which part.") : CGXL(@"This answer did not use your memory.") hasItems:rows.count > 0 identifier:@"chat.citations"];
    if (!page && !_read.busy && !_read.error && _read.result) [rows addObject:[self note:CGXL(@"The answer could not be matched. Read it again.")]];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if (rows.count && page) s.footer = CGXL(@"What ChatGPT remembered and used for this answer. Tap one to rate it or correct it.");
    self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class]) { [super form:f didSelectRow:row]; return; }
    NSDictionary *c = row.userInfo; [_target release]; _target = [c retain];
    NSMutableArray *b = [NSMutableArray array], *k = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(_core, @"memories.feedback")) {
        if (![c[@"feedback"] isEqual:@"positive"]) { [b addObject:CGXL(@"Helpful")]; [k addObject:@"positive"]; }
        if (![c[@"feedback"] isEqual:@"negative"]) { [b addObject:CGXL(@"Not helpful")]; [k addObject:@"negative"]; }
        if ([c[@"feedback"] isKindOfClass:NSString.class]) { [b addObject:CGXL(@"Clear rating")]; [k addObject:@"clear"]; }
    }
    if (CGXAccountFeatureAvailable(_core, @"memories.correctCitation")) { [b addObject:CGXL(@"Correct this…")]; [k addObject:@"correct"]; }
    CGXShowActionSheet(self.view.window ?: self.view, row.title, b, nil, ^(NSInteger n, NSString *t) {
        (void)t; if (n < 0 || (NSUInteger)n >= k.count) return; NSString *key = k[(NSUInteger)n];
        if ([key isEqual:@"correct"]) {
            UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXL(@"Correct this memory") message:CGXL(@"Say what is wrong. ChatGPT uses your correction from now on.") delegate:self cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Send"), nil] autorelease];
            a.alertViewStyle = UIAlertViewStylePlainTextInput; [_alert release]; _alert = [a retain]; [a show]; return;
        }
        [self feedback:[key isEqual:@"clear"] ? (id)NSNull.null : key];
    });
}
- (NSDictionary *)base { NSDictionary *p = [self page]; NSString *rev = CGXText(p[@"revision"], nil), *cit = CGXText(_target[@"id"], nil); return rev && cit ? @{@"expectedRevision": rev, @"conversationId": _conversationId, @"messageId": _messageId, @"citationId": cit} : nil; }
- (void)feedback:(id)value {
    if (!_target || ![self base]) return; NSMutableDictionary *p = [[[self base] mutableCopy] autorelease]; p[@"feedback"] = value;
    CGXRunMutationWithFeedback(self.view.window, _core, @"memories.feedback", p, [NSString stringWithFormat:@"memories.feedback:%@:%@", _messageId, _target[@"id"]], @"memories.reconcile", CGXL(@"Thanks for the rating."), ^(NSDictionary *r) { (void)r; [self load]; });
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if (a == _alert) { [_alert autorelease]; _alert = nil; }
    if (i == a.cancelButtonIndex || !_target || ![self base]) return;
    NSString *text = Trim([a textFieldAtIndex:0].text); if (!text.length || text.length > 8000) { CGXSay(self.view.window, CGXL(@"Write the correction first.")); return; }
    NSMutableDictionary *p = [[[self base] mutableCopy] autorelease]; p[@"correction"] = text;
    CGXRunMutationWithFeedback(self.view.window, _core, @"memories.correctCitation", p, [NSString stringWithFormat:@"memories.correctCitation:%@:%@", _messageId, _target[@"id"]], @"memories.reconcile", CGXL(@"Correction sent."), ^(NSDictionary *r) { (void)r; [self load]; });
}
- (void)dealloc { _alert.delegate = nil; [_alert dismissWithClickedButtonIndex:_alert.cancelButtonIndex animated:NO]; [_alert release]; [_conversationId release]; [_messageId release]; [_target release]; [super dealloc]; }
@end

#pragma mark - Mention an app (composer.mentions.list)

@interface CGXMentionPicker : CGXAccountFeatureForm { NSString *_query; NSTimer *_timer; void (^_chosen)(NSDictionary *); }
- (id)initWithCore:(CGXAPICore *)core chosen:(void (^)(NSDictionary *mention))chosen;
@end
@implementation CGXMentionPicker
- (id)initWithCore:(CGXAPICore *)core chosen:(void (^)(NSDictionary *))chosen {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Mention an app")])) { _chosen = [chosen copy]; self.tableView.accessibilityIdentifier = @"chat.mentions.table"; }
    return self;
}
- (void)load { [_read perform:@"composer.mentions.list" parameters:@{@"query": _query ?: @""}]; [self render]; }
- (void)render {
    CGXFormRow *q = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Search")]; q.text = _query; q.placeholder = CGXL(@"App name"); q.maxLength = 240; q.identifier = @"chat.mentions.search";
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *m in [_read.result[@"items"] isKindOfClass:NSArray.class] ? _read.result[@"items"] : @[]) {
        if (![m isKindOfClass:NSDictionary.class] || !CGXText(m[@"id"], nil) || !CGXText(m[@"name"], nil)) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:m[@"name"]]; r.subtitle = CGXText(m[@"description"], nil); r.glyph = @"at"; r.tile = CGXTilePurple; r.userInfo = m; r.identifier = @"chat.mentions.row"; [rows addObject:r];
    }
    [self addStateOf:_read to:rows empty:(_query.length ? CGXL(@"Nothing found.") : CGXL(@"No apps can be mentioned on this account.")) hasItems:rows.count > 0 identifier:@"chat.mentions"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows]; s.footer = CGXL(@"The app you mention helps with the next message. It may read what you write in it.");
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:@[q]], s];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; NSString *t = Trim(row.text); if ([t isEqual:_query ?: @""]) return; [_query release]; _query = [t copy];
    [_timer invalidate]; _timer = [NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(fire:) userInfo:nil repeats:NO];
}
- (void)fire:(NSTimer *)t { (void)t; _timer = nil; [self load]; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class]) { [super form:f didSelectRow:row]; return; }
    void (^c)(NSDictionary *) = [[_chosen copy] autorelease]; NSDictionary *m = row.userInfo; [self endEditing];
    [self.navigationController popViewControllerAnimated:YES]; if (c) c(m);
}
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [_timer invalidate]; _timer = nil; }
- (void)dealloc { [_timer invalidate]; [_query release]; [_chosen release]; [super dealloc]; }
@end

#pragma mark - Library folder chooser for a saved answer (library.favoriteFolders.list)

@interface CGXFolderChooser : CGXAccountFeatureForm { CGXOperationPager *_folders; void (^_chosen)(id parentId); }
- (id)initWithCore:(CGXAPICore *)core chosen:(void (^)(id parentId))chosen;
@end
@implementation CGXFolderChooser
- (id)initWithCore:(CGXAPICore *)core chosen:(void (^)(id))chosen {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Move to folder")])) {
        _chosen = [chosen copy]; _folders = [[self pager:@"library.favoriteFolders.list" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"] retain];
        self.tableView.accessibilityIdentifier = @"chat.saved.folders";
    }
    return self;
}
- (void)load { [_folders reload]; [self render]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array];
    CGXFormRow *root = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"Library (no folder)")]; root.glyph = @"library"; root.tile = CGXTileTeal; root.userInfo = @{@"parent": NSNull.null}; root.identifier = @"chat.saved.folder"; [rows addObject:root];
    for (NSDictionary *n in _folders.items) {
        if (![n[@"kind"] isEqual:@"directory"]) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(n[@"name"], CGXL(@"Folder"))]; r.glyph = @"folder"; r.tile = CGXTileTeal; r.userInfo = @{@"parent": n[@"id"]}; r.identifier = @"chat.saved.folder"; [rows addObject:r];
    }
    [self addStateOfPager:_folders to:rows empty:nil identifier:@"chat.saved.folders"];
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class] || !row.userInfo[@"parent"]) { [super form:f didSelectRow:row]; return; }
    void (^c)(id) = [[_chosen copy] autorelease]; id parent = row.userInfo[@"parent"];
    [self.navigationController popViewControllerAnimated:YES]; if (c) c(parent);
}
- (void)dealloc { [_folders release]; [_chosen release]; [super dealloc]; }
@end

#pragma mark - Saved items of an answer (library.entity.*, trusted host descriptors only)

@interface CGXEntitiesScreen : CGXAccountFeatureForm { NSArray *_entities; NSMutableDictionary *_status; NSMutableArray *_calls; }
- (id)initWithCore:(CGXAPICore *)core entities:(NSArray *)entities;
@end
@implementation CGXEntitiesScreen
- (id)initWithCore:(CGXAPICore *)core entities:(NSArray *)entities {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Saved items")])) { _entities = [entities copy]; _status = [NSMutableDictionary new]; _calls = [NSMutableArray new]; self.tableView.accessibilityIdentifier = @"chat.entities.table"; }
    return self;
}
- (void)load {
    [_calls removeAllObjects]; [_status removeAllObjects];
    for (NSDictionary *e in _entities) { CGXScopedOperation *c = [self call]; [_calls addObject:c]; [c perform:@"library.entity.status" parameters:@{@"referenceId": e[@"referenceId"]}]; }
    [self render];
}
- (NSDictionary *)statusOf:(NSDictionary *)e { for (CGXScopedOperation *c in _calls) if ([c.result[@"referenceId"] isEqual:e[@"referenceId"]]) return c.result; return nil; }
- (CGXScopedOperation *)callOf:(NSUInteger)i { return i < _calls.count ? _calls[i] : nil; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; NSUInteger i = 0;
    for (NSDictionary *e in _entities) {
        CGXScopedOperation *c = [self callOf:i++]; NSDictionary *s = [self statusOf:e];
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(e[@"title"], CGXL(@"Untitled"))]; r.subtitle = CGXText(e[@"category"], nil); r.glyph = @"star"; r.tile = CGXTileYellow; r.identifier = @"chat.entities.row";
        r.busy = c.busy; r.value = c.error ? CGXL(@"Unknown") : s ? ([s[@"isSaved"] isEqual:@YES] ? CGXL(@"Saved") : CGXL(@"Not saved")) : nil;
        BOOL act = s && (CGXAccountFeatureAvailable(_core, @"library.entity.set") || ([s[@"isSaved"] isEqual:@YES] && CGXAccountFeatureAvailable(_core, @"library.entity.move")));
        r.enabled = act; r.disclosure = act; r.userInfo = act ? @{@"entity": e, @"status": s} : nil; [rows addObject:r];
    }
    CGXFormSection *sec = [CGXFormSection sectionWithTitle:nil rows:rows]; sec.footer = CGXL(@"Places, products and images from this answer that you can keep in your Library.");
    self.sections = @[sec];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class] || !row.userInfo[@"entity"]) { [super form:f didSelectRow:row]; return; }
    NSDictionary *e = row.userInfo[@"entity"], *s = row.userInfo[@"status"]; BOOL saved = [s[@"isSaved"] isEqual:@YES];
    NSMutableArray *b = [NSMutableArray array], *k = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(_core, @"library.entity.set")) { [b addObject:saved ? CGXL(@"Remove from Library") : CGXL(@"Save to Library")]; [k addObject:@"set"]; }
    if (saved && CGXAccountFeatureAvailable(_core, @"library.entity.move") && CGXAccountFeatureAvailable(_core, @"library.favoriteFolders.list")) { [b addObject:CGXL(@"Move to folder…")]; [k addObject:@"move"]; }
    NSString *ref = e[@"referenceId"];
    CGXShowActionSheet(self.view.window ?: self.view, row.title, b, nil, ^(NSInteger n, NSString *t) {
        (void)t; if (n < 0 || (NSUInteger)n >= k.count) return;
        if ([k[(NSUInteger)n] isEqual:@"set"]) { CGXRunMutationWithFeedback(self.view.window, _core, @"library.entity.set", @{@"referenceId": ref, @"isSaved": @(!saved)}, [@"library.entity.set:" stringByAppendingString:ref], @"catalog.reconcile", saved ? CGXL(@"Removed from Library.") : CGXL(@"Saved to Library."), ^(NSDictionary *r) { (void)r; [self load]; }); return; }
        [self.navigationController pushViewController:[[[CGXFolderChooser alloc] initWithCore:_core chosen:^(id parent) {
            CGXRunMutationWithFeedback(self.view.window, _core, @"library.entity.move", @{@"referenceId": ref, @"parentId": parent}, [@"library.entity.move:" stringByAppendingString:ref], @"catalog.reconcile", CGXL(@"Moved."), ^(NSDictionary *r) { (void)r; [self load]; });
        }] autorelease] animated:YES];
    });
}
- (void)dealloc { [_entities release]; [_status release]; [_calls release]; [super dealloc]; }
@end

#pragma mark - Helper

@interface CGXConversationFeatureActions () <CGXChatModelDelegate> {
    CGXAPICore *_core; id<CGXConversationInteractionHost> _host; CGXConversationInteractions *_conversationInteractions; CGXModelCatalog *_catalog;
    NSDictionary *_gpt; NSMutableArray *_mentions; NSDictionary *_handoff; NSString *_handoffFor, *_saveMessage;
    CGXScopedOperation *_aux; NSUInteger _life; BOOL _handoffRead, _workForHandoff, _autoChecked;
}
@end

@implementation CGXConversationFeatureActions
@synthesize catalog = _catalog, gpt = _gpt;
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host interactions:(CGXConversationInteractions *)interactions {
    if ((self = [super init])) {
        _core = [core retain]; _host = host; _conversationInteractions = [interactions retain]; _mentions = [NSMutableArray new];
        _aux = [[CGXScopedOperation alloc] initWithCore:core]; _aux.delegate = self;
        __block CGXConversationFeatureActions *me = self; // the conversation interaction coordinator is detached before this one is released
        _conversationInteractions.sendFinished = ^(NSString *op, NSDictionary *r) { [me sendFinished:op result:r]; };
    }
    return self;
}
- (UIView *)hud { UIViewController *p = [_host interactionPresenter]; return p.view.window ?: p.view; }
- (void)say:(NSString *)t { CGXSay([self hud], t); }
- (BOOL)temporary { return [[_host interactionDraftRequest][@"temporary"] boolValue]; }
- (NSString *)cid { NSString *c = [_host interactionConversationId]; return RealId(c) ? c : nil; }
- (BOOL)realMessage:(NSDictionary *)r { return RealId(r[@"id"]) && [self cid] && ![self temporary]; }
- (void)chatModelDidChange:(id)m { if (m == _aux) [self auxChanged]; }

#pragma mark Send modes (GPT, Work, mentions)

- (void)applyMode:(NSDictionary *)mode { [_conversationInteractions setSendMode:mode]; [_host interactionRender]; }
- (void)setGPT:(NSDictionary *)gpt {
    if (![gpt isKindOfClass:NSDictionary.class] || !CGXText(gpt[@"id"], nil) || !CGXAccountFeatureAvailable(_core, @"gpts.send")) return;
    [_gpt release]; _gpt = [@{@"id": gpt[@"id"], @"name": CGXText(gpt[@"name"], CGXL(@"GPT"))} copy];
    NSString *gid = _gpt[@"id"];
    [self applyMode:@{@"operation": @"gpts.send", @"reconcile": @"connectors.operation.reconcile", @"title": _gpt[@"name"], @"glyph": @"gpt", @"chip": @(CGXChipPurple), @"sticky": @YES,
                      @"build": [[^NSDictionary *(NSString *text) { (void)text; return @{@"gptId": gid}; } copy] autorelease]}];
}
- (void)sendFinished:(NSString *)op result:(NSDictionary *)r {
    if ([op isEqual:@"gpts.send"] && _gpt && RealId(r[@"conversationId"])) { if (!gGPTChats) gGPTChats = [NSMutableDictionary new]; gGPTChats[r[@"conversationId"]] = _gpt; }
    if ([op isEqual:@"composer.mentions.send"]) [_mentions removeAllObjects];
}
- (void)conversationLoaded {
    NSString *cid = [self cid]; if (!cid) return;
    NSDictionary *g = gGPTChats[cid]; if (g && !_conversationInteractions.sendMode && !_conversationInteractions.toolMode) [self setGPT:g]; // a GPT chat of this session keeps talking to its GPT
    if (!_handoffRead && ![self temporary] && CGXAccountFeatureAvailable(_core, @"work.handoff.get")) { _handoffRead = YES; [_handoffFor release]; _handoffFor = [cid copy]; [_aux perform:@"work.handoff.get" parameters:@{@"conversationId": cid}]; }
}
// Called on appearance and again when the catalog becomes ready: the latch is set only once a
// request actually started (or the cached observation applied); a stop signal ends automatic reads
// for this context (CGXAutoPreference), and the draft and chosen model are never touched by a failure.
- (void)newChatOpened {
    if (_autoChecked || [_host interactionConversationId] || !_catalog || !_catalog.loaded || _catalog.chosenModelId || !CGXAccountFeatureAvailable(_core, @"modelControls.autoPreference.get")) return;
    NSUInteger life = _life; CGXModelCatalog *catalog = _catalog;
    _autoChecked = [[CGXAutoPreference forCore:_core] request:^(NSDictionary *r) {
        if (life != _life || !_host || catalog != _catalog || catalog.chosenModelId || [_host interactionConversationId]) return;
        NSString *model = [r[@"selection"] isKindOfClass:NSDictionary.class] ? r[@"selection"][@"modelId"] : nil;
        if ([r[@"prefersAuto"] isEqual:@YES] && [r[@"eligible"] isEqual:@YES] && [r[@"selection"][@"lane"] isEqual:@"auto"] && [catalog modeForModel:model]) [catalog select:model]; // the stored preference: new chats start on Auto
    }];
}
- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions {
    if ([self temporary] || _gpt) return;
    if (CGXAccountFeaturesAvailable(_core, @[@"work.models", @"work.send"])) { CGXActivityItem *i = [CGXActivityItem itemWithTitle:CGXL(@"Work") glyph:@"bag" tile:CGXTileGraphite]; i.on = [_conversationInteractions.sendMode[@"operation"] isEqual:@"work.send"]; [items addObject:i]; [actions addObject:@"account-feature:work"]; }
}
- (BOOL)handlePlusAction:(NSString *)a {
    if ([a isEqual:@"account-feature:mention"]) {
        CGXMentionPicker *p = [[[CGXMentionPicker alloc] initWithCore:_core chosen:^(NSDictionary *m) { [self insertMention:m]; }] autorelease];
        [[_host interactionPresenter].navigationController pushViewController:p animated:YES]; return YES;
    }
    if ([a isEqual:@"account-feature:work"]) {
        if ([_conversationInteractions.sendMode[@"operation"] isEqual:@"work.send"]) { [self applyMode:nil]; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, CGXL(@"Work is off")); return YES; }
        [_aux perform:@"work.models" parameters:@{}]; [CGXHUD showText:CGXL(@"Loading…") kind:CGXHUDTextOnly inView:[self hud] seconds:0.8]; return YES;
    }
    return NO;
}
- (void)insertMention:(NSDictionary *)m {
    if (!_host || !CGXAccountFeatureAvailable(_core, @"composer.mentions.send")) return;
    NSString *text = [_host interactionComposer].text ?: @"", *sep = text.length && ![text hasSuffix:@" "] && ![text hasSuffix:@"\n"] ? @" " : @"";
    NSString *token = [@"@" stringByAppendingString:m[@"name"]]; NSUInteger at = text.length + sep.length;
    if (at + token.length + 1 > 16000) { [self say:CGXL(@"The message is too long.")]; return; }
    if (_mentions.count >= 16) { [self say:CGXL(@"You can mention up to 16 apps in one message.")]; return; }
    [_host interactionSetDraftText:[NSString stringWithFormat:@"%@%@%@ ", text, sep, token]];
    [_mentions addObject:@{@"id": m[@"id"], @"name": m[@"name"], @"location": @(at)}];
    NSMutableArray *mentions = _mentions; UIView *hud = [self hud];
    [self applyMode:@{@"operation": @"composer.mentions.send", @"reconcile": @"connectors.operation.reconcile", @"title": CGXL(@"App mention"), @"glyph": @"at", @"chip": @(CGXChipPurple),
                      @"build": [[^NSDictionary *(NSString *t) { NSArray *r = CGXMentionRanges(t, mentions);
                          if (!r.count) { CGXSay(hud, CGXL(@"The app mention is no longer in the text. Mention the app again or turn the mode off.")); return nil; }
                          return @{@"mentions": r}; } copy] autorelease]}];
}
- (void)chooseWork:(NSArray *)models {
    NSMutableArray *titles = [NSMutableArray array], *ids = [NSMutableArray array];
    for (NSDictionary *m in models) if ([m isKindOfClass:NSDictionary.class] && CGXText(m[@"id"], nil)) { [titles addObject:CGXText(m[@"name"], m[@"id"])]; [ids addObject:m[@"id"]]; }
    if (!ids.count) { [self say:CGXL(@"Work is not available on this account.")]; return; }
    NSUInteger life = _life;
    CGXShowActionSheet([self hud], CGXL(@"Work does longer tasks with files, spreadsheets and documents. Choose the model for the next message."), titles, nil, ^(NSInteger n, NSString *t) {
        if (life != _life || !_host || n < 0 || (NSUInteger)n >= ids.count) return; NSString *model = ids[(NSUInteger)n];
        [self applyMode:@{@"operation": @"work.send", @"reconcile": @"connectors.operation.reconcile", @"title": [NSString stringWithFormat:CGXL(@"Work · %@"), t], @"glyph": @"bag", @"chip": @(CGXChipGreen),
                          @"build": [[^NSDictionary *(NSString *x) { (void)x; return @{@"modelId": model}; } copy] autorelease]}];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, CGXL(@"Work is on for the next message"));
    });
}

#pragma mark Answer «⋯»

- (BOOL)researchExportAvailable:(NSDictionary *)r {
    id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost();
    return [r[@"role"] isEqual:@"assistant"] && [r[@"researchReport"] isEqual:@YES] && [self realMessage:r] && CGXAccountFeatureAvailable(_core, @"research.exportPDF") && [h respondsToSelector:@selector(chatTakeExportURLs:)];
}
- (NSArray *)entitiesFor:(NSDictionary *)r {
    id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost(); if (![h respondsToSelector:@selector(chatSavedEntitiesForConversation:message:)] || ![self realMessage:r]) return nil;
    NSMutableArray *a = [NSMutableArray array];
    for (NSDictionary *e in [h chatSavedEntitiesForConversation:[self cid] message:r[@"id"]]) if ([e isKindOfClass:NSDictionary.class] && CGXIsUUIDString(e[@"referenceId"])) [a addObject:e];
    return a;
}
- (NSArray *)moreTitlesForRow:(NSDictionary *)r isLast:(BOOL)last {
    (void)last; NSMutableArray *t = [NSMutableArray array];
    if (![self realMessage:r] || [r[@"continued"] isEqual:@YES]) return t; // one entry per message, not per text chunk
    BOOL answer = [r[@"role"] isEqual:@"assistant"];
    if (CGXAccountFeatureAvailable(_core, @"conversations.branch")) [t addObject:CGXL(@"Branch into a new chat")];
    if (answer && CGXAccountFeaturesAvailable(_core, @[@"library.responses.list", @"library.response.set"])) [t addObject:CGXL(@"Save to Library…")];
    if (answer && [self entitiesFor:r].count && CGXAccountFeatureAvailable(_core, @"library.entity.status")) [t addObject:CGXL(@"Saved items…")];
    if (answer && CGXAccountFeatureAvailable(_core, @"memories.citations")) [t addObject:CGXL(@"Memory used")];
    if ([self researchExportAvailable:r]) [t addObject:CGXL(@"Research report as PDF")];
    if (CGXAccountFeaturesAvailable(_core, @[@"conversations.reportReasons", @"conversations.report"])) [t addObject:CGXL(@"Report…")];
    return t;
}
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)r {
    NSString *cid = [self cid], *mid = r[@"id"]; if (!cid || !RealId(mid)) return NO;
    UIViewController *p = [_host interactionPresenter];
    if ([title isEqual:CGXL(@"Branch into a new chat")]) { [self branch:mid]; return YES; }
    if ([title isEqual:CGXL(@"Save to Library…")]) { [_saveMessage release]; _saveMessage = [mid copy]; [_aux perform:@"library.responses.list" parameters:@{@"conversationId": cid, @"pageToken": NSNull.null}]; return YES; }
    if ([title isEqual:CGXL(@"Saved items…")]) { [p.navigationController pushViewController:[[[CGXEntitiesScreen alloc] initWithCore:_core entities:[self entitiesFor:r]] autorelease] animated:YES]; return YES; }
    if ([title isEqual:CGXL(@"Memory used")]) { CGXCitationsScreen *s = [[[CGXCitationsScreen alloc] initWithCore:_core conversation:cid message:mid] autorelease]; s.marked = CGXContentUsesMemory(r[@"text"]); [p.navigationController pushViewController:s animated:YES]; return YES; }
    if ([title isEqual:CGXL(@"Research report as PDF")]) { [self exportPDF:mid]; return YES; }
    if ([title isEqual:CGXL(@"Report…")]) { CGXRunAccountFeatureConversationAction(p, _core, @"report", @{@"id": cid}, [_host interactionNavigator]); return YES; }
    return NO;
}
- (void)branch:(NSString *)mid {
    NSString *cid = [self cid]; id<CGXConversationInteractionHost> host = _host; NSUInteger life = _life;
    CGXConfirm([self hud], CGXL(@"Start a new chat that continues from this message? This chat stays as it is."), CGXL(@"Branch into a new chat"), NO, ^{
        if (life != _life || !_host) return;
        CGXRunMutationWithFeedback([self hud], _core, @"conversations.branch", @{@"conversationId": cid, @"messageId": mid}, [@"conversations.branch:" stringByAppendingString:mid], @"locked.reconcile", CGXL(@"New chat created."), ^(NSDictionary *r) {
            NSString *n = [r[@"conversation"] isKindOfClass:NSDictionary.class] ? r[@"conversation"][@"id"] : nil;
            if (life == _life && _host == host && RealId(n)) [host chatOpenConversation:n];
        });
    });
}
- (void)savedState:(NSDictionary *)page message:(NSString *)mid {
    NSString *cid = [self cid]; if (!cid) return; NSDictionary *saved = nil;
    for (NSDictionary *i in [page[@"items"] isKindOfClass:NSArray.class] ? page[@"items"] : @[]) if ([i isKindOfClass:NSDictionary.class] && [i[@"messageId"] isEqual:mid]) saved = i;
    BOOL more = [page[@"nextPageToken"] isKindOfClass:NSString.class] && !saved; // only the first page was read: unknown beyond it
    NSMutableArray *b = [NSMutableArray array], *k = [NSMutableArray array];
    if (saved) { [b addObject:CGXL(@"Remove from Library")]; [k addObject:@"remove"]; if (CGXAccountFeaturesAvailable(_core, @[@"library.response.move", @"library.favoriteFolders.list"])) { [b addObject:CGXL(@"Move to folder…")]; [k addObject:@"move"]; } }
    else { [b addObject:CGXL(@"Save to Library")]; [k addObject:@"save"]; }
    NSString *title = saved ? CGXL(@"This answer is saved in your Library.") : more ? CGXL(@"Save this answer to your Library? (Saved answers of long chats may not all be listed.)") : CGXL(@"Save this answer to your Library? The saved copy keeps the answer as it is now.");
    NSUInteger life = _life;
    CGXShowActionSheet([self hud], title, b, nil, ^(NSInteger n, NSString *t) {
        (void)t; if (life != _life || !_host || n < 0 || (NSUInteger)n >= k.count) return; NSString *key = k[(NSUInteger)n];
        if ([key isEqual:@"move"]) {
            [[_host interactionPresenter].navigationController pushViewController:[[[CGXFolderChooser alloc] initWithCore:_core chosen:^(id parent) {
                CGXRunMutationWithFeedback([self hud], _core, @"library.response.move", @{@"conversationId": cid, @"messageId": mid, @"parentId": parent}, [@"library.response.move:" stringByAppendingString:mid], @"catalog.reconcile", CGXL(@"Moved."), nil);
            }] autorelease] animated:YES];
            return;
        }
        BOOL save = [key isEqual:@"save"];
        CGXRunMutationWithFeedback([self hud], _core, @"library.response.set", @{@"conversationId": cid, @"messageId": mid, @"isSaved": @(save)}, [@"library.response.set:" stringByAppendingString:mid], @"catalog.reconcile", save ? CGXL(@"Saved to Library.") : CGXL(@"Removed from Library."), nil);
    });
}
- (void)exportPDF:(NSString *)mid {
    NSString *cid = [self cid]; NSUInteger life = _life;
    CGXHUD *busy = [[CGXHUD showText:CGXL(@"Preparing the PDF…") kind:CGXHUDBusy inView:[self hud] seconds:0] retain];
    [_core perform:@"research.exportPDF" parameters:@{@"operationId": CGXNewOperationID(), @"conversationId": cid, @"messageId": mid} event:nil completion:^(NSDictionary *r, NSError *e) {
        [busy hide]; [busy autorelease]; if (life != _life || !_host) return;
        if (e) { [self say:[e.userInfo[@"code"] isEqual:@"not_found"] || [e.userInfo[@"code"] isEqual:@"invalid_request"] ? CGXL(@"Only a research report can be saved as PDF.") : CGXOperationErrorText(e)]; return; }
        id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost(); NSArray *urls = [h respondsToSelector:@selector(chatTakeExportURLs:)] ? [h chatTakeExportURLs:r[@"exportToken"]] : nil;
        if (!urls.count) { [self say:CGXL(@"The PDF was prepared but could not be handed to other apps.")]; return; }
        UIActivityViewController *a = [[[UIActivityViewController alloc] initWithActivityItems:urls applicationActivities:nil] autorelease];
        [CGXTheme presentActivityController:a fromViewController:[_host interactionPresenter] anchorView:nil];
    }];
}

#pragma mark Work handoff card

- (BOOL)handoffPending { return [_handoff[@"state"] isEqual:@"pending"] && RealId(_handoff[@"handoffId"]) && [_handoff[@"conversationId"] isEqual:[self cid]]; }
- (NSString *)answerRevisionForRow:(NSDictionary *)r isLast:(BOOL)last { return last && [self handoffPending] && [r[@"role"] isEqual:@"assistant"] && RealId(r[@"id"]) ? [@"handoff:" stringByAppendingString:_handoff[@"handoffId"]] : nil; }
- (void)configureAnswerRow:(NSDictionary *)r parts:(NSMutableArray *)parts isLast:(BOOL)last measuring:(BOOL)measuring {
    if (!last || ![self handoffPending] || ![r[@"role"] isEqual:@"assistant"] || !RealId(r[@"id"])) return;
    CGXTaskPartView *t = [[[CGXTaskPartView alloc] initWithGlyph:@"bag" tile:CGXTileGraphite] autorelease];
    t.title = CGXL(@"Continue in Work?"); t.subtitle = CGXText(_handoff[@"reason"], CGXL(@"ChatGPT suggests doing this task in Work mode.")); t.progress = -1;
    NSMutableArray *pills = [NSMutableArray array];
    if (CGXAccountFeaturesAvailable(_core, @[@"work.handoff.accept", @"work.models"])) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXL(@"Continue")]; if (!measuring) [b addTarget:self action:@selector(acceptHandoff) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.work.accept"; [pills addObject:b]; }
    if (CGXAccountFeatureAvailable(_core, @"work.handoff.decline")) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXL(@"No, thanks")]; if (!measuring) [b addTarget:self action:@selector(declineHandoff) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.work.decline"; [pills addObject:b]; }
    t.footerButtons = pills; [parts addObject:t];
}
- (void)acceptHandoff { if (![self handoffPending] || ![_host interactionIdle]) return; _workForHandoff = YES; if (![_aux perform:@"work.models" parameters:@{}]) _workForHandoff = NO; }
- (void)handoffWrite:(NSString *)op extra:(NSDictionary *)extra done:(NSString *)done {
    NSDictionary *h = [[_handoff retain] autorelease]; if (![self handoffPending]) return;
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:@{@"conversationId": h[@"conversationId"], @"handoffId": h[@"handoffId"]}]; [p addEntriesFromDictionary:extra];
    NSUInteger life = _life; id<CGXConversationInteractionHost> host = _host;
    CGXRunMutationWithFeedback([self hud], _core, op, p, [NSString stringWithFormat:@"%@:%@", op, h[@"handoffId"]], @"connectors.operation.reconcile", done, ^(NSDictionary *r) {
        if (life != _life || _host != host) return;
        [_handoff release]; _handoff = nil; [host interactionRender];
        if (RealId(r[@"conversationId"]) && ![r[@"conversationId"] isEqual:[host interactionConversationId]]) [host chatOpenConversation:r[@"conversationId"]]; else [host interactionReload];
    });
}
- (void)declineHandoff {
    NSUInteger life = _life;
    CGXConfirm([self hud], CGXL(@"Keep working in this chat without Work mode?"), CGXL(@"No, thanks"), NO, ^{ if (life == _life) [self handoffWrite:@"work.handoff.decline" extra:@{} done:CGXL(@"You stay in this chat.")]; });
}

#pragma mark Reads

- (void)auxChanged {
    if (_aux.busy) return; NSString *op = _aux.operation; NSDictionary *r = _aux.result;
    if ([op isEqual:@"work.handoff.get"]) {
        if (!_aux.error && [r[@"conversationId"] isEqual:_handoffFor] && [r[@"conversationId"] isEqual:[self cid]]) { [_handoff release]; _handoff = [r copy]; [_host interactionRender]; }
        return; // a failed offer read stays silent: nothing is offered
    }
    if (_aux.error) { _workForHandoff = NO; [self say:CGXOperationErrorText(_aux.error)]; return; }
    if ([op isEqual:@"work.models"]) {
        NSArray *items = [r[@"items"] isKindOfClass:NSArray.class] ? r[@"items"] : @[];
        if ([self handoffPending] && _workForHandoff) {
            _workForHandoff = NO; NSMutableArray *titles = [NSMutableArray array], *ids = [NSMutableArray array];
            for (NSDictionary *m in items) if ([m isKindOfClass:NSDictionary.class] && CGXText(m[@"id"], nil)) { [titles addObject:CGXText(m[@"name"], m[@"id"])]; [ids addObject:m[@"id"]]; }
            if (!ids.count) { [self say:CGXL(@"Work is not available on this account.")]; return; }
            NSUInteger life = _life;
            CGXShowActionSheet([self hud], CGXL(@"Continue this task in Work with:"), titles, nil, ^(NSInteger n, NSString *t) { (void)t; if (life == _life && n >= 0 && (NSUInteger)n < ids.count) [self handoffWrite:@"work.handoff.accept" extra:@{@"modelId": ids[(NSUInteger)n]} done:CGXL(@"Work started.")]; });
        } else [self chooseWork:items];
        return;
    }
    if ([op isEqual:@"library.responses.list"]) { NSString *mid = [[_saveMessage retain] autorelease]; if (mid) [self savedState:r message:mid]; return; }
}
- (BOOL)confirmLeaving:(void (^)(void))proceed {
    id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost(); NSString *draft = [h respondsToSelector:@selector(chatStagedScanDraftId)] ? [h chatStagedScanDraftId] : nil;
    if (!draft || !CGXIsUUIDString(draft) || !CGXAccountFeaturesAvailable(_core, @[@"scanDraft.leave", @"scanDraft.discard", @"scanDraft.keep"])) return NO;
    void (^go)(void) = [[proceed copy] autorelease]; NSUInteger life = _life;
    [_core perform:@"scanDraft.leave" parameters:@{@"draftId": draft} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (life != _life || !_host) return;
        if (e || ![r[@"requiresConfirmation"] isEqual:@YES] || !CGXIsUUIDString(r[@"confirmationToken"])) { if (!e && go) go(); else if (e) [self say:CGXOperationErrorText(e)]; return; }
        NSString *token = r[@"confirmationToken"], *title = [NSString stringWithFormat:@"%@\n%@", CGXText(r[@"title"], CGXL(@"Scanned pages")), CGXText(r[@"message"], @"")];
        CGXShowActionSheet([self hud], title, @[CGXL(@"Keep pages")], CGXL(@"Discard pages"), ^(NSInteger n, NSString *t) {
            (void)t; if (life != _life) return;
            if (n == -2) [_core perform:@"scanDraft.discard" parameters:@{@"operationId": CGXNewOperationID(), @"draftId": draft, @"confirmationToken": token, @"confirm": @YES} event:nil completion:^(NSDictionary *d, NSError *de) {
                if (life != _life) return; if (de || ![d[@"discarded"] isEqual:@YES]) { [self say:de ? CGXOperationErrorText(de) : CGXL(@"The pages were not discarded.")]; return; } if (go) go(); }];
            else [_core perform:@"scanDraft.keep" parameters:@{@"draftId": draft, @"confirmationToken": token} event:nil completion:^(NSDictionary *k, NSError *ke) { (void)k; (void)ke; }];
        });
    }];
    return YES;
}

#pragma mark Lifecycle

- (void)prepareForBackground { _life++; [_aux cancel]; }
- (void)detach { [self prepareForBackground]; _host = nil; _aux.delegate = nil; _conversationInteractions.sendFinished = nil; }
- (NSDictionary *)diagnostics { NSString *auxIssue = [_aux.error.userInfo[@"code"] isKindOfClass:NSString.class] ? _aux.error.userInfo[@"code"] : nil; NSString *issue = auxIssue ?: [CGXAutoPreference forCore:_core].lastIssue; return @{@"gpt": @(_gpt != nil), @"mentions": @(_mentions.count), @"handoff": @([self handoffPending]), @"sendMode": _conversationInteractions.sendMode[@"operation"] ?: @"", @"autoChecked": @(_autoChecked), @"lastIssue": issue ?: @"", @"auxIssue": auxIssue ?: @"", @"autoPreference": [[CGXAutoPreference forCore:_core] diagnostics] ?: @{}}; }
- (void)dealloc { [self detach]; [_aux release]; [_core release]; [_conversationInteractions release]; [_catalog release]; [_gpt release]; [_mentions release]; [_handoff release]; [_handoffFor release]; [_saveMessage release]; [super dealloc]; }
@end

#pragma mark - Chat «⋯» actions

NSArray *CGXAccountFeatureConversationActions(CGXAPICore *core, NSDictionary *v) {
    NSString *cid = v[@"id"]; NSMutableArray *a = [NSMutableArray array]; if (!RealId(cid)) return a;
    if (CGXAccountFeaturesAvailable(core, @[@"locked.status", @"locked.pin.verify", @"locked.conversations.lock"])) [a addObject:@{@"key": @"lock", @"title": CGXL(@"Lock chat…")}];
    if (CGXAccountFeaturesAvailable(core, @[@"conversations.reportReasons", @"conversations.report"])) [a addObject:@{@"key": @"report", @"title": CGXL(@"Report…")}];
    id<CGXAccountFeatureHost> h = CGXCurrentAccountFeatureHost();
    if ([h respondsToSelector:@selector(chatVoiceSessionIdForConversation:)] && [h chatVoiceSessionIdForConversation:cid] && CGXAccountFeatureAvailable(core, @"voice.usage.get")) [a addObject:@{@"key": @"voice", @"title": CGXL(@"Voice conversation")}];
    return a;
}
void CGXRunAccountFeatureConversationAction(UIViewController *host, CGXAPICore *core, NSString *key, NSDictionary *v, id<CGXChatNavigator> nav) {
    NSString *cid = v[@"id"]; UINavigationController *nc = [host isKindOfClass:UINavigationController.class] ? (id)host : host.navigationController; if (!RealId(cid) || !nc) return;
    UIViewController *c = nil;
    if ([key isEqual:@"lock"]) c = CGXCreateLockConversation(core, cid, CGXText(v[@"title"], nil), nav);
    else if ([key isEqual:@"report"]) c = [[[CGXReportScreen alloc] initWithCore:core conversation:cid reasons:nil parent:nil reason:nil] autorelease];
    else if ([key isEqual:@"voice"]) c = CGXCreateVoiceSession(core, cid);
    if (c) [nc pushViewController:c animated:YES];
}
