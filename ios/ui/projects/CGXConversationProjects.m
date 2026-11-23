#import "../common/CGXChatNavigator.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXMutationFeedback.h"
#import "CGXConversationProjects.h"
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

static NSMutableArray *gProjects;
void CGXRememberProject(NSDictionary *p) {
    if (![p[@"projectId"] isKindOfClass:NSString.class] || ![p[@"name"] isKindOfClass:NSString.class]) return;
    if (!gProjects) gProjects = [NSMutableArray new];
    for (NSDictionary *o in [[gProjects copy] autorelease]) if ([o[@"projectId"] isEqual:p[@"projectId"]]) [gProjects removeObject:o];
    [gProjects insertObject:@{@"projectId": p[@"projectId"], @"name": p[@"name"], @"canWrite": @([p[@"canWrite"] isEqual:@YES])} atIndex:0];
    while (gProjects.count > 12) [gProjects removeLastObject];
}
NSArray *CGXRecentProjects(void) { return gProjects ? [[gProjects copy] autorelease] : @[]; }
void CGXResetCollectionSession(void) { [gProjects removeAllObjects]; CGXResetUnresolvedIntents(); }
BOOL CGXProjectsAvailable(CGXAPICore *c) { return CGXCanPerformOperation(c, @"projects.get") && CGXCanPerformOperation(c, @"routes.resolve"); }


