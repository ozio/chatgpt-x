#import "CGXBrowserHandoff.h"
#import "../common/CGXOperationAccess.h"
#import "../../localization/CGXLocalization.h"
#import "CGXHUD.h"

static BOOL HandoffURL(NSURL *u) {
    NSString *h = u.host.lowercaseString;
    return [u.scheme.lowercaseString isEqual:@"https"] && !u.user && !u.password && !u.port && [@[@"chatgpt.com", @"auth.openai.com", @"openai.com", @"privacy.openai.com", @"help.openai.com"] containsObject:h ?: @""];
}
void CGXOpenBrowserHandoff(UIViewController *host, CGXAPICore *core, NSString *op) {
    if (!CGXCanPerformOperation(core, op)) return;
    UIView *hud = host.view.window ?: host.view;
    [core perform:op parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) {
        NSURL *u = [r[@"url"] isKindOfClass:NSString.class] ? [NSURL URLWithString:r[@"url"]] : nil;
        if (e || !u || !HandoffURL(u) || ![r[@"completed"] isEqual:@NO]) { [CGXHUD showText:e ? CGXOperationErrorText(e) : CGXL(@"This page cannot be opened.") kind:CGXHUDTextOnly inView:hud seconds:2]; return; }
        // The user tapped this Safari row: open it. The step finishes on the web page; the app shows nothing as done.
        if ([UIApplication.sharedApplication openURL:u]) [CGXHUD showText:CGXL(@"Continue in Safari.") kind:CGXHUDTextOnly inView:hud seconds:1.2];
    }];
}
