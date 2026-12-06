// Library management (library.*; prototype s-tools.js libraryScreen): the destinations the
// Library grid shows above its files — «Files and folders» (browse with search, type and
// source filters, list/grid and name/service order, folders with their path, «New folder…»),
// «Favorites» (with favorite folders), «Trash» (restore, delete forever, empty), «Connected
// sources» (read-only provider browse/search) and «Use in answers» (auto context). A node card
// (library.node.get) offers rename, move to a folder (fresh destination path, no folder into
// itself or its subfolders), favorite and delete — each only when its operation is granted and
// the node can be changed. Every write: explicit tap (+ purpose-specific confirmation when it
// deletes), one operation ID through CGXRunMutationWithFeedback with catalog.reconcile, then a fresh read.
#import "../common/CGXMutationFeedback.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXLibraryManagement.h"
#import "CGXLibraryPresentation.h"
#import "CGXGridViewController.h"
#import "CGXGlyph.h"

static NSString *Intent(NSString *op, NSString *target) { return [NSString stringWithFormat:@"%@:%@", op, target ?: @"root"]; }
static BOOL NativeId(id v) {
    return [v isKindOfClass:NSString.class] && [v length] && [v length] <= 128 && ![v hasPrefix:@"external-"]
        && [v rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"] invertedSet]].location == NSNotFound;
}
static NSArray *Nodes(NSArray *items) { NSMutableArray *a = [NSMutableArray array]; for (id i in items) if (CGXLibraryNode(i)) [a addObject:i]; return a; }
static UIView *Host(UIViewController *c) { return c.view.window ?: c.view; }

static NSString *NodeSubtitle(NSDictionary *n) {
    NSMutableArray *a = [NSMutableArray array];
    if (CGXLibraryIsFolder(n)) [a addObject:CGXL(@"Folder")]; else [a addObject:CGXBytes(n[@"bytes"]) ?: CGXLibraryKindTitle(n)];
    NSString *d = CGXRelativeDate(n[@"updatedAt"]); if (d) [a addObject:d];
    if ([n[@"access"] isEqual:@"shared"] || [n[@"access"] isEqual:@"mounted"]) [a addObject:CGXLibraryAccessTitle(n[@"access"])];
    return [a componentsJoinedByString:@" · "];
}
static CGXTileColor NodeTile(NSDictionary *n) { return CGXLibraryIsFolder(n) ? CGXTileBlue : CGXLibraryIsPicture(n) ? CGXTileOrange : CGXTileGray; }
static CGXFormRow *NodeRow(NSDictionary *n, NSString *identifier, BOOL tappable) {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(n[@"name"], CGXL(@"Untitled"))];
    r.subtitle = NodeSubtitle(n); r.glyph = CGXLibraryNodeGlyph(n); r.tile = NodeTile(n);
    r.disclosure = tappable; r.enabled = tappable; r.userInfo = n; r.identifier = identifier; return r;
}

#pragma mark - Name prompt (stock UIAlertView with a text field; the delegate lives until the choice)

static NSMutableSet *gPrompts;
@interface CGXLibraryPrompt : NSObject <UIAlertViewDelegate> { void (^_done)(NSString *text); }
@end
@implementation CGXLibraryPrompt
+ (void)askTitle:(NSString *)title text:(NSString *)text confirm:(NSString *)confirm done:(void (^)(NSString *text))done {
    CGXLibraryPrompt *p = [[[CGXLibraryPrompt alloc] init] autorelease]; p->_done = [done copy];
    if (!gPrompts) gPrompts = [NSMutableSet new]; [gPrompts addObject:p];
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:title message:nil delegate:p cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:confirm, nil] autorelease];
    a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = text; [a textFieldAtIndex:0].autocapitalizationType = UITextAutocapitalizationTypeSentences;
    [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    [[self retain] autorelease]; [gPrompts removeObject:self]; a.delegate = nil;
    if (i != a.cancelButtonIndex && _done) _done([a textFieldAtIndex:0].text);
}
- (void)alertViewCancel:(UIAlertView *)a { a.delegate = nil; [[self retain] autorelease]; [gPrompts removeObject:self]; }
- (void)dealloc { [_done release]; [super dealloc]; }
@end

// Validated name → block, or an explanation HUD.
static void AskName(UIViewController *host, NSString *title, NSString *text, NSString *confirm, void (^named)(NSString *name)) {
    void (^n)(NSString *) = [[named copy] autorelease];
    [CGXLibraryPrompt askTitle:title text:text confirm:confirm done:^(NSString *t) {
        NSString *problem = nil, *name = CGXLibraryName(t, &problem);
        if (name) n(name); else CGXSay(Host(host), problem);
    }];
}
// library.folder.create under parentId (nil: the top level) after the name prompt.
static void CreateFolder(UIViewController *host, CGXAPICore *core, NSString *parentId, void (^created)(void)) {
    void (^c)(void) = [[created copy] autorelease];
    AskName(host, CGXL(@"New folder"), @"", CGXL(@"Create"), ^(NSString *name) {
        CGXRunMutationWithFeedback(Host(host), core, @"library.folder.create", @{@"parentId": parentId ?: (id)NSNull.null, @"name": name},
                         Intent(@"library.folder.create", [NSString stringWithFormat:@"%@/%@", parentId ?: @"root", name]), @"catalog.reconcile", CGXL(@"Folder created."), ^(NSDictionary *r) { (void)r; if (c) c(); });
    });
}

@interface CGXLibraryBrowser : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav; NSString *_directoryId, *_query, *_category, *_source;
    CGXOperationPager *_pager; CGXScopedOperation *_path, *_viewGet, *_viewSet; NSTimer *_timer; BOOL _loaded, _reloadAfterView; void (^_changed)(void);
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav directory:(NSString *)directoryId title:(NSString *)title changed:(void (^)(void))changed;
@end

