// GPT discovery: search, the user’s GPTs and discovery collections (one query per keyboard
// «Найти»), «Мои GPT» (gpts.personal) and the discovery collections (gpts.explore); a collection
// continues with gpts.category; then a GPT card (gpts.get) with its external actions
// (gpts.actions.get, read only) and «Начать чат» (gpts.send through the conversation's GPT mode).
// Every list keeps the service's opaque nextPageToken (sent back unchanged) and its own error and
// «Прочитать снова»: a failed «Мои GPT» is shown even when discovery succeeded, and vice versa.
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXChatModelDelegate.h"
#import "CGXGPTCatalogController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXGridViewController.h"
#import "CGXGlyph.h"

@interface CGXGPTCardController : CGXAccountFeatureForm { NSDictionary *_gpt; CGXScopedOperation *_actions; }
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav gpt:(NSDictionary *)gpt;
@end

static CGXGridItem *GPTItem(NSDictionary *g) {
    CGXGridItem *i = [CGXGridItem itemWithTitle:CGXText(g[@"name"], CGXL(@"Untitled")) subtitle:CGXText(g[@"description"], @"") glyph:@"gpt" tile:CGXTilePurple];
    i.userInfo = g; i.showsDisclosure = YES; return i;
}
static CGXGridItem *StateItem(NSString *title, NSString *glyph, id info) { CGXGridItem *i = [CGXGridItem itemWithTitle:title subtitle:nil glyph:glyph tile:CGXTileGray]; i.userInfo = info; return i; }
// The state rows of one list inside its own section: error + «Read again», «Show more», «Loading…».
static void PagerItems(CGXOperationPager *p, NSMutableArray *items) {
    if (p.busy) { [items addObject:StateItem(CGXL(@"Loading…"), @"clock", nil)]; return; }
    if (p.error) { CGXGridItem *e = StateItem(p.retryAvailable ? CGXL(@"Read again") : CGXOperationErrorText(p.error), @"regen", p.retryAvailable ? @{@"pager": p, @"action": @"retry"} : nil); e.subtitle = p.retryAvailable ? CGXOperationErrorText(p.error) : nil; [items addObject:e]; return; }
    if (p.hasMore) [items addObject:StateItem(CGXL(@"Show more"), @"down", @{@"pager": p, @"action": @"more"})];
}

#pragma mark - One collection (gpts.category)

