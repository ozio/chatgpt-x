#import "CGXModelCatalog.h"
#import "CGXModelPicker.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"
#import "CGXTheme.h"
#import "CGXHUD.h"
#import "CGXChecklistViewController.h"

// «Модель» on the kit's CGXChecklistViewController: Default, Model family, Mode and Thinking
// effort sections. This class only binds catalog data and callbacks; every tap is one
// models.select of an exact (model, effort) pair and the catalog's notification moves the checks.
static id FirstItem(NSArray *a) { return a.count ? a[0] : nil; } // -firstObject is not public before iOS 7
// The effort kept when the mode changes: only one the new mode really offers.
static NSString *AvailableEffort(CGXModelCatalog *c, NSDictionary *mode) { return [[mode[@"efforts"] valueForKey:@"id"] containsObject:c.chosenEffort] ? c.chosenEffort : nil; }
static CGXChecklistRow *ModelPickerRow(NSString *title, NSString *detail, BOOL on, NSString *identifier) {
    CGXChecklistRow *r = [CGXChecklistRow rowWithTitle:title detail:detail checked:on]; r.identifier = identifier; return r;
}

@interface CGXModelPickerController : CGXChecklistViewController <CGXChecklistDelegate> { CGXModelCatalog *_catalog; BOOL (^_allow)(void); NSArray *_actions; NSString *_family; }
- (id)initWithCatalog:(CGXModelCatalog *)catalog allow:(BOOL (^)(void))allow;
@end
@implementation CGXModelPickerController
- (id)initWithCatalog:(CGXModelCatalog *)catalog allow:(BOOL (^)(void))allow {
    if ((self = [super init])) {
        _catalog = [catalog retain]; _allow = [allow copy]; self.delegate = self; self.title = CGXL(@"Model");
        self.footerText = CGXL(@"“Default” uses the account’s default model and the service’s default thinking effort.");
        self.busyAccessibilityLabel = CGXL(@"Choosing the model…");
        NSString *shown = catalog.chosenModelId ?: catalog.catalogDefaultModelId;
        _family = [([catalog familyForModel:shown] ?: FirstItem(catalog.families))[@"id"] copy];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(catalogChanged:) name:CGXModelCatalogDidChangeNotification object:catalog];
        [self bind];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; self.delegate = nil; [_catalog release]; [_allow release]; [_actions release]; [_family release]; [super dealloc]; }
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.models"; }
- (NSDictionary *)shownFamily { for (NSDictionary *f in _catalog.families) if ([f[@"id"] isEqual:_family]) return f; return FirstItem(_catalog.families); }
// Sections and, in parallel, one action block per row.
- (void)bind {
    CGXModelCatalog *c = _catalog; NSString *chosen = c.chosenModelId; NSDictionary *mode = [c modeForModel:chosen];
    if (chosen) { NSString *f = [[c familyForModel:chosen][@"id"] copy]; [_family release]; _family = f; }
    NSDictionary *family = [self shownFamily];
    NSMutableArray *sections = [NSMutableArray array], *actions = [NSMutableArray array];
    void (^add)(NSString *, NSArray *, NSArray *) = ^(NSString *title, NSArray *rows, NSArray *blocks) { [sections addObject:[CGXChecklistSection sectionWithTitle:title rows:rows]]; [actions addObject:blocks]; };
    if ([c canUseDefault]) {
        NSString *def = c.catalogDefaultModelId ? [c titleForModel:c.catalogDefaultModelId effort:nil] : nil;
        add(nil, @[ModelPickerRow(CGXL(@"Default"), def, !chosen, @"chat.models.default")], @[[[^{ [c useDefault]; } copy] autorelease]]);
    }
    NSMutableArray *rows = [NSMutableArray array], *blocks = [NSMutableArray array];
    for (NSDictionary *f in c.families) {
        [rows addObject:ModelPickerRow(f[@"title"], nil, chosen && [[c familyForModel:chosen][@"id"] isEqual:f[@"id"]], @"chat.models.family")];
        [blocks addObject:[[^{
            // Switching the family keeps the mode (and an effort the new mode still offers) when the family has it.
            NSString *current = [c modeForModel:c.chosenModelId ?: c.catalogDefaultModelId][@"id"]; NSDictionary *target = nil;
            for (NSDictionary *m in f[@"modes"]) if ([m[@"id"] isEqual:current]) target = m;
            for (NSDictionary *m in f[@"modes"]) if (!target && [m[@"modelId"] isEqual:c.catalogDefaultModelId]) target = m;
            if (!target) target = FirstItem(f[@"modes"]);
            NSString *effort = AvailableEffort(c, target);
            if ([target[@"modelId"] isEqual:c.chosenModelId] && (effort == c.chosenEffort || [effort isEqual:c.chosenEffort])) return;
            [c selectModel:target[@"modelId"] effort:effort];
        } copy] autorelease]];
    }
    if (rows.count) add(c.structured ? CGXL(@"Model family") : nil, rows, blocks); // flat legacy models: no family heading
    NSArray *modes = family[@"modes"]; BOOL titled = NO;
    for (NSDictionary *m in modes) if ([m[@"title"] length]) titled = YES;
    if (titled) {
        rows = [NSMutableArray array]; blocks = [NSMutableArray array];
        for (NSDictionary *m in modes) {
            [rows addObject:ModelPickerRow(m[@"title"], nil, [m[@"modelId"] isEqual:chosen], @"chat.models.mode")];
            [blocks addObject:[[^{ if (![m[@"modelId"] isEqual:c.chosenModelId]) [c selectModel:m[@"modelId"] effort:AvailableEffort(c, m)]; } copy] autorelease]];
        }
        add(CGXL(@"Mode"), rows, blocks);
    }
    NSArray *efforts = mode[@"efforts"];
    if (chosen && efforts.count) {
        NSString *defaultTitle = nil; for (NSDictionary *e in efforts) if ([e[@"id"] isEqual:mode[@"defaultEffort"]]) defaultTitle = e[@"title"];
        rows = [NSMutableArray arrayWithObject:ModelPickerRow(CGXL(@"Default"), defaultTitle, !c.chosenEffort, @"chat.models.effort")];
        blocks = [NSMutableArray arrayWithObject:[[^{ if (c.chosenEffort) [c selectModel:chosen effort:nil]; } copy] autorelease]];
        for (NSDictionary *e in efforts) {
            [rows addObject:ModelPickerRow(e[@"title"], nil, [e[@"id"] isEqual:c.chosenEffort], @"chat.models.effort")];
            [blocks addObject:[[^{ if (![e[@"id"] isEqual:c.chosenEffort]) [c selectModel:chosen effort:e[@"id"]]; } copy] autorelease]];
        }
        add(CGXL(@"Thinking effort"), rows, blocks);
    }
    NSArray *a = [actions copy]; [_actions release]; _actions = a;
    self.sections = sections; self.busy = c.busy;
}
- (void)catalogChanged:(NSNotification *)n {
    (void)n; [self bind];
    if (_catalog.busy || !_catalog.issue || !self.isViewLoaded || !self.view.window) return;
    NSString *text = [_catalog.issue isEqual:@"default_unknown"] ? CGXL(@"The service did not name its default model, so the chosen model stays.") : CGXChatErrorText(CGXAPIError(_catalog.issue, @"none"));
    [CGXHUD showText:text kind:CGXHUDTextOnly inView:self.view.window seconds:1.8];
}
- (BOOL)checklist:(CGXChecklistViewController *)list shouldSelectRow:(NSUInteger)row inSection:(NSUInteger)section {
    (void)list; (void)row; (void)section; return !_catalog.busy && (!_allow || _allow());
}
- (void)checklist:(CGXChecklistViewController *)list didSelectRow:(NSUInteger)row inSection:(NSUInteger)section {
    (void)list; NSArray *blocks = section < _actions.count ? _actions[section] : nil;
    void (^action)(void) = row < blocks.count ? [[blocks[row] retain] autorelease] : nil;
    if (action) action();
}
@end

UIViewController *CGXCreateModelPicker(CGXModelCatalog *catalog, BOOL (^allow)(void)) {
    return [[[CGXModelPickerController alloc] initWithCatalog:catalog allow:allow] autorelease];
}