@interface CGXLibraryNodeScreen : CGXAccountFeatureForm {
    NSString *_id, *_kind; NSDictionary *_seed; CGXScopedOperation *_fav, *_where; BOOL _favorites; void (^_changed)(NSString *change);
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav node:(NSDictionary *)node identifier:(NSString *)nodeId kind:(NSString *)kind favorites:(BOOL)favorites changed:(void (^)(NSString *change))changed;
@end

@interface CGXLibraryFolderPicker : CGXAccountFeatureForm {
    NSDictionary *_node; NSString *_dir; BOOL _favorites, _moveAfterCheck; CGXOperationPager *_list; CGXScopedOperation *_check; void (^_moved)(void);
}
- (id)initWithCore:(CGXAPICore *)core node:(NSDictionary *)node directory:(NSString *)directoryId title:(NSString *)title favorites:(BOOL)favorites moved:(void (^)(void))moved;
@end

#pragma mark - Files and folders (library.browse, view, path, folder.create)

@implementation CGXLibraryBrowser
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav directory:(NSString *)directoryId title:(NSString *)title changed:(void (^)(void))changed {
    if ((self = [super initWithStyle:CGXGridStyleLibrary title:title])) {
        _core = [core retain]; _nav = nav; _directoryId = [directoryId copy]; _changed = [changed copy]; self.delegate = self;
        self.searchPlaceholder = _directoryId ? CGXL(@"Search in this folder") : CGXL(@"Search files"); self.emptyGlyph = @"folder";
        _pager = [[CGXOperationPager alloc] initWithCore:core operation:@"library.browse" parameters:CGXLibraryBrowseParameters(_directoryId, @"", nil, nil) tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]; _pager.delegate = self;
        _path = [[CGXScopedOperation alloc] initWithCore:core]; _path.delegate = self;
        _viewGet = [[CGXScopedOperation alloc] initWithCore:core]; _viewGet.delegate = self;
        _viewSet = [[CGXScopedOperation alloc] initWithCore:core]; _viewSet.delegate = self;
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.library6.browser";
    UIBarButtonItem *b = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:@"sliders" size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:self action:@selector(options)] autorelease];
    b.accessibilityLabel = CGXL(@"Filters and view"); self.navigationItem.rightBarButtonItem = b;
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [self load]; } [self render]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [_timer invalidate]; _timer = nil; }
- (void)load {
    [_pager reload];
    if (_directoryId && CGXAccountFeatureAvailable(_core, @"library.folder.path")) [_path perform:@"library.folder.path" parameters:@{@"directoryId": _directoryId}];
    if (!_viewGet.result && !_viewGet.busy && CGXAccountFeatureAvailable(_core, @"library.view.get")) [_viewGet perform:@"library.view.get" parameters:@{}];
    [self render];
}
- (void)applyFilters { _pager.parameters = CGXLibraryBrowseParameters(_directoryId, _query, _category, _source); [_pager reload]; [self render]; }
- (NSDictionary *)currentView {
    for (NSDictionary *v in @[_viewSet.result ?: @{}, _viewGet.result ?: @{}, _pager.lastPage[@"view"] ?: @{}]) if ([v isKindOfClass:NSDictionary.class] && v[@"layout"] && v[@"sort"]) return v;
    return nil;
}
- (NSDictionary *)folder { NSDictionary *last = CGXLibraryNode([_path.result[@"items"] lastObject]); return [last[@"id"] isEqual:_directoryId] ? last : nil; }
- (BOOL)canCreate { return CGXAccountFeatureAvailable(_core, @"library.folder.create") && (!_directoryId || CGXLibraryCanMutate([self folder])); }
- (void)chatModelDidChange:(id)m {
    if (m == _viewSet && !_viewSet.busy && _viewSet.result && _reloadAfterView) { _reloadAfterView = NO; [_pager reload]; } // name order applies to pages read from now on
    if (m == _viewSet && !_viewSet.busy && _viewSet.error) { _reloadAfterView = NO; CGXSay(Host(self), CGXOperationErrorText(_viewSet.error)); }
    if (m == _path && [self folder]) self.title = CGXText([self folder][@"name"], self.title);
    [self render];
}
- (void)render {
    if (![self isViewLoaded]) return;
    NSDictionary *view = [self currentView]; self.showsGrid = [view[@"layout"] isEqual:@"grid"];
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *n in Nodes(_pager.items)) {
        CGXGridItem *g = [CGXGridItem itemWithTitle:CGXText(n[@"name"], CGXL(@"Untitled")) subtitle:NodeSubtitle(n) glyph:CGXLibraryNodeGlyph(n) tile:NodeTile(n)];
        g.fileIcon = !CGXLibraryIsFolder(n); g.showsDisclosure = YES; g.userInfo = n; [items addObject:g];
    }
    NSMutableArray *sections = [NSMutableArray array], *notes = [NSMutableArray array];
    if (_category || _source) [notes addObject:[NSString stringWithFormat:CGXL(@"Showing: %@ · %@."), CGXLibraryCategoryTitle(_category), CGXLibrarySourceTitle(_source)]];
    if ([view[@"sort"] isEqual:@"name"]) [notes addObject:CGXL(@"Sorted by name within each page the service returns.")];
    if (_pager.busy) [notes addObject:CGXL(@"Loading…")]; else if (_pager.error) [notes addObject:CGXOperationErrorText(_pager.error)];
    if (items.count) {
        CGXGridSection *s = [CGXGridSection sectionWithTitle:(_path.result ? CGXLibraryPathText(_path.result[@"items"]) : nil) items:items];
        s.footer = notes.count ? [notes componentsJoinedByString:@"\n"] : nil; [sections addObject:s];
    }
    CGXGridItem *more = nil;
    if (_pager.error && _pager.retryAvailable) { more = [CGXGridItem itemWithTitle:CGXL(@"Read again") subtitle:nil glyph:@"regen" tile:CGXTileGray]; more.userInfo = @"retry"; }
    else if (!_pager.busy && !_pager.error && _pager.hasMore) { more = [CGXGridItem itemWithTitle:CGXL(@"Show more") subtitle:nil glyph:@"down" tile:CGXTileGray]; more.userInfo = @"more"; }
    if (more) [sections addObject:[CGXGridSection sectionWithTitle:nil items:@[more]]];
    self.sections = sections;
    self.emptyTitle = _pager.busy ? CGXL(@"Loading…") : _query.length ? CGXL(@"Nothing found") : CGXL(@"No files");
    self.emptyText = _pager.error ? CGXOperationErrorText(_pager.error) : notes.count && !_pager.busy ? [notes componentsJoinedByString:@"\n"] : _directoryId ? CGXL(@"This folder is empty.") : CGXL(@"Your uploaded and created files appear here.");
    [self reloadData];
}
- (void)options {
    NSDictionary *view = [self currentView]; BOOL viewable = view && CGXAccountFeatureAvailable(_core, @"library.view.set");
    NSMutableArray *titles = [NSMutableArray array], *keys = [NSMutableArray array];
    void (^add)(NSString *, NSString *) = ^(NSString *t, NSString *k) { [titles addObject:t]; [keys addObject:k]; };
    add([NSString stringWithFormat:CGXL(@"Type: %@"), CGXLibraryCategoryTitle(_category)], @"category");
    add([NSString stringWithFormat:CGXL(@"Source: %@"), CGXLibrarySourceTitle(_source)], @"source");
    if (viewable) add([view[@"layout"] isEqual:@"grid"] ? CGXL(@"Show as list") : CGXL(@"Show as grid"), @"layout");
    if (viewable) add([view[@"sort"] isEqual:@"name"] ? CGXL(@"Service order") : CGXL(@"Sort by name"), @"sort");
    if ([self canCreate]) add(CGXL(@"New folder…"), @"create");
    if (_directoryId && CGXAccountFeatureAvailable(_core, @"library.node.get")) add(CGXL(@"Folder details"), @"details");
    CGXShowActionSheet(Host(self), nil, titles, nil, ^(NSInteger i, NSString *t) { (void)t; if (i >= 0 && (NSUInteger)i < keys.count) [self option:keys[(NSUInteger)i]]; });
}
- (void)option:(NSString *)key {
    NSDictionary *view = [self currentView];
    if ([key isEqual:@"category"] || [key isEqual:@"source"]) {
        BOOL cat = [key isEqual:@"category"]; NSArray *values = cat ? CGXLibraryCategories() : CGXLibrarySources();
        NSMutableArray *titles = [NSMutableArray arrayWithObject:(cat ? CGXLibraryCategoryTitle(nil) : CGXLibrarySourceTitle(nil))];
        for (NSString *v in values) [titles addObject:cat ? CGXLibraryCategoryTitle(v) : CGXLibrarySourceTitle(v)];
        CGXShowActionSheet(Host(self), (cat ? CGXL(@"File type") : CGXL(@"Source")), titles, nil, ^(NSInteger i, NSString *t) {
            (void)t; if (i < 0 || (NSUInteger)i > values.count) return;
            NSString *v = i == 0 ? nil : values[(NSUInteger)i - 1];
            if (cat) { [_category release]; _category = [v copy]; } else { [_source release]; _source = [v copy]; }
            [self applyFilters];
        });
    } else if ([key isEqual:@"layout"] || [key isEqual:@"sort"]) {
        BOOL layout = [key isEqual:@"layout"];
        NSString *l = layout ? ([view[@"layout"] isEqual:@"grid"] ? @"list" : @"grid") : view[@"layout"];
        NSString *s = layout ? view[@"sort"] : ([view[@"sort"] isEqual:@"name"] ? @"server" : @"name");
        _reloadAfterView = !layout;
        [_viewSet perform:@"library.view.set" parameters:@{@"layout": l, @"sort": s}]; [self render];
    } else if ([key isEqual:@"create"]) {
        CreateFolder(self, _core, _directoryId, ^{ [self load]; });
    } else if ([key isEqual:@"details"]) {
        NSString *selfId = _directoryId; UINavigationController *nc = self.navigationController; void (^changed)(void) = [[_changed copy] autorelease];
        CGXLibraryNodeScreen *c = [[[CGXLibraryNodeScreen alloc] initWithCore:_core navigator:_nav node:[self folder] identifier:selfId kind:@"directory" favorites:NO changed:^(NSString *change) {
            if (changed) changed();
            if ([change isEqual:@"renamed"] || [change isEqual:@"favorite"]) { [self load]; return; }
            NSUInteger at = [nc.viewControllers indexOfObject:self]; // moved/deleted: this folder's screen is no longer where it was
            if (at != NSNotFound && at > 0) [nc popToViewController:nc.viewControllers[at - 1] animated:YES]; else [self load];
        }] autorelease];
        [self.navigationController pushViewController:c animated:YES];
    }
}
- (void)grid:(CGXGridViewController *)g didSelectItem:(CGXGridItem *)item {
    (void)g; id i = item.userInfo;
    if ([i isEqual:@"more"]) { [_pager loadMore]; [self render]; return; }
    if ([i isEqual:@"retry"]) { [_pager retry]; [self render]; return; }
    NSDictionary *n = CGXLibraryNode(i); if (!n) return;
    if (CGXLibraryIsFolder(n)) {
        if (!NativeId(n[@"id"])) return;
        [self.navigationController pushViewController:[[[CGXLibraryBrowser alloc] initWithCore:_core navigator:_nav directory:n[@"id"] title:CGXText(n[@"name"], CGXL(@"Folder")) changed:^{ [self load]; }] autorelease] animated:YES];
        return;
    }
    UINavigationController *nc = self.navigationController;
    [nc pushViewController:[[[CGXLibraryNodeScreen alloc] initWithCore:_core navigator:_nav node:n identifier:n[@"id"] kind:@"file" favorites:NO changed:^(NSString *change) { (void)change; [self load]; }] autorelease] animated:YES];
}
// One read after typing pauses (0.45 s); the keyboard «Search» reads at once.
- (void)grid:(CGXGridViewController *)g searchTextDidChange:(NSString *)text {
    (void)g; [_timer invalidate]; _timer = nil;
    NSString *q = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if ([q isEqual:_query ?: @""]) return;
    [_query release]; _query = [q copy]; [_pager cancel];
    _timer = [NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(searchTimer:) userInfo:nil repeats:NO];
}
- (void)grid:(CGXGridViewController *)g searchDidSubmit:(NSString *)text {
    (void)g; (void)text; if (!_timer) return; [_timer invalidate]; _timer = nil; [self applyFilters];
}
- (void)searchTimer:(NSTimer *)t { (void)t; _timer = nil; [self applyFilters]; }
- (void)dealloc {
    [_timer invalidate]; self.delegate = nil;
    _pager.delegate = nil; [_pager cancel]; [_pager release]; _path.delegate = nil; [_path cancel]; [_path release];
    _viewGet.delegate = nil; [_viewGet cancel]; [_viewGet release]; _viewSet.delegate = nil; [_viewSet cancel]; [_viewSet release];
    [_core release]; [_directoryId release]; [_query release]; [_category release]; [_source release]; [_changed release]; [super dealloc];
}
@end

