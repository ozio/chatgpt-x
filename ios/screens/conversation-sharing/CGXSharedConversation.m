#import "../common/CGXSettingsFormController.h"
#import "CGXSharedConversation.h"
#import "../projects/CGXProjectManagement.h"
#import "../../api/CGXAPISchema.h"
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "CGXSharePreparation.h"
#import "../attachments/CGXAttachmentViews.h"
#import "../attachments/CGXFilePresentation.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "CGXGlyph.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "../../chat/CGXChatScreens.h"
#import "../../core/CGXContent.h"
#import "CGXFormViewController.h"
#import "CGXGridViewController.h"
#import "CGXShareLinkSheet.h"
#import "CGXReportViewController.h"
#import "CGXTheme.h"
#import "CGXHUD.h"
#import "../common/CGXCollectionFormController.h"
#import "../common/CGXMutationFeedback.h"

BOOL CGXSharedConversationAvailable(CGXAPICore *c) { return CGXCanPerformOperation(c, @"shares.get"); }
NSString *CGXShareIDFromURL(NSURL *u) {
    if (![u.scheme.lowercaseString isEqual:@"https"] || ![u.host.lowercaseString isEqual:@"chatgpt.com"] || u.user || u.password || u.port || u.query || u.fragment) return nil;
    NSArray *c = [u.path componentsSeparatedByString:@"/"]; // "", "share", ["e",] id
    NSString *i = c.count == 3 && [c[1] isEqual:@"share"] ? c[2] : c.count == 4 && [c[1] isEqual:@"share"] && [c[2] isEqual:@"e"] ? c[3] : nil;
    return CGXIsUUIDString(i) ? i.lowercaseString : nil;
}
@interface CGXSharedConversationController : CGXCollectionFormController { @public NSString *_shareId; }
@end
// Opens a source of the shared chat in Safari (the report keeps no strong delegate: one lives here).
@interface CGXSharedSourceLinks : NSObject <CGXReportViewControllerDelegate>
@end
@implementation CGXSharedSourceLinks
- (void)report:(CGXReportViewController *)r didSelectSource:(CGXSourceItem *)s { (void)r; NSString *sch = s.URL.scheme.lowercaseString; if ([sch isEqual:@"https"] || [sch isEqual:@"http"]) [UIApplication.sharedApplication openURL:s.URL]; }
@end
@implementation CGXSharedConversationController
- (void)load { [_read perform:@"shares.get" parameters:@{@"shareId": _shareId}]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray arrayWithObject:[self note:(_read.busy ? CGXL(@"Loading the shared chat…") : _read.error ? CGXOperationErrorText(_read.error) : CGXL(@"Loading the shared chat…"))]];
    if (CGXCanRetryRead(_read.error)) [rows addObject:[self button:CGXL(@"Read again") info:@"reload" identifier:@"chat.shared.reload"]];
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row { (void)f; if ([row.userInfo isEqual:@"reload"] && CGXCanRetryRead(_read.error)) [self load]; }
- (void)chatModelDidChange:(id)m {
    NSDictionary *c = _read.result[@"conversation"];
    if (m == _read && !_read.busy && !_read.error && [c isKindOfClass:NSDictionary.class] && self.navigationController) {
        NSMutableString *md = [NSMutableString string]; NSUInteger n = 0;
        // Whole messages (one heading for an answer however long), their references
        // resolved as in the chat: source pills, pictures, nothing raw.
        NSString *role = nil; NSMutableArray *sources = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *m in c[@"messages"]) {
            if (![m isKindOfClass:NSDictionary.class] || ![@[@"user", @"assistant"] containsObject:m[@"role"] ?: @""] || ![m[@"text"] isKindOfClass:NSString.class]) continue;
            NSDictionary *extras = CGXChatMessageExtras(m[@"parts"]);
            // As in the chat: pictures, link lists and fallbacks in place of their markers.
            NSString *t = [m[@"role"] isEqual:@"assistant"] ? CGXContentResolveAnswer(m[@"text"], extras[@"sources"], extras[@"markers"])[@"text"] : m[@"text"];
            for (NSDictionary *s in extras[@"sources"]) if (sources.count < 100 && [s[@"url"] isKindOfClass:NSString.class] && ![seen containsObject:s[@"url"]]) { [seen addObject:s[@"url"]]; [sources addObject:CGXChatSourceItem(s)]; }
            if (![[t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length]) continue;
            n++;
            if (![m[@"role"] isEqual:role]) [md appendFormat:@"### %@\n\n", [m[@"role"] isEqual:@"user"] ? CGXL(@"Question") : @"ChatGPT"];
            [md appendFormat:@"%@\n\n", t]; role = m[@"role"];
        }
        CGXReportViewController *report = [[[CGXReportViewController alloc] initWithTitle:([c[@"title"] length] ? c[@"title"] : CGXL(@"Shared chat")) markdown:md] autorelease];
        report.meta = [NSString stringWithFormat:CGXL(@"Shared link · read only · %lu messages"), (unsigned long)n]; report.title = CGXL(@"Shared chat");
        static CGXSharedSourceLinks *links; if (!links) links = [[CGXSharedSourceLinks alloc] init];
        report.sources = sources; report.delegate = links; // every source of the chat, once, with its site, date and excerpt
        NSMutableArray *vcs = [[self.navigationController.viewControllers mutableCopy] autorelease]; NSUInteger i = [vcs indexOfObject:self];
        if (i != NSNotFound) { [vcs replaceObjectAtIndex:i withObject:report]; [self.navigationController setViewControllers:vcs animated:NO]; return; }
    }
    [super chatModelDidChange:m];
}
- (void)dealloc { [_shareId release]; [super dealloc]; }
@end