@interface CGXGPTCategoryController : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate> { CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXOperationPager *_list; NSArray *_first; BOOL _loaded; }
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav category:(NSDictionary *)category;
@end
@implementation CGXGPTCategoryController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav category:(NSDictionary *)c {
    if ((self = [super initWithStyle:CGXGridStyleGPT title:CGXText(c[@"name"], CGXL(@"GPT"))])) {
        _core = [core retain]; _nav = nav; self.delegate = self; self.emptyGlyph = @"gpt"; _first = [c[@"gpts"] isKindOfClass:NSArray.class] ? [c[@"gpts"] copy] : [@[] retain];
        _list = [[CGXOperationPager alloc] initWithCore:core operation:@"gpts.category" parameters:@{@"categoryId": c[@"id"]} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _list.delegate = self;
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.gpts.category"; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [_list reload]; } [self render]; }
- (void)chatModelDidChange:(id)m { (void)m; [self render]; }
- (void)render {
    if (![self isViewLoaded]) return;
    NSMutableArray *items = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *g in _list.loaded ? _list.items : _first) if ([g isKindOfClass:NSDictionary.class] && CGXText(g[@"id"], nil) && ![seen containsObject:g[@"id"]]) { [seen addObject:g[@"id"]]; [items addObject:GPTItem(g)]; }
    PagerItems(_list, items);
    self.sections = items.count ? @[[CGXGridSection sectionWithTitle:nil items:items]] : @[];
    self.emptyTitle = self.title; self.emptyText = _list.loaded && !_list.items.count ? CGXL(@"This collection is empty.") : nil;
    [self reloadData];
}
- (void)grid:(CGXGridViewController *)g didSelectItem:(CGXGridItem *)item {
    (void)g; id i = item.userInfo;
    if ([i isKindOfClass:NSDictionary.class] && [i[@"pager"] isKindOfClass:CGXOperationPager.class]) { if ([i[@"action"] isEqual:@"retry"]) [i[@"pager"] retry]; else [i[@"pager"] loadMore]; [self render]; return; }
    if ([i isKindOfClass:NSDictionary.class] && i[@"id"]) [self.navigationController pushViewController:[[[CGXGPTCardController alloc] initWithCore:_core navigator:_nav gpt:i] autorelease] animated:YES];
}
- (void)dealloc { _list.delegate = nil; [_list cancel]; [_list release]; [_first release]; self.delegate = nil; [_core release]; [super dealloc]; }
@end

#pragma mark - GPT screen

@interface CGXGPTCatalogController : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav;
    CGXScopedOperation *_explore; CGXOperationPager *_mine, *_search; NSString *_query; BOOL _loaded;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav;
@end

@implementation CGXGPTCatalogController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav {
    // The screen IS the grid (like the Library screen): one view, one view controller.
    if ((self = [super initWithStyle:CGXGridStyleGPT title:CGXL(@"GPT")])) {
        _core = [core retain]; _nav = nav; self.delegate = self; self.emptyGlyph = @"gpt";
        if (CGXAccountFeatureAvailable(core, @"gpts.search")) self.searchPlaceholder = CGXL(@"Search GPTs");
        _explore = [[CGXScopedOperation alloc] initWithCore:core]; _explore.delegate = self;
        _mine = [[CGXOperationPager alloc] initWithCore:core operation:@"gpts.personal" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _mine.delegate = self;
        _search = [[CGXOperationPager alloc] initWithCore:core operation:@"gpts.search" parameters:@{@"query": @""} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _search.delegate = self;
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.gpts.table"; }
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [self load]; } [self render]; }
- (void)load {
    [_explore perform:@"gpts.explore" parameters:@{}];
    if (CGXAccountFeatureAvailable(_core, @"gpts.personal")) [_mine reload];
}
- (void)grid:(CGXGridViewController *)g searchTextDidChange:(NSString *)text {
    (void)g; if ([[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length]) return;
    [_query release]; _query = nil; [_search reset]; [self render]; // cleared: back to the collections, nothing sent
}
- (void)grid:(CGXGridViewController *)g searchDidSubmit:(NSString *)text {
    (void)g; NSString *q = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!q.length || q.length > 240) return;
    [_query release]; _query = [q copy]; _search.parameters = @{@"query": q}; [_search reload]; [self render];
}
- (void)chatModelDidChange:(id)m { (void)m; [self render]; }
- (void)render {
    if (![self isViewLoaded]) return;
    NSMutableArray *sections = [NSMutableArray array]; NSString *state = nil;
    if (_query) {
        NSMutableArray *items = [NSMutableArray array]; for (NSDictionary *g in _search.items) [items addObject:GPTItem(g)];
        if (items.count || _search.error || _search.hasMore) { PagerItems(_search, items); [sections addObject:[CGXGridSection sectionWithTitle:CGXL(@"Results") items:items]]; }
        state = _search.busy ? CGXL(@"Searching…") : _search.loaded ? CGXL(@"Nothing found.") : nil;
        self.emptyTitle = CGXL(@"Search GPTs");
    } else {
        // «Мои GPT»: its own section with its own error/retry/continuation, independent of discovery.
        if (CGXAccountFeatureAvailable(_core, @"gpts.personal")) {
            NSMutableArray *items = [NSMutableArray array]; for (NSDictionary *g in _mine.items) [items addObject:GPTItem(g)];
            PagerItems(_mine, items);
            if (items.count) [sections addObject:[CGXGridSection sectionWithTitle:CGXL(@"My GPTs") items:items]];
        }
        for (NSDictionary *c in [_explore.result[@"items"] isKindOfClass:NSArray.class] ? _explore.result[@"items"] : @[]) {
            if (![c isKindOfClass:NSDictionary.class]) continue;
            NSMutableArray *items = [NSMutableArray array]; for (NSDictionary *g in c[@"gpts"]) if ([g isKindOfClass:NSDictionary.class] && CGXText(g[@"id"], nil)) [items addObject:GPTItem(g)];
            if (CGXText(c[@"id"], nil) && CGXAccountFeatureAvailable(_core, @"gpts.category")) [items addObject:StateItem(CGXL(@"Show all"), @"down", @{@"category": c})];
            if (items.count) [sections addObject:[CGXGridSection sectionWithTitle:CGXText(c[@"name"], nil) items:items]];
        }
        if (_explore.error && CGXCanRetryRead(_explore.error)) [sections addObject:[CGXGridSection sectionWithTitle:nil items:@[StateItem(CGXL(@"Read again"), @"regen", @"explore-retry")]]];
        state = _explore.busy ? CGXL(@"Loading…") : _explore.error ? CGXOperationErrorText(_explore.error) : _explore.result ? CGXL(@"The service returned no GPTs.") : nil;
        if (_explore.error && sections.count) { CGXGridSection *last = sections.lastObject; last.footer = CGXOperationErrorText(_explore.error); }
        self.emptyTitle = CGXL(@"GPT");
    }
    self.sections = sections; self.emptyText = sections.count ? nil : state; [self reloadData];
}
- (void)grid:(CGXGridViewController *)g didSelectItem:(CGXGridItem *)item {
    (void)g; id i = item.userInfo;
    if ([i isEqual:@"explore-retry"]) { if (CGXCanRetryRead(_explore.error)) [_explore perform:@"gpts.explore" parameters:@{}]; [self render]; return; }
    if (![i isKindOfClass:NSDictionary.class]) return;
    if ([i[@"pager"] isKindOfClass:CGXOperationPager.class]) { if ([i[@"action"] isEqual:@"retry"]) [i[@"pager"] retry]; else [i[@"pager"] loadMore]; [self render]; return; }
    if (i[@"category"]) { [self.navigationController pushViewController:[[[CGXGPTCategoryController alloc] initWithCore:_core navigator:_nav category:i[@"category"]] autorelease] animated:YES]; return; }
    [self.navigationController pushViewController:[[[CGXGPTCardController alloc] initWithCore:_core navigator:_nav gpt:i] autorelease] animated:YES];
}
- (void)dealloc {
    _explore.delegate = nil; _mine.delegate = nil; _search.delegate = nil; [_explore cancel]; [_mine cancel]; [_search cancel];
    [_explore release]; [_mine release]; [_search release]; self.delegate = nil; [_core release]; [_query release]; [super dealloc];
}
@end

#pragma mark - GPT card

@implementation CGXGPTCardController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav gpt:(NSDictionary *)gpt {
    if ((self = [super initWithCore:core navigator:nav title:CGXText(gpt[@"name"], CGXL(@"GPT"))])) {
        _gpt = [gpt retain]; _actions = [[CGXScopedOperation alloc] initWithCore:core]; _actions.delegate = self;
        self.tableView.accessibilityIdentifier = @"chat.gpt.card";
    }
    return self;
}
- (void)load {
    if (!CGXText(_gpt[@"id"], nil)) return;
    if (CGXAccountFeatureAvailable(_core, @"gpts.get")) [_read perform:@"gpts.get" parameters:@{@"gptId": _gpt[@"id"]}];
    if (CGXAccountFeatureAvailable(_core, @"gpts.actions.get")) [_actions perform:@"gpts.actions.get" parameters:@{@"gptId": _gpt[@"id"]}];
    [self render];
}
- (NSDictionary *)fresh { return [_read.result[@"id"] isEqual:_gpt[@"id"]] ? _read.result : nil; }
- (BOOL)chatAvailable { NSDictionary *g = [self fresh]; return g && [g[@"canChat"] isEqual:@YES] && CGXAccountFeatureAvailable(_core, @"gpts.send") && [(id)_nav respondsToSelector:@selector(chatNewChatWithGPT:)]; }
- (void)render {
    NSDictionary *g = [self fresh] ?: _gpt; NSMutableArray *sections = [NSMutableArray array];
    CGXFormRow *head = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(g[@"name"], CGXL(@"GPT"))];
    head.subtitle = CGXText(g[@"description"], nil); head.glyph = @"gpt"; head.tile = CGXTilePurple; head.enabled = NO; head.identifier = @"chat.gpt.name";
    NSMutableArray *rows = [NSMutableArray arrayWithObject:head];
    [self addStateOf:_read to:rows empty:nil hasItems:YES identifier:@"chat.gpt"];
    CGXFormSection *top = [CGXFormSection sectionWithTitle:nil rows:rows];
    if ([self chatAvailable]) [rows addObject:[self button:CGXL(@"Start a chat") info:@"chat" identifier:@"chat.gpt.start"]];
    else if ([self fresh]) top.footer = [[self fresh][@"canChat"] isEqual:@NO] ? CGXL(@"This GPT is not available for chats on this account.") : CGXL(@"ChatGPT X cannot start a chat with a GPT.");
    top.rows = rows; [sections addObject:top];
    NSMutableArray *starters = [NSMutableArray array]; BOOL tap = [self chatAvailable];
    for (id s in [g[@"starters"] isKindOfClass:NSArray.class] ? g[@"starters"] : @[]) if ([s isKindOfClass:NSString.class] && [s length]) {
        CGXFormRow *r = tap ? [CGXFormRow rowWithKind:CGXFormRowValue title:s] : [CGXFormRow rowWithKind:CGXFormRowNote title:s];
        if (tap) { r.userInfo = @{@"starter": s}; r.disclosure = YES; } r.identifier = @"chat.gpt.starter"; [starters addObject:r];
    }
    if (starters.count) { CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Examples") rows:starters]; if (tap) s.footer = CGXL(@"Tap an example to put it into a new chat with this GPT. It is sent only when you tap Send."); [sections addObject:s]; }
    NSMutableArray *acts = [NSMutableArray array];
    for (NSDictionary *a in [_actions.result[@"items"] isKindOfClass:NSArray.class] ? _actions.result[@"items"] : @[]) if ([a isKindOfClass:NSDictionary.class] && CGXText(a[@"domain"], nil)) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:a[@"domain"]]; r.glyph = @"globe"; r.tile = CGXTileBlue; r.enabled = NO; [acts addObject:r]; }
    // Action permissions themselves change only on the first-party GPT page (gpts.actions.get says settingsOpened:false).
    if (acts.count && CGXGPTPageURL(_gpt[@"id"])) [acts addObject:[self button:CGXL(@"Action permissions on the website…") info:@"web" identifier:@"chat.gpt.actions.web"]];
    if (acts.count) { CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Actions") rows:acts]; s.footer = CGXL(@"This GPT can contact these external services. Allowing or blocking them happens on the ChatGPT website; ChatGPT X changes nothing here."); [sections addObject:s]; }
    else if (_actions.error) { NSMutableArray *er = [NSMutableArray arrayWithObject:[self note:CGXOperationErrorText(_actions.error)]]; if (CGXCanRetryRead(_actions.error)) [er addObject:[self button:CGXL(@"Read again") info:@"actions" identifier:@"chat.gpt.actions.retry"]]; [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Actions") rows:er]]; }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"web"]) {
        NSURL *u = CGXGPTPageURL(_gpt[@"id"]); if (!u) return;
        CGXConfirm(self.view.window ?: self.view, CGXL(@"Open this GPT on the ChatGPT website to manage its action permissions? Nothing changes in ChatGPT X."), CGXL(@"Open in Safari"), NO, ^{
            if ([UIApplication.sharedApplication openURL:u]) CGXSay(self.view.window, CGXL(@"Continue in Safari."));
        });
        return;
    }
    if ([i isEqual:@"actions"]) { [_actions perform:@"gpts.actions.get" parameters:@{@"gptId": _gpt[@"id"]}]; [self render]; return; }
    if (([i isEqual:@"chat"] || ([i isKindOfClass:NSDictionary.class] && i[@"starter"])) && [self chatAvailable]) {
        NSMutableDictionary *g = [[[self fresh] mutableCopy] autorelease]; if ([i isKindOfClass:NSDictionary.class]) g[@"starter"] = i[@"starter"];
        [(id)_nav chatNewChatWithGPT:g]; return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { _actions.delegate = nil; [_actions cancel]; [_actions release]; [_gpt release]; [super dealloc]; }
@end

UIViewController *CGXCreateGPTCatalog(CGXAPICore *core, id<CGXChatNavigator> nav) { return [[[CGXGPTCatalogController alloc] initWithCore:core navigator:nav] autorelease]; }