#pragma mark - Node card (library.node.get; rename, move, favorite, delete)

@implementation CGXLibraryNodeScreen
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav node:(NSDictionary *)node identifier:(NSString *)nodeId kind:(NSString *)kind favorites:(BOOL)favorites changed:(void (^)(NSString *))changed {
    if ((self = [super initWithCore:core navigator:nav title:CGXText(node[@"name"], [kind isEqual:@"directory"] ? CGXL(@"Folder") : CGXL(@"File"))])) {
        _id = [nodeId copy]; _kind = [kind copy]; _seed = [([node[@"id"] isEqual:nodeId] ? node : nil) copy]; _favorites = favorites; _changed = [changed copy];
        _fav = [self call]; _where = [self call];
        self.tableView.accessibilityIdentifier = @"chat.library6.node";
    }
    return self;
}
- (BOOL)isFile { return [_kind isEqual:@"file"]; }
- (void)load {
    if (CGXAccountFeatureAvailable(_core, @"library.node.get")) [_read perform:@"library.node.get" parameters:@{@"id": _id, @"kind": _kind}];
    if ([self isFile] && CGXAccountFeatureAvailable(_core, @"library.favorite.status")) [_fav perform:@"library.favorite.status" parameters:@{@"id": _id}];
    [self render];
}
- (NSDictionary *)node {
    NSDictionary *n = CGXLibraryNode(_read.result);
    if ([n[@"id"] isEqual:_id] && [n[@"kind"] isEqual:_kind]) return n;
    return _read.busy || _read.error || !CGXAccountFeatureAvailable(_core, @"library.node.get") ? _seed : nil;
}
- (BOOL)fresh { NSDictionary *n = CGXLibraryNode(_read.result); return [n[@"id"] isEqual:_id] && !_read.busy; } // writes only from a fresh card
- (BOOL)can:(NSString *)op { return [self fresh] && CGXLibraryCanMutate([self node]) && ![self node][@"trashedAt"] && CGXAccountFeatureAvailable(_core, op); }
- (void)chatModelDidChange:(id)m {
    if (m == _read && [self fresh]) {
        NSDictionary *n = [self node]; self.title = CGXText(n[@"name"], self.title);
        id parent = n[@"parentId"];
        if (NativeId(parent) && CGXAccountFeatureAvailable(_core, @"library.folder.path")) [_where perform:@"library.folder.path" parameters:@{@"directoryId": parent}];
        else [_where reset];
    }
    [super chatModelDidChange:m];
}
- (void)render {
    NSDictionary *n = [self node]; NSMutableArray *sections = [NSMutableArray array];
    if (!n) {
        NSMutableArray *rows = [NSMutableArray array];
        if (![self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.library6.node"]) [rows addObject:[self note:(CGXAccountFeatureAvailable(_core, @"library.node.get") ? CGXL(@"Loading…") : CGXL(@"This item cannot be read now."))]];
        self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; return;
    }
    CGXFormRow *head = NodeRow(n, @"chat.library6.node.name", NO); head.subtitle = CGXLibraryKindTitle(n);
    NSMutableArray *info = [NSMutableArray arrayWithObject:head];
    if (!CGXLibraryIsFolder(n) && CGXText(n[@"mediaType"], nil)) [info addObject:[self value:CGXL(@"Type") value:n[@"mediaType"] info:nil identifier:@"chat.library6.node.type"]];
    if (CGXBytes(n[@"bytes"])) [info addObject:[self value:CGXL(@"Size") value:CGXBytes(n[@"bytes"]) info:nil identifier:@"chat.library6.node.size"]];
    if (CGXRelativeDate(n[@"updatedAt"])) [info addObject:[self value:CGXL(@"Updated") value:CGXRelativeDate(n[@"updatedAt"]) info:nil identifier:@"chat.library6.node.updated"]];
    NSString *where = n[@"parentId"] == nil || n[@"parentId"] == NSNull.null ? CGXL(@"Library") : _where.result ? CGXLibraryPathText(_where.result[@"items"]) : nil;
    if (where) [info addObject:[self value:CGXL(@"Location") value:where info:nil identifier:@"chat.library6.node.location"]];
    [info addObject:[self value:CGXL(@"Access") value:CGXLibraryAccessTitle(n[@"access"]) info:nil identifier:@"chat.library6.node.access"]];
    if (n[@"trashedAt"] && n[@"trashedAt"] != NSNull.null) [info addObject:[self value:CGXL(@"In Trash since") value:(CGXRelativeDate(n[@"trashedAt"]) ?: CGXL(@"Unknown")) info:nil identifier:@"chat.library6.node.trashed"]];
    [self addStateOf:_read to:info empty:nil hasItems:YES identifier:@"chat.library6.node"];
    [sections addObject:[CGXFormSection sectionWithTitle:nil rows:info]];
    // Favorite state (files): library.favorite.status, then library.favorite.set on an explicit tap.
    if ([self isFile] && CGXAccountFeatureAvailable(_core, @"library.favorite.status")) {
        NSMutableArray *rows = [NSMutableArray array]; NSDictionary *f = [_fav.result[@"targetId"] isEqual:_id] ? _fav.result : nil;
        if (f) {
            BOOL on = [f[@"isFavorited"] isEqual:@YES];
            [rows addObject:[self value:CGXL(@"In favorites") value:(on ? CGXL(@"Yes") : CGXL(@"No")) info:nil identifier:@"chat.library6.node.favorite_state"]];
            if (![f[@"available"] isEqual:@YES]) [rows addObject:[self note:CGXL(@"This file cannot be added to favorites.")]];
            else if ([self can:@"library.favorite.set"]) [rows addObject:[self button:(on ? CGXL(@"Remove from favorites") : CGXL(@"Add to favorites")) info:@"favorite" identifier:@"chat.library6.node.favorite"]];
        } else [self addStateOf:_fav to:rows empty:nil hasItems:NO identifier:@"chat.library6.node.favorite_state"];
        if (rows.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Favorites") rows:rows]];
    }
    NSMutableArray *acts = [NSMutableArray array];
    if ([self can:@"library.node.rename"]) [acts addObject:[self button:CGXL(@"Rename…") info:@"rename" identifier:@"chat.library6.node.rename"]];
    if ([self can:@"library.node.move"] && (CGXAccountFeatureAvailable(_core, @"library.browse") || (_favorites && CGXAccountFeatureAvailable(_core, @"library.favoriteFolders.list")))) [acts addObject:[self button:CGXL(@"Move to folder…") info:@"move" identifier:@"chat.library6.node.move"]];
    if ([self can:@"library.node.delete"]) { CGXFormRow *d = [self button:CGXL(@"Move to Trash") info:@"delete" identifier:@"chat.library6.node.delete"]; d.destructive = YES; [acts addObject:d]; }
    CGXFormSection *a = [CGXFormSection sectionWithTitle:nil rows:acts];
    if ([self fresh] && !CGXLibraryCanMutate(n)) a.footer = CGXL(@"This item cannot be changed from ChatGPT X: it is shared with you, comes from a connected source or is managed by the service.");
    else if ([self fresh] && n[@"trashedAt"] && n[@"trashedAt"] != NSNull.null) a.footer = CGXL(@"This item is in Trash. Restore it from Trash first.");
    if (acts.count || a.footer) [sections addObject:a];
    self.sections = sections;
}
- (void)write:(NSString *)op parameters:(NSDictionary *)p done:(NSString *)done change:(NSString *)change {
    UINavigationController *nc = self.navigationController; void (^changed)(NSString *) = [[_changed copy] autorelease];
    CGXRunMutationWithFeedback(Host(self), _core, op, p, Intent(op, _id), @"catalog.reconcile", done, ^(NSDictionary *r) {
        (void)r; if (changed) changed(change);
        if ([change isEqual:@"deleted"]) { if (nc.topViewController == self) [nc popViewControllerAnimated:YES]; }
        else [self load]; // read the card again
    });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSDictionary *n = [self node]; id i = row.userInfo;
    if ([i isEqual:@"rename"] && [self can:@"library.node.rename"]) {
        NSString *old = CGXText(n[@"name"], @"");
        AskName(self, ([self isFile] ? CGXL(@"Rename file") : CGXL(@"Rename folder")), old, CGXL(@"Rename"), ^(NSString *name) {
            if ([name isEqual:old]) return;
            [self write:@"library.node.rename" parameters:@{@"id": _id, @"kind": _kind, @"name": name} done:CGXL(@"Renamed.") change:@"renamed"];
        });
        return;
    }
    if ([i isEqual:@"move"] && [self can:@"library.node.move"]) {
        UINavigationController *nc = self.navigationController; void (^changed)(NSString *) = [[_changed copy] autorelease];
        CGXLibraryFolderPicker *p = [[[CGXLibraryFolderPicker alloc] initWithCore:_core node:n directory:nil title:CGXL(@"Move to") favorites:_favorites moved:^{
            if ([nc.viewControllers containsObject:self]) [nc popToViewController:self animated:YES]; [self load]; if (changed) changed(@"moved");
        }] autorelease];
        [nc pushViewController:p animated:YES]; return;
    }
    if ([i isEqual:@"favorite"] && [self can:@"library.favorite.set"]) {
        BOOL on = ![_fav.result[@"isFavorited"] isEqual:@YES]; NSDictionary *p = CGXLibraryFavoriteParameters(_id, on); if (!p) return;
        [self write:@"library.favorite.set" parameters:p done:(on ? CGXL(@"Added to favorites.") : CGXL(@"Removed from favorites.")) change:@"favorite"]; return;
    }
    if ([i isEqual:@"delete"] && [self can:@"library.node.delete"]) {
        NSString *name = CGXText(n[@"name"], CGXL(@"Untitled"));
        NSString *q = [self isFile] ? [NSString stringWithFormat:CGXL(@"Move «%@» to Trash? You can restore it from Trash."), name]
                                    : [NSString stringWithFormat:CGXL(@"Move the folder «%@» and everything in it to Trash?"), name];
        CGXConfirm(Host(self), q, CGXL(@"Move to Trash"), YES, ^{ [self write:@"library.node.delete" parameters:@{@"id": _id, @"kind": _kind} done:CGXL(@"Moved to Trash.") change:@"deleted"]; });
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_id release]; [_kind release]; [_seed release]; [_changed release]; [super dealloc]; }
@end

#pragma mark - Folder picker for «Move to folder…»

@implementation CGXLibraryFolderPicker
- (id)initWithCore:(CGXAPICore *)core node:(NSDictionary *)node directory:(NSString *)dir title:(NSString *)title favorites:(BOOL)favorites moved:(void (^)(void))moved {
    if ((self = [super initWithCore:core navigator:nil title:title])) {
        _node = [node copy]; _dir = [dir copy]; _favorites = favorites && !dir && CGXAccountFeatureAvailable(core, @"library.favoriteFolders.list"); _moved = [moved copy];
        _list = _favorites ? [self pager:@"library.favoriteFolders.list" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"]
                           : [self pager:@"library.browse" parameters:CGXLibraryBrowseParameters(_dir, @"", nil, nil) tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
        _check = [self call];
        self.tableView.accessibilityIdentifier = @"chat.library6.picker";
    }
    return self;
}
- (void)load {
    [_list reload];
    if (_dir && CGXAccountFeatureAvailable(_core, @"library.folder.path")) [_read perform:@"library.folder.path" parameters:@{@"directoryId": _dir}];
    [self render];
}
- (NSString *)knownProblem { // what is already clear before the fresh check
    if (!_dir) return CGXLibraryMoveProblem(_node, nil, nil);
    if (!CGXAccountFeatureAvailable(_core, @"library.folder.path")) return CGXL(@"ChatGPT X cannot check this folder, so it cannot move items into it.");
    NSArray *path = _read.result[@"items"]; // only a path that ends at this folder tells anything yet
    return [CGXLibraryNode([path lastObject])[@"id"] isEqual:_dir] ? CGXLibraryMoveProblem(_node, _dir, path) : nil;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array], *top = [NSMutableArray array];
    NSString *problem = [self knownProblem];
    if (problem) [top addObject:[self note:problem]];
    else { CGXFormRow *b = [self button:CGXL(@"Move here") info:@"move" identifier:@"chat.library6.picker.move"]; b.busy = _check.busy; [top addObject:b]; }
    if (_check.error) [top addObject:[self note:CGXOperationErrorText(_check.error)]];
    NSString *where = !_dir ? CGXL(@"Library") : _read.result ? CGXLibraryPathText(_read.result[@"items"]) : nil;
    CGXFormSection *s = [CGXFormSection sectionWithTitle:where rows:top];
    s.footer = [NSString stringWithFormat:CGXL(@"«%@» is moved here."), CGXText(_node[@"name"], CGXL(@"Untitled"))];
    [sections addObject:s];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *n in Nodes(_list.items)) {
        if (!CGXLibraryIsFolder(n) || !NativeId(n[@"id"]) || [n[@"id"] isEqual:_node[@"id"]]) continue; // a folder is never offered inside itself
        [rows addObject:NodeRow(n, @"chat.library6.picker.folder", YES)];
    }
    BOOL state = [self addStateOfPager:_list to:rows empty:nil identifier:@"chat.library6.picker"];
    if (!rows.count && !state && _list.loaded) [rows addObject:[self note:CGXL(@"No folders here.")]];
    [sections addObject:[CGXFormSection sectionWithTitle:(_favorites ? CGXL(@"Favorite folders") : CGXL(@"Folders")) rows:rows]];
    self.sections = sections;
}
- (void)move {
    NSString *problem = CGXLibraryMoveProblem(_node, _dir, _check.result[@"items"]);
    if (problem) { CGXSay(Host(self), problem); [self render]; return; }
    void (^moved)(void) = [[_moved copy] autorelease];
    CGXRunMutationWithFeedback(Host(self), _core, @"library.node.move", @{@"id": _node[@"id"], @"kind": _node[@"kind"], @"parentId": _dir ?: (id)NSNull.null},
                     Intent(@"library.node.move", _node[@"id"]), @"catalog.reconcile", CGXL(@"Moved."), ^(NSDictionary *r) { (void)r; if (moved) moved(); });
}
- (void)chatModelDidChange:(id)m {
    if (m == _check && _moveAfterCheck && !_check.busy) { _moveAfterCheck = NO; if (_check.result && !_check.error) [self move]; }
    [super chatModelDidChange:m];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"move"]) {
        if ([self knownProblem] || _check.busy) return;
        if (!_dir) { [self move]; return; }
        _moveAfterCheck = YES; // the destination's path is read fresh right before the move
        if (![_check perform:@"library.folder.path" parameters:@{@"directoryId": _dir}]) _moveAfterCheck = NO;
        [self render]; return;
    }
    NSDictionary *n = CGXLibraryNode(i);
    if (n && CGXLibraryIsFolder(n)) {
        [self.navigationController pushViewController:[[[CGXLibraryFolderPicker alloc] initWithCore:_core node:_node directory:n[@"id"] title:CGXText(n[@"name"], CGXL(@"Folder")) favorites:NO moved:_moved] autorelease] animated:YES];
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_node release]; [_dir release]; [_moved release]; [super dealloc]; }
@end

#pragma mark - Trash (library.trash.list; restore, delete forever, empty)

@interface CGXLibraryTrash : CGXAccountFeatureForm { CGXOperationPager *_list; }
@end
@implementation CGXLibraryTrash
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) {
        _list = [self pager:@"library.trash.list" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
        self.tableView.accessibilityIdentifier = @"chat.library6.trash";
    }
    return self;
}
- (void)load { [_list reload]; [self render]; }
- (BOOL)actionable:(NSDictionary *)n { return !CGXLibraryIsFolder(n) && CGXLibraryCanMutate(n) && (CGXAccountFeatureAvailable(_core, @"library.node.restore") || CGXAccountFeatureAvailable(_core, @"library.node.deleteForever")); }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; BOOL folders = NO;
    for (NSDictionary *n in Nodes(_list.items)) { if (CGXLibraryIsFolder(n)) folders = YES; [rows addObject:NodeRow(n, @"chat.library6.trash.row", [self actionable:n])]; }
    [self addStateOfPager:_list to:rows empty:CGXL(@"Trash is empty.") identifier:@"chat.library6.trash"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    s.footer = folders ? CGXL(@"Files in Trash can be restored. Folders in Trash cannot be restored or deleted from ChatGPT X.") : CGXL(@"Files in Trash can be restored.");
    NSMutableArray *sections = [NSMutableArray arrayWithObject:s];
    if (CGXAccountFeatureAvailable(_core, @"library.trash.empty") && _list.loaded && _list.items.count) {
        CGXFormRow *e = [self button:CGXL(@"Empty Trash") info:@"empty" identifier:@"chat.library6.trash.empty"]; e.destructive = YES;
        CGXFormSection *x = [CGXFormSection sectionWithTitle:nil rows:@[e]]; x.footer = CGXL(@"Emptying Trash deletes every file in it forever, including files not shown yet."); [sections addObject:x];
    }
    self.sections = sections;
}
- (void)write:(NSString *)op parameters:(NSDictionary *)p target:(NSString *)target done:(NSString *)done {
    CGXRunMutationWithFeedback(Host(self), _core, op, p, Intent(op, target), @"catalog.reconcile", done, ^(NSDictionary *r) { (void)r; [self load]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"empty"]) {
        CGXConfirm(Host(self), CGXL(@"Delete everything in Trash forever? This cannot be undone."), CGXL(@"Empty Trash"), YES, ^{
            [self write:@"library.trash.empty" parameters:@{} target:@"account" done:CGXL(@"Trash emptied.")];
        });
        return;
    }
    NSDictionary *n = CGXLibraryNode(i);
    if (n && [self actionable:n]) {
        NSString *nodeId = n[@"id"], *name = CGXText(n[@"name"], CGXL(@"Untitled"));
        BOOL restore = CGXAccountFeatureAvailable(_core, @"library.node.restore"), forever = CGXAccountFeatureAvailable(_core, @"library.node.deleteForever");
        CGXShowActionSheet(Host(self), name, (restore ? @[CGXL(@"Restore")] : @[]), (forever ? CGXL(@"Delete forever") : nil), ^(NSInteger k, NSString *t) {
            (void)t;
            if (k == 0 && restore) [self write:@"library.node.restore" parameters:@{@"id": nodeId} target:nodeId done:CGXL(@"Restored.")];
            else if (k == -2 && forever) CGXConfirm(Host(self), [NSString stringWithFormat:CGXL(@"Delete «%@» forever? This cannot be undone."), name], CGXL(@"Delete forever"), YES, ^{
                [self write:@"library.node.deleteForever" parameters:@{@"id": nodeId} target:nodeId done:CGXL(@"Deleted forever.")];
            });
        });
        return;
    }
    [super form:f didSelectRow:row];
}
@end

