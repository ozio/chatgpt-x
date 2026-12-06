#import "CGXComposerCatalogController.h"
#import "CGXComposerSelection.h"
#import "../skills/CGXSkillDetailsController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXRequestOutcome.h"

static NSString *Text(id v) { return [v isKindOfClass:NSString.class] ? v : @""; }
static NSString *ComposeOp(NSString *kind) {
    return [kind isEqual:@"suggestions"] ? @"compose.suggestions" : [kind isEqual:@"autocomplete"] ? @"compose.autocomplete.get" : [kind isEqual:@"prediction"] ? @"compose.workPrediction.get" : @"skills.list";
}
static NSString *ComposeTitle(NSString *kind) {
    return [kind isEqual:@"suggestions"] ? CGXL(@"Conversation starters") : [kind isEqual:@"autocomplete"] ? CGXL(@"Complete my draft") : [kind isEqual:@"prediction"] ? CGXL(@"Suggested next request") : CGXL(@"Skills");
}

@interface CGXComposerCatalogController : CGXAccountFeatureForm {
    NSString *_kind, *_original, *_scope; NSDictionary *_catalog; id<CGXConversationInteractionHost> _host;
    NSUInteger _generation; BOOL _visible;
}
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind host:(id<CGXConversationInteractionHost>)host;
@end
@implementation CGXComposerCatalogController
- (id)initWithCore:(CGXAPICore *)core kind:(NSString *)kind host:(id<CGXConversationInteractionHost>)host {
    if ((self = [super initWithCore:core navigator:[host interactionNavigator] title:ComposeTitle(kind)])) {
        _kind = [kind copy]; _host = host; _original = [[host interactionComposer].text copy]; _scope = [@"installed" copy]; _generation = CGXOperationContextGeneration(core);
    } return self;
}
- (void)viewWillAppear:(BOOL)a { _visible = YES; [super viewWillAppear:a]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; _visible = NO; [_read cancel]; }
- (void)load {
    if (_generation != CGXOperationContextGeneration(_core)) return;
    NSString *op = ComposeOp(_kind); NSDictionary *p = @{};
    if ([_kind isEqual:@"autocomplete"]) p = @{@"inputText": _original ?: @""};
    else if ([_kind isEqual:@"skills"]) p = @{@"scope": _scope};
    else if ([_kind isEqual:@"prediction"]) { NSString *cid = [_host interactionConversationId]; p = cid ? @{@"conversationId":cid, @"expectedMessageId":[_host interactionLastMessageId] ?: (id)NSNull.null, @"generationTrigger":@"live"} : @{}; }
    [_read perform:op parameters:p]; [self render];
}
- (void)render {
    NSMutableArray *rows = [NSMutableArray array];
    if ([_kind isEqual:@"skills"]) [rows addObject:[self value:CGXL(@"Show") value:[self scopeTitle:_scope] info:@"scope" identifier:@"chat.skills.scope"]];
    if (_generation != CGXOperationContextGeneration(_core)) { [rows addObject:[self note:CGXL(@"The session changed. Open this screen again.")]]; }
    else {
        NSArray *items = [_catalog[@"items"] isKindOfClass:NSArray.class] ? _catalog[@"items"] : @[];
        for (NSDictionary *item in items) {
            NSString *name = Text(item[@"displayName"]); if (!name.length) name = Text(item[@"title"]); if (!name.length) name = Text(item[@"name"]); if (!name.length) name = Text(item[@"text"]);
            CGXFormRow *r = [self value:name value:nil info:item identifier:[@"chat.compose20." stringByAppendingString:_kind]];
            r.subtitle = Text(item[@"description"]); r.enabled = !_read.busy; [rows addObject:r];
        }
        [self addStateOf:_read to:rows empty:CGXL(@"Nothing to show yet.") hasItems:items.count > 0 identifier:@"chat.compose20"];
    }
    self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]];
}
- (NSString *)scopeTitle:(NSString *)scope {
    NSDictionary *labels = @{@"installed":CGXL(@"Installed"), @"created":CGXL(@"Created by me"), @"shared-personal":CGXL(@"Shared with me"), @"workspace-shared":CGXL(@"Workspace")};
    return labels[scope] ?: scope;
}
- (void)chatModelDidChange:(id)m {
    (void)m; if (!_visible || _read.busy || _generation != CGXOperationContextGeneration(_core)) { [self render]; return; }
    NSString *op = _read.operation;
    if (!_read.error && ([op isEqual:@"compose.suggestions.select"] || [op isEqual:@"compose.autocomplete.select"] || [op isEqual:@"compose.workPrediction.select"])) {
        NSString *selected = Text(_read.result[[_kind isEqual:@"suggestions"] ? @"prompt" : @"text"]);
        NSString *draft = CGXSelectedComposerDraft([_host interactionComposer].text ?: @"", _original ?: @"", CGXOperationContextGeneration(_core), _generation, selected, [_kind isEqual:@"autocomplete"]);
        if (draft && [_host interactionIdle]) { [_host interactionSetDraftText:draft]; [self.navigationController popViewControllerAnimated:YES]; }
        else CGXSay(self.view.window ?: self.view, selected.length ? CGXL(@"The draft changed. Open the suggestions again.") : CGXL(@"This suggestion opens a feature that is not available here."));
    } else if (!_read.error && _read.result) {
        [_catalog release];
        if ([_kind isEqual:@"prediction"]) {
            NSString *suggestion = Text(_read.result[@"suggestion"]); NSString *response = Text(_read.result[@"responseId"]);
            _catalog = [@{@"items":suggestion.length && response.length ? @[@{@"text":suggestion, @"responseId":response}] : @[]} copy];
        } else _catalog = [_read.result copy];
    }
    [self render];
}
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    id info = row.userInfo;
    if ([info isEqual:@"scope"]) {
        NSArray *scopes = @[@"installed", @"created", @"shared-personal", @"workspace-shared"]; NSMutableArray *titles = [NSMutableArray array]; for (NSString *s in scopes) [titles addObject:[self scopeTitle:s]];
        CGXShowActionSheet(self.view.window ?: self.view, CGXL(@"Skills"), titles, nil, ^(NSInteger i, NSString *t) { (void)t; if (i >= 0 && i < (NSInteger)scopes.count && _visible && _generation == CGXOperationContextGeneration(_core)) { [_scope release]; _scope = [scopes[(NSUInteger)i] copy]; [_catalog release]; _catalog = nil; [self load]; } }); return;
    }
    if (![info isKindOfClass:NSDictionary.class]) { [super form:form didSelectRow:row]; return; }
    if (_read.busy || !_visible || _generation != CGXOperationContextGeneration(_core)) return;
    if ([_kind isEqual:@"skills"]) [self.navigationController pushViewController:CGXSkillDetailsScreen(_core, info) animated:YES];
    else if ([_kind isEqual:@"suggestions"]) [_read perform:@"compose.suggestions.select" parameters:@{@"catalogId":_catalog[@"catalogId"], @"suggestionId":info[@"id"]}];
    else if ([_kind isEqual:@"autocomplete"]) [_read perform:@"compose.autocomplete.select" parameters:@{@"referenceId":info[@"referenceId"], @"inputText":_original ?: @""}];
    else [_read perform:@"compose.workPrediction.select" parameters:@{@"responseId":info[@"responseId"]}];
    [self render];
}
- (void)dealloc { _host = nil; [_kind release]; [_original release]; [_scope release]; [_catalog release]; [super dealloc]; }
@end
UIViewController *CGXComposerCatalogScreen(CGXAPICore *core, NSString *kind, id<CGXConversationInteractionHost> host) {
    if (!CGXCanPerformOperation(core, ComposeOp(kind))) return nil;
    if ([kind isEqual:@"autocomplete"] && (![host interactionComposer].text.length || [host interactionComposer].text.length > 512)) return nil;
    return [[[CGXComposerCatalogController alloc] initWithCore:core kind:kind host:host] autorelease];
}
