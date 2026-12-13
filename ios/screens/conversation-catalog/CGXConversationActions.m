#import "../common/CGXChatNavigator.h"
#import "../common/CGXMutationFeedback.h"
#import "../library/CGXRemoteLibrary.h"
#import "../projects/CGXConversationProjects.h"
#import "CGXConversationActions.h"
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
#import "../conversation-sharing/CGXSharedConversation.h"

NSArray *CGXConversationActions(CGXAPICore *c, NSDictionary *v) {
    if (![v[@"id"] isKindOfClass:NSString.class]) return nil;
    NSMutableArray *a = [NSMutableArray array];
    if (CGXCanPerformOperation(c, @"conversations.rename")) [a addObject:@"rename"];
    if (CGXCanPerformOperation(c, @"conversations.pin")) [a addObject:[v[@"pinned"] isEqual:@YES] ? @"unpin" : @"pin"];
    if (CGXCanPerformOperation(c, @"shares.create") && CGXIsUUIDString(v[@"id"])) [a addObject:@"share"]; // the node is read when the sheet opens
    if (CGXCanPerformOperation(c, @"projects.moveConversation")) [a addObject:@"move"];
    if (CGXCanPerformOperation(c, @"library.conversationFiles")) [a addObject:@"files"];
    if ([v[@"archived"] isEqual:@YES]) { if (CGXCanPerformOperation(c, @"conversations.unarchive")) [a addObject:@"unarchive"]; }
    else if (CGXCanPerformOperation(c, @"conversations.archive")) [a addObject:@"archive"];
    if (CGXCanPerformOperation(c, @"conversations.delete")) [a addObject:@"delete"];
    return a.count ? a : nil;
}
CGXConversationActionAccess CGXConversationActionAccessFor(CGXAPICore *c) {
    CGXConversationActionAccess x;
    // Rename, pin/unpin, move, files and delete do not depend on the row.
    x.always = CGXCanPerformOperation(c, @"conversations.rename") || CGXCanPerformOperation(c, @"conversations.pin") || CGXCanPerformOperation(c, @"projects.moveConversation") || CGXCanPerformOperation(c, @"library.conversationFiles") || CGXCanPerformOperation(c, @"conversations.delete");
    x.share = CGXCanPerformOperation(c, @"shares.create");
    x.archive = CGXCanPerformOperation(c, @"conversations.archive");
    x.unarchive = CGXCanPerformOperation(c, @"conversations.unarchive");
    return x;
}
BOOL CGXConversationHasActions(CGXConversationActionAccess x, NSDictionary *v) {
    id cid = v[@"id"];
    if (![cid isKindOfClass:NSString.class]) return NO;
    if (x.always || (x.share && CGXIsUUIDString(cid))) return YES;
    return [v[@"archived"] isEqual:@YES] ? x.unarchive : x.archive;
}
@interface CGXConversationActionPrompt : NSObject <UIAlertViewDelegate, UIActionSheetDelegate> { @public void (^block)(NSInteger index, NSString *text); NSInteger destructive; }
@end
@implementation CGXConversationActionPrompt
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i != a.cancelButtonIndex && block) block(i, a.alertViewStyle == UIAlertViewStylePlainTextInput ? [a textFieldAtIndex:0].text : nil); [self autorelease]; }
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i { if (i != s.cancelButtonIndex && i >= 0 && block) block(i, [s buttonTitleAtIndex:i]); [self autorelease]; }
- (void)dealloc { [block release]; [super dealloc]; }
@end
static CGXConversationActionPrompt *Prompt(void (^b)(NSInteger, NSString *)) { CGXConversationActionPrompt *p = [[CGXConversationActionPrompt alloc] init]; p->block = [b copy]; return p; } // released after the choice

static void ChooseMoveProject(UIViewController *host, CGXAPICore *core, NSString *token, void (^chosen)(id)) {
    UIView *view = host.view.window;
    if (!view) return;
    NSUInteger generation = CGXOperationContextGeneration(core);
    void (^show)(NSArray *, NSString *) = ^(NSArray *projects, NSString *next) {
        if (generation != CGXOperationContextGeneration(core) || host.view.window != view || host.presentedViewController) return;
        NSMutableArray *destinations = [NSMutableArray array];
        NSMutableArray *titles = [NSMutableArray array];
        for (NSDictionary *project in projects) {
            if (![project[@"canWrite"] isEqual:@YES]) continue;
            [destinations addObject:project[@"projectId"]];
            [titles addObject:project[@"name"]];
        }
        [titles addObject:CGXL(@"Remove from project")];
        if (next) [titles addObject:CGXL(@"Show more")];
        CGXShowActionSheet(view, CGXL(@"Move to project"), titles, nil, ^(NSInteger index, NSString *title) {
            (void)title;
            if (index < 0 || generation != CGXOperationContextGeneration(core) || host.view.window != view) return;
            if ((NSUInteger)index < destinations.count) chosen(destinations[(NSUInteger)index]);
            else if ((NSUInteger)index == destinations.count) chosen(NSNull.null);
            else if (next && (NSUInteger)index == destinations.count + 1) ChooseMoveProject(host, core, next, chosen);
        });
    };
    if (!CGXAccountFeatureAvailable(core, @"projects.list")) { show(CGXRecentProjects(), nil); return; }
    CGXHUD *busy = [CGXHUD showText:CGXL(@"Loading…") kind:CGXHUDBusy inView:view seconds:0];
    [core perform:@"projects.list" parameters:@{@"pageToken": token ?: (id)NSNull.null, @"query": @""} event:nil completion:^(NSDictionary *response, NSError *error) {
        [busy hide];
        if (generation != CGXOperationContextGeneration(core) || host.view.window != view) return;
        if (error) { [CGXHUD showText:CGXOperationErrorText(error) kind:CGXHUDTextOnly inView:view seconds:2.2]; return; }
        NSString *next = [response[@"nextPageToken"] isKindOfClass:NSString.class] ? response[@"nextPageToken"] : nil;
        show(response[@"items"], next);
    }];
}