#pragma mark - Favorites (library.favorites.list, favorite folders)

@interface CGXLibraryFavorites : CGXAccountFeatureForm { CGXOperationPager *_list, *_folders; NSString *_kind; }
@end
@implementation CGXLibraryFavorites
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) {
        _list = [self pager:@"library.favorites.list" parameters:@{@"kind": NSNull.null} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"favoriteId"];
        if (CGXAccountFeatureAvailable(core, @"library.favoriteFolders.list")) _folders = [self pager:@"library.favoriteFolders.list" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
        self.tableView.accessibilityIdentifier = @"chat.library6.favorites";
    }
    return self;
}
- (void)load { [_list reload]; [_folders reload]; [self render]; }
- (BOOL)opens:(NSDictionary *)item { NSDictionary *n = CGXLibraryNode(item[@"node"]); return n && [@[@"file", @"image"] containsObject:item[@"kind"] ?: @""] && !CGXLibraryIsFolder(n) && NativeId(n[@"id"]) && CGXAccountFeatureAvailable(_core, @"library.node.get"); }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array];
    CGXFormRow *k = [self value:CGXL(@"Show") value:CGXLibraryFavoriteKindTitle(_kind) info:@"kind" identifier:@"chat.library6.favorites.kind"];
    [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[k]]];
    NSMutableArray *rows = [NSMutableArray array]; BOOL others = NO;
    for (NSDictionary *item in _list.items) {
        NSDictionary *n = CGXLibraryNode(item[@"node"]); if (!n) continue;
        BOOL opens = [self opens:item]; if (!opens) others = YES;
        CGXFormRow *r = NodeRow(n, @"chat.library6.favorites.row", opens);
        NSString *d = CGXRelativeDate(n[@"updatedAt"]); NSString *kind = CGXLibraryFavoriteKindTitle(item[@"kind"]);
        r.subtitle = d ? [NSString stringWithFormat:@"%@ · %@", kind, d] : kind;
        if (![item[@"kind"] isEqual:@"file"]) { r.glyph = CGXLibraryFavoriteKindGlyph(item[@"kind"]); r.tile = CGXTileYellow; }
        r.userInfo = item; [rows addObject:r];
    }
    [self addStateOfPager:_list to:rows empty:(_kind ? CGXL(@"Nothing of this kind in favorites.") : CGXL(@"No favorites yet.")) identifier:@"chat.library6.favorites"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if (others) s.footer = CGXL(@"Saved answers, places, products and other saved items are listed here; ChatGPT X opens only files from favorites.");
    [sections addObject:s];
    if (_folders) {
        NSMutableArray *f = [NSMutableArray array];
        for (NSDictionary *n in Nodes(_folders.items)) if (CGXLibraryIsFolder(n)) [f addObject:NodeRow(n, @"chat.library6.favorites.folder", NativeId(n[@"id"]) && CGXAccountFeatureAvailable(_core, @"library.browse"))];
        [self addStateOfPager:_folders to:f empty:CGXL(@"No folders yet.") identifier:@"chat.library6.favorites.folders"];
        if (CGXAccountFeatureAvailable(_core, @"library.folder.create")) [f addObject:[self button:CGXL(@"New folder…") info:@"create" identifier:@"chat.library6.favorites.create"]];
        CGXFormSection *x = [CGXFormSection sectionWithTitle:CGXL(@"Folders") rows:f];
        if (CGXAccountFeatureAvailable(_core, @"library.node.move")) x.footer = CGXL(@"To put a favorite file into a folder, open it and choose Move to folder.");
        [sections addObject:x];
    }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isEqual:@"kind"]) {
        NSArray *kinds = CGXLibraryFavoriteKinds(); NSMutableArray *titles = [NSMutableArray arrayWithObject:CGXLibraryFavoriteKindTitle(nil)];
        for (NSString *k in kinds) [titles addObject:CGXLibraryFavoriteKindTitle(k)];
        CGXShowActionSheet(Host(self), CGXL(@"Show"), titles, nil, ^(NSInteger n, NSString *t) {
            (void)t; if (n < 0 || (NSUInteger)n > kinds.count) return;
            NSString *k = n == 0 ? nil : kinds[(NSUInteger)n - 1]; [_kind release]; _kind = [k copy];
            _list.parameters = @{@"kind": _kind ?: (id)NSNull.null}; [_list reload]; [self render];
        });
        return;
    }
    if ([i isEqual:@"create"]) { CreateFolder(self, _core, nil, ^{ [_folders reload]; [self render]; }); return; }
    if ([i isKindOfClass:NSDictionary.class] && i[@"favoriteId"] && [self opens:i]) {
        NSDictionary *n = i[@"node"];
        [self.navigationController pushViewController:[[[CGXLibraryNodeScreen alloc] initWithCore:_core navigator:_nav node:n identifier:n[@"id"] kind:@"file" favorites:YES changed:^(NSString *c) { (void)c; [self load]; }] autorelease] animated:YES];
        return;
    }
    NSDictionary *n = CGXLibraryNode(i);
    if (n && CGXLibraryIsFolder(n) && NativeId(n[@"id"]) && CGXAccountFeatureAvailable(_core, @"library.browse")) {
        [self.navigationController pushViewController:[[[CGXLibraryBrowser alloc] initWithCore:_core navigator:_nav directory:n[@"id"] title:CGXText(n[@"name"], CGXL(@"Folder")) changed:^{ [self load]; }] autorelease] animated:YES];
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_kind release]; [super dealloc]; }
@end

