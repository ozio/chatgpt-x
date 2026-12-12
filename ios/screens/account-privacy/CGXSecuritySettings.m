#import "CGXSecuritySettings.h"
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

@interface CGXSecuritySettingsController : CGXSettingsFormController
@end
@implementation CGXSecuritySettingsController
- (void)load { if (CGXCanPerformOperation(_core, @"security.policy")) [_read perform:@"security.policy" parameters:@{}]; }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array]; CGXFormSection *issue = [self issueSection]; if (issue) [sections addObject:issue];
    if (CGXCanPerformOperation(_core, @"account.sessions.list")) {
        CGXFormRow *link = [self row:CGXFormRowValue title:CGXL(@"Devices and sessions") value:nil identifier:@"chat.settings.devices"];
        link.disclosure = YES;
        link.enabled = YES;
        link.userInfo = @{@"accountSettingsEntry": @"devices"};
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[link]]];
    }
    NSDictionary *p = _read.result; BOOL known = p != nil;
    if (known) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Protection") rows:@[[self row:CGXFormRowValue title:CGXL(@"Two-step verification") value:CGXOnOffLabel(p[@"mfaEnabled"]) identifier:@"chat.security.mfa"], [self row:CGXFormRowValue title:CGXL(@"Advanced account security") value:CGXOnOffLabel(p[@"advancedSecurity"]) identifier:@"chat.security.advanced"]]]];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSArray *e in @[@[CGXL(@"Confirm it is you"), @"security.reauthenticate", @"chat.security.reauth"], @[CGXL(@"Change password"), @"security.passwordChange", @"chat.security.password"], @[CGXL(@"Change e-mail"), @"security.emailChange", @"chat.security.email"]])
        if (CGXCanPerformOperation(_core, e[1])) [rows addObject:[self handoff:e[0] op:e[1] identifier:e[2]]];
    // MFA management only when the read policy allows it (advanced security turns it off).
    BOOL mfa = CGXCanPerformOperation(_core, @"security.mfaSetup") && known && [p[@"mfaManagementAllowed"] isEqual:@YES];
    if (mfa) [rows addObject:[self handoff:CGXL(@"Authenticator app") op:@"security.mfaSetup" identifier:@"chat.security.mfa_setup"]];
    else if (known && CGXCanPerformOperation(_core, @"security.mfaSetup")) [rows addObject:[self note:CGXL(@"Two-step verification cannot be changed while advanced account security is on.")]];
    if (CGXCanPerformOperation(_core, @"security.recovery")) [rows addObject:[self handoff:CGXL(@"Lost access to two-step verification") op:@"security.recovery" identifier:@"chat.security.recovery"]];
    if (rows.count) { CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"On the service page") rows:rows]; s.footer = CGXL(@"Entered in Safari. ChatGPT X does not see them."); [sections addObject:s]; }
    self.sections = sections;
}
@end

UIViewController *CGXCreateSecuritySettings(CGXAPICore *core) {
    return [[[CGXSecuritySettingsController alloc] initWithCore:core title:CGXL(@"Security")] autorelease];
}