#pragma mark - Share link sheet (history.get → shares.create; chat.sharedLink.delete; open → shares.get)

// The sheet opens Preparing: one read-only history.get of the exact conversation supplies its
// current node (list summaries may lack it). "Create link" appears only after that read;
// the tap re-checks the prepared conversation/node/context. Nothing is published automatically.
@interface CGXShareConversationController : NSObject <CGXShareLinkSheetDelegate, CGXChatModelDelegate, UIActionSheetDelegate> {
@public CGXAPICore *core; CGXShareLinkSheet *sheet; CGXJournaledMutation *create; CGXSharePreparation *prep; NSString *cid; NSString *shareId; UIViewController *host;
}
@end
@implementation CGXShareConversationController
- (void)prepare { if (![prep prepareConversation:cid]) { sheet.preparationRetryAvailable = NO; sheet.failureText = nil; sheet.state = CGXShareLinkPreparationFailed; } }
- (void)shareLinkSheetRetryPreparation:(CGXShareLinkSheet *)s { (void)s; [prep retry]; } // a read again, never a create
- (void)preparationChanged {
    CGXShareLinkState st = sheet.state; NSString *p = prep.phase;
    if (st == CGXShareLinkCreating || st == CGXShareLinkCreated || st == CGXShareLinkFailed) return; // the create path owns the sheet now
    if ([p isEqual:@"preparing"]) { sheet.failureText = nil; sheet.state = CGXShareLinkPreparing; }
    else if ([p isEqual:@"ready"]) { sheet.failureText = nil; sheet.state = CGXShareLinkIdle; }
    else if ([p isEqual:@"failed"]) { sheet.failureText = nil; sheet.preparationRetryAvailable = prep.retryAvailable; sheet.state = CGXShareLinkPreparationFailed; } // kit text: no service details
}
- (void)shareLinkSheet:(CGXShareLinkSheet *)s createLinkIncludingName:(BOOL)name {
    (void)name; NSDictionary *params = [prep createParametersForConversation:cid]; // bound to the prepared conversation, node and context, re-checked now
    if (!params) { if (s.state != CGXShareLinkPreparationFailed) { sheet.preparationRetryAvailable = prep.retryAvailable; s.failureText = nil; s.state = CGXShareLinkPreparationFailed; } return; }
    if (!create) { create = [[CGXJournaledMutation alloc] initWithCore:core reconcile:@"conversations.reconcile"]; create.delegate = self; }
    // Busy BEFORE the dispatch: a synchronous reply (done / failed / uncertain) lands in
    // -chatModelDidChange: and must not be overwritten afterwards. A refusal sends nothing.
    s.failureText = nil; s.state = CGXShareLinkCreating;
    if (![create perform:@"shares.create" parameters:params intent:[@"share:" stringByAppendingString:cid]]) { s.failureText = CGXL(@"The previous attempt has an unknown result. It is not sent again; check the chat first."); s.state = CGXShareLinkFailed; }
}
- (void)chatModelDidChange:(id)m {
    if (m == prep) { [self preparationChanged]; return; }
    if (m != create) return;
    NSString *p = create.phase; NSDictionary *share = create.receipt[@"share"];
    if ([p isEqual:@"running"] || [p isEqual:@"reconciling"]) return;
    if (([p isEqual:@"done"]) && [share[@"url"] isKindOfClass:NSString.class]) { [shareId release]; shareId = [share[@"id"] copy]; sheet.link = share[@"url"]; sheet.state = CGXShareLinkCreated;
        sheet.openAvailable = CGXCanPerformOperation(core, @"shares.get"); sheet.revokeAvailable = CGXCanPerformOperation(core, @"chat.sharedLink.delete"); return; }
    sheet.state = CGXShareLinkFailed;
    sheet.failureText = [p isEqual:@"uncertain"] ? CGXL(@"The link may have been created. It is not created again; check your shared links in the web version.") : CGXOperationErrorText(create.error);
}
- (void)shareLinkSheet:(CGXShareLinkSheet *)s shareLink:(NSString *)link { (void)s; UIActivityViewController *a = [[[UIActivityViewController alloc] initWithActivityItems:@[link] applicationActivities:nil] autorelease]; [CGXTheme presentActivityController:a fromViewController:sheet anchorView:nil]; }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s openLink:(NSString *)link { (void)s; (void)link; if (shareId) [sheet.navigationController pushViewController:CGXCreateSharedConversation(core, shareId) animated:YES]; }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s revokeLink:(NSString *)link {
    (void)link; UIActionSheet *a = [[[UIActionSheet alloc] initWithTitle:CGXL(@"Delete this link? People who have it can no longer open the chat.") delegate:self cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:CGXL(@"Delete link") otherButtonTitles:nil] autorelease];
    [a showInView:s.view.window ?: s.view];
}
- (void)actionSheet:(UIActionSheet *)a clickedButtonAtIndex:(NSInteger)i {
    if (i != a.destructiveButtonIndex || !shareId) return;
    [CGXMutationFeedback runWithCore:core op:@"chat.sharedLink.delete" params:@{@"shareId": shareId} intent:[@"share-delete:" stringByAppendingString:shareId] reconcile:@"tools.operation.reconcile" view:sheet.view.window done:CGXL(@"Link deleted.") finished:^(NSDictionary *r) { if ([r[@"deleted"] isEqual:@YES]) { sheet.revokeAvailable = NO; sheet.openAvailable = NO; } }];
}
- (void)shareLinkSheetDidFinish:(CGXShareLinkSheet *)s { [s dismissViewControllerAnimated:YES completion:nil]; create.delegate = nil; prep.delegate = nil; [prep cancel]; CGXReleasePresentedFlow(self); }
- (void)dealloc { prep.delegate = nil; [prep cancel]; [prep release]; [core release]; [sheet release]; [create release]; [cid release]; [shareId release]; [super dealloc]; }
@end
static NSMutableDictionary *gSharePresentation;
NSDictionary *CGXSharePresentationDiagnostics(void) { return gSharePresentation ? [[gSharePresentation copy] autorelease] : @{}; }
static void ShareNote(NSDictionary *d) { if (!gSharePresentation) gSharePresentation = [NSMutableDictionary new]; [gSharePresentation addEntriesFromDictionary:d]; }
void CGXPresentConversationShare(UIViewController *host, CGXAPICore *core, NSDictionary *v) {
    NSString *cid = v[@"id"];
    UIView *view = host.view.window ?: host.view;
    if (!CGXIsUUIDString(cid) || !CGXCanPerformOperation(core, @"shares.create")) return;
    NSInteger attempts = [gSharePresentation[@"attempts"] integerValue] + 1; [gSharePresentation removeAllObjects]; // one record per attempt
    ShareNote(@{@"attempts": @(attempts), @"presenter": NSStringFromClass(host.class) ?: @"", @"presenterInWindow": @(host.view.window != nil),
                @"presenterBusy": NSStringFromClass(host.presentedViewController.class) ?: @"", @"keyWindowIsMain": @(UIApplication.sharedApplication.keyWindow == host.view.window), @"completed": @NO});
    if (host.presentedViewController || !host.view.window) { ShareNote(@{@"refused": @YES}); [CGXHUD showText:CGXL(@"This change cannot be sent now.") kind:CGXHUDTextOnly inView:view seconds:1.6]; return; } // never a modal on a busy/hidden presenter
    CGXShareConversationController *c = [[[CGXShareConversationController alloc] init] autorelease]; CGXRetainPresentedFlow(c); // kept until the sheet finishes
    // cid is canonical lowercase: one latch key and one comparison per UUID.
    c->core = [core retain]; c->cid = [[cid lowercaseString] copy];
    c->host = host;
    c->sheet = [[CGXShareLinkSheet alloc] init];
    if (!c->sheet) { ShareNote(@{@"refused": @YES, @"sheetMissing": @YES}); CGXReleasePresentedFlow(c); return; } // never present an empty navigation controller
    c->prep = [[CGXSharePreparation alloc] initWithCore:core]; c->prep.delegate = c;
    NSString *title = [v[@"title"] isKindOfClass:NSString.class] && [v[@"title"] length] ? v[@"title"] : CGXL(@"Chat");
    c->sheet.delegate = c; c->sheet.chatTitle = title; c->sheet.showsNameSwitch = NO; c->sheet.title = CGXL(@"Share link"); c->sheet.state = CGXShareLinkPreparing;
    UINavigationController *nav = [CGXShareLinkSheet navigationControllerWithSheet:c->sheet]; CGXShareLinkSheet *sheet = c->sheet;
    [host presentViewController:nav animated:YES completion:^{
        UIWindow *w = nav.view.window; CGRect f = nav.view.frame;
        ShareNote(@{@"completed": @YES, @"presentedInWindow": @(w != nil), @"presentedWindowIsKey": @(w != nil && w.isKeyWindow), @"sheetLoaded": @(sheet.isViewLoaded), @"sheetInWindow": @(sheet.isViewLoaded && sheet.view.window != nil),
                    @"presentedFrame": NSStringFromCGRect(f), @"sheetState": @((int)sheet.state), @"presentingClass": NSStringFromClass(nav.presentingViewController.class) ?: @""});
    }];
    [c prepare];
}
UIViewController *CGXCreateSharedConversation(CGXAPICore *c, NSString *shareId) {
    CGXSharedConversationController *s = [[[CGXSharedConversationController alloc] initWithCore:c navigator:nil title:CGXL(@"Shared chat")] autorelease]; s->_shareId = [shareId copy]; return s;
}
