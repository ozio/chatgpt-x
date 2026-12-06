#import "../common/CGXChatNavigator.h"
#import "../common/CGXSettingsFormController.h"
#import "CGXConversationActions.h"
#import "CGXConversationArchive.h"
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
#import "../common/CGXCollectionFormController.h"

BOOL CGXConversationArchiveAvailable(CGXAPICore *c) { return CGXCanPerformOperation(c, @"archives.list"); }
@interface CGXConversationArchiveController : CGXCollectionFormController { NSMutableArray *_items; NSNumber *_next; }
@end
@implementation CGXConversationArchiveController
- (void)load { [_items release]; _items = [NSMutableArray new]; [_next release]; _next = nil; [_read perform:@"archives.list" parameters:@{@"offset": @0, @"limit": @20}]; }
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy && !_read.error && [_read.result[@"items"] isKindOfClass:NSArray.class]) {
        NSMutableSet *seen = [NSMutableSet set]; for (NSDictionary *i in _items) [seen addObject:i[@"id"]];
        for (NSDictionary *i in _read.result[@"items"]) if (![seen containsObject:i[@"id"]]) [_items addObject:i];
        [_next release]; _next = [_read.result[@"nextOffset"] isKindOfClass:NSNumber.class] ? [_read.result[@"nextOffset"] retain] : nil;
    }
    [super chatModelDidChange:m];
}
- (void)render {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *i in _items) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:([i[@"title"] length] ? i[@"title"] : CGXL(@"Untitled"))]; r.disclosure = YES; r.userInfo = i; r.identifier = @"chat.archive.row"; [rows addObject:r]; }
    if (_read.busy) [rows addObject:[self note:CGXL(@"Loading…")]];
    else if (_read.error) { [rows addObject:[self note:CGXOperationErrorText(_read.error)]]; if (CGXCanRetryRead(_read.error)) [rows addObject:[self button:CGXL(@"Read again") info:@"retry" identifier:@"chat.archive.retry"]]; }
    else if (_next) [rows addObject:[self button:CGXL(@"Show more") info:@"more" identifier:@"chat.archive.more"]];
    else if (!_items.count && _loaded) [rows addObject:[self note:CGXL(@"No archived chats.")]];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; id i = row.userInfo;
    if ([i isEqual:@"retry"]) { if (!CGXCanRetryRead(_read.error)) return; if (_next) [_read perform:@"archives.list" parameters:@{@"offset": _next, @"limit": @20}]; else [self load]; return; }
    if ([i isEqual:@"more"]) { [_read perform:@"archives.list" parameters:@{@"offset": _next, @"limit": @20}]; return; }
    if (![i isKindOfClass:NSDictionary.class]) return;
    [_sheetItem release]; _sheetItem = [i retain];
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:row.title delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:CGXL(@"Open"), nil] autorelease];
    if (CGXCanPerformOperation(_core, @"conversations.unarchive")) [s addButtonWithTitle:CGXL(@"Return from archive")];
    if (CGXCanPerformOperation(_core, @"conversations.delete")) s.destructiveButtonIndex = [s addButtonWithTitle:CGXL(@"Delete")];
    s.cancelButtonIndex = [s addButtonWithTitle:CGXL(@"Cancel")];
    [s showInView:self.view.window ?: self.view];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)n {
    NSDictionary *i = [[_sheetItem retain] autorelease]; if (n == s.cancelButtonIndex || !i) return;
    NSString *t = [s buttonTitleAtIndex:n];
    if ([t isEqual:CGXL(@"Open")]) [_nav chatOpenConversation:i[@"id"] title:i[@"title"]];
    else CGXRunConversationAction(self, _core, [t isEqual:CGXL(@"Delete")] ? @"delete" : @"unarchive", @{@"id": i[@"id"], @"title": i[@"title"] ?: @"", @"archived": @YES}, _nav);
}
- (void)dealloc { [_items release]; [_next release]; [super dealloc]; }
@end
UIViewController *CGXCreateConversationArchive(CGXAPICore *c, id<CGXChatNavigator> n) { return [[[CGXConversationArchiveController alloc] initWithCore:c navigator:n title:CGXL(@"Archive (collection)")] autorelease]; }
