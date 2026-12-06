#import "../common/CGXChatNavigator.h"
#import "../common/CGXSettingsFormController.h"
#import "CGXRemoteLibrary.h"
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

BOOL CGXRemoteLibraryAvailable(CGXAPICore *c) { return CGXCanPerformOperation(c, @"library.list"); }
@interface CGXRemoteLibraryController : CGXGridViewController <CGXGridViewControllerDelegate, CGXChatModelDelegate> {
    CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXScopedOperation *_read; NSMutableArray *_items; NSString *_next, *_query, *_conversation; NSTimer *_timer; BOOL _loaded;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav conversation:(NSString *)conversation;
@end
@interface CGXRemoteLibraryItemController : CGXCollectionFormController { NSDictionary *_item; CGXScopedOperation *_attach; }
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav item:(NSDictionary *)item;
@end
@implementation CGXRemoteLibraryController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav conversation:(NSString *)conversation {
    if ((self = [super initWithStyle:CGXGridStyleLibrary title:(conversation ? CGXL(@"Files in this chat") : CGXL(@"Library"))])) {
        _core = [core retain]; _nav = nav; _conversation = [conversation copy]; _items = [NSMutableArray new]; self.delegate = self;
        _read = [[CGXScopedOperation alloc] initWithCore:core]; _read.delegate = self;
        if (!conversation && CGXCanPerformOperation(core, @"library.search")) self.searchPlaceholder = CGXL(@"Search in Library");
        self.emptyGlyph = @"library";
    }
    return self;
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [self page:nil]; } [self render]; }
- (void)page:(NSString *)token {
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObjectsAndKeys:(token ?: (id)NSNull.null), @"pageToken", @25, @"limit", nil];
    NSString *op = @"library.list";
    if (_conversation) { op = @"library.conversationFiles"; p[@"conversationId"] = _conversation; }
    else if (_query.length) { op = @"library.search"; p[@"query"] = _query; }
    if (!token) { [_items removeAllObjects]; [_next release]; _next = nil; }
    if (![_read perform:op parameters:p]) [self render];
}
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy && !_read.error && [_read.result[@"items"] isKindOfClass:NSArray.class]) {
        [_items addObjectsFromArray:_read.result[@"items"]]; [_next release]; _next = [_read.result[@"nextPageToken"] isKindOfClass:NSString.class] ? [_read.result[@"nextPageToken"] copy] : nil;
    }
    [self render];
}
- (void)render {
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *i in _items) {
        NSString *size = [i[@"bytes"] isKindOfClass:NSNumber.class] ? CGXFormatByteCount([i[@"bytes"] unsignedLongLongValue]) : nil;
        NSString *sub = [[NSArray arrayWithObjects:(([i[@"mediaType"] isKindOfClass:NSString.class]) ? i[@"mediaType"] : CGXL(@"File")), (size ?: @""), nil] componentsJoinedByString:@" · "];
        BOOL picture = [i[@"mediaType"] isKindOfClass:NSString.class] && [i[@"mediaType"] hasPrefix:@"image/"];
        CGXGridItem *g = [CGXGridItem itemWithTitle:i[@"name"] subtitle:sub glyph:(picture ? @"photo" : @"file") tile:([i[@"canAttach"] isEqual:@YES] ? CGXTileBlue : CGXTileGray)];
        g.fileIcon = YES; if(picture)g.image=CGXAttachmentLocalThumbnail(i[@"fileId"]); g.showsDisclosure = YES; g.userInfo = i; [items addObject:g];
    }
    NSMutableArray *sections = [NSMutableArray array];
    // Only show management destinations granted for this account.
    NSMutableArray *managementItems = [NSMutableArray array];
    if (!_conversation && !_query.length) for (NSDictionary *e in CGXLibraryEntries(_core)) { CGXGridItem *g = [CGXGridItem itemWithTitle:e[@"title"] subtitle:e[@"subtitle"] glyph:e[@"glyph"] tile:(CGXTileColor)[e[@"tile"] intValue]]; g.showsDisclosure = YES; g.userInfo = @{@"managementEntry": e[@"key"]}; [managementItems addObject:g]; }
    if (managementItems.count) [sections addObject:[CGXGridSection sectionWithTitle:nil items:managementItems]];
    CGXGridSection *s = [CGXGridSection sectionWithTitle:(managementItems.count && items.count ? CGXL(@"Files") : nil) items:items];
    if (_read.busy) s.footer = CGXL(@"Loading…"); else if (_read.error) s.footer = CGXOperationErrorText(_read.error);
    [sections addObject:s];
    if (!_read.busy && ((_next && !_read.error) || CGXCanRetryRead(_read.error))) { CGXGridItem *more = [CGXGridItem itemWithTitle:(_read.error ? CGXL(@"Read again") : CGXL(@"Show more")) subtitle:nil glyph:@"down" tile:CGXTileGray]; more.userInfo = _read.error ? @"retry" : @"more"; [sections addObject:[CGXGridSection sectionWithTitle:nil items:@[more]]]; }
    self.sections = sections;
    self.emptyTitle = _read.busy ? CGXL(@"Loading…") : _query.length ? CGXL(@"Nothing found") : CGXL(@"No files");
    self.emptyText = _read.error ? CGXOperationErrorText(_read.error) : nil;
    self.tableView.accessibilityIdentifier = _conversation ? @"chat.conversation.files" : @"chat.library";
}
- (void)grid:(CGXGridViewController *)g didSelectItem:(CGXGridItem *)item {
    (void)g; id i = item.userInfo;
    if ([i isEqual:@"more"]) { [self page:_next]; return; }
    if ([i isEqual:@"retry"]) { if (CGXCanRetryRead(_read.error)) [self page:_next]; return; }
    if ([i isKindOfClass:NSDictionary.class] && i[@"managementEntry"]) { UIViewController *c = CGXCreateLibraryManagementScreen(_core, i[@"managementEntry"], _nav); if (c) [self.navigationController pushViewController:c animated:YES]; return; }
    if ([i isKindOfClass:NSDictionary.class]) [self.navigationController pushViewController:[[[CGXRemoteLibraryItemController alloc] initWithCore:_core navigator:_nav item:i] autorelease] animated:YES];
}
// One request after typing pauses (0.45 s), like the history search.
- (void)grid:(CGXGridViewController *)g searchTextDidChange:(NSString *)text {
    (void)g; [_timer invalidate]; _timer = nil; [_query release]; _query = [[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] copy];
    [_read cancel]; _timer = [NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(searchTimer:) userInfo:nil repeats:NO];
}
- (void)searchTimer:(NSTimer *)t { (void)t; _timer = nil; [self page:nil]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [_timer invalidate]; _timer = nil; }
- (void)dealloc { [_timer invalidate]; _read.delegate = nil; [_read cancel]; [_read release]; [_core release]; [_items release]; [_next release]; [_query release]; [_conversation release]; [super dealloc]; }
@end

