#import "CGXModelControlsSettings.h"
#import "../common/CGXSettingsMutation.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../settings/CGXFeatureSettingsPresentation.h"
#import "CGXHUD.h"

@interface CGXModelsScreen : CGXAccountFeatureForm { CGXScopedOperation *_catalog; NSDictionary *_selection; }
@end
@implementation CGXModelsScreen
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) _catalog = [[self call] retain];
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.models.table"; }
- (void)load {
    if (CGXAccountFeatureAvailable(_core, @"modelControls.autoPreference.get")) [_read perform:@"modelControls.autoPreference.get" parameters:@{@"temporary": @NO}];
    if (CGXAccountFeatureAvailable(_core, @"modelControls.catalog")) [_catalog perform:@"modelControls.catalog" parameters:@{@"temporary": @NO}];
    [self render];
}
- (NSDictionary *)auto6 { return [_read.result isKindOfClass:NSDictionary.class] ? _read.result : nil; }
- (NSDictionary *)current { return _selection ?: ([[self auto6][@"selection"] isKindOfClass:NSDictionary.class] ? [self auto6][@"selection"] : nil); }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; NSDictionary *a = [self auto6], *cat = [_catalog.result isKindOfClass:NSDictionary.class] ? _catalog.result : nil, *sel = [self current];
    if (CGXAccountFeatureAvailable(_core, @"modelControls.autoPreference.get")) {
        NSMutableArray *rows = [NSMutableArray array]; CGXFormSection *s;
        if (a) {
            BOOL eligible = [a[@"eligible"] isEqual:@YES];
            if (eligible && CGXAccountFeatureAvailable(_core, @"modelControls.autoPreference.set")) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Prefer Auto")]; r.on = [a[@"prefersAuto"] isEqual:@YES]; r.identifier = @"chat.models.auto"; [rows addObject:r]; }
            else [rows addObject:[self value:CGXL(@"Prefer Auto") value:([a[@"prefersAuto"] isEqual:@YES] ? CGXL(@"On") : CGXL(@"Off")) info:nil identifier:@"chat.models.auto"]];
            NSString *now = CGXSelectionText(sel, cat); if (now) [rows addObject:[self value:CGXL(@"Next message") value:now info:nil identifier:@"chat.models.current"]];
            s = [CGXFormSection sectionWithTitle:CGXL(@"Auto") rows:rows];
            s.footer = !eligible ? CGXL(@"Auto is not available for this account.") : [a[@"applied"] isEqual:@YES] ? CGXL(@"Auto picks a model for each message.") : CGXL(@"Auto is not in use for the next message.");
        } else { [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.models.auto"]; s = [CGXFormSection sectionWithTitle:CGXL(@"Auto") rows:rows]; }
        [sections addObject:s];
    }
    if (CGXAccountFeatureAvailable(_core, @"modelControls.catalog")) {
        BOOL select = CGXAccountFeatureAvailable(_core, @"modelControls.select"); NSArray *families = CGXModelFamilies(cat);
        for (NSDictionary *fam in families) {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *m in fam[@"versions"]) {
                CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:CGXText(m[@"title"], CGXLaneName(m[@"lane"]))];
                NSMutableArray *efforts = [NSMutableArray array]; for (NSDictionary *e in m[@"efforts"]) if ([e isKindOfClass:NSDictionary.class] && CGXText(e[@"title"], nil)) [efforts addObject:e[@"title"]];
                NSString *lane = CGXLaneName(m[@"lane"]);
                r.subtitle = efforts.count ? [NSString stringWithFormat:@"%@ · %@", lane, [efforts componentsJoinedByString:@", "]] : lane;
                r.checked = [m[@"id"] isEqual:sel[@"modelId"]] && [m[@"lane"] isEqual:sel[@"lane"]];
                r.enabled = select; r.userInfo = select ? @{@"model": m} : nil; r.identifier = @"chat.models.version"; [rows addObject:r];
            }
            [sections addObject:[CGXFormSection sectionWithTitle:fam[@"title"] rows:rows]];
        }
        NSMutableArray *state = [NSMutableArray array];
        [self addStateOf:_catalog to:state empty:CGXL(@"The service returned no models.") hasItems:families.count > 0 identifier:@"chat.models.catalog"];
        CGXFormSection *last = [CGXFormSection sectionWithTitle:nil rows:state];
        last.footer = CGXL(@"The model menu in a chat (tap the title) also chooses the model for the next message.");
        [sections addObject:last];
    }
    self.sections = sections;
}
- (void)choose:(NSDictionary *)m effort:(id)effort {
    NSDictionary *p = CGXModelSelectParameters(m, effort); if (!p) return;
    CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"modelControls.select", p, @"modelControls.select:selection", @"configuration.operation.reconcile", CGXL(@"Model selected."), ^(NSString *o, NSDictionary *r) {
        if ([o isEqual:@"confirmed"] && CGXText(r[@"modelId"], nil)) {
            [_selection release]; _selection = [r copy];
            // The chats send with the shared catalog: the same model + effort for the next ordinary Send.
            if (!CGXApplySelection(CGXChatCatalog(), r)) CGXSay(CGXSettingsHUDView(self), CGXL(@"Choose this model in the chat's model menu to use it there."));
        }
        [self load];
    });
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; BOOL on = row.on; [self render]; // the switch follows the confirmed preference
    CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"modelControls.autoPreference.set", CGXAutoPreferenceParameters(on), @"modelControls.autoPreference.set:auto",
                     @"configuration.operation.reconcile", CGXL(@"Saved."), ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [[CGXAutoPreference forCore:_core] invalidate]; [_selection release]; _selection = nil; [self load]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSDictionary *m = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"model"] : nil;
    if (!m) { [super form:f didSelectRow:row]; return; }
    [self render];
    NSMutableArray *titles = [NSMutableArray array], *ids = [NSMutableArray array];
    for (NSDictionary *e in m[@"efforts"]) {
        if (![e isKindOfClass:NSDictionary.class] || !CGXText(e[@"id"], nil)) continue;
        NSString *t = CGXText(e[@"title"], e[@"id"]);
        [titles addObject:([e[@"id"] isEqual:m[@"defaultEffort"]] ? [NSString stringWithFormat:CGXL(@"%@ (default)"), t] : t)]; [ids addObject:e[@"id"]];
    }
    if (!ids.count) { [self choose:m effort:nil]; return; }
    CGXShowActionSheet(CGXSettingsHUDView(self), CGXL(@"Thinking effort"), titles, nil, ^(NSInteger i, NSString *t) {
        (void)t; if (i >= 0 && (NSUInteger)i < ids.count) [self choose:m effort:ids[(NSUInteger)i]];
    });
}
- (void)dealloc { [_catalog release]; [_selection release]; [super dealloc]; }
@end

UIViewController *CGXCreateModelControlsSettings(CGXAPICore *core) {
    return [[[CGXModelsScreen alloc] initWithCore:core navigator:nil title:CGXL(@"Models")] autorelease];
}
