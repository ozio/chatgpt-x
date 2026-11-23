#import "CGXSettingsMutation.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "CGXAccountFeatureForm.h"
#import "../settings/CGXFeatureSettingsPresentation.h"
#import "CGXHUD.h"

NSString *CGXSettingYesNo(id v) { return [v isEqual:@YES] ? CGXL(@"Yes") : [v isEqual:@NO] ? CGXL(@"No") : CGXL(@"Unknown"); }
UIView *CGXSettingsHUDView(UIViewController *c) { return c.view.window ?: c.view; }

#pragma mark - Write runner (HUDs and the «Check» alert)

static NSMutableSet *gSettingsRunners; // a runner lives until its write and alerts end
@interface CGXSettingsMutation : NSObject <CGXChatModelDelegate, UIAlertViewDelegate> {
@public CGXSettingsWrite *write; UIView *hud; NSString *done, *intent; CGXSettingsMutationResult finished; CGXHUD *busy;
}
@end
@implementation CGXSettingsMutation
- (void)end { write.delegate = nil; [[self retain] autorelease]; [gSettingsRunners removeObject:self]; }
- (void)busyText:(NSString *)t { if (!busy) busy = [[CGXHUD showText:t kind:CGXHUDBusy inView:hud seconds:0] retain]; }
- (void)unbusy { [busy hide]; [busy release]; busy = nil; }
- (void)report:(NSString *)o { if (finished) finished(o, write.receipt); }
- (void)ask:(NSString *)title message:(NSString *)message {
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:title message:message delegate:self cancelButtonTitle:CGXL(@"Later") otherButtonTitles:CGXL(@"Check"), nil] autorelease];
    [a show];
}
- (void)chatModelDidChange:(id)m {
    (void)m; NSString *o = write.outcome;
    if ([o isEqual:@"running"]) { [self busyText:CGXL(@"Saving…")]; return; }
    if ([o isEqual:@"checking"]) { [self busyText:CGXL(@"Checking…")]; return; }
    [self unbusy];
    if ([o isEqual:@"confirmed"]) { [CGXHUD showText:done kind:CGXHUDDone inView:hud seconds:1.4]; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, done); [self report:o]; [self end]; return; }
    if ([o isEqual:@"rejected"]) { CGXSay(hud, CGXL(@"The service did not make this change.")); [self report:o]; [self end]; return; }
    if ([o isEqual:@"unconfirmed"]) { [self report:o]; [self ask:CGXL(@"Not confirmed yet") message:CGXL(@"The service has not confirmed this change yet. It is not sent again. Check the current state?")]; return; }
    if ([o isEqual:@"uncertain"]) { [self report:o]; [self ask:CGXL(@"Result unknown") message:CGXL(@"The connection ended before the service confirmed the change. It is not sent again. Check the current state?")]; return; }
    CGXSay(hud, CGXOperationErrorText(write.error)); [self report:o]; [self end]; // failed (not sent) / blocked (stop signal)
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if (i == a.cancelButtonIndex) { [self end]; return; }
    if ([write check] || [write checkIntent:intent]) return; // read-only reconcile; the outcome arrives through the delegate
    CGXSay(hud, CGXL(@"This change cannot be checked now.")); [self end];
}
- (void)dealloc { write.delegate = nil; [write release]; [hud release]; [done release]; [intent release]; [finished release]; [busy release]; [super dealloc]; }
@end

// One explicit settings write. An intent whose earlier write is still unknown is not sent again:
// the user is asked to check it (read-only) instead. NO: nothing was sent.
BOOL CGXRunSettingsMutation(UIView *view, CGXAPICore *core, NSString *op, NSDictionary *p, NSString *intent, NSString *reconcile, NSString *done, CGXSettingsMutationResult finished) {
    if (!view) return NO;
    if (!p || !intent || !CGXAccountFeatureAvailable(core, op)) { CGXSay(view, CGXL(@"This change cannot be sent now.")); return NO; }
    if (!gSettingsRunners) gSettingsRunners = [NSMutableSet new];
    CGXSettingsMutation *r = [[[CGXSettingsMutation alloc] init] autorelease];
    r->write = [[CGXSettingsWrite alloc] initWithCore:core reconcile:reconcile]; r->write.delegate = r;
    r->hud = [view retain]; r->done = [done copy]; r->intent = [intent copy]; r->finished = [finished copy];
    [gSettingsRunners addObject:r];
    if (CGXIntentIsUnresolved(intent)) {
        [r ask:CGXL(@"Result unknown") message:CGXL(@"An earlier attempt of this change has an unknown result. It is not sent again. Check the current state?")];
        return NO;
    }
    if ([r->write perform:op parameters:p intent:intent]) return YES;
    CGXSay(view, CGXL(@"This change cannot be sent now.")); [r end];
    return NO;
}
