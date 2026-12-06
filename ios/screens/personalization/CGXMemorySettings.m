#import "CGXMemorySettings.h"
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

static NSSet *gPolicies;
@interface CGXMemorySettingsController : CGXSettingsFormController
@end
@implementation CGXMemorySettingsController
- (void)load { [_read perform:@"memory.get" parameters:@{}]; }
- (CGXFormRow *)value:(NSString *)t key:(NSString *)k locked:(NSString *)l state:(NSDictionary *)s {
    NSString *v = CGXOnOffLabel(s[k]); if ([s[l] isEqual:@YES]) v = [NSString stringWithFormat:CGXL(@"%@ · locked"), v];
    return [self row:CGXFormRowValue title:t value:v identifier:[@"chat.memory." stringByAppendingString:k]];
}
- (void)render {
    NSDictionary *s = _read.result; NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    if (s) {
        NSString *mode = s[@"mode"]; NSMutableArray *rows = [NSMutableArray arrayWithObject:[self value:CGXL(@"Saved memory") key:@"enabled" locked:@"enabledLocked" state:s]];
        if ([mode isEqual:@"legacy"]) [rows addObject:[self value:CGXL(@"Reference chat history") key:@"history" locked:@"historyLocked" state:s]];
        [rows addObject:[self value:CGXL(@"Memory in search") key:@"search" locked:@"searchLocked" state:s]];
        CGXFormSection *m = [CGXFormSection sectionWithTitle:CGXL(@"Memory") rows:rows];
        m.footer = [mode isEqual:@"unavailable"] ? CGXL(@"The service reports no memory settings for this account.") : nil;
        [sections addObject:m];
        // Saved memories and their management actions, gated by the available operations.
        NSMutableArray *memoryRows = [NSMutableArray array];
        for (NSDictionary *e in CGXMemoryEntries(_core)) { CGXFormRow *r = [self row:CGXFormRowValue title:e[@"title"] value:e[@"value"] identifier:e[@"identifier"]]; r.disclosure = YES; r.enabled = YES; r.userInfo = @{@"accountSettingsEntry": e[@"key"]}; [memoryRows addObject:r]; }
        if (memoryRows.count) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:memoryRows]];
        CGXFormSection *n = [CGXFormSection sectionWithTitle:nil rows:@[]];
        BOOL write = [gPolicies containsObject:@"memory"] && CGXCanPerformOperation(_core, @"memory.setEnabled");
        n.footer = write ? nil : CGXPolicyReadOnlyNote();
        [sections addObject:n];
    }
    self.sections = sections;
}
@end

void CGXSetMemorySettingsPolicies(NSSet *policies) { NSSet *p = [policies copy]; [gPolicies release]; gPolicies = p; }

UIViewController *CGXCreateMemorySettings(CGXAPICore *core) {
    return [[[CGXMemorySettingsController alloc] initWithCore:core title:CGXL(@"Memory")] autorelease];
}