#pragma mark - Connected sources (read-only: capabilities, roots, browse, search)

@interface CGXLibraryMounted : CGXAccountFeatureForm { NSString *_provider, *_dir, *_query; CGXOperationPager *_list; CGXScopedOperation *_search; NSTimer *_timer; }
- (id)initWithCore:(CGXAPICore *)core provider:(NSString *)provider directory:(NSString *)dir title:(NSString *)title;
@end
@implementation CGXLibraryMounted
- (id)initWithCore:(CGXAPICore *)core provider:(NSString *)provider directory:(NSString *)dir title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nil title:title])) {
        _provider = [provider copy]; _dir = [dir copy]; _search = [self call];
        NSDictionary *p = CGXLibraryMountedBrowseParameters(provider, dir);
        if (p && CGXAccountFeatureAvailable(core, @"library.mounted.browse")) _list = [self pager:@"library.mounted.browse" parameters:p tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
        self.tableView.accessibilityIdentifier = @"chat.library6.mounted";
    }
    return self;
}
- (BOOL)searchable { return !_dir && CGXAccountFeatureAvailable(_core, @"library.mounted.search"); }
- (void)load { [_list reload]; [self render]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [_timer invalidate]; _timer = nil; }
- (NSArray *)rowsFor:(NSArray *)items {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *n in Nodes(items)) {
        BOOL open = CGXLibraryIsFolder(n) && CGXAccountFeatureAvailable(_core, @"library.mounted.browse") && CGXLibraryMountedBrowseParameters(_provider, n[@"id"]) && [CGXLibraryProviderOfId(n[@"id"]) isEqual:_provider];
        [rows addObject:NodeRow(n, @"chat.library6.mounted.row", open)];
    }
    return rows;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array];
    if ([self searchable]) {
        CGXFormRow *q = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Search")]; q.text = _query; q.maxLength = 256; q.identifier = @"chat.library6.mounted.search";
        q.placeholder = [NSString stringWithFormat:CGXL(@"Search in %@"), CGXLibraryProviderTitle(_provider)];
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[q]]];
        if (_query.length) {
            NSMutableArray *rows = [NSMutableArray arrayWithArray:[self rowsFor:_search.result[@"items"]]];
            [self addStateOf:_search to:rows empty:CGXL(@"Nothing found.") hasItems:rows.count > 0 identifier:@"chat.library6.mounted.results"];
            [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Results") rows:rows]];
        }
    }
    if (_list) {
        NSMutableArray *rows = [NSMutableArray arrayWithArray:[self rowsFor:_list.items]];
        [self addStateOfPager:_list to:rows empty:CGXL(@"This folder is empty.") identifier:@"chat.library6.mounted.list"];
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    } else if (![self searchable]) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self note:CGXL(@"ChatGPT X cannot open this source now.")]]]];
    CGXFormSection *last = sections.lastObject;
    last.footer = CGXL(@"Connected sources are read-only here: files are not downloaded, copied or attached.");
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; if (![row.identifier isEqual:@"chat.library6.mounted.search"]) return;
    NSString *t = [row.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if ([t isEqual:_query ?: @""]) return;
    [_query release]; _query = [t copy]; [_timer invalidate]; _timer = nil; [_search cancel];
    if (!_query.length) { [_search reset]; [self render]; return; }
    _timer = [NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(searchTimer:) userInfo:nil repeats:NO]; // one read after typing pauses
}
- (void)searchTimer:(NSTimer *)t {
    (void)t; _timer = nil; NSDictionary *p = CGXLibraryMountedSearchParameters(_provider, _query);
    if (p) [_search perform:@"library.mounted.search" parameters:p]; [self render];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSDictionary *n = CGXLibraryNode(row.userInfo);
    if (n && CGXLibraryIsFolder(n) && CGXLibraryMountedBrowseParameters(_provider, n[@"id"]) && CGXAccountFeatureAvailable(_core, @"library.mounted.browse")) {
        [self.navigationController pushViewController:[[[CGXLibraryMounted alloc] initWithCore:_core provider:_provider directory:n[@"id"] title:CGXText(n[@"name"], CGXL(@"Folder"))] autorelease] animated:YES];
        return;
    }
    if ([row.userInfo isEqual:@"retry"] && _query.length) { [self searchTimer:nil]; return; } // the search's own «Read again»
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_timer invalidate]; [_provider release]; [_dir release]; [_query release]; [super dealloc]; }
@end