void CGXRunConversationAction(UIViewController *host, CGXAPICore *core, NSString *action, NSDictionary *v, id<CGXChatNavigator> nav) {
    NSString *cid = v[@"id"]; UIView *view = host.view.window ?: host.view; if (![cid isKindOfClass:NSString.class]) return;
    void (^run)(NSString *, NSDictionary *, NSString *, NSString *, NSString *) = ^(NSString *op, NSDictionary *p, NSString *intent, NSString *done, NSString *change) {
        [CGXMutationFeedback runWithCore:core op:op params:p intent:intent reconcile:([op hasPrefix:@"projects."] ? @"projects.reconcile" : @"conversations.reconcile") view:view done:done finished:^(NSDictionary *r) { (void)r; [nav chatConversation:cid changed:change]; }];
    };
    if ([action isEqual:@"rename"]) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXL(@"Rename chat") message:nil delegate:Prompt(^(NSInteger i, NSString *t) {
            (void)i; NSString *title = [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (title.length && title.length <= 200 && ![title isEqual:v[@"title"]]) run(@"conversations.rename", @{@"conversationId": cid, @"title": title}, [@"rename:" stringByAppendingString:cid], CGXL(@"Chat renamed."), @"renamed");
        }) cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Rename"), nil] autorelease];
        a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].text = v[@"title"]; [a show];
    } else if ([action isEqual:@"pin"] || [action isEqual:@"unpin"]) {
        BOOL pin = [action isEqual:@"pin"]; run(@"conversations.pin", @{@"conversationId": cid, @"pinned": @(pin)}, [@"pin:" stringByAppendingString:cid], pin ? CGXL(@"Chat pinned.") : CGXL(@"Chat unpinned."), @"pinned");
    } else if ([action isEqual:@"archive"] || [action isEqual:@"unarchive"] || [action isEqual:@"delete"]) {
        BOOL del = [action isEqual:@"delete"], arch = [action isEqual:@"archive"];
        NSString *q = del ? CGXL(@"Delete this chat from your account? This cannot be undone here.") : arch ? CGXL(@"Move this chat to the archive? It stays in your account.") : CGXL(@"Return this chat from the archive?");
        NSString *b = del ? CGXL(@"Delete chat") : arch ? CGXL(@"Archive (action)") : CGXL(@"Return");
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:q delegate:Prompt(^(NSInteger i, NSString *t) {
            (void)i; (void)t;
            if (del) run(@"conversations.delete", @{@"conversationId": cid}, [@"delete:" stringByAppendingString:cid], CGXL(@"Delete requested."), @"deleted");
            else run(arch ? @"conversations.archive" : @"conversations.unarchive", @{@"conversationId": cid}, [NSString stringWithFormat:@"%@:%@", action, cid], arch ? CGXL(@"Chat archived.") : CGXL(@"Chat returned."), arch ? @"archived" : @"unarchived");
        }) cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:((del || arch) ? b : nil) otherButtonTitles:((del || arch) ? nil : b), nil] autorelease];
        [s showInView:view];
    } else if ([action isEqual:@"share"]) {
        CGXPresentConversationShare(host, core, v);
    } else if ([action isEqual:@"move"]) {
        if (!CGXIsUUIDString(cid) || !CGXCanPerformOperation(core, @"projects.moveConversation")) return;
        ChooseMoveProject(host, core, nil, ^(id destination) {
            run(@"projects.moveConversation", @{@"projectId": destination, @"conversationId": cid}, [@"move:" stringByAppendingString:cid], destination == NSNull.null ? CGXL(@"Removed from the project.") : CGXL(@"Moved to the project."), @"moved");
        });
    } else if ([action isEqual:@"files"]) {
        [host.navigationController pushViewController:CGXCreateConversationFiles(core, cid, nav) animated:YES];
    }
}
