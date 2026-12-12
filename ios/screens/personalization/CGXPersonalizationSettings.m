#import "CGXPersonalizationSettings.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXRequestOutcome.h"
#import "../attachments/CGXFilePresentation.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "../../chat/CGXChatScreens.h"
#import "CGXChecklistViewController.h"
#import "CGXTheme.h"
#import "CGXHUD.h"

@class CGXPersonalizationSettingsController;
@interface CGXPersonalizationCatalogController : CGXSettingsFormController
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind state:(NSDictionary *)state owner:(CGXPersonalizationSettingsController *)owner;
@end
@interface CGXPersonalizationSettingsController : CGXSettingsFormController { NSMutableDictionary *_edits; NSString *_pending; }
@end
@implementation CGXPersonalizationSettingsController
- (void)load { [_edits release]; _edits = [NSMutableDictionary new]; if (CGXCanPerformOperation(_core, @"personalization.get")) [_read perform:@"personalization.get" parameters:@{}]; }
- (NSDictionary *)state { return [_read.operation isEqual:@"personalization.get"] ? _read.result : nil; }
- (BOOL)can:(NSString *)op { return CGXCanPerformOperation(_core, op) && [self state][@"revision"]; }
- (NSString *)text:(NSString *)key { id v = _edits[key] ?: [self state][key]; return [v isKindOfClass:NSString.class] ? v : nil; }
- (CGXFormRow *)field:(NSString *)key title:(NSString *)t editable:(BOOL)e long:(BOOL)l {
    NSString *v = [self text:key];
    if (!e) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowNote title:t]; r.subtitle = v.length ? [NSString stringWithFormat:@"%@: %@", t, v] : [NSString stringWithFormat:@"%@: %@", t, ([self state][key] == NSNull.null ? CGXL(@"Unknown") : CGXL(@"Not set"))]; return r; }
    CGXFormRow *r = [CGXFormRow rowWithKind:(l ? CGXFormRowLongText : CGXFormRowText) title:t]; r.text = v; r.placeholder = t; r.maxLength = 1500; r.userInfo = key; r.identifier = [@"chat.personalization." stringByAppendingString:key];
    return r;
}
- (void)render {
    NSDictionary *s = [self state]; NSMutableArray *sections = [NSMutableArray array];
    CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    if (CGXCanPerformOperation(_core, @"preferences.advanced.get")) {
        CGXFormRow *link = [self row:CGXFormRowValue title:CGXL(@"Answers") value:nil identifier:@"chat.settings.answers"];
        link.disclosure = YES;
        link.enabled = YES;
        link.userInfo = @{@"accountSettingsEntry": @"answers"};
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[link]]];
    }
    if (s) {
        BOOL ins = [self can:@"instructions.update"], pro = [self can:@"profile.update"];
        CGXFormRow *on = [CGXFormRow rowWithKind:(ins ? CGXFormRowSwitch : CGXFormRowValue) title:CGXL(@"Use personalization")]; on.on = [(_edits[@"enabled"] ?: s[@"enabled"]) isEqual:@YES]; on.value = CGXOnOffLabel(s[@"enabled"]); on.userInfo = @"enabled"; on.identifier = @"chat.personalization.enabled";
        NSMutableArray *a = [NSMutableArray arrayWithObjects:on, [self field:@"instructions" title:CGXL(@"Custom instructions") editable:ins long:YES], nil];
        if (ins) [a addObject:[self button:CGXL(@"Save instructions") identifier:@"chat.personalization.save_instructions" info:@"save-instructions"]];
        CGXFormSection *i = [CGXFormSection sectionWithTitle:CGXL(@"Instructions") rows:a]; i.footer = ins ? CGXL(@"Up to 1,500 characters. The service may have its own limits.") : nil; [sections addObject:i];
        NSMutableArray *b = [NSMutableArray arrayWithObjects:[self field:@"nickname" title:CGXL(@"What should ChatGPT call you?") editable:pro long:NO], [self field:@"occupation" title:CGXL(@"Occupation") editable:pro long:NO], [self field:@"about" title:CGXL(@"More about you") editable:pro long:YES], nil];
        if (pro) [b addObject:[self button:CGXL(@"Save profile") identifier:@"chat.personalization.save_profile" info:@"save-profile"]];
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"About you") rows:b]];
        CGXFormRow *style = [self row:CGXFormRowValue title:CGXL(@"Base style and tone") value:([s[@"personality"] isKindOfClass:NSString.class] && [s[@"personality"] length] ? s[@"personality"] : CGXL(@"Default")) identifier:@"chat.personalization.personality"];
        style.disclosure = CGXCanPerformOperation(_core, @"personalities.list"); style.userInfo = @"personality";
        CGXFormRow *traits = [self row:CGXFormRowValue title:CGXL(@"Characteristics") value:[NSString stringWithFormat:@"%lu", (unsigned long)([s[@"traits"] isKindOfClass:NSArray.class] ? [s[@"traits"] count] : 0)] identifier:@"chat.personalization.traits"];
        traits.disclosure = CGXCanPerformOperation(_core, @"traits.list"); traits.userInfo = @"traits";
        CGXFormSection *st = [CGXFormSection sectionWithTitle:CGXL(@"Style") rows:@[style, traits]]; [sections addObject:st];
        CGXFormSection *w = [self writeSection]; if (w) [sections addObject:w];
        CGXFormSection *note = [CGXFormSection sectionWithTitle:nil rows:@[]]; note.footer = (ins && pro) ? nil : CGXWriteAvailableOnWebNote(); [sections addObject:note];
    }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { (void)f; if ([row.userInfo isEqual:@"enabled"]) _edits[@"enabled"] = @(row.on); }
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row { (void)f; if ([row.userInfo isKindOfClass:NSString.class]) _edits[row.userInfo] = row.text ?: @""; }
- (void)writeOp:(NSString *)op params:(NSDictionary *)p {
    if (!_write) { _write = [[CGXJournaledMutation alloc] initWithCore:_core reconcile:@"settings.reconcile"]; _write.delegate = self; }
    [self endEditing];
    if (![_write perform:op parameters:p intent:[@"personalization:" stringByAppendingString:op]]) [CGXHUD showText:CGXL(@"This change cannot be sent now.") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
}
- (void)selected:(CGXFormRow *)row {
    NSDictionary *s = [self state]; NSString *rev = s[@"revision"]; if (!rev) return;
    if ([row.userInfo isEqual:@"save-instructions"]) {
        NSMutableDictionary *c = [NSMutableDictionary dictionary]; if (_edits[@"enabled"]) c[@"enabled"] = _edits[@"enabled"]; if (_edits[@"instructions"]) c[@"text"] = _edits[@"instructions"];
        if (c.count) [self writeOp:@"instructions.update" params:@{@"expectedRevision": rev, @"changes": c}];
    } else if ([row.userInfo isEqual:@"save-profile"]) {
        NSMutableDictionary *c = [NSMutableDictionary dictionary]; for (NSString *k in @[@"nickname", @"occupation", @"about"]) if (_edits[k]) c[k] = _edits[k];
        if (c.count) [self writeOp:@"profile.update" params:@{@"expectedRevision": rev, @"changes": c}];
    } else if ([row.userInfo isEqual:@"personality"] || [row.userInfo isEqual:@"traits"]) {
        [self.navigationController pushViewController:[[[CGXPersonalizationCatalogController alloc] initWithCore:_core kind:row.userInfo state:s owner:self] autorelease] animated:YES];
    }
}
- (void)dealloc { [_edits release]; [_pending release]; [super dealloc]; }
@end

// personalities.list / traits.list: the server catalogue; a choice is sent only when the
// update operation is live_verified (otherwise the list is shown read-only).
@interface CGXPersonalizationCatalogController () { NSString *_kind; NSDictionary *_state; CGXPersonalizationSettingsController *_owner; }
@end
@implementation CGXPersonalizationCatalogController
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind state:(NSDictionary *)state owner:(CGXPersonalizationSettingsController *)owner {
    if ((self = [super initWithCore:core title:([kind isEqual:@"traits"] ? CGXL(@"Characteristics") : CGXL(@"Base style and tone"))])) { _kind = [kind copy]; _state = [state copy]; _owner = owner; }
    return self;
}
- (BOOL)traits { return [_kind isEqual:@"traits"]; }
- (void)load { [_read perform:([self traits] ? @"traits.list" : @"personalities.list") parameters:@{}]; }
- (BOOL)editable { return CGXCanPerformOperation(_core, [self traits] ? @"traits.update" : @"personality.update") && _state[@"revision"]; }
- (NSString *)levelOf:(NSString *)key { for (NSDictionary *t in ([_state[@"traits"] isKindOfClass:NSArray.class] ? _state[@"traits"] : @[])) if ([t[@"key"] isEqual:key]) return t[@"level"]; return @"default"; }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    NSArray *items = [_read.result[@"items"] isKindOfClass:NSArray.class] ? _read.result[@"items"] : nil; BOOL edit = [self editable];
    if ([self traits]) {
        for (NSDictionary *t in items) { NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *l in t[@"levels"]) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:l[@"label"]]; r.subtitle = [l[@"description"] length] ? l[@"description"] : nil; r.checked = [[self levelOf:t[@"key"]] isEqual:l[@"key"]]; r.enabled = edit; r.userInfo = @{@"key": t[@"key"], @"level": l[@"key"]}; [rows addObject:r]; }
            [sections addObject:[CGXFormSection sectionWithTitle:t[@"label"] rows:rows]]; }
    } else if (items) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *p in items) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:p[@"label"]]; r.subtitle = [p[@"description"] length] ? p[@"description"] : nil; r.checked = [_state[@"personality"] isEqual:p[@"key"]]; r.enabled = edit; r.userInfo = @{@"key": p[@"key"]}; [rows addObject:r]; }
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    }
    CGXFormSection *w = [self writeSection]; if (w) [sections addObject:w];
    CGXFormSection *n = [CGXFormSection sectionWithTitle:nil rows:@[]]; n.footer = edit ? nil : CGXWriteAvailableOnWebNote(); [sections addObject:n];
    self.sections = sections;
}
- (void)selected:(CGXFormRow *)row {
    NSDictionary *i = row.userInfo; if (![i isKindOfClass:NSDictionary.class] || ![self editable]) return;
    if (!_write) { _write = [[CGXJournaledMutation alloc] initWithCore:_core reconcile:@"settings.reconcile"]; _write.delegate = self; }
    if ([self traits]) [_write perform:@"traits.update" parameters:@{@"expectedRevision": _state[@"revision"], @"changes": @[@{@"key": i[@"key"], @"level": i[@"level"]}]} intent:[@"traits:" stringByAppendingString:i[@"key"]]];
    else [_write perform:@"personality.update" parameters:@{@"expectedRevision": _state[@"revision"], @"key": i[@"key"]} intent:@"personality"];
}
- (void)written { if ([_write.phase isEqual:@"done"]) { [_owner load]; [self.navigationController popViewControllerAnimated:YES]; } }
- (void)dealloc { [_kind release]; [_state release]; [super dealloc]; }
@end

UIViewController *CGXCreatePersonalizationSettings(CGXAPICore *core) {
    return [[[CGXPersonalizationSettingsController alloc] initWithCore:core title:CGXL(@"Personalization")] autorelease];
}
