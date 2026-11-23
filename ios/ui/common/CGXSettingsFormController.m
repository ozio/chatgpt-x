#import "CGXSettingsFormController.h"
#import "CGXOperationAccess.h"
#import "CGXRequestOutcome.h"
#import "../account/CGXBrowserHandoff.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "../../localization/CGXLocalization.h"

NSString *CGXWriteAvailableOnWebNote(void) { return CGXL(@"You can change this in the web version."); }
BOOL CGXCanRetryRead(NSError *e) { return e && !CGXIsServiceStopSignal(e.userInfo[@"code"]); } // no new attempt after a service stop signal
NSString *CGXPolicyReadOnlyNote(void) { return CGXL(@"Shown for reference. You can change this in the web version."); }
NSString *CGXOnOffLabel(id v) { return [v isEqual:@YES] ? CGXL(@"On") : [v isEqual:@NO] ? CGXL(@"Off") : CGXL(@"Unknown"); }

@implementation CGXSettingsFormController
- (id)initWithCore:(CGXAPICore *)core title:(NSString *)title {
    if ((self = [super init])) { _core = [core retain]; self.title = title; self.delegate = self; _read = [[CGXScopedOperation alloc] initWithCore:core]; _read.delegate = self; }
    return self;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; if (!_loaded) { _loaded = YES; [self load]; } [self render]; }
- (void)load {}
- (void)render {}
- (void)written { if ([_write.phase isEqual:@"done"]) [self load]; }
- (void)chatModelDidChange:(id)model {
    self.busy = _read.busy || [_write.phase isEqual:@"running"] || [_write.phase isEqual:@"reconciling"];
    if (model == _write && ![_write.phase isEqual:@"running"] && ![_write.phase isEqual:@"reconciling"]) [self written];
    [self render];
}
- (CGXFormRow *)row:(CGXFormRowKind)k title:(NSString *)t value:(NSString *)v identifier:(NSString *)i { CGXFormRow *r = [CGXFormRow rowWithKind:k title:t]; r.value = v; r.identifier = i; return r; }
- (CGXFormRow *)note:(NSString *)t { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowNote title:t]; return r; }
- (CGXFormRow *)button:(NSString *)t identifier:(NSString *)i info:(id)info { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowButton title:t]; r.identifier = i; r.userInfo = info; return r; }
- (CGXFormRow *)handoff:(NSString *)t op:(NSString *)op identifier:(NSString *)i { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.disclosure = YES; r.value = CGXL(@"Safari"); r.userInfo = @{@"handoff": op}; r.identifier = i; return r; }
// Error/empty state of the screen's read with an explicit new attempt (a read; nothing is written).
- (CGXFormSection *)issueSection {
    if (_read.busy || !_read.error) return nil;
    NSArray *rows = CGXCanRetryRead(_read.error) ? @[[self note:CGXOperationErrorText(_read.error)], [self button:CGXL(@"Read again") identifier:@"chat.settings.reload" info:@"reload"]] : @[[self note:CGXOperationErrorText(_read.error)]];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    return s;
}
// Write status: running / done (verified or only acknowledged) / failed / uncertain with «Проверить».
- (CGXFormSection *)writeSection {
    NSString *p = _write.phase; if (!p || [p isEqual:@"idle"]) return nil;
    NSMutableArray *rows = [NSMutableArray array];
    if ([p isEqual:@"done"]) [rows addObject:[self note:_write.verified ? CGXL(@"The change was saved and read back from the service.") : CGXL(@"The service accepted the change, but it was not read back yet.")]];
    else if ([p isEqual:@"failed"] || [p isEqual:@"blocked"]) [rows addObject:[self note:CGXOperationErrorText(_write.error)]];
    else if ([p isEqual:@"uncertain"]) [rows addObject:[self note:CGXL(@"The result of the change is unknown. It is not sent again; check the current state.")]];
    else [rows addObject:[self note:CGXL(@"Saving…")]];
    if (([p isEqual:@"uncertain"] || ([p isEqual:@"done"] && !_write.verified))) [rows addObject:[self button:CGXL(@"Check") identifier:@"chat.settings.reconcile" info:@"reconcile"]];
    return [CGXFormSection sectionWithTitle:nil rows:rows];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; id info = row.userInfo;
    if ([info isEqual:@"reload"]) { if (!_read.error || CGXCanRetryRead(_read.error)) [self load]; return; }
    if ([info isEqual:@"reconcile"]) { [_write reconcile]; return; }
    if ([info isKindOfClass:NSDictionary.class] && info[@"handoff"]) { CGXOpenBrowserHandoff(self, _core, info[@"handoff"]); return; }
    if ([info isKindOfClass:NSDictionary.class] && info[@"accountSettingsEntry"]) { UIViewController *c = CGXCreateAccountFeatureScreen(_core, info[@"accountSettingsEntry"]); if (c) [self.navigationController pushViewController:c animated:YES]; return; }
    [self selected:row];
}
- (void)selected:(CGXFormRow *)row { (void)row; }
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { (void)f; (void)row; [self render]; }
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row { (void)f; (void)row; }
- (void)dealloc { _read.delegate = nil; _write.delegate = nil; [_read cancel]; [_read release]; [_write release]; [_core release]; [super dealloc]; }
@end
