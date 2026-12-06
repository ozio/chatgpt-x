#import "CGXAlternateSignIn.h"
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

NSArray *CGXSignInHandoffs(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    for (NSDictionary *h in CGXSignInHandoffCandidates()) if (CGXAccountFeatureAvailable(core, h[@"operation"])) [e addObject:h];
    return e;
}
void CGXOpenSignInHandoff(UIView *view, CGXAPICore *core, NSString *op) {
    if (!view || !CGXAccountFeatureAvailable(core, op)) return;
    UIView *hud = view.window ?: view;
    [core perform:op parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) {
        NSURL *u = e ? nil : CGXSignInHandoffURL(r);
        if (!u) { CGXSay(hud, e ? CGXOperationErrorText(e) : CGXL(@"This page cannot be opened.")); return; }
        // The user chose this page: Safari owns every code and password; nothing is done in ChatGPT X.
        CGXSay(hud, [UIApplication.sharedApplication openURL:u] ? CGXL(@"Continue in Safari. Then come back and sign in here.") : CGXL(@"This page cannot be opened."));
    }];
}
void CGXChooseSignInHandoff(UIView *view, CGXAPICore *core) {
    NSArray *pages = CGXSignInHandoffs(core); if (!view || !pages.count) return;
    NSMutableArray *titles = [NSMutableArray array]; for (NSDictionary *h in pages) [titles addObject:h[@"title"]];
    CGXShowActionSheet(view, CGXL(@"These steps happen on the ChatGPT website in Safari. ChatGPT X does not see your codes or password."), titles, nil, ^(NSInteger i, NSString *t) {
        (void)t; if (i >= 0 && (NSUInteger)i < pages.count) CGXOpenSignInHandoff(view, core, pages[(NSUInteger)i][@"operation"]);
    });
}