@implementation CGXRemoteLibraryItemController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav item:(NSDictionary *)item {
    if ((self = [super initWithCore:core navigator:nav title:item[@"name"]])) { _item = [item copy]; _attach = [[CGXScopedOperation alloc] initWithCore:core]; _attach.delegate = self; }
    return self;
}
- (void)load { [_read perform:@"library.get" parameters:@{@"libraryId": _item[@"id"]}]; } // fresh detail before any attach
- (NSDictionary *)item { return [_read.result[@"id"] isEqual:_item[@"id"]] ? _read.result : _item; }
- (void)render {
    NSDictionary *i = [self item]; NSMutableArray *rows = [NSMutableArray array];
    void (^v)(NSString *, id) = ^(NSString *t, id x) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:t]; r.value = [x isKindOfClass:NSString.class] ? x : [x isKindOfClass:NSNumber.class] ? [x description] : CGXL(@"Unknown"); [rows addObject:r]; };
    v(CGXL(@"Name"), i[@"name"]); v(CGXL(@"Type"), i[@"mediaType"]);
    v(CGXL(@"Size"), [i[@"bytes"] isKindOfClass:NSNumber.class] ? CGXFormatByteCount([i[@"bytes"] unsignedLongLongValue]) : nil);
    v(CGXL(@"State"), i[@"state"]); v(CGXL(@"Access"), [i[@"access"] isEqual:@"owned"] ? CGXL(@"Yours") : [i[@"access"] isEqual:@"shared"] ? CGXL(@"Shared with you") : [i[@"access"] isEqual:@"mounted"] ? CGXL(@"Connected source") : CGXL(@"Unknown"));
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    NSMutableArray *act = [NSMutableArray array];
    if (_read.busy) [act addObject:[self note:CGXL(@"Checking the file…")]];
    else if (_read.error) [act addObject:[self note:CGXOperationErrorText(_read.error)]];
    BOOL can = !_read.busy && !_read.error && [i[@"canAttach"] isEqual:@YES];
    NSString *draft = [_nav chatCurrentDraftId];
    if (can && CGXCanPerformOperation(_core, @"library.attach") && draft) { CGXFormRow *b = [self button:CGXL(@"Add to message") info:@"attach" identifier:@"chat.library.attach"]; b.busy = _attach.busy; [act addObject:b]; }
    else if (can && CGXCanPerformOperation(_core, @"library.attach")) [act addObject:[self note:CGXL(@"Open a chat and start typing to add this file to a message.")]];
    else if (![i[@"canAttach"] isEqual:@YES]) [act addObject:[self note:CGXL(@"This file cannot be added to a message from ChatGPT X (only your own ready documents up to 8 MB).")]];
    if (_attach.error) [act addObject:[self note:CGXOperationErrorText(_attach.error)]];
    CGXFormSection *a = [CGXFormSection sectionWithTitle:nil rows:act]; a.footer = CGXCanPerformOperation(_core, @"library.attach") ? nil : CGXWriteAvailableOnWebNote();
    [sections addObject:a];
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; NSString *draft = [_nav chatCurrentDraftId];
    if ([row.userInfo isEqual:@"attach"] && draft) [_attach perform:@"library.attach" parameters:@{@"libraryId": _item[@"id"], @"draftId": draft, @"replaceAssetId": NSNull.null}];
}
- (void)chatModelDidChange:(id)m {
    if (m == _attach && !_attach.busy && !_attach.error && _attach.result) {
        if ([_nav chatAttachLibraryDraft:_attach.result item:[self item]]) { [CGXHUD showText:CGXL(@"Added to the message. Nothing is sent until you tap Send.") kind:CGXHUDDone inView:self.view.window seconds:1.6]; [self.navigationController popToRootViewControllerAnimated:YES]; return; }
    }
    [super chatModelDidChange:m];
}
- (void)dealloc { _attach.delegate = nil; [_attach cancel]; [_attach release]; [_item release]; [super dealloc]; }
@end
UIViewController *CGXCreateRemoteLibrary(CGXAPICore *c, id<CGXChatNavigator> n) { return [[[CGXRemoteLibraryController alloc] initWithCore:c navigator:n conversation:nil] autorelease]; }
UIViewController *CGXCreateConversationFiles(CGXAPICore *c, NSString *cid, id<CGXChatNavigator> n) { return [[[CGXRemoteLibraryController alloc] initWithCore:c navigator:n conversation:cid] autorelease]; }