@interface CGXLibrarySourcesScreen : CGXAccountFeatureForm { CGXScopedOperation *_roots; }
@end
@implementation CGXLibrarySourcesScreen
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) { _roots = [self call]; self.tableView.accessibilityIdentifier = @"chat.library6.sources"; }
    return self;
}
- (void)load {
    [_read perform:@"library.mounted.capabilities" parameters:@{}];
    if (CGXAccountFeatureAvailable(_core, @"library.mounted.roots")) [_roots perform:@"library.mounted.roots" parameters:@{}];
    [self render];
}
- (BOOL)available:(NSString *)provider {
    for (NSDictionary *p in _read.result[@"providers"]) if ([p isKindOfClass:NSDictionary.class] && [p[@"provider"] isEqual:provider]) return [p[@"state"] isEqual:@"available"];
    return NO;
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array], *rows = [NSMutableArray array]; BOOL unavailable = NO;
    for (NSDictionary *p in [_read.result[@"providers"] isKindOfClass:NSArray.class] ? _read.result[@"providers"] : @[]) {
        if (![p isKindOfClass:NSDictionary.class] || ![CGXLibraryProviders() containsObject:p[@"provider"] ?: @""]) continue;
        BOOL on = [p[@"state"] isEqual:@"available"], open = on && CGXAccountFeatureAvailable(_core, @"library.mounted.search"); if (!on) unavailable = YES;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXLibraryProviderTitle(p[@"provider"])];
        r.value = on ? CGXL(@"Connected") : [p[@"state"] isEqual:@"unavailable"] ? CGXL(@"Not available") : CGXL(@"Unknown");
        r.showsLamp = YES; r.lamp = on ? CGXLampOK : [p[@"state"] isEqual:@"unavailable"] ? CGXLampOff : CGXLampWarn;
        r.glyph = @"cloud"; r.tile = CGXTileTeal; r.disclosure = open; r.enabled = open; r.userInfo = open ? @{@"provider": p[@"provider"]} : nil; r.identifier = @"chat.library6.sources.provider";
        [rows addObject:r];
    }
    [self addStateOf:_read to:rows empty:CGXL(@"No connected sources.") hasItems:rows.count > 0 identifier:@"chat.library6.sources"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Services") rows:rows];
    NSString *readOnly = CGXL(@"Connected sources are read-only here: files are not downloaded, copied or attached.");
    NSString *reconnect = unavailable ? CGXL(@"Services are connected and reconnected in the web version; ChatGPT X does not change connections.") : nil;
    BOOL roots = CGXAccountFeatureAvailable(_core, @"library.mounted.roots");
    s.footer = roots ? reconnect : reconnect ? [NSString stringWithFormat:@"%@\n%@", reconnect, readOnly] : readOnly;
    [sections addObject:s];
    if (roots) {
        NSMutableArray *f = [NSMutableArray array];
        for (NSDictionary *n in Nodes(_roots.result[@"items"])) {
            NSString *provider = CGXLibraryProviderOfId(n[@"id"]);
            BOOL open = provider && [self available:provider] && CGXAccountFeatureAvailable(_core, @"library.mounted.browse");
            CGXFormRow *r = NodeRow(n, @"chat.library6.sources.root", open); r.glyph = CGXLibraryIsFolder(n) ? @"folder" : @"file"; r.tile = CGXTileTeal;
            r.subtitle = provider ? CGXLibraryProviderTitle(provider) : r.subtitle; r.userInfo = open ? @{@"provider": provider, @"node": n} : nil; [f addObject:r];
        }
        [self addStateOf:_roots to:f empty:CGXL(@"No folders from connected sources.") hasItems:f.count > 0 identifier:@"chat.library6.sources.roots"];
        CGXFormSection *x = [CGXFormSection sectionWithTitle:CGXL(@"Folders") rows:f];
        x.footer = readOnly; [sections addObject:x];
    }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id i = row.userInfo;
    if ([i isKindOfClass:NSDictionary.class] && i[@"provider"] && !i[@"pager"]) {
        NSDictionary *n = i[@"node"]; NSString *provider = i[@"provider"];
        UIViewController *c = [[[CGXLibraryMounted alloc] initWithCore:_core provider:provider directory:(n ? n[@"id"] : nil) title:(n ? CGXText(n[@"name"], CGXLibraryProviderTitle(provider)) : CGXLibraryProviderTitle(provider))] autorelease];
        [self.navigationController pushViewController:c animated:YES]; return;
    }
    [super form:f didSelectRow:row];
}
@end

