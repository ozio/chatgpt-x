#import "CGXFormMutation.h"
#import "CGXJournaledMutation.h"
#import "CGXOperationAccess.h"
#import "CGXUnresolvedIntents.h"
#import "CGXAccountFeatureForm.h"
#import "CGXHUD.h"

// Hold the form busy until the journaled mutation or its reconciliation returns.
@interface CGXFormMutation : NSObject <CGXChatModelDelegate, UIAlertViewDelegate> {
@public CGXJournaledMutation *_write; CGXFormViewController *_form; NSString *_done; void (^_finished)(NSDictionary *); CGXHUD *_hud;
}
@end
static NSMutableSet *gFormWrites; // each write stays alive until it ends (-end)
@implementation CGXFormMutation
- (UIView *)view { return _form.view.window ?: _form.view; }
- (void)setBusy:(BOOL)busy {
    _form.busy = busy; _form.navigationItem.leftBarButtonItem.enabled = !busy; _form.navigationItem.hidesBackButton = busy;
}
- (void)chatModelDidChange:(id)m {
    (void)m; NSString *p = _write.phase;
    if ([p isEqual:@"running"] || [p isEqual:@"reconciling"]) return;
    [_hud hide]; [_hud release]; _hud = nil;
    if ([p isEqual:@"done"]) {
        [CGXHUD showText:(_write.verified ? _done : [NSString stringWithFormat:@"%@ %@", _done, CGXL(@"(not read back yet)")]) kind:CGXHUDDone inView:[self view] seconds:1.4];
        [self setBusy:NO]; void (^f)(NSDictionary *) = [[_finished retain] autorelease]; NSDictionary *r = [[_write.receipt retain] autorelease];
        [self end]; if (f) f(r); return;
    }
    if ([p isEqual:@"uncertain"]) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXL(@"Result unknown") message:CGXL(@"The connection ended before the service confirmed the change. It is not sent again. Check the current state?") delegate:self cancelButtonTitle:CGXL(@"Later") otherButtonTitles:CGXL(@"Check"), nil] autorelease];
        [a show]; return;
    }
    [CGXHUD showText:CGXOperationErrorText(_write.error) kind:CGXHUDTextOnly inView:[self view] seconds:2.2];
    [self setBusy:NO]; [self end];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if (i != a.cancelButtonIndex && [_write reconcile]) { _hud = [[CGXHUD showText:CGXL(@"Checking…") kind:CGXHUDBusy inView:[self view] seconds:0] retain]; return; }
    [self setBusy:NO]; [self end];
}
- (void)end { _write.delegate = nil; [[self retain] autorelease]; [gFormWrites removeObject:self]; }
- (void)dealloc { [_write release]; [_form release]; [_done release]; [_finished release]; [_hud release]; [super dealloc]; }
@end

BOOL CGXRunFormMutation(CGXFormViewController *form, CGXAPICore *core, NSString *op, NSDictionary *params, NSString *intent, NSString *reconcile, NSString *doneText, void (^done)(NSDictionary *)) {
    UIView *view = form.view.window ?: form.view;
    if (form.busy) return NO;
    if (CGXIntentIsUnresolved(intent)) { CGXSay(view, CGXL(@"The previous attempt has an unknown result. It is not sent again.")); return NO; }
    CGXFormMutation *w = [[[CGXFormMutation alloc] init] autorelease];
    if (!gFormWrites) gFormWrites = [NSMutableSet new]; [gFormWrites addObject:w]; // kept until the write ends (-end)
    w->_write = [[CGXJournaledMutation alloc] initWithCore:core reconcile:reconcile]; w->_write.delegate = w; w->_form = [form retain]; w->_done = [doneText copy]; w->_finished = [done copy];
    [w setBusy:YES];
    w->_hud = [[CGXHUD showText:CGXL(@"Saving…") kind:CGXHUDBusy inView:view seconds:0] retain];
    if (![w->_write perform:op parameters:params intent:intent]) {
        [w->_hud hide]; [w setBusy:NO]; CGXSay(view, CGXL(@"This change cannot be sent now.")); [w end]; return NO;
    }
    return YES;
}