// https://chatgpt.com/g/g-p-<32 hex>[-slug]/project → chatgpt://project/<id>, then routes.resolve
// validates it and projects.get proves it; nothing else is accepted.
static NSString *ProjectRoute(NSString *text) {
    NSString *t = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; NSURL *u = [NSURL URLWithString:t];
    if ([@[@"chatgpt", @"openai", @"com.openai.chat"] containsObject:u.scheme.lowercaseString ?: @""]) return t;
    if (![u.scheme.lowercaseString isEqual:@"https"] || ![u.host.lowercaseString isEqual:@"chatgpt.com"] || u.query || u.fragment) return nil;
    NSTextCheckingResult *m = [[NSRegularExpression regularExpressionWithPattern:@"^/g/(g-p-[0-9a-f]{32})(-[A-Za-z0-9-]*)?/project/?$" options:0 error:NULL] firstMatchInString:u.path options:0 range:NSMakeRange(0, u.path.length)];
    return m ? [@"chatgpt://project/" stringByAppendingString:[u.path substringWithRange:[m rangeAtIndex:1]]] : nil;
}
@interface CGXProjectListController : CGXCollectionFormController <UIAlertViewDelegate> { CGXScopedOperation *_list; NSMutableArray *_listItems; NSString *_listNext, *_query; NSTimer *_queryTimer; }
@end
@implementation CGXProjectListController
// projects.list: the account's own projects, paged; the link entry stays.
- (BOOL)listed { return CGXAccountFeatureAvailable(_core, @"projects.list"); }
- (void)load { if ([self listed]) [self loadList:YES]; }
- (void)loadList:(BOOL)first {
    if (!_list) { _list = [[CGXScopedOperation alloc] initWithCore:_core]; _list.delegate = self; }
    if (first) { [_listItems release]; _listItems = [NSMutableArray new]; [_listNext release]; _listNext = nil; }
    [_list perform:@"projects.list" parameters:@{@"pageToken": _listNext ?: (id)NSNull.null, @"query": _query ?: @""}]; // query: a filter over each server page
}
- (void)render {
    if ([self listed]) { [self renderListed]; return; }
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *p in CGXRecentProjects()) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:p[@"name"]]; r.glyph = @"folder"; r.tile = CGXTileTeal; r.disclosure = YES; r.userInfo = p; r.identifier = @"chat.projects.row"; [rows addObject:r]; }
    if (!rows.count) [rows addObject:[self note:CGXL(@"Projects you open by link appear here until you log out.")]];
    CGXFormSection *recent = [CGXFormSection sectionWithTitle:CGXL(@"Recent") rows:rows];
    CGXFormRow *open = [self button:CGXL(@"Open by link…") info:@"open" identifier:@"chat.projects.open"]; open.busy = _read.busy;
    NSMutableArray *a = [NSMutableArray arrayWithObject:open]; if (_read.error) [a addObject:[self note:CGXOperationErrorText(_read.error)]];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:a];
    s.footer = CGXL(@"ChatGPT X cannot list your projects: the service has no such request in this build. Paste a project link from the web version (chatgpt.com/g/…/project).");
    self.sections = @[recent, s];
}
- (void)renderListed {
    NSMutableArray *rows = [NSMutableArray array], *top = [NSMutableArray array];
    CGXFormRow *q = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Search")]; q.text = _query; q.placeholder = CGXL(@"Search projects"); q.maxLength = 256; q.identifier = @"chat.projects.search"; [top addObject:q];
    if (CGXProjectCreateAvailable(_core)) {
        UIBarButtonItem *create = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(createProject)] autorelease];
        create.accessibilityLabel = CGXL(@"New project…"); self.navigationItem.rightBarButtonItem = create;
    } else self.navigationItem.rightBarButtonItem = nil;
    for (NSDictionary *p in _listItems) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:p[@"name"]]; r.glyph = @"folder"; r.tile = CGXTileTeal; r.disclosure = YES; r.userInfo = p; r.identifier = @"chat.projects.row"; [rows addObject:r]; }
    if (_list.busy) [rows addObject:[self note:CGXL(@"Loading…")]];
    else if (_list.error) { [rows addObject:[self note:CGXOperationErrorText(_list.error)]]; if (CGXCanRetryRead(_list.error)) [rows addObject:[self button:CGXL(@"Read again") info:@"list" identifier:@"chat.projects.retry"]]; }
    else if (_listNext) [rows addObject:[self button:CGXL(@"Show more") info:@"list-more" identifier:@"chat.projects.more"]];
    else if (!_listItems.count && _list.result) [rows addObject:[self note:(_query.length ? CGXL(@"Nothing found.") : CGXL(@"No projects yet."))]];
    if (_query.length && [_list.result[@"scanned"] isKindOfClass:NSNumber.class] && !_list.busy && _listNext) [rows addObject:[self note:CGXL(@"Search looks through one page of projects at a time. Show more to look further.")]];
    CGXFormRow *open = [self button:CGXL(@"Open by link…") info:@"open" identifier:@"chat.projects.open"]; open.busy = _read.busy;
    NSMutableArray *a = [NSMutableArray arrayWithObject:open]; if (_read.error) [a addObject:[self note:CGXOperationErrorText(_read.error)]];
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:top], [CGXFormSection sectionWithTitle:nil rows:rows], [CGXFormSection sectionWithTitle:nil rows:a]];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row {
    (void)f; if (![row.identifier isEqual:@"chat.projects.search"]) return;
    NSString *t = [row.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if ([t isEqual:_query ?: @""]) return;
    [_query release]; _query = [t copy]; [_queryTimer invalidate]; _queryTimer = [NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(queryTimer:) userInfo:nil repeats:NO]; // one read after typing pauses
}
- (void)createProject {
    if (!CGXProjectCreateAvailable(_core)) return;
    UIViewController *c = CGXCreateProjectEditor(_core, nil, ^(NSString *projectId) { [self loadList:YES]; if (projectId) [_nav chatOpenProject:projectId]; });
    if (c) [self.navigationController pushViewController:c animated:YES];
}
- (void)queryTimer:(NSTimer *)t { (void)t; _queryTimer = nil; [self loadList:YES]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [_queryTimer invalidate]; _queryTimer = nil; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    if ([row.userInfo isEqual:@"list"]) { [self loadList:YES]; return; }
    if ([row.userInfo isEqual:@"list-more"]) { [self loadList:NO]; return; }
    if ([row.userInfo isEqual:@"create"]) {
        UIViewController *c = CGXCreateProjectEditor(_core, nil, ^(NSString *projectId) { [self loadList:YES]; if (projectId) [_nav chatOpenProject:projectId]; });
        if (c) [self.navigationController pushViewController:c animated:YES]; return;
    }
    if ([row.userInfo isKindOfClass:NSDictionary.class]) { CGXRememberProject(row.userInfo); [_nav chatOpenProject:row.userInfo[@"projectId"]]; return; }
    if ([row.userInfo isEqual:@"open"]) {
        UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXL(@"Project link") message:nil delegate:self cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Open"), nil] autorelease];
        a.alertViewStyle = UIAlertViewStylePlainTextInput; [a textFieldAtIndex:0].keyboardType = UIKeyboardTypeURL; [a textFieldAtIndex:0].autocorrectionType = UITextAutocorrectionTypeNo; [a textFieldAtIndex:0].autocapitalizationType = UITextAutocapitalizationTypeNone;
        [a show];
    }
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i {
    if (i == a.cancelButtonIndex) return;
    NSString *route = ProjectRoute([a textFieldAtIndex:0].text);
    if (!route || ![_read perform:@"routes.resolve" parameters:@{@"url": route}]) [CGXHUD showText:CGXL(@"This is not a project link.") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
}
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy) {
        if (!_read.error && [_read.result[@"destination"] isEqual:@"project"] && [_read.result[@"projectId"] isKindOfClass:NSString.class]) { [_nav chatOpenProject:_read.result[@"projectId"]]; [_read reset]; }
        else if (_read.error) [CGXHUD showText:CGXL(@"This is not a project link.") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
    }
    if (m == _list && !_list.busy && !_list.error) {
        NSMutableSet *seen = [NSMutableSet set]; for (NSDictionary *p in _listItems) [seen addObject:p[@"projectId"]];
        for (NSDictionary *p in _list.result[@"items"]) if ([p isKindOfClass:NSDictionary.class] && [p[@"projectId"] isKindOfClass:NSString.class] && [p[@"name"] isKindOfClass:NSString.class] && ![seen containsObject:p[@"projectId"]]) [_listItems addObject:p];
        [_listNext release]; _listNext = [_list.result[@"nextPageToken"] isKindOfClass:NSString.class] && [_list.result[@"nextPageToken"] length] ? [_list.result[@"nextPageToken"] copy] : nil;
    }
    [super chatModelDidChange:m];
}
- (void)dealloc { [_queryTimer invalidate]; _list.delegate = nil; [_list cancel]; [_list release]; [_listItems release]; [_listNext release]; [_query release]; [super dealloc]; }
@end

@interface CGXProjectSourcePicker : CGXFormViewController <CGXFormDelegate> {
@public void (^chosen)(CGXFormViewController *, NSDictionary *);
}
@end
@implementation CGXProjectSourcePicker
- (void)viewDidLoad { [super viewDidLoad]; self.delegate = self; }
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    if (chosen) chosen(form, row.userInfo);
}
- (void)dealloc { self.delegate = nil; [chosen release]; [super dealloc]; }
@end

@interface CGXProjectController : CGXCollectionFormController {
    NSString *_projectId; CGXScopedOperation *_chats, *_files, *_memory, *_uploads;
    NSMutableArray *_chatItems, *_fileItems; NSString *_chatsNext, *_filesNext;
}
- (void)showUploadedSources;
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav project:(NSString *)projectId;
@end
@implementation CGXProjectController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav project:(NSString *)projectId {
    if ((self = [super initWithCore:core navigator:nav title:CGXL(@"Project")])) {
        _projectId = [projectId copy]; _chatItems = [NSMutableArray new]; _fileItems = [NSMutableArray new];
        _chats = [[CGXScopedOperation alloc] initWithCore:core]; _chats.delegate = self; _files = [[CGXScopedOperation alloc] initWithCore:core]; _files.delegate = self; _memory = [[CGXScopedOperation alloc] initWithCore:core]; _memory.delegate = self;
        _uploads = [[CGXScopedOperation alloc] initWithCore:core]; _uploads.delegate = self;
    }
    return self;
}
- (void)load {
    [_read perform:@"projects.get" parameters:@{@"projectId": _projectId}];
    [_chatItems removeAllObjects]; [_chatsNext release]; _chatsNext = nil;
    if (CGXCanPerformOperation(_core, @"projects.conversations")) [_chats perform:@"projects.conversations" parameters:@{@"projectId": _projectId, @"pageToken": NSNull.null, @"limit": @20}];
    [_fileItems removeAllObjects]; [_filesNext release]; _filesNext = nil;
    if (CGXCanPerformOperation(_core, @"projects.filesList")) [self readFiles];
}
- (void)readFiles {
    [_files perform:@"projects.filesList" parameters:@{@"projectId": _projectId, @"pageToken": _filesNext ?: (id)NSNull.null, @"limit": @20}];
}
- (NSDictionary *)project { NSDictionary *p = _memory.result[@"projectId"] ? _memory.result : _read.result; return [p[@"projectId"] isEqual:_projectId] ? p : nil; }
// The project menu offers rename, appearance, instructions and delete when granted.
- (void)renderActions {
    NSDictionary *p = [self project]; NSArray *a = p ? CGXProjectManagementActions(_core, p) : nil;
    if (!a.count) { self.navigationItem.rightBarButtonItem = nil; return; }
    UIBarButtonItem *b = [[[UIBarButtonItem alloc] initWithImage:[CGXGlyph imageNamed:@"more" size:20 color:[UIColor whiteColor]] style:UIBarButtonItemStyleBordered target:self action:@selector(projectActions)] autorelease];
    b.accessibilityLabel = CGXL(@"Project actions"); self.navigationItem.rightBarButtonItem = b;
}
- (void)projectActions {
    NSDictionary *p = [self project]; NSArray *a = p ? CGXProjectManagementActions(_core, p) : nil; if (!a.count) return;
    NSMutableArray *titles = [NSMutableArray array], *keys = [NSMutableArray array]; NSString *destructive = nil, *destructiveKey = nil;
    for (NSDictionary *x in a) { if ([x[@"destructive"] boolValue]) { destructive = x[@"title"]; destructiveKey = x[@"key"]; } else { [titles addObject:x[@"title"]]; [keys addObject:x[@"key"]]; } }
    NSDictionary *project = [[p copy] autorelease]; id<CGXChatNavigator> nav = _nav; UINavigationController *nc = self.navigationController;
    CGXShowActionSheet(self.view.window ?: self.view, project[@"name"], titles, destructive, ^(NSInteger n, NSString *t) {
        (void)t; NSString *key = n == -2 ? destructiveKey : (n >= 0 && (NSUInteger)n < keys.count) ? keys[(NSUInteger)n] : nil; if (!key) return;
        CGXRunProjectManagementAction(self, _core, key, project, nav, ^(NSString *change) { if ([change isEqual:@"deleted"]) { if (nc.topViewController == self) [nc popViewControllerAnimated:YES]; } else [self load]; });
    });
}
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy && [self project]) { CGXRememberProject([self project]); self.title = [self project][@"name"]; }
    if (m == _read && !_read.busy) [self renderActions];
    if (m == _chats && !_chats.busy && !_chats.error && [_chats.result[@"items"] isKindOfClass:NSArray.class]) { [_chatItems addObjectsFromArray:_chats.result[@"items"]]; [_chatsNext release]; _chatsNext = [_chats.result[@"nextPageToken"] isKindOfClass:NSString.class] ? [_chats.result[@"nextPageToken"] copy] : nil; }
    if (m == _files && !_files.busy && !_files.error && _files.result) {
        [_fileItems addObjectsFromArray:_files.result[@"items"]];
        [_filesNext release]; _filesNext = [_files.result[@"nextPageToken"] isKindOfClass:NSString.class] ? [_files.result[@"nextPageToken"] copy] : nil;
    }
    if (m == _uploads && !_uploads.busy && _uploads.result) [self showUploadedSources];
    [super chatModelDidChange:m];
}
- (void)showUploadedSources {
    UINavigationController *navigation = self.navigationController;
    if (navigation.topViewController != self || !self.view.window) return;
    NSArray *files = _uploads.result[@"items"];
    if (!files.count) {
        [CGXHUD showText:CGXL(@"Upload a file in a chat first. You can add it here once it is ready.") kind:CGXHUDTextOnly inView:self.view.window seconds:2.7];
        return;
    }
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *file in files) {
        CGXFormRow *row = [CGXFormRow rowWithKind:CGXFormRowValue title:file[@"name"]];
        row.value = CGXFormatByteCount([file[@"bytes"] unsignedLongLongValue]); row.glyph = @"file"; row.tile = CGXTileBlue;
        row.disclosure = YES; row.userInfo = file;
        [rows addObject:row];
    }
    CGXProjectSourcePicker *picker = [[[CGXProjectSourcePicker alloc] init] autorelease];
    picker.title = CGXL(@"Add file to project");
    picker.sections = @[[CGXFormSection sectionWithTitle:CGXL(@"Files") rows:rows]];
    NSUInteger generation = CGXOperationContextGeneration(_core);
    picker->chosen = [^(CGXFormViewController *form, NSDictionary *file) {
        if (generation != CGXOperationContextGeneration(_core)) return;
        CGXShowActionSheet(form.view.window, file[@"name"], @[CGXL(@"Add file to project")], nil, ^(NSInteger index, NSString *title) {
            (void)title;
            if (index != 0 || generation != CGXOperationContextGeneration(_core) || form.navigationController.topViewController != form) return;
            [form.navigationController popViewControllerAnimated:YES];
            NSString *intent = [NSString stringWithFormat:@"project-file-add:%@:%@", _projectId, file[@"fileId"]];
            CGXRunMutationWithFeedback(self.view.window, _core, @"projects.filesAdd", @{@"projectId": _projectId, @"files": @[file]}, intent, @"projects.reconcile", CGXL(@"Source added."), ^(NSDictionary *receipt) {
                (void)receipt; [self load];
            });
        });
    } copy];
    [navigation pushViewController:picker animated:YES];
}
- (void)render {
    NSDictionary *p = [self project]; NSMutableArray *sections = [NSMutableArray array];
    if (!p) { CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:@[[self note:(_read.busy ? CGXL(@"Loading…") : _read.error ? CGXOperationErrorText(_read.error) : CGXL(@"The project could not be read."))]]]; if (CGXCanRetryRead(_read.error)) s.rows = [s.rows arrayByAddingObject:[self button:CGXL(@"Read again") info:@"reload" identifier:@"chat.project.reload"]]; [sections addObject:s]; self.sections = sections; return; }
    BOOL write = [p[@"canWrite"] isEqual:@YES];
    NSString *scope = [p[@"memoryScope"] isEqual:@"project-only"] ? CGXL(@"Only this project") : [p[@"memoryScope"] isEqual:@"default"] ? CGXL(@"Default") : CGXL(@"Unknown");
    CGXFormRow *mem = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"Memory")]; mem.value = scope; mem.identifier = @"chat.project.memory";
    CGXFormRow *src = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"Sources")]; src.value = [p[@"fileCount"] description];
    NSMutableArray *info = [NSMutableArray arrayWithObjects:mem, src, nil];
    if (CGXCanPerformOperation(_core, @"projects.memoryGet")) { CGXFormRow *r = [self button:CGXL(@"Read project memory again") info:@"memory" identifier:@"chat.project.memory_read"]; r.busy = _memory.busy; [info addObject:r]; }
    if (write && CGXCanPerformOperation(_core, @"projects.memoryUpdate") && ![p[@"memoryScope"] isEqual:@"project-only"]) [info addObject:[self button:CGXL(@"Use only this project's memory") info:@"memory-update" identifier:@"chat.project.memory_update"]];
    if ([p[@"shared"] isEqual:@YES]) [info addObject:[self note:CGXL(@"This project is shared. ChatGPT X does not change shared projects.")]];
    CGXFormSection *is = [CGXFormSection sectionWithTitle:nil rows:info];
    is.footer = write ? nil : CGXL(@"Changes to this project are not available: ChatGPT X cannot confirm your user and workspace for it.");
    [sections addObject:is];
    if (write && CGXCanPerformOperation(_core, @"projects.newDraft") && CGXCanPerformOperation(_core, @"projects.send")) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self button:CGXL(@"New chat in this project") info:@"new" identifier:@"chat.project.new"]]]];
    NSMutableArray *chats = [NSMutableArray array];
    for (NSDictionary *c in _chatItems) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:([c[@"title"] length] ? c[@"title"] : CGXL(@"Untitled"))]; r.disclosure = YES; r.userInfo = @{@"chat": c}; [chats addObject:r]; }
    if (_chats.busy) [chats addObject:[self note:CGXL(@"Loading…")]]; else if (_chats.error) [chats addObject:[self note:CGXOperationErrorText(_chats.error)]]; else if (_chatsNext) [chats addObject:[self button:CGXL(@"Show more") info:@"chats-more" identifier:@"chat.project.chats_more"]]; else if (!chats.count && CGXCanPerformOperation(_core, @"projects.conversations")) [chats addObject:[self note:CGXL(@"No chats in this project.")]];
    if (chats.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Chats") rows:chats]];
    NSMutableArray *files = [NSMutableArray array];
    for (NSDictionary *f in _fileItems) {
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:f[@"name"]]; r.value = [f[@"bytes"] isKindOfClass:NSNumber.class] ? CGXFormatByteCount([f[@"bytes"] unsignedLongLongValue]) : nil; r.glyph = @"file"; r.tile = CGXTileBlue;
        if (write && CGXCanPerformOperation(_core, @"projects.filesRemove")) { r.disclosure = YES; r.userInfo = @{@"file": f}; }
        [files addObject:r];
    }
    if (_files.busy) [files addObject:[self note:CGXL(@"Loading…")]];
    else if (_files.error) {
        [files addObject:[self note:CGXOperationErrorText(_files.error)]];
        if (CGXCanRetryRead(_files.error)) [files addObject:[self button:CGXL(@"Read again") info:@"files-more" identifier:@"chat.project.files_retry"]];
    } else if (_filesNext) [files addObject:[self button:CGXL(@"Show more") info:@"files-more" identifier:@"chat.project.files_more"]];
    if (write && CGXCanPerformAllOperations(_core, @[@"projects.uploads.list", @"projects.filesAdd", @"projects.reconcile"])) {
        CGXFormRow *add = [self button:CGXL(@"Add file to project") info:@"add-file" identifier:@"chat.project.files_add"];
        add.busy = _uploads.busy; [files addObject:add];
        if (_uploads.error) [files addObject:[self note:CGXOperationErrorText(_uploads.error)]];
    }
    if (files.count) { CGXFormSection *fs = [CGXFormSection sectionWithTitle:CGXL(@"Sources") rows:files]; [sections addObject:fs]; }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f; id i = row.userInfo; NSDictionary *p = [self project];
    if ([i isEqual:@"reload"]) { if (CGXCanRetryRead(_read.error)) [self load]; }
    else if ([i isEqual:@"memory"]) [_memory perform:@"projects.memoryGet" parameters:@{@"projectId": _projectId}];
    else if ([i isEqual:@"chats-more"]) [_chats perform:@"projects.conversations" parameters:@{@"projectId": _projectId, @"pageToken": _chatsNext, @"limit": @20}];
    else if ([i isEqual:@"files-more"] && !_files.busy) [self readFiles];
    else if ([i isEqual:@"add-file"] && !_uploads.busy && [p[@"canWrite"] isEqual:@YES]) [_uploads perform:@"projects.uploads.list" parameters:@{}];
    else if ([i isEqual:@"new"] && p) [_nav chatNewChatInProject:p];
    else if ([i isEqual:@"memory-update"]) {
        [CGXMutationFeedback runWithCore:_core op:@"projects.memoryUpdate" params:@{@"projectId": _projectId, @"memoryScope": @"project-only"} intent:[@"project-memory:" stringByAppendingString:_projectId] reconcile:@"projects.reconcile" view:self.view.window done:CGXL(@"Project memory changed.") finished:^(NSDictionary *r) { (void)r; [self load]; }];
    } else if ([i isKindOfClass:NSDictionary.class] && i[@"chat"]) [_nav chatOpenConversation:i[@"chat"][@"conversationId"] title:i[@"chat"][@"title"]];
    else if ([i isKindOfClass:NSDictionary.class] && i[@"file"]) {
        [_sheetItem release]; _sheetItem = [i[@"file"] retain];
        UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXL(@"Remove this source from the project? The file stays in your Library.") delegate:self cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:CGXL(@"Remove") otherButtonTitles:nil] autorelease];
        [s showInView:self.view.window ?: self.view];
    }
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)n {
    NSDictionary *f = [[_sheetItem retain] autorelease]; if (n != s.destructiveButtonIndex || !f) return;
    [CGXMutationFeedback runWithCore:_core op:@"projects.filesRemove" params:@{@"projectId": _projectId, @"fileId": f[@"fileId"]} intent:[NSString stringWithFormat:@"project-file:%@:%@", _projectId, f[@"fileId"]] reconcile:@"projects.reconcile" view:self.view.window done:CGXL(@"Source removed.") finished:^(NSDictionary *r) { (void)r; [self load]; }];
}
- (void)dealloc {
    for (CGXScopedOperation *c in @[_chats, _files, _memory, _uploads]) { c.delegate = nil; [c cancel]; }
    [_chats release]; [_files release]; [_memory release]; [_uploads release];
    [_chatItems release]; [_fileItems release]; [_chatsNext release]; [_filesNext release]; [_projectId release]; [super dealloc];
}
@end
UIViewController *CGXCreateProjectList(CGXAPICore *c, id<CGXChatNavigator> n) { return [[[CGXProjectListController alloc] initWithCore:c navigator:n title:CGXL(@"Projects")] autorelease]; }
UIViewController *CGXCreateProject(CGXAPICore *c, NSString *p, id<CGXChatNavigator> n) { return [[[CGXProjectController alloc] initWithCore:c navigator:n project:p] autorelease]; }
