#import "CGXMutationFeedback.h"
#import "../projects/CGXProjectManagement.h"
#import "../../api/CGXAPISchema.h"
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../conversation-sharing/CGXSharePreparation.h"
#import "../attachments/CGXAttachmentViews.h"
#import "../attachments/CGXFilePresentation.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "CGXGlyph.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "CGXFormViewController.h"
#import "CGXGridViewController.h"
#import "CGXShareLinkSheet.h"
#import "CGXReportViewController.h"
#import "CGXTheme.h"
#import "CGXHUD.h"
#import "CGXCollectionFormController.h"

static NSMutableSet *gLive;
void CGXRetainPresentedFlow(id o) { if (!gLive) gLive = [NSMutableSet new]; [gLive addObject:o]; }
void CGXReleasePresentedFlow(id o) { [[o retain] autorelease]; [gLive removeObject:o]; }

@implementation CGXMutationFeedback
+ (CGXMutationFeedback *)runWithCore:(CGXAPICore *)core op:(NSString *)op params:(NSDictionary *)p intent:(NSString *)intent reconcile:(NSString *)rec view:(UIView *)view done:(NSString *)text finished:(void (^)(NSDictionary *))block {
    return [self runWithCore:core op:op params:p intent:intent reconcile:rec view:view done:text operationId:nil finished:block];
}
+ (CGXMutationFeedback *)runWithCore:(CGXAPICore *)core op:(NSString *)op params:(NSDictionary *)p intent:(NSString *)intent reconcile:(NSString *)rec view:(UIView *)view done:(NSString *)text operationId:(NSString *)given finished:(void (^)(NSDictionary *))block {
    if (CGXIntentIsUnresolved(intent)) { [CGXHUD showText:CGXL(@"The previous attempt has an unknown result. It is not sent again; check the chat first.") kind:CGXHUDTextOnly inView:view seconds:2.2]; return nil; }
    CGXMutationFeedback *r = [[[CGXMutationFeedback alloc] init] autorelease]; CGXRetainPresentedFlow(r); // kept until the write ends
    r->write = [[CGXJournaledMutation alloc] initWithCore:core reconcile:rec]; r->write.delegate = r; r->hud = [view retain]; r->done = [text copy]; r->finished = [block copy];
    r->busy = [[CGXHUD showText:CGXL(@"Saving…") kind:CGXHUDBusy inView:view seconds:0] retain];
    if (![r->write perform:op parameters:p intent:intent operationId:given]) { [r->busy hide]; [CGXHUD showText:CGXL(@"This change cannot be sent now.") kind:CGXHUDTextOnly inView:view seconds:1.6]; [r end]; return nil; }
    return r;
}
- (void)chatModelDidChange:(id)m {
    (void)m; NSString *p = write.phase;
    if ([p isEqual:@"running"] || [p isEqual:@"reconciling"]) return;
    [busy hide]; [busy release]; busy = nil;
    // A receipt can state the outcome itself without an error: rejected = not made,
    // uncertain = unknown (latched, only the read-only check is offered), never shown as done.
    NSString *state = [write.receipt[@"state"] isKindOfClass:NSString.class] ? write.receipt[@"state"] : nil;
    if ([p isEqual:@"done"] && [state isEqual:@"rejected"]) { [CGXHUD showText:CGXL(@"The service did not make this change.") kind:CGXHUDTextOnly inView:hud seconds:2.2]; [self end]; return; }
    if ([p isEqual:@"done"] && [state isEqual:@"uncertain"]) { CGXMarkIntentUnresolved(write.intent); p = @"uncertain"; }
    if ([p isEqual:@"done"]) {
        [CGXHUD showText:(write.verified ? done : [NSString stringWithFormat:@"%@ %@", done, CGXL(@"(not read back yet)")]) kind:CGXHUDDone inView:hud seconds:1.4];
        if (finished) finished(write.receipt);
        [self end]; return;
    }
    if ([p isEqual:@"uncertain"]) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXL(@"Result unknown") message:CGXL(@"The connection ended before the service confirmed the change. It is not sent again. Check the current state?") delegate:self cancelButtonTitle:CGXL(@"Later") otherButtonTitles:CGXL(@"Check"), nil] autorelease];
        [a show]; return;
    }
    [CGXHUD showText:CGXOperationErrorText(write.error) kind:CGXHUDTextOnly inView:hud seconds:2.2];
    [self end];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if (i != a.cancelButtonIndex && [write reconcile]) { busy = [[CGXHUD showText:CGXL(@"Checking…") kind:CGXHUDBusy inView:hud seconds:0] retain]; return; }
    [self end];
}
- (void)end { write.delegate = nil; CGXReleasePresentedFlow(self); }
- (void)dealloc { [write release]; [hud release]; [done release]; [finished release]; [busy release]; [super dealloc]; }
@end

BOOL CGXRunMutationWithFeedback(UIView *view, CGXAPICore *core, NSString *op, NSDictionary *p, NSString *intent, NSString *rec, NSString *text, void (^finished)(NSDictionary *)) {
    return [CGXMutationFeedback runWithCore:core op:op params:p intent:intent reconcile:rec view:view done:text finished:finished] != nil;
}
BOOL CGXRunMutationWithOperationID(UIView *view, CGXAPICore *core, NSString *op, NSDictionary *p, NSString *intent, NSString *rec, NSString *text, NSString *operationId, void (^finished)(NSDictionary *)) {
    return operationId && [CGXMutationFeedback runWithCore:core op:op params:p intent:intent reconcile:rec view:view done:text operationId:operationId finished:finished] != nil;
}