#pragma mark - Use in answers (library.autoContext)

// The host prepares the trusted eligibility policy right before the write (CGXPrepare); only a
// nil error lets the write run, otherwise the switch goes back to the last read value.
@interface CGXLibrarySettings : CGXAccountFeatureForm { id<CGXAPITask> _prepare; BOOL _preparing; }
@end
@implementation CGXLibrarySettings
- (void)load { [_read perform:@"library.autoContext.get" parameters:@{}]; [self render]; }
- (BOOL)writable { return CGXAccountFeatureAvailable(_core, @"library.autoContext.update") && CGXPolicyWritable(@"library.autoContext.update", @"autoContext"); }
- (void)stopPreparing { _preparing = NO; [_prepare cancel]; [(id)_prepare release]; _prepare = nil; self.busy = NO; }
- (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; if (self.isMovingFromParentViewController || self.isBeingDismissed) [self stopPreparing]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; id enabled = _read.busy ? nil : _read.result[@"enabled"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if ([enabled isKindOfClass:NSNumber.class]) {
        if ([self writable]) {
            CGXFormRow *sw = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Use Library files in answers")]; sw.on = [enabled boolValue]; sw.glyph = @"library"; sw.tile = CGXTilePurple; sw.identifier = @"chat.library6.autocontext"; [rows addObject:sw];
            s.footer = CGXL(@"ChatGPT can look at files in your Library when they help with an answer.");
        } else {
            CGXFormRow *v = [self value:CGXL(@"Use Library files in answers") value:([enabled boolValue] ? CGXL(@"On") : CGXL(@"Off")) info:nil identifier:@"chat.library6.autocontext"]; v.glyph = @"library"; v.tile = CGXTilePurple; [rows addObject:v];
            s.footer = CGXL(@"ChatGPT X cannot confirm that this setting may be changed for your account, so it is shown read-only. You can change it in the web version.");
        }
    }
    [self addStateOf:_read to:rows empty:nil hasItems:YES identifier:@"chat.library6.autocontext"];
    if (!rows.count) [rows addObject:[self note:CGXL(@"Loading…")]];
    s.rows = rows; self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; BOOL on = row.on; [self render]; // the switch shows the read state until the write is confirmed
    if (_preparing || ![self writable] || ![_read.result[@"enabled"] isKindOfClass:NSNumber.class]) return;
    _preparing = YES; self.busy = YES;
    id<CGXAPITask> t = CGXPrepare(@"library.autoContext.update", @"autoContext", ^(NSError *e) { [self prepared:e on:on]; });
    if (_preparing) { [(id)_prepare release]; _prepare = [(id)t retain]; } // still pending (an asynchronous host)
}
- (void)prepared:(NSError *)e on:(BOOL)on {
    _preparing = NO; [(id)_prepare release]; _prepare = nil; self.busy = NO;
    if (e) { [self render]; CGXSay(Host(self), CGXOperationErrorText(e)); return; } // nothing was written
    CGXRunMutationWithFeedback(Host(self), _core, @"library.autoContext.update", @{@"enabled": @(on)}, Intent(@"library.autoContext.update", @"account"), @"catalog.reconcile",
                     (on ? CGXL(@"Library files will be used in answers.") : CGXL(@"Library files will not be used in answers.")), ^(NSDictionary *r) { (void)r; [self load]; });
}
- (void)dealloc { [_prepare cancel]; [(id)_prepare release]; [super dealloc]; }
@end

#pragma mark - Entry points

NSArray *CGXLibraryEntries(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(core, @"library.browse")) [e addObject:@{@"key": @"files", @"title": CGXL(@"Files and folders"), @"subtitle": CGXL(@"Folders, filters and search"), @"glyph": @"folder", @"tile": @(CGXTileBlue), @"identifier": @"chat.library6.files"}];
    if (CGXAccountFeatureAvailable(core, @"library.favorites.list")) [e addObject:@{@"key": @"favorites", @"title": CGXL(@"Favorites"), @"glyph": @"star", @"tile": @(CGXTileYellow), @"identifier": @"chat.library6.favorites"}];
    if (CGXAccountFeatureAvailable(core, @"library.mounted.capabilities")) [e addObject:@{@"key": @"sources", @"title": CGXL(@"Connected sources"), @"subtitle": CGXL(@"Read only"), @"glyph": @"cloud", @"tile": @(CGXTileTeal), @"identifier": @"chat.library6.sources"}];
    if (CGXAccountFeatureAvailable(core, @"library.autoContext.get")) [e addObject:@{@"key": @"settings", @"title": CGXL(@"Use in answers"), @"glyph": @"library", @"tile": @(CGXTilePurple), @"identifier": @"chat.library6.settings"}];
    if (CGXAccountFeatureAvailable(core, @"library.trash.list")) [e addObject:@{@"key": @"trash", @"title": CGXL(@"Trash"), @"glyph": @"trash", @"tile": @(CGXTileGray), @"identifier": @"chat.library6.trash"}];
    return e;
}
UIViewController *CGXCreateLibraryManagementScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> nav) {
    if ([key isEqual:@"files"] && CGXAccountFeatureAvailable(core, @"library.browse")) return [[[CGXLibraryBrowser alloc] initWithCore:core navigator:nav directory:nil title:CGXL(@"Files and folders") changed:nil] autorelease];
    if ([key isEqual:@"favorites"] && CGXAccountFeatureAvailable(core, @"library.favorites.list")) return [[[CGXLibraryFavorites alloc] initWithCore:core navigator:nav title:CGXL(@"Favorites")] autorelease];
    if ([key isEqual:@"trash"] && CGXAccountFeatureAvailable(core, @"library.trash.list")) return [[[CGXLibraryTrash alloc] initWithCore:core navigator:nav title:CGXL(@"Trash")] autorelease];
    if ([key isEqual:@"sources"] && CGXAccountFeatureAvailable(core, @"library.mounted.capabilities")) return [[[CGXLibrarySourcesScreen alloc] initWithCore:core navigator:nav title:CGXL(@"Connected sources")] autorelease];
    if ([key isEqual:@"settings"] && CGXAccountFeatureAvailable(core, @"library.autoContext.get")) return [[[CGXLibrarySettings alloc] initWithCore:core navigator:nav title:CGXL(@"Use in answers")] autorelease];
    return nil;
}
UIViewController *CGXCreateLibraryItem(CGXAPICore *core, NSString *libraryItemId, id<CGXChatNavigator> nav) {
    if (!NativeId(libraryItemId) || !CGXAccountFeatureAvailable(core, @"library.node.get")) return nil;
    return [[[CGXLibraryNodeScreen alloc] initWithCore:core navigator:nav node:nil identifier:libraryItemId kind:@"file" favorites:NO changed:nil] autorelease];
}
