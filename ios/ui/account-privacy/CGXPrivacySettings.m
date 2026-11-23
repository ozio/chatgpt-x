#import "CGXPrivacySettings.h"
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

@interface CGXPrivacySettingsController : CGXSettingsFormController { CGXScopedOperation *_age; }
@end
@implementation CGXPrivacySettingsController
- (void)load {
    if (CGXCanPerformOperation(_core, @"privacy.center")) [_read perform:@"privacy.center" parameters:@{}];
    else { [_read perform:@"privacy.get" parameters:@{}]; [self loadAge]; }
}
- (void)loadAge { if (!_age) { _age = [[CGXScopedOperation alloc] initWithCore:_core]; _age.delegate = self; } [_age perform:@"safety.ageStatus" parameters:@{}]; }
- (NSDictionary *)settings { return [_read.operation isEqual:@"privacy.center"] ? _read.result[@"settings"] : _read.result; }
- (NSDictionary *)age { return _age.result ?: ([_read.operation isEqual:@"privacy.center"] ? _read.result[@"age"] : nil); }
- (CGXFormRow *)value:(NSString *)t key:(NSString *)k s:(NSDictionary *)s {
    NSString *v = CGXOnOffLabel(s[k]); if ([s[[k stringByAppendingString:@"Locked"]] isEqual:@YES]) v = [NSString stringWithFormat:CGXL(@"%@ · locked"), v];
    return [self row:CGXFormRowValue title:t value:v identifier:[@"chat.privacy." stringByAppendingString:k]];
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    NSDictionary *s = [self settings];
    if (s) {
        CGXFormSection *t = [CGXFormSection sectionWithTitle:CGXL(@"Improve the model for everyone") rows:@[[self value:CGXL(@"Chats") key:@"trainingText" s:s], [self value:CGXL(@"Audio") key:@"trainingAudio" s:s], [self value:CGXL(@"Video") key:@"trainingVideo" s:s]]];
        t.footer = CGXPolicyReadOnlyNote(); [sections addObject:t];
        BOOL sens = CGXCanPerformOperation(_core, @"safety.sensitiveContent.set") && s[@"revision"] && ![s[@"sensitiveContentLocked"] isEqual:@YES] && [s[@"sensitiveContent"] isKindOfClass:NSNumber.class];
        CGXFormRow *r = [CGXFormRow rowWithKind:(sens ? CGXFormRowSwitch : CGXFormRowValue) title:CGXL(@"Extra protection from sensitive content")]; r.on = [s[@"sensitiveContent"] isEqual:@YES]; r.value = CGXOnOffLabel(s[@"sensitiveContent"]); r.userInfo = @"sensitive"; r.identifier = @"chat.privacy.sensitive";
        CGXFormSection *c = [CGXFormSection sectionWithTitle:CGXL(@"Content") rows:@[r]]; c.footer = sens ? nil : CGXWriteAvailableOnWebNote(); [sections addObject:c];
    }
    NSDictionary *a = [self age];
    if (a || CGXCanPerformOperation(_core, @"safety.ageStatus")) {
        NSString *g = [a[@"ageGroup"] isEqual:@"adult"] ? CGXL(@"Adult") : [a[@"ageGroup"] isEqual:@"teen"] ? CGXL(@"Under 18") : a ? CGXL(@"Not determined") : (_age.busy ? CGXL(@"Checking…") : CGXL(@"Unknown"));
        NSMutableArray *rows = [NSMutableArray arrayWithObject:[self row:CGXFormRowValue title:CGXL(@"Age group") value:g identifier:@"chat.privacy.age"]];
        if (a) [rows addObject:[self row:CGXFormRowValue title:CGXL(@"Age or birth date verified") value:([a[@"hasVerifiedAgeOrDOB"] isEqual:@YES] ? CGXL(@"Yes") : CGXL(@"No")) identifier:@"chat.privacy.age_verified"]];
        if ([a[@"canVerifyAge"] isEqual:@YES] && CGXCanPerformOperation(_core, @"safety.ageVerify")) [rows addObject:[self handoff:CGXL(@"Verify age") op:@"safety.ageVerify" identifier:@"chat.privacy.age_verify"]];
        if (CGXCanPerformOperation(_core, @"safety.ageStatus")) [rows addObject:[self button:CGXL(@"Check age status again") identifier:@"chat.privacy.age_check" info:@"age"]];
        CGXFormSection *x = [CGXFormSection sectionWithTitle:CGXL(@"Age") rows:rows]; x.footer = _age.error ? CGXOperationErrorText(_age.error) : nil; [sections addObject:x];
    }
    NSMutableArray *links = [NSMutableArray array];
    if (CGXCanPerformOperation(_core, @"privacy.openCenter")) [links addObject:[self handoff:CGXL(@"Privacy center") op:@"privacy.openCenter" identifier:@"chat.privacy.center"]];
    if (CGXCanPerformOperation(_core, @"privacy.requestsHelp")) [links addObject:[self handoff:CGXL(@"Privacy Portal: data requests") op:@"privacy.requestsHelp" identifier:@"chat.privacy.requests"]];
    // Native account data controls, before the Safari pages.
    NSMutableArray *data = [NSMutableArray array];
    for (NSDictionary *e in CGXPrivacyEntries(_core)) { CGXFormRow *r = [self row:CGXFormRowValue title:e[@"title"] value:e[@"value"] identifier:e[@"identifier"]]; r.disclosure = YES; r.enabled = YES; r.userInfo = @{@"accountSettingsEntry": e[@"key"]}; [data addObject:r]; }
    if (data.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Data controls") rows:data]];
    if (links.count) { CGXFormSection *l = [CGXFormSection sectionWithTitle:CGXL(@"Your data") rows:links]; l.footer = CGXL(@"These pages open in Safari. Requests made there are not tracked in ChatGPT X."); [sections addObject:l]; }
    CGXFormSection *w = [self writeSection]; if (w) [sections addObject:w];
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; NSDictionary *s = [self settings];
    if (![row.userInfo isEqual:@"sensitive"] || !s[@"revision"]) { [self render]; return; }
    if (!_write) { _write = [[CGXJournaledMutation alloc] initWithCore:_core reconcile:@"privacy.reconcile"]; _write.delegate = self; }
    if (![_write perform:@"safety.sensitiveContent.set" parameters:@{@"expectedRevision": s[@"revision"], @"enabled": @(row.on)} intent:@"privacy:sensitive"]) [self render];
}
- (void)selected:(CGXFormRow *)row { if ([row.userInfo isEqual:@"age"]) [self loadAge]; }
- (void)dealloc { _age.delegate = nil; [_age cancel]; [_age release]; [super dealloc]; }
@end

UIViewController *CGXCreatePrivacySettings(CGXAPICore *core) {
    return [[[CGXPrivacySettingsController alloc] initWithCore:core title:CGXL(@"Privacy")] autorelease];
}
