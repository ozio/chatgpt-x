#import "../conversation-sharing/CGXSharedConversation.h"
#import "../../core/CGXContent.h"
#import "../library/CGXRemoteLibrary.h"
#import "../attachments/CGXAssetRevalidator.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../composer/CGXComposerEditorBinding.h"
#import "../images/CGXImageExport.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatCapabilities.h"
#import "../common/CGXChatModelDelegate.h"
#import "../generation/CGXGenerationPresentation.h"
#import "CGXConversationInteractions.h"
#import "../images/CGXImagePreview.h"
#import "../../localization/CGXLocalization.h"
#import "../../chat/CGXChatUIState.h"
#import "../../chat/CGXChatScreens.h"
#import "CGXFormViewController.h"
#import "CGXAnswerCardView.h"
#import "CGXImagePartView.h"
#import "CGXPartPlaceholderView.h"
#import "CGXImageViewerController.h"
#import "CGXTaskPartView.h"
#import "CGXClarifyPartView.h"
#import "CGXPlaybackView.h"
#import "CGXMarkdownView.h"
#import "CGXTheme.h"
#import "CGXHUD.h"
#import "CGXButton.h"
#import "CGXUserMessageView.h"

static NSArray *(^gExportResolver)(NSString *);
void CGXSetImageExportResolver(NSArray *(^r)(NSString *)) { [gExportResolver release]; gExportResolver = [r copy]; }
BOOL CGXIsChatRoute(NSURL *u) { return [@[@"chatgpt", @"openai", @"com.openai.chat", @"codex"] containsObject:u.scheme.lowercaseString ?: @""]; }
// routes.resolve only (local parser), then in-app navigation; compose text goes into the field,
// never sent, and an existing draft is never replaced (the navigator decides).
BOOL CGXHandleChatRoute(CGXAPICore *core, NSURL *url, id<CGXChatNavigator> nav, void (^home)(void)) {
    if (!CGXIsChatRoute(url) || !CGXCanPerformOperation(core, @"routes.resolve") || url.absoluteString.length > 4096) return NO;
    [core perform:@"routes.resolve" parameters:@{@"url": url.absoluteString} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) { [CGXHUD showText:CGXL(@"This link is not supported by ChatGPT X.") kind:CGXHUDTextOnly inView:UIApplication.sharedApplication.keyWindow seconds:1.8]; return; }
        NSString *d = r[@"destination"];
        if ([d isEqual:@"conversation"] && [r[@"conversationId"] isKindOfClass:NSString.class]) [nav chatRouteToConversation:r[@"conversationId"]]; // keeps an unsent draft
        else if ([d isEqual:@"project"] && [r[@"projectId"] isKindOfClass:NSString.class]) [nav chatOpenProject:r[@"projectId"]];
        else if ([d isEqual:@"compose"] && [r[@"text"] isKindOfClass:NSString.class]) [nav chatComposeText:r[@"text"]];
        else if ([d isEqual:@"home"] && home) home();
    }];
    return YES;
}

static NSDictionary *Tools(void) {
    return @{@"research": @[@"tools.deepResearch", CGXL(@"Deep research"), @"research", @(CGXTileOrange), @(CGXChipOrange)],
             @"analysis": @[@"tools.dataAnalysis", CGXL(@"Data analysis"), @"chart", @(CGXTileGreen), @(CGXChipGreen)],
             @"study": @[@"tools.study", CGXL(@"Study"), @"book", @(CGXTilePurple), @(CGXChipPurple)],
             @"image": @[@"images.create", CGXL(@"Create image"), @"images", @(CGXTileBlue), @(CGXChipBlue)]};
}
static NSDictionary *gToolTurns;
// iOS 6 has no public Base64 decoder; strict alphabet, padding only at the end (the API already validated the PNG).
static NSData *DecodeEncodedImage(NSString *s) {
    static const char *a = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; NSData *in = [s dataUsingEncoding:NSASCIIStringEncoding];
    if (!in || in.length % 4) return nil; const unsigned char *b = in.bytes; NSMutableData *out = [NSMutableData dataWithCapacity:in.length / 4 * 3]; unsigned v = 0; int n = 0, pad = 0;
    for (NSUInteger i = 0; i < in.length; i++) { unsigned char c = b[i]; if (c == '=') { if (i + 2 < in.length) return nil; pad++; v <<= 6; } else { const char *f = strchr(a, c); if (!f || !c || pad) return nil; v = (v << 6) | (unsigned)(f - a); } if (++n == 4) { unsigned char t[3] = { (unsigned char)(v >> 16), (unsigned char)(v >> 8), (unsigned char)v }; [out appendBytes:t length:(NSUInteger)(3 - pad)]; v = 0; n = 0; } }
    return out;
} // assistant message ID → {operation, operationId} of this process (analysis results, research status)

#pragma mark - Stack page (kit part views on linen)

@interface CGXConversationPartsController : UIViewController { @public UIScrollView *_scroll; NSMutableArray *_views; }
- (void)setViews:(NSArray *)views;
@end
@implementation CGXConversationPartsController
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:UIScreen.mainScreen.applicationFrame] autorelease]; v.backgroundColor = [CGXTheme contentBackgroundColor];
    _scroll = [[UIScrollView alloc] initWithFrame:v.bounds]; _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [v addSubview:_scroll]; self.view = v;
    for (UIView *p in _views) [_scroll addSubview:p];
}
- (void)setViews:(NSArray *)views { for (UIView *p in _views) [p removeFromSuperview]; [_views release]; _views = [views mutableCopy]; if (self.isViewLoaded) for (UIView *p in _views) [_scroll addSubview:p]; [self.view setNeedsLayout]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews]; CGFloat w = self.view.bounds.size.width - 20, y = 10;
    for (UIView *p in _views) { CGFloat h = [p respondsToSelector:@selector(heightForWidth:)] ? [(id)p heightForWidth:w] : p.frame.size.height; p.frame = CGRectMake(10, y, w, h); y += h + 10; }
    _scroll.contentSize = CGSizeMake(self.view.bounds.size.width, y);
}
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self.view setNeedsLayout]; }
- (void)dealloc { [_scroll release]; [_views release]; [super dealloc]; }
@end

#pragma mark - Helper

// The measuring card's stand-in for the live questions view: the same height, never shown.
@interface CGXPendingHeightView : UIView { UIView *_source; }
- (id)initWithSource:(UIView *)source;
@end
@implementation CGXPendingHeightView
- (id)initWithSource:(UIView *)source { if ((self = [super initWithFrame:CGRectZero])) _source = [source retain]; return self; }
- (void)dealloc { [_source release]; [super dealloc]; }
- (CGFloat)heightForWidth:(CGFloat)w { return [(CGXPartView *)_source heightForWidth:w]; }
@end

@interface CGXConversationInteractions () <CGXChatModelDelegate, CGXPlaybackViewDelegate, CGXClarifyPartViewDelegate, CGXFormDelegate, UIActionSheetDelegate, CGXImageViewerControllerDelegate> {
    NSDictionary *_pendingViewer, *_viewerInfo; CGXImageViewerController *_viewer;
    CGXAPICore *_core; id<CGXConversationInteractionHost> _host; NSString *_toolMode, *_projectId; NSDictionary *_project;
    // running generation (tool / continue / project / respond)
    NSString *_runOp, *_runId, *_runPrompt, *_runText, *_runPhase, *_runStatus, *_runIntent, *_runReconcile, *_runTitle; NSDictionary *_runResult; NSError *_runError; id<CGXAPITask> _runTask; NSUInteger _runEpoch; BOOL _runContinue;
    NSDictionary *_sendMode; void (^_sendFinished)(NSString *, NSDictionary *);
    // images, playback, streaming, mail, pending
    NSMutableDictionary *_imageAssets, *_players; CGXScopedOperation *_playback, *_export, *_stream, *_aux; NSTimer *_poll; NSString *_playing, *_streamId; BOOL _streaming;
    NSDictionary *_pendingRow, *_pendingClarify, *_pendingApproval; CGXConversationPartsController *_page; BOOL _pendingInline; CGXClarifyPartView *_inlineClarify; NSString *_inlineClarifyId; NSUInteger _pendingRevision; NSString *_mailId; CGXFormViewController *_mail; NSMutableDictionary *_mailIds;
    NSUInteger _life; CGXImageExport *_images; CGXComposerEditorBinding *_editor; CGXAssetRevalidator *_gate; CGXImagePreview *_preview; NSDictionary *_pendingExport; // _life: background/teardown/owner change drops every late callback
}
@end

@implementation CGXConversationInteractions
@synthesize projectId = _projectId, project = _project, toolMode = _toolMode, streaming = _streaming, sendMode = _sendMode, sendFinished = _sendFinished;
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host {
    if ((self = [super init])) {
        _core = [core retain]; _host = host; _imageAssets = [NSMutableDictionary new]; _players = [NSMutableDictionary new]; _mailIds = [NSMutableDictionary new];
        _playback = [[CGXScopedOperation alloc] initWithCore:core]; _export = [[CGXScopedOperation alloc] initWithCore:core]; _stream = [[CGXScopedOperation alloc] initWithCore:core]; _aux = [[CGXScopedOperation alloc] initWithCore:core];
        _playback.delegate = _export.delegate = _stream.delegate = _aux.delegate = self;
        _images = [[CGXImageExport alloc] initWithCore:core]; _images.delegate = self; _gate = [[CGXAssetRevalidator alloc] initWithCore:core];
        _preview = [[CGXImagePreview alloc] initWithCore:core]; _preview.delegate = self;
    }
    return self;
}
- (UIView *)hud { if (_viewer.isViewLoaded && _viewer.view.window) return _viewer.view; UIViewController *p = [_host interactionPresenter]; return p.view.window ?: p.view; } // the lightbox covers the chat: feedback goes over the image
// Saving from the lightbox: a busy HUD over the image until Photos answers (exportFinished); elsewhere the short note.
- (void)exportStarted:(NSString *)text destination:(NSString *)dest {
    if ([dest isEqual:@"photos"] && _viewer.isViewLoaded && _viewer.view.window) [_viewer showHUDText:text kind:CGXHUDBusy seconds:0];
    else [CGXHUD showText:text kind:CGXHUDTextOnly inView:[self hud] seconds:1.2];
}
- (void)say:(NSString *)t { [_viewer hideHUD]; /* a note ends any save in progress over the image */ [CGXHUD showText:t kind:CGXHUDTextOnly inView:[self hud] seconds:2]; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, t); }
- (BOOL)realId:(NSString *)i { return [i isKindOfClass:NSString.class] && i.length && i.length <= 128 && ![i hasPrefix:@"local-"] && ![i hasPrefix:@"tool-"] && ![i isEqual:@"failed-send"]; }

#pragma mark Tools and project chat

- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions {
    NSDictionary *t = Tools(); BOOL temporary = [[_host interactionDraftRequest][@"temporary"] boolValue];
    for (NSString *k in @[@"research", @"analysis", @"study", @"image"]) {
        NSArray *d = t[k]; if (temporary || _projectId || !CGXCanPerformOperation(_core, d[0])) continue;
        CGXActivityItem *i = [CGXActivityItem itemWithTitle:d[1] glyph:d[2] tile:(CGXTileColor)[d[3] intValue]]; i.on = [_toolMode isEqual:k]; [items addObject:i]; [actions addObject:[@"tool:" stringByAppendingString:k]];
    }
    if (CGXRemoteLibraryAvailable(_core) && CGXCanPerformOperation(_core, @"library.attach") && !temporary) { [items addObject:[CGXActivityItem itemWithTitle:CGXL(@"From Library") glyph:@"library" tile:CGXTileTeal]]; [actions addObject:@"library"]; }
}
- (void)renderChip {
    NSArray *d = _toolMode ? Tools()[_toolMode] : nil; CGXComposerView *c = [_host interactionComposer];
    if (!d && _sendMode) d = @[_sendMode[@"operation"] ?: @"", _sendMode[@"title"] ?: @"", _sendMode[@"glyph"] ?: @"gpt", @(CGXTileGray), _sendMode[@"chip"] ?: @(CGXChipPurple)];
    [c setModeChipTitle:d[1] glyph:d[2] color:(CGXChipColor)[d[4] intValue]];
    [_host interactionRender];
}
- (BOOL)handlePlusAction:(NSString *)a {
    if ([a hasPrefix:@"tool:"]) {
        NSString *k = [a substringFromIndex:5]; NSString *m = [_toolMode isEqual:k] ? nil : k;
        [_toolMode release]; _toolMode = [m copy]; if (m) { [_sendMode release]; _sendMode = nil; } [self renderChip];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, m ? [NSString stringWithFormat:CGXL(@"%@ is on for the next message"), Tools()[m][1]] : CGXL(@"Tool mode is off"));
        return YES;
    }
    if ([a isEqual:@"library"]) { [[_host interactionPresenter].navigationController pushViewController:CGXCreateRemoteLibrary(_core, [_host interactionNavigator]) animated:YES]; return YES; }
    return NO;
}
- (void)refreshModeChip { if (_toolMode || _sendMode) [self renderChip]; }
- (void)clearToolMode { [_toolMode release]; _toolMode = nil; [_sendMode release]; _sendMode = nil; [self renderChip]; }
- (void)setSendMode:(NSDictionary *)m {
    if (m && (![m[@"operation"] isKindOfClass:NSString.class] || !CGXCanPerformOperation(_core, m[@"operation"]))) m = nil;
    if (m == _sendMode || [m isEqual:_sendMode]) return;
    [_sendMode release]; _sendMode = [m copy]; if (m) { [_toolMode release]; _toolMode = nil; } [self renderChip];
}
- (BOOL)wantsSend { return (_toolMode != nil) || (_sendMode != nil) || (_projectId && ![_host interactionConversationId]); }
- (BOOL)running { return _runTask != nil || [_runPhase isEqual:@"running"]; }
- (void)send {
    NSString *text = [_host interactionComposer].text ?: @""; NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!trimmed.length || text.length > 16000 || [self running] || ![_host interactionIdle]) return;
    NSDictionary *draft = [_host interactionDraftRequest]; NSString *cid = [_host interactionConversationId];
    NSString *parent = cid ? [_host interactionLastMessageId] : draft[@"parentMessageId"];
    if (![parent isKindOfClass:NSString.class]) { [self say:CGXL(@"This chat is not ready yet. Wait until it is loaded.")]; return; }
    if (_sendMode && !_toolMode) {
        NSString *op = _sendMode[@"operation"]; NSDictionary *(^build)(NSString *) = _sendMode[@"build"];
        NSDictionary *extra = build ? build(text) : @{}; if (!extra || !CGXCanPerformOperation(_core, op)) return; // the build block explained a refusal
        NSMutableDictionary *p = [NSMutableDictionary dictionaryWithDictionary:@{@"conversationId": cid ?: (id)NSNull.null, @"parentMessageId": parent, @"modelId": [_host interactionModelId] ?: @"web-current", @"text": text}];
        [p addEntriesFromDictionary:extra];
        [self run:op parameters:p prompt:text intent:nil]; return;
    }
    if (_projectId && !cid) { [self startProjectChat:text parent:parent]; return; }
    NSString *op = Tools()[_toolMode][0]; if (!op || !CGXCanPerformOperation(_core, op)) return;
    [self run:op parameters:@{@"conversationId": cid ?: (id)NSNull.null, @"parentMessageId": parent, @"modelId": [_host interactionModelId] ?: @"web-current", @"text": text} prompt:text intent:nil];
}
// projects.newDraft (reads the project, binds the draft) → projects.send (real native generation).
- (void)startProjectChat:(NSString *)text parent:(NSString *)parent {
    if (!CGXCanPerformOperation(_core, @"projects.newDraft") || !CGXCanPerformOperation(_core, @"projects.send")) return;
    NSString *draft = CGXNewOperationID(), *model = [_host interactionModelId] ?: @"web-current";
    [_runPhase release]; _runPhase = [@"running" copy]; [_runPrompt release]; _runPrompt = [text copy]; [_runText release]; _runText = nil; [_host interactionSetDraftText:@""]; [_host interactionRender];
    NSUInteger epoch = ++_runEpoch;
    [_host interactionBeginSend:draft];
    [_core perform:@"projects.newDraft" parameters:@{@"projectId": _projectId, @"draftId": draft, @"modelId": model, @"parentMessageId": parent} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (epoch != _runEpoch) return;
        [_host interactionEndSend:e uncertain:NO];
        if (e || !r) { [self failRun:e restore:YES]; return; }
        [self run:@"projects.send" parameters:@{@"projectId": _projectId, @"draftId": draft, @"modelId": model, @"parentMessageId": parent, @"text": text} prompt:text intent:nil];
    }];
}
- (void)run:(NSString *)op parameters:(NSDictionary *)p prompt:(NSString *)prompt intent:(NSString *)intent {
    if (CGXIntentIsUnresolved(intent)) { [self say:CGXL(@"The previous attempt has an unknown result. It is not sent again; check the chat first.")]; return; }
    NSMutableDictionary *q = [[p mutableCopy] autorelease]; NSString *operationId = CGXNewOperationID(); q[@"operationId"] = operationId;
    [_runOp release]; _runOp = [op copy]; [_runId release]; _runId = [operationId copy]; [_runIntent release]; _runIntent = [intent copy];
    BOOL modeRun = _sendMode && [_sendMode[@"operation"] isEqual:op];
    [_runReconcile release]; _runReconcile = [(modeRun ? _sendMode[@"reconcile"] : [op isEqual:@"projects.send"] ? @"projects.reconcileChat" : @"tools.operation.reconcile") copy];
    [_runTitle release]; _runTitle = [(modeRun ? _sendMode[@"title"] : nil) copy];
    [_runPrompt release]; _runPrompt = [prompt copy]; [_runText release]; _runText = nil; [_runStatus release]; _runStatus = nil; [_runResult release]; _runResult = nil; [_runError release]; _runError = nil;
    [_runPhase release]; _runPhase = [@"running" copy]; _runContinue = [op isEqual:@"chat.continue"];
    if (prompt) [_host interactionSetDraftText:@""]; // the field clears like Send; a proven refusal puts it back
    NSUInteger epoch = ++_runEpoch; __block BOOL finished = NO;
    if (prompt) [_host interactionBeginSend:operationId];
    id<CGXAPITask> t = [_core perform:op parameters:q event:^(NSDictionary *ev) {
        if (epoch != _runEpoch) return; NSDictionary *pl = [ev[@"payload"] isKindOfClass:NSDictionary.class] ? ev[@"payload"] : nil;
        if ([ev[@"name"] isEqual:@"message"] && [pl[@"text"] isKindOfClass:NSString.class]) { [_runText release]; _runText = [pl[@"text"] copy]; }
        else if ([ev[@"name"] isEqual:@"status"]) { [_runStatus release]; _runStatus = [CGXGenerationStatusTitle(pl[@"phase"]) copy]; }
        [_host interactionRender];
    } completion:^(NSDictionary *r, NSError *e) { finished = YES; if (epoch != _runEpoch) return; [_runTask release]; _runTask = nil;
        if (_runPrompt) [_host interactionEndSend:e uncertain:[r[@"state"] isEqual:@"uncertain"]];
        [self finishRun:r error:e]; }];
    if (!finished && epoch == _runEpoch) _runTask = [t retain];
    [_host interactionRender];
}
- (void)failRun:(NSError *)e restore:(BOOL)restore {
    [_runError release]; _runError = [e retain]; [_runPhase release]; _runPhase = [@"failed" copy];
    if (restore && _runPrompt.length && ![[_host interactionComposer].text length]) [_host interactionSetDraftText:_runPrompt]; // proven not sent: the text returns to the field
    [self say:e ? CGXOperationErrorText(e) : CGXL(@"The request was not sent.")];
    [_runPrompt release]; _runPrompt = nil; [_host interactionRender];
}
- (void)finishRun:(NSDictionary *)r error:(NSError *)e {
    NSString *state = r[@"state"];
    if (e) {
        BOOL none = [e.userInfo[@"dispatch"] isEqual:@"none"] && ![e.userInfo[@"code"] isEqual:@"cancelled"];
        if (none) { [self failRun:e restore:YES]; return; }
        CGXMarkIntentUnresolved(_runIntent ?: _runId);
        [_runError release]; _runError = [e retain]; [_runPhase release]; _runPhase = [@"uncertain" copy];
        [self say:CGXL(@"The result is unknown. It is not sent again; tap Check.")]; [_host interactionRender]; return;
    }
    [_runResult release]; _runResult = [r copy];
    if (_sendMode && [_sendMode[@"operation"] isEqual:_runOp] && [state isEqual:@"completed"] && _sendFinished) _sendFinished(_runOp, r);
    if (r[@"assistantMessageId"] != nil && [r[@"assistantMessageId"] isKindOfClass:NSString.class] && ([_runOp isEqual:@"tools.dataAnalysis"] || [_runOp isEqual:@"tools.deepResearch"])) {
        NSMutableDictionary *m = [[gToolTurns mutableCopy] autorelease] ?: [NSMutableDictionary dictionary]; m[r[@"assistantMessageId"]] = @{@"operation": _runOp, @"operationId": _runId}; [gToolTurns release]; gToolTurns = [m copy];
    }
    [_runPhase release]; _runPhase = [([state isEqual:@"background"] ? @"background" : [state isEqual:@"uncertain"] ? @"uncertain" : [state isEqual:@"completed"] ? @"completed" : @"failed") copy];
    if ([state isEqual:@"completed"] || [r[@"state"] isEqual:@"completed"]) {
        if ([_runOp isEqual:@"images.create"] && ![r[@"images"] count]) [self say:CGXL(@"No image was created. The answer explains why.")];
        NSString *cid = r[@"conversationId"], *mine = [_host interactionConversationId];
        [self clearRun];
        if (_toolMode || (_sendMode && ![_sendMode[@"sticky"] boolValue])) [self clearToolMode];
        if ([cid isKindOfClass:NSString.class] && ![cid isEqual:mine]) [_host chatOpenConversation:cid]; else [_host interactionReload];
        return;
    }
    if ([state isEqual:@"uncertain"]) CGXMarkIntentUnresolved(_runIntent ?: _runId);
    [_host interactionRender];
}
- (void)clearRun { _runEpoch++; [_runTask cancel]; [_runTask release]; _runTask = nil; [_runPhase release]; _runPhase = nil; [_runPrompt release]; _runPrompt = nil; [_runText release]; _runText = nil; [_runStatus release]; _runStatus = nil; }
- (BOOL)stop {
    if (!_runTask) return NO;
    if (_runPrompt) [_host interactionEndSend:nil uncertain:NO];
    // A cancelled generation may already be running on the service: uncertain, never resent.
    _runEpoch++; [_runTask cancel]; [_runTask release]; _runTask = nil; CGXMarkIntentUnresolved(_runIntent ?: _runId);
    [_runPhase release]; _runPhase = [@"uncertain" copy]; [_host interactionRender]; return YES;
}
- (NSArray *)rows {
    if (!_runPhase) return @[];
    NSMutableArray *rows = [NSMutableArray array];
    if (_runPrompt.length && !_runContinue) [rows addObject:@{@"kind": @"user", @"id": @"tool-user", @"text": _runPrompt, @"delivery": @([_runPhase isEqual:@"running"] ? CGXDeliverySending : CGXDeliverySent), @"meta": (_runOp ? _runTitle ?: Tools()[_toolMode ?: @""][1] ?: CGXL(@"Project chat") : @"")}];
    NSMutableDictionary *a = [NSMutableDictionary dictionaryWithObjectsAndKeys:@"answer", @"kind", @"tool-answer", @"id", (_runText ?: @""), @"text", nil];
    if ([_runPhase isEqual:@"running"]) { a[@"state"] = @(_runText.length ? CGXAnswerStreaming : CGXAnswerThinking); if (_runStatus) a[@"reasoning"] = _runStatus; }
    else if ([_runPhase isEqual:@"background"]) { a[@"state"] = @(CGXAnswerDone); a[@"toolOperation"] = @"background"; }
    else { a[@"state"] = @(CGXAnswerCut); a[@"note"] = [_runPhase isEqual:@"uncertain"] ? CGXL(@"The result is unknown. It is not sent again.") : (_runError ? CGXOperationErrorText(_runError) : CGXL(@"The answer is incomplete")); }
    [rows addObject:a];
    return rows;
}

#pragma mark Answer rows: continue, images, audio, task card

- (BOOL)continueAvailable:(NSDictionary *)r last:(BOOL)last {
    return last && [r[@"state"] isEqual:@(CGXAnswerCut)] && [self realId:r[@"id"]] && [_host interactionConversationId] && ![self running] && CGXCanPerformOperation(_core, @"chat.continue");
}
- (BOOL)continueRow:(NSDictionary *)r {
    NSString *cid = [_host interactionConversationId]; if (![self realId:r[@"id"]] || !cid || [self running] || !CGXCanPerformOperation(_core, @"chat.continue") || ![_host interactionIdle]) return NO;
    [self run:@"chat.continue" parameters:@{@"conversationId": cid, @"assistantMessageId": r[@"id"], @"modelId": [_host interactionModelId] ?: @"web-current"} prompt:nil intent:[@"continue:" stringByAppendingString:r[@"id"]]];
    return YES;
}
- (BOOL)imagesAvailable { return CGXCanPerformOperation(_core, @"images.export") && CGXChatSupportsFeature(_core, CGXChatFeatureDownload) && [_host interactionConversationId]; }
- (BOOL)wav:(NSDictionary *)f { NSString *m = [f[@"mediaType"] isKindOfClass:NSString.class] ? [f[@"mediaType"] lowercaseString] : @"", *n = [f[@"name"] isKindOfClass:NSString.class] ? [f[@"name"] lowercaseString] : @""; return [m isEqual:@"audio/wav"] || [m isEqual:@"audio/x-wav"] || [n hasSuffix:@".wav"]; }
- (void)configureAnswerRow:(NSDictionary *)r card:(id)card parts:(NSMutableArray *)parts isLast:(BOOL)last { [self configureAnswerRow:r card:card parts:parts isLast:last measuring:NO]; }
// Measuring builds throwaway kit views of the same size: a persistent player is never added to the
// measuring card (that would reparent it out of the live cell), and nothing is registered or cached.
- (void)configureAnswerRow:(NSDictionary *)r card:(id)card parts:(NSMutableArray *)parts isLast:(BOOL)last measuring:(BOOL)measuring {
    CGXAnswerCardView *c = card;
    if ([self continueAvailable:r last:last]) c.continueAvailable = YES;
    if ([r[@"toolOperation"] isEqual:@"background"]) {
        CGXTaskPartView *t = [[[CGXTaskPartView alloc] initWithGlyph:@"research" tile:CGXTileOrange] autorelease];
        t.title = CGXL(@"Deep research"); t.subtitle = CGXL(@"Running on the service. Check the status yourself; it is not polled automatically."); t.progress = -1;
        NSMutableArray *pills = [NSMutableArray array];
        if (CGXCanPerformOperation(_core, @"tools.deepResearch.status")) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXL(@"Check status")]; [b addTarget:self action:@selector(researchStatus) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.research.status"; [pills addObject:b]; }
        if (CGXCanPerformOperation(_core, @"tools.deepResearch.cancel")) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePillRed title:CGXL(@"Stop")]; [b addTarget:self action:@selector(researchStop) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.research.stop"; [pills addObject:b]; }
        t.footerButtons = pills; [parts addObject:t];
    }
    // Images: shown automatically (one download into the private vault, queued and started outside the
    // render, then a cached thumbnail); Save (Photos) / Send (system share) reuse that validated asset.
    if ([self imagesAvailable] && [self realId:r[@"id"]] && [r[@"images"] count]) {
        for (NSUInteger k = 0; k < parts.count; k++) if ([parts[k] isKindOfClass:CGXPartPlaceholderView.class] && [[parts[k] accessibilityLabel] rangeOfString:CGXL(@"Image")].location != NSNotFound) { [parts removeObjectAtIndex:k]; k--; }
        NSString *cid = [_host interactionConversationId];
        for (NSDictionary *img in r[@"images"]) {
            CGXImagePartView *v = [[[CGXImagePartView alloc] initWithFrame:CGRectMake(0, 0, 280, 280)] autorelease]; v.actionsEnabled = NO; v.viewerAvailable = CGXCanPerformOperation(_core, @"images.gallery.prepare"); v.accessibilityLabel = CGXL(@"Image");
            if (measuring) { [parts addObject:v]; continue; } // fixed height: no tag, target, asset entry or cache read
            NSString *file = [img[@"fileId"] isKindOfClass:NSString.class] ? img[@"fileId"] : @"";
            NSDictionary *info = @{@"fileId": file, @"messageId": r[@"id"], @"conversationId": cid, @"caption":r[@"imageCaption"] ?: r[@"text"] ?: CGXL(@"Image")};
            [self showPreviewIn:v file:file message:r[@"id"] conversation:cid];
            v.saveButton.accessibilityIdentifier = @"chat.image.save"; v.sendButton.accessibilityIdentifier = @"chat.image.share"; v.artButton.accessibilityIdentifier = @"chat.image.preview";
            [v.artButton addTarget:self action:@selector(imagePreview:) forControlEvents:UIControlEventTouchUpInside];
            [v.artButton addGestureRecognizer:[[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(imageLongPress:)] autorelease]];
            v.artButton.tag = (NSInteger)[_imageAssets count] + 1000; _imageAssets[@(v.artButton.tag)] = info; [parts addObject:v];
        }
    }
    // Saved WAV answer files: local player (playback.*), one at a time.
    if (CGXCanPerformOperation(_core, @"playback.start")) {
        NSArray *files = r[@"files"], *downloads = r[@"downloads"];
        for (NSUInteger k = 0; k < files.count && k < downloads.count; k++) {
            NSDictionary *d = downloads[k]; if (![d[@"state"] isEqual:@"saved"] || ![d[@"assetId"] isKindOfClass:NSString.class] || ![self wav:files[k]]) continue;
            CGXPlaybackView *p = _players[d[@"assetId"]];
            if (measuring) { // a detached copy of what the live player shows (its height depends on state)
                CGXPlaybackView *m = [[[CGXPlaybackView alloc] initWithFrame:CGRectMake(0, 0, 280, 100)] autorelease];
                m.title = p ? p.title : files[k][@"name"]; m.rateAvailable = CGXCanPerformOperation(_core, @"playback.rate");
                if (p) { m.state = p.state; m.position = p.position; m.duration = p.duration; m.rate = p.rate; m.failureText = p.failureText; m.busy = p.busy; }
                [parts addObject:m]; continue;
            }
            if (!p) { p = [[[CGXPlaybackView alloc] initWithFrame:CGRectMake(0, 0, 280, 100)] autorelease]; p.title = files[k][@"name"]; p.delegate = self; p.rateAvailable = CGXCanPerformOperation(_core, @"playback.rate"); p.accessibilityIdentifier = @"chat.playback"; _players[d[@"assetId"]] = p; }
            [parts addObject:p];
        }
    }
}
- (NSString *)assetForPlayer:(CGXPlaybackView *)v { for (NSString *k in _players) if (_players[k] == v) return k; return nil; }

#pragma mark Image preview and export

// The cached thumbnail (current owner/generation) at once, else the honest state. An offer-state
// image is only queued here with a probe of this part (no request inside the render): the preview
// model starts one on-screen image per later run-loop turn and its change re-renders the row.
// Failed, unknown and unavailable images are never started automatically.
- (void)showPreviewIn:(CGXImagePartView *)v file:(NSString *)file message:(NSString *)msg conversation:(NSString *)cid {
    if (!CGXImagePreviewCanResolve()) { v.previewState = CGXImagePreviewUnavailable; return; }
    CGImageRef cg = [_preview imageForFile:file message:msg conversation:cid];
    if (cg) { v.image = [UIImage imageWithCGImage:cg scale:2 orientation:UIImageOrientationUp]; v.previewState = CGXImagePreviewShown; return; }
    // Gone once the part leaves its window (cell reuse, card rebuilt, screen closed); on screen when it
    // intersects the window. The block keeps the part only while the image is queued.
    NSString *s = [_preview autoShowFile:file message:msg conversation:cid visibility:^NSInteger{
        UIWindow *w = v.window; if (!w) return -1;
        return !v.hidden && CGRectIntersectsRect([v convertRect:v.bounds toView:nil], w.bounds) ? 1 : 0;
    }];
    v.previewState = [s isEqual:@"loading"] ? CGXImagePreviewLoading : [s isEqual:@"failed"] ? CGXImagePreviewFailed : [s isEqual:@"unknown"] ? CGXImagePreviewUnknown : [s isEqual:@"unavailable"] ? CGXImagePreviewUnavailable : [s isEqual:@"deleted"] ? CGXImagePreviewDeleted : [s isEqual:@"blocked"] ? CGXImagePreviewBlocked : CGXImagePreviewOffer;
}
- (UIImage *)sentImageForFile:(NSString *)file row:(NSDictionary *)r view:(UIView *)v {
    if (![file isKindOfClass:NSString.class] || !file.length || ![self realId:r[@"id"]] || ![self imagesAvailable] || !CGXImagePreviewCanResolve()) return nil;
    NSString *cid = [_host interactionConversationId];
    CGImageRef cg = [_preview imageForFile:file message:r[@"id"] conversation:cid];
    if (cg) return [UIImage imageWithCGImage:cg scale:2 orientation:UIImageOrientationUp];
    if (v) [_preview autoShowFile:file message:r[@"id"] conversation:cid visibility:^NSInteger{
        UIWindow *w = v.window; if (!w) return -1;
        return !v.hidden && CGRectIntersectsRect([v convertRect:v.bounds toView:nil], w.bounds) ? 1 : 0;
    }];
    return nil;
}
// The host puts this into the row: a preview change (loading, shown, failed, evicted) changes exactly
// the rows whose images it shows, so the host's row diff reconfigures only those (their height is
// fixed). Pure reads like -showPreviewIn:: no request, no cache change; nil without live image parts.
- (NSString *)imagePreviewRevisionForRow:(NSDictionary *)r {
    if (![r[@"images"] count] || ![self realId:r[@"id"]] || ![self imagesAvailable]) return nil;
    if (!CGXImagePreviewCanResolve()) return @"unavailable";
    NSString *cid = [_host interactionConversationId]; NSMutableString *s = [NSMutableString string];
    for (NSDictionary *img in r[@"images"]) { NSString *file = [img[@"fileId"] isKindOfClass:NSString.class] ? img[@"fileId"] : @""; [s appendString:[_preview imageForFile:file message:r[@"id"] conversation:cid] ? @"shown" : [_preview stateForFile:file message:r[@"id"] conversation:cid]]; [s appendString:@"|"]; }
    return s;
}
// The tapped card's own binding, and only while this screen still shows that conversation.
- (NSDictionary *)imageInfo:(UIButton *)b { NSDictionary *info = _imageAssets[@(b.tag)]; return _host && info && [info[@"conversationId"] isEqual:[_host interactionConversationId]] ? info : nil; }
- (void)showViewerForInfo:(NSDictionary *)info {
    if (_viewer || !_host || ![info[@"conversationId"] isEqual:[_host interactionConversationId]]) return;
    NSString *asset = [_preview assetForFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]];
    CGImageRef cg = [_preview imageForFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]];
    if (!asset || !cg || !CGXCanPerformOperation(_core, @"images.gallery.prepare")) return;
    UIImage *image = [UIImage imageWithCGImage:cg scale:1 orientation:UIImageOrientationUp]; NSUInteger life = _life, gen = CGXOperationContextGeneration(_core);
    [_core perform:@"images.gallery.prepare" parameters:@{@"assetId":asset} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (life != _life || gen != CGXOperationContextGeneration(_core) || !_host || _viewer) return;
        if (e || ![r[@"available"] isEqual:@YES]) { [self say:e ? CGXOperationErrorText(e) : CGXL(@"The image is no longer available.")]; return; }
        [_viewerInfo release]; _viewerInfo = [info copy];
        _viewer = [[CGXImageViewerController alloc] initWithImage:image caption:[info[@"caption"] length] ? info[@"caption"] : CGXL(@"Image")]; _viewer.delegate = self;
        _viewer.saveAvailable = _viewer.shareAvailable = CGXCanPerformOperation(_core, @"images.export"); _viewer.editAvailable = NO;
        _viewer.view.accessibilityIdentifier = @"chat.images.gallery";
        UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:_viewer] autorelease];
        [[_host interactionPresenter] presentViewController:nav animated:YES completion:nil];
    }];
}
- (void)imagePreview:(UIButton *)b {
    NSDictionary *info = [self imageInfo:b]; if (!info || _viewer) return;
    [_pendingViewer release]; _pendingViewer = [info copy];
    if ([_preview showFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]]) {
        if (_pendingViewer && !_preview.busy) [self previewChanged]; [_host interactionRender]; return;
    }
    [_pendingViewer release]; _pendingViewer = nil;
    [self say:[_preview.refusal isEqual:@"unresolved"] ? CGXL(@"The image download has an unknown result. It is not repeated.") : CGXL(@"Wait until the image is ready.")];
}
- (void)imageViewerDidTapSave:(CGXImageViewerController *)v { if (v == _viewer) [self imageExportInfo:_viewerInfo destination:@"photos"]; }
- (void)imageViewerDidTapShare:(CGXImageViewerController *)v {
    if (v != _viewer) return;
    if (_viewerInfo[@"chart"]) { [CGXTheme presentActivityController:[[[UIActivityViewController alloc] initWithActivityItems:@[_viewerInfo[@"chart"]] applicationActivities:nil] autorelease] fromViewController:_viewer anchorView:nil]; return; }
    [self imageExportInfo:_viewerInfo destination:@"share"];
}
- (void)imageViewerDidFinish:(CGXImageViewerController *)v {
    if (v != _viewer) return; v.delegate = nil; [[_host interactionPresenter] dismissViewControllerAnimated:YES completion:nil];
    [_viewer release]; _viewer = nil; [_viewerInfo release]; _viewerInfo = nil;
}
- (void)imageExport:(UIButton *)b destination:(NSString *)dest { [self imageExportInfo:[self imageInfo:b] destination:dest]; }
- (BOOL)canExportImagesForRow:(NSDictionary *)r {
    return [self imagesAvailable] && [self realId:r[@"id"]] && [r[@"images"] count] > 0;
}
- (void)exportImagesForRow:(NSDictionary *)r destination:(NSString *)destination {
    if (![self canExportImagesForRow:r] || ![@[@"photos", @"share"] containsObject:destination]) return;
    NSString *cid = [_host interactionConversationId]; NSMutableArray *images = [NSMutableArray array], *titles = [NSMutableArray array];
    for (NSDictionary *image in r[@"images"]) if ([image[@"fileId"] isKindOfClass:NSString.class] && [image[@"fileId"] length]) {
        [images addObject:@{@"fileId":image[@"fileId"], @"messageId":r[@"id"], @"conversationId":cid}];
        [titles addObject:[NSString stringWithFormat:CGXL(@"Image %lu"), (unsigned long)images.count]];
    }
    if (images.count == 1) { [self imageExportInfo:images[0] destination:destination]; return; }
    if (!images.count) return;
    NSUInteger life = _life, generation = CGXOperationContextGeneration(_core);
    CGXShowActionSheet([self hud], CGXL(@"Choose image"), titles, nil, ^(NSInteger index, NSString *title) {
        (void)title; if (life != _life || generation != CGXOperationContextGeneration(_core) || index < 0 || (NSUInteger)index >= images.count) return;
        [self imageExportInfo:images[(NSUInteger)index] destination:destination];
    });
}
- (void)imageExportInfo:(NSDictionary *)info destination:(NSString *)dest {
    NSString *cid = info[@"conversationId"]; if (!info || ![cid isEqual:[_host interactionConversationId]]) return;
    // The validated preview asset: no second download (exportAsset revalidates it first).
    NSString *asset = [_preview assetForFile:info[@"fileId"] message:info[@"messageId"] conversation:cid];
    if (asset) { if ([_images exportAsset:asset key:info[@"fileId"] destination:dest]) { [self exportStarted:([dest isEqual:@"photos"] ? CGXL(@"Saving to Photos…") : CGXL(@"Preparing…")) destination:dest]; return; } }
    else if (CGXImagePreviewCanResolve() && !_images.busy && !_pendingExport) {
        // Not on this iPhone yet: the one download of the preview, then this export of its asset.
        _pendingExport = [@{@"info": info, @"destination": dest} copy]; // before the call: a synchronous reply already finds it
        if ([_preview showFile:info[@"fileId"] message:info[@"messageId"] conversation:cid]) {
            if (_pendingExport && !_preview.busy) [self previewChanged]; // nothing left to wait for
            else if (_pendingExport) [self exportStarted:CGXL(@"Downloading the image to this iPhone…") destination:dest];
            [_host interactionRender]; return;
        }
        [_pendingExport release]; _pendingExport = nil;
        NSString *why = _preview.refusal;
        [self say:[why isEqual:@"busy"] ? CGXL(@"Wait until the image is ready.") : [why isEqual:@"unresolved"] ? CGXL(@"The image download has an unknown result. It is not repeated.") : CGXL(@"The image could not be prepared for sharing.")]; return;
    }
    else if (_pendingExport) { [self say:CGXL(@"Wait until the image is ready.")]; return; }
    else if ([_images exportFile:info[@"fileId"] message:info[@"messageId"] conversation:cid destination:dest]) {
        [self exportStarted:(_images.busy && [_images.phase isEqual:@"downloading"] ? CGXL(@"Downloading the image to this iPhone…") : [dest isEqual:@"photos"] ? CGXL(@"Saving to Photos…") : CGXL(@"Preparing…")) destination:dest];
        return;
    }
    NSString *why = _images.refusal;
    [self say:[why isEqual:@"busy"] ? CGXL(@"Wait until the image is ready.") : [why isEqual:@"unresolved"] ? ([dest isEqual:@"photos"] ? CGXL(@"The photo may already be saved. It is not saved again; check Photos.") : CGXL(@"The image download has an unknown result. It is not repeated.")) : CGXL(@"The image could not be prepared for sharing.")];
}
// A long press on a generated image: the same actions as a picture in an answer (Open, Save
// to Photos, Share…), each through the image's validated asset; the press is acknowledged at once.
- (void)imageLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || ![g.view isKindOfClass:UIButton.class]) return;
    UIButton *b = (UIButton *)g.view; NSDictionary *info = [self imageInfo:b]; if (!info) return;
    [UIView animateWithDuration:.08 animations:^{ b.alpha = .6; } completion:^(BOOL done) { [UIView animateWithDuration:.15 animations:^{ b.alpha = 1; }]; }];
    NSUInteger life = _life, generation = CGXOperationContextGeneration(_core); NSMutableArray *titles = [NSMutableArray array];
    if (b.isEnabled && [b allTargets].count) [titles addObject:CGXL(@"Open")];
    [titles addObjectsFromArray:@[CGXL(@"Save to Photos"), CGXL(@"Share…")]];
    CGXShowActionSheet([self hud], nil, titles, nil, ^(NSInteger index, NSString *title) {
        if (life != _life || generation != CGXOperationContextGeneration(_core) || index < 0) return;
        if ([title isEqual:CGXL(@"Open")]) [self imagePreview:b];
        else [self imageExportInfo:info destination:[title isEqual:CGXL(@"Save to Photos")] ? @"photos" : @"share"];
    });
}
- (void)imageSave:(UIButton *)b { [self imageExport:b destination:@"photos"]; }
- (void)imageShare:(UIButton *)b { [self imageExport:b destination:@"share"]; }
// The preview's download finished: a Save/Send that waited for it exports the validated asset
// once; a failed or unknown download is reported, never repeated.
- (void)previewChanged {
    if (_pendingViewer && !_preview.busy) {
        NSDictionary *info = [[_pendingViewer retain] autorelease]; [_pendingViewer release]; _pendingViewer = nil;
        if ([_preview imageForFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]]) [self showViewerForInfo:info];
        else if (_preview.error) [self say:CGXOperationErrorText(_preview.error)];
    }
    NSDictionary *pending = [[_pendingExport retain] autorelease], *info = pending[@"info"];
    if (pending) {
        NSString *asset = [_preview assetForFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]];
        if (asset || !_preview.busy) { [_pendingExport release]; _pendingExport = nil; }
        if (asset && [info[@"conversationId"] isEqual:[_host interactionConversationId]]) {
            if (![_images exportAsset:asset key:info[@"fileId"] destination:pending[@"destination"]]) [self say:[_images.refusal isEqual:@"unresolved"] ? CGXL(@"The photo may already be saved. It is not saved again; check Photos.") : CGXL(@"The image could not be prepared for sharing.")];
        } else if (!asset && !_preview.busy) [self say:[[_preview stateForFile:info[@"fileId"] message:info[@"messageId"] conversation:info[@"conversationId"]] isEqual:@"unknown"] ? CGXL(@"The image download has an unknown result. It is not repeated.") : _preview.error ? CGXOperationErrorText(_preview.error) : CGXL(@"The image could not be prepared for sharing.")];
    }
    [_host interactionRender];
}
- (void)exportFinished {
    NSString *p = _images.phase;
    if (_images.busy || [p isEqual:@"idle"]) return;
    if ([p isEqual:@"saved"] && _viewer.isViewLoaded && _viewer.view.window) { [_viewer finishHUDWithText:CGXL(@"Saved to Photos.")]; return; }
    [_viewer hideHUD];
    if ([p isEqual:@"shared"]) { // one-use token → validated vault URLs → the system sheet (completed stays false)
        NSArray *urls = gExportResolver && _images.token ? gExportResolver(_images.token) : nil;
        if (!urls.count) { [self say:CGXL(@"The image could not be prepared for sharing.")]; return; }
        [CGXTheme presentActivityController:[[[UIActivityViewController alloc] initWithActivityItems:urls applicationActivities:nil] autorelease] fromViewController:(_viewer ?: [_host interactionPresenter]) anchorView:nil]; return;
    }
    if ([p isEqual:@"saved"]) { [CGXHUD showText:CGXL(@"Saved to Photos.") kind:CGXHUDDone inView:[self hud] seconds:0]; return; }
    if ([p isEqual:@"uncertain"]) { [self say:CGXL(@"The photo may already be saved. It is not saved again; check Photos.")]; return; }
    [self say:_images.error ? CGXOperationErrorText(_images.error) : CGXL(@"Photos did not confirm the save.")];
}

#pragma mark Playback (local, audio focus)

- (void)playback:(NSString *)op params:(NSDictionary *)p { if (![_playback perform:op parameters:p]) [self say:CGXL(@"Playback is not available.")]; }
- (void)playbackViewDidTapPlay:(CGXPlaybackView *)v {
    NSString *asset = [self assetForPlayer:v]; if (!asset) return;
    if (_streaming || ![_host interactionIdle]) { [self say:CGXL(@"Finish dictation before listening.")]; return; }
    if ([_playing isEqual:asset] && v.state == CGXPlaybackPaused) [self playback:@"playback.resume" params:@{}];
    else {
        // The saved file is revalidated for this owner first (G rebinds it after a deactivate); a late reply is dropped.
        NSUInteger life = _life; [_playing release]; _playing = [asset copy];
        if (![_gate revalidate:asset completion:^(NSDictionary *s, NSError *e) { (void)s; if (life != _life || !_host) return; if (e) { v.state = CGXPlaybackFailed; v.failureText = CGXOperationErrorText(e); return; } [self playback:@"playback.start" params:@{@"assetId": asset}]; }]) [self say:CGXL(@"Playback is not available.")];
    }
}
- (void)playbackViewDidTapPause:(CGXPlaybackView *)v { (void)v; [self playback:@"playback.pause" params:@{}]; }
- (void)playbackViewDidTapStop:(CGXPlaybackView *)v { (void)v; [self playback:@"playback.stop" params:@{}]; }
- (void)playbackViewDidTapRetry:(CGXPlaybackView *)v { (void)v; [self playback:@"playback.retry" params:@{}]; }
- (void)playbackView:(CGXPlaybackView *)v didChooseRate:(double)rate { (void)v; [self playback:@"playback.rate" params:@{@"rate": @(rate)}]; }
- (void)applyPlayback:(NSDictionary *)s {
    CGXPlaybackView *v = _players[_playing ?: @""]; if (!v || ![s isKindOfClass:NSDictionary.class]) return;
    if (![s[@"assetId"] isEqual:_playing]) { v.state = CGXPlaybackStopped; [_poll invalidate]; [_poll release]; _poll = nil; return; }
    NSString *st = s[@"state"]; v.state = [st isEqual:@"playing"] ? CGXPlaybackPlaying : [st isEqual:@"paused"] ? CGXPlaybackPaused : [st isEqual:@"stopped"] ? CGXPlaybackStopped : [st isEqual:@"failed"] ? CGXPlaybackFailed : CGXPlaybackIdle;
    v.position = [s[@"position"] doubleValue]; v.duration = [s[@"duration"] doubleValue]; v.rate = [s[@"rate"] doubleValue] ?: 1;
    BOOL playing = v.state == CGXPlaybackPlaying;
    if (playing && !_poll) _poll = [[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(pollPlayback) userInfo:nil repeats:YES] retain];
    else if (!playing) { [_poll invalidate]; [_poll release]; _poll = nil; }
}
- (void)pollPlayback { if (!_playback.busy) [_playback perform:@"playback.status" parameters:@{}]; } // local player state, no network
- (void)stopPlayback { [_poll invalidate]; [_poll release]; _poll = nil; if (_playing && CGXCanPerformOperation(_core, @"playback.stop")) [_playback perform:@"playback.stop" parameters:@{}]; CGXPlaybackView *v = _players[_playing ?: @""]; if (v) v.state = CGXPlaybackStopped; [_playing release]; _playing = nil; }

#pragma mark Model callbacks

- (void)chatModelDidChange:(id)m {
    if (!_host) return;
    if (m == _playback && !_playback.busy) { if (_playback.error) { CGXPlaybackView *v = _players[_playing ?: @""]; v.state = CGXPlaybackFailed; v.failureText = CGXOperationErrorText(_playback.error); } else [self applyPlayback:_playback.result]; }
    if (m == _images) [self exportFinished];
    if (m == _preview) [self previewChanged];
    if (m == _stream) [self streamChanged];
    if (m == _aux && !_aux.busy) [self auxFinished];
}

#pragma mark More menu: email, pending questions/approvals, analysis results, research

- (NSArray *)moreTitlesForRow:(NSDictionary *)r isLast:(BOOL)last {
    NSMutableArray *t = [NSMutableArray array];
    if ([r[@"id"] isEqual:@"tool-answer"]) { if ([_runPhase isEqual:@"uncertain"] && _runReconcile && CGXCanPerformOperation(_core, _runReconcile)) [t addObject:CGXL(@"Check result")]; return t; }
    if ([self canExportImagesForRow:r]) [t addObject:CGXL(@"Save image to Photos")];
    if (CGXCanPerformAllOperations(_core, @[@"emailDraft.set", @"emailDraft.prepare"]) && [r[@"text"] length]) [t addObject:CGXL(@"Create e-mail from answer…")];
    BOOL real = [self realId:r[@"id"]] && [_host interactionConversationId];
    if (last && ([self realId:r[@"pendingMessageId"]] || real) && (([r[@"pendingQuestions"] isEqual:@YES] && CGXCanPerformOperation(_core, @"compose.clarifications.get")) || ([r[@"pendingAction"] isEqual:@YES] && CGXCanPerformOperation(_core, @"tools.actionApproval.get")))) [t addObject:CGXL(@"Questions and actions")];
    NSDictionary *turn = real ? gToolTurns[r[@"id"]] : nil;
    if ([turn[@"operation"] isEqual:@"tools.dataAnalysis"] && CGXCanPerformOperation(_core, @"tools.dataAnalysis.result")) [t addObject:CGXL(@"Analysis results")];
    if ([turn[@"operation"] isEqual:@"tools.deepResearch"] && CGXCanPerformOperation(_core, @"tools.deepResearch.status")) [t addObject:CGXL(@"Research status")];
    return t;
}
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)r {
    if ([title isEqual:CGXL(@"Save image to Photos")]) { [self exportImagesForRow:r destination:@"photos"]; return YES; }
    if ([title isEqual:CGXL(@"Check result")]) { [self reconcileRun]; return YES; }
    if ([title isEqual:CGXL(@"Create e-mail from answer…")]) { [self openMail:r]; return YES; }
    if ([title isEqual:CGXL(@"Questions and actions")]) { [self openPending:r]; return YES; }
    if ([title isEqual:CGXL(@"Analysis results")]) { [_aux perform:@"tools.dataAnalysis.result" parameters:@{@"operationId": gToolTurns[r[@"id"]][@"operationId"]}]; return YES; }
    if ([title isEqual:CGXL(@"Research status")]) { [_aux perform:@"tools.deepResearch.status" parameters:@{@"operationId": gToolTurns[r[@"id"]][@"operationId"]}]; return YES; }
    return NO;
}
- (BOOL)runUncertain { return [_runPhase isEqual:@"uncertain"] && _runId && _runReconcile && CGXCanPerformOperation(_core, _runReconcile); }
- (void)reconcileRun { if (_runId && _runReconcile) [_aux perform:_runReconcile parameters:@{@"operationId": _runId}]; }
- (void)researchStatus { NSString *op = _runId; if (op) [_aux perform:@"tools.deepResearch.status" parameters:@{@"operationId": op}]; }
- (void)researchStop {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:CGXL(@"Ask the service to stop this research? Work already done may stay.") delegate:self cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:CGXL(@"Stop research") otherButtonTitles:nil] autorelease];
    s.tag = 71; [s showInView:[self hud]];
}
- (void)actionSheet:(UIActionSheet *)s clickedButtonAtIndex:(NSInteger)i {
    if (s.tag == 71 && i == s.destructiveButtonIndex && _runId) {
        NSString *key = [@"research-stop:" stringByAppendingString:_runId];
        if (CGXIntentIsUnresolved(key)) { [self say:CGXL(@"The stop request has an unknown result. It is not sent again.")]; return; }
        NSUInteger life = _life;
        [_core perform:@"tools.deepResearch.cancel" parameters:@{@"operationId": CGXNewOperationID(), @"taskOperationId": _runId} event:nil completion:^(NSDictionary *r, NSError *e) {
            if (e && ![e.userInfo[@"dispatch"] isEqual:@"none"]) CGXMarkIntentUnresolved(key);
            if (life != _life || !_host) return;
            if (e) { [self say:CGXOperationErrorText(e)]; return; }
            [self say:[r[@"stopRequested"] isEqual:@YES] ? CGXL(@"The service accepted the stop request. It may take a moment to stop.") : CGXL(@"The research has already finished.")];
        }];
    } else if (s.tag == 72 && i == s.destructiveButtonIndex) [self respondApproval:@"allow"];
}
- (void)auxFinished {
    NSString *op = _aux.operation; NSDictionary *r = _aux.result;
    if (_aux.error) { [self say:CGXOperationErrorText(_aux.error)]; return; }
    if ([op isEqual:@"tools.operation.reconcile"] || [op isEqual:@"projects.reconcileChat"] || [op isEqual:_runReconcile]) {
        // Workspace integration and preference receipts include confirmed and resourceId; conversation mutations include conversationId.
        BOOL found = [r[@"state"] isEqual:@"completed"] && (r[@"confirmed"] == nil || [r[@"confirmed"] isEqual:@YES]);
        if (found) { NSString *cid = [r[@"conversationId"] isKindOfClass:NSString.class] ? r[@"conversationId"] : r[@"resourceId"]; [self clearRun]; if ([cid isKindOfClass:NSString.class] && ![cid isEqual:[_host interactionConversationId]]) [_host chatOpenConversation:cid]; else [_host interactionReload]; [self say:CGXL(@"The answer was found in the chat.")]; }
        else [self say:CGXL(@"The result is still unknown. Nothing was sent again.")];
        return;
    }
    if ([op isEqual:@"tools.deepResearch.status"]) {
        NSString *s = [r[@"status"] isEqual:@"complete"] ? CGXL(@"Research finished. Open the chat to read the report.") : [r[@"status"] isEqual:@"running"] ? [NSString stringWithFormat:CGXL(@"Still running. You can check again in %@ s."), r[@"nextPollAfterSeconds"]] : [r[@"status"] isEqual:@"failed"] ? CGXL(@"The research failed on the service.") : CGXL(@"The status is not available.");
        [self say:s]; if ([r[@"status"] isEqual:@"complete"]) { NSString *cid = [[_runResult[@"conversationId"] retain] autorelease]; [self clearRun]; if ([cid isKindOfClass:NSString.class] && ![cid isEqual:[_host interactionConversationId]]) [_host chatOpenConversation:cid]; else [_host interactionReload]; } return;
    }
    if ([op isEqual:@"tools.dataAnalysis.result"]) { [self showAnalysis:r]; return; }
    if ([op isEqual:@"compose.clarifications.get"]) { [_pendingClarify release]; _pendingClarify = [r copy]; [self pendingStep]; return; }
    if ([op isEqual:@"tools.actionApproval.get"]) { [_pendingApproval release]; _pendingApproval = [r copy]; [self showPending]; return; }
}

#pragma mark Analysis results (visible executions only; no hidden reasoning)

static NSString *CGXRunStateText(id state) {
    if ([state isEqual:@"completed"]) return CGXL(@"Done");
    if ([state isEqual:@"error"]) return CGXL(@"Ended with an error");
    if ([state isEqual:@"running"]) return CGXL(@"The code is running");
    if ([state isEqual:@"paused"]) return CGXL(@"The run was stopped");
    return [state isKindOfClass:NSString.class] ? state : @"";
}

- (void)showAnalysis:(NSDictionary *)r {
    NSMutableArray *views = [NSMutableArray array];
    CGXTaskPartView *head = [[[CGXTaskPartView alloc] initWithGlyph:@"chart" tile:CGXTileGreen] autorelease]; head.title = CGXL(@"Analysis results"); head.progress = -1;
    head.subtitle = ![r[@"observed"] boolValue] ? CGXL(@"No calculation was observed in this answer. The answer text is all there is.") : [NSString stringWithFormat:CGXL(@"%lu runs · %@"), (unsigned long)[r[@"executions"] count], CGXRunStateText(r[@"state"])];
    [views addObject:head];
    NSUInteger n = 0;
    for (NSDictionary *x in r[@"executions"]) {
        n++; CGXCodeBlockView *code = [[[CGXCodeBlockView alloc] initWithCode:x[@"code"] ?: @"" language:@"python"] autorelease]; code.copyEnabled = YES; [views addObject:code];
        NSMutableArray *rows = [NSMutableArray array];
        for (NSDictionary *o in x[@"output"]) [rows addObject:[CGXTaskRow paramWithKey:o[@"kind"] value:o[@"text"]]];
        CGXTaskPartView *out = [[[CGXTaskPartView alloc] initWithGlyph:@"text" tile:([x[@"status"] isEqual:@"error"] ? CGXTileRed : CGXTileGray)] autorelease];
        out.title = [NSString stringWithFormat:CGXL(@"Run %lu"), (unsigned long)n]; out.subtitle = CGXRunStateText(x[@"status"]); out.rows = rows; out.progress = -1; [views addObject:out];
        // Static chart fallback: the validated PNG, whole and titled, opens in the viewer; without a
        // readable picture the title and the reason stay as text (the run's output is above it).
        for (NSDictionary *v in x[@"visualizations"]) {
            NSString *title = [v[@"title"] isKindOfClass:NSString.class] && [v[@"title"] length] ? v[@"title"] : [v[@"type"] isEqual:@"chart"] ? CGXL(@"Chart") : CGXL(@"Image");
            BOOL inline_ = [v[@"available"] boolValue] && [v[@"data"] isKindOfClass:NSString.class];
            NSData *png = inline_ ? DecodeEncodedImage(v[@"data"]) : nil; UIImage *picture = png ? [UIImage imageWithData:png] : nil;
            if (picture) {
                CGXImagePartView *img = [[[CGXImagePartView alloc] initWithFrame:CGRectMake(0, 0, 280, 280)] autorelease]; img.actionsEnabled = NO;
                img.fitsImage = YES; img.image = picture; img.caption = title; img.previewState = CGXImagePreviewShown; img.viewerAvailable = YES;
                [img.artButton addTarget:self action:@selector(openChart:) forControlEvents:UIControlEventTouchUpInside];
                [views addObject:img]; continue;
            }
            CGXTaskPartView *note = [[[CGXTaskPartView alloc] initWithGlyph:@"chart" tile:CGXTileGray] autorelease]; note.title = title; note.progress = -1;
            note.subtitle = inline_ ? CGXL(@"The chart's picture could not be read.") : [x[@"images"] count] ? CGXL(@"Its picture is shown in the answer.") : [v[@"artifactId"] isKindOfClass:NSString.class] ? CGXL(@"The chart's picture stays in the account; it is not downloaded here.") : CGXL(@"Only the chart's description is available; the picture is not shown here.");
            [views addObject:note];
        }
    }
    CGXConversationPartsController *page = [[[CGXConversationPartsController alloc] init] autorelease]; page.title = CGXL(@"Analysis results"); [page setViews:views];
    [[_host interactionPresenter].navigationController pushViewController:page animated:YES];
}

// A chart picture from the results page: the viewer with Share (the system sheet can also save it).
- (void)openChart:(UIButton *)b {
    UIView *v = b; while (v && ![v isKindOfClass:CGXImagePartView.class]) v = v.superview;
    CGXImagePartView *part = (CGXImagePartView *)v; if (!part.image || _viewer || !_host) return;
    [_viewerInfo release]; _viewerInfo = [@{@"chart": part.image} retain];
    _viewer = [[CGXImageViewerController alloc] initWithImage:part.image caption:part.caption ?: CGXL(@"Chart")]; _viewer.delegate = self;
    _viewer.saveAvailable = NO; _viewer.shareAvailable = YES; _viewer.editAvailable = NO; _viewer.returnFocusView = part;
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:_viewer] autorelease];
    [[_host interactionPresenter] presentViewController:nav animated:YES completion:nil];
}

#pragma mark Pending clarifications and action approvals

- (void)openPendingInline:(NSDictionary *)r {
    if (_inlineClarify && [_inlineClarifyId isEqual:r[@"id"]]) return;
    [self openPending:r]; _pendingInline = YES;
}
- (UIView *)pendingViewForRow:(NSDictionary *)r measuring:(BOOL)measuring {
    if (!_inlineClarify || ![_inlineClarifyId isEqual:r[@"id"]] || _inlineClarify.answered) return nil;
    return measuring ? [[[CGXPendingHeightView alloc] initWithSource:_inlineClarify] autorelease] : _inlineClarify;
}
- (NSUInteger)pendingRevisionForMessageId:(NSString *)messageId { return [_inlineClarifyId isEqual:messageId] ? _pendingRevision : 0; }
- (void)dropInlineClarify { _inlineClarify.delegate = nil; [_inlineClarify release]; _inlineClarify = nil; [_inlineClarifyId release]; _inlineClarifyId = nil; _pendingRevision++; }
- (void)openPending:(NSDictionary *)r {
    _pendingInline = NO;
    [_pendingRow release]; _pendingRow = [r copy]; [_pendingClarify release]; _pendingClarify = nil; [_pendingApproval release]; _pendingApproval = nil;
    NSDictionary *p = @{@"conversationId": [_host interactionConversationId], @"messageId": r[@"pendingMessageId"] ?: r[@"id"]};
    if ([r[@"pendingQuestions"] isEqual:@YES] && CGXCanPerformOperation(_core, @"compose.clarifications.get")) [_aux perform:@"compose.clarifications.get" parameters:p];
    else [self pendingStep];
}
- (void)pendingStep { // then the approval read (sequential, one Core call at a time)
    if ([_pendingRow[@"pendingAction"] isEqual:@YES] && CGXCanPerformOperation(_core, @"tools.actionApproval.get") && _pendingRow) [_aux perform:@"tools.actionApproval.get" parameters:@{@"conversationId": [_host interactionConversationId], @"messageId": _pendingRow[@"pendingMessageId"] ?: _pendingRow[@"id"]}];
    else [self showPending];
}
- (void)showPending {
    NSMutableArray *views = [NSMutableArray array]; NSArray *qs = _pendingClarify[@"questions"]; NSDictionary *ap = _pendingApproval;
    BOOL answer = CGXCanPerformOperation(_core, @"compose.clarifications.respond") && [_pendingClarify[@"challengeId"] isKindOfClass:NSString.class];
    if (qs.count && answer) {
        CGXClarifyPartView *c = [[[CGXClarifyPartView alloc] initWithFrame:CGRectMake(0, 0, 300, 200)] autorelease]; NSMutableArray *qq = [NSMutableArray array];
        for (NSDictionary *q in qs) { NSMutableArray *o = [NSMutableArray array]; for (NSDictionary *x in q[@"options"]) [o addObject:x[@"label"]]; CGXClarifyQuestion *cq = [CGXClarifyQuestion questionWithText:q[@"question"] options:o multiple:[q[@"multiple"] boolValue]]; cq.requiresAnswer = ![q[@"allowSkip"] boolValue]; cq.ownAnswerHidden = ![q[@"allowFreeText"] boolValue]; [qq addObject:cq]; }
        c.questions = qq; c.delegate = (id)self; [views addObject:c];
    } else if (qs.count) {
        for (NSDictionary *q in qs) { CGXTaskPartView *t = [[[CGXTaskPartView alloc] initWithGlyph:@"text" tile:CGXTileBlue] autorelease]; t.title = q[@"question"]; t.progress = -1; NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *x in q[@"options"]) [rows addObject:[CGXTaskRow stepWithText:x[@"label"] lamp:CGXLampOff]]; t.rows = rows; t.subtitle = CGXL(@"Answering from ChatGPT X is not enabled yet; answer in the web version."); [views addObject:t]; }
    }
    if ([ap[@"challengeId"] isKindOfClass:NSString.class] || [ap[@"title"] length]) {
        CGXTaskPartView *t = [[[CGXTaskPartView alloc] initWithGlyph:@"shield" tile:CGXTilePurple] autorelease]; t.title = ap[@"title"]; t.subtitle = ap[@"description"]; t.progress = -1;
        t.rows = @[[CGXTaskRow paramWithKey:CGXL(@"Recipient") value:ap[@"recipient"] ?: @""]];
        if (CGXCanPerformOperation(_core, @"tools.actionApproval.respond") && [ap[@"challengeId"] isKindOfClass:NSString.class]) {
            NSMutableArray *pills = [NSMutableArray array];
            if ([ap[@"canAllow"] boolValue]) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXL(@"Allow")]; [b addTarget:self action:@selector(approvalAllow) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.approval.allow"; [pills addObject:b]; }
            if ([ap[@"canDeny"] boolValue]) { CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStylePillRed title:CGXL(@"Deny")]; [b addTarget:self action:@selector(approvalDeny) forControlEvents:UIControlEventTouchUpInside]; [b sizeToFit]; b.accessibilityIdentifier = @"chat.approval.deny"; [pills addObject:b]; }
            t.footerButtons = pills;
        } else t.subtitle = [NSString stringWithFormat:@"%@ %@", ap[@"description"] ?: @"", CGXL(@"Answering from ChatGPT X is not enabled yet; answer in the web version.")];
        [views addObject:t];
    }
    if (!views.count) { [self say:CGXL(@"This answer does not wait for questions or actions.")]; return; }
    // Asked from the answer itself and only questions to answer: they stay in the answer.
    if (_pendingInline && views.count == 1 && [views[0] isKindOfClass:CGXClarifyPartView.class] && [_pendingRow[@"id"] isKindOfClass:NSString.class]) {
        [self dropInlineClarify]; _inlineClarify = [views[0] retain]; _inlineClarifyId = [_pendingRow[@"id"] copy]; _inlineClarify.accessibilityIdentifier = @"chat.pending.questions";
        [_host interactionRender]; return;
    }
    [_page release]; _page = [[CGXConversationPartsController alloc] init]; _page.title = CGXL(@"Questions and actions"); [_page setViews:views];
    for (UIView *v in views) if ([v isKindOfClass:CGXPartView.class] && ![v isKindOfClass:CGXClarifyPartView.class]) ((CGXPartView *)v).delegate = (id)_page;
    [[_host interactionPresenter].navigationController pushViewController:_page animated:YES];
}
- (void)clarifyPart:(CGXClarifyPartView *)part didFinishWithSelections:(NSArray *)sel {
    NSArray *qs = _pendingClarify[@"questions"]; NSMutableArray *answers = [NSMutableArray array];
    for (NSUInteger i = 0; i < qs.count && i < sel.count; i++) {
        NSArray *idx = sel[i][@"options"]; NSArray *opts = qs[i][@"options"]; NSString *own = sel[i][@"text"];
        NSMutableArray *labels = [NSMutableArray array]; for (NSNumber *n in idx) if (n.unsignedIntegerValue < opts.count && labels.count < ([qs[i][@"multiple"] boolValue] ? 20u : 1u)) [labels addObject:opts[n.unsignedIntegerValue][@"label"]];
        [answers addObject:@{@"questionId": qs[i][@"id"], @"selectedOptions": labels, @"freeText": own.length ? own : (id)NSNull.null}];
    }
    if (part == _inlineClarify) { [[part retain] autorelease]; [self dropInlineClarify]; [_host interactionRender]; } else [self.class popPage:_page];
    NSString *ch = _pendingClarify[@"challengeId"];
    [self run:@"compose.clarifications.respond" parameters:@{@"challengeId": ch, @"answers": answers} prompt:nil intent:[@"clarify:" stringByAppendingString:ch]];
}
- (void)partViewDidChangeHeight:(CGXPartView *)p { if (p == _inlineClarify) { _pendingRevision++; [_host interactionRender]; return; } [_page.view setNeedsLayout]; }
+ (void)popPage:(UIViewController *)page { UINavigationController *n = page.navigationController; if (n.topViewController == page) [n popViewControllerAnimated:YES]; }
- (void)approvalAllow {
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:[NSString stringWithFormat:CGXL(@"Allow this action once? %@"), _pendingApproval[@"title"] ?: @""] delegate:self cancelButtonTitle:CGXL(@"Cancel") destructiveButtonTitle:CGXL(@"Allow once") otherButtonTitles:nil] autorelease];
    s.tag = 72; [s showInView:[self hud]];
}
- (void)approvalDeny { [self respondApproval:@"deny"]; }
- (void)respondApproval:(NSString *)action {
    NSString *ch = _pendingApproval[@"challengeId"]; if (![ch isKindOfClass:NSString.class]) return; [self.class popPage:_page];
    [self run:@"tools.actionApproval.respond" parameters:@{@"challengeId": ch, @"action": action} prompt:nil intent:[@"approval:" stringByAppendingString:ch]];
}

#pragma mark E-mail draft (local; Mail opens the prepared mailto, nothing is sent here)

- (void)openMail:(NSDictionary *)r {
    NSString *mid = r[@"id"] ?: @"answer"; NSString *draftId = _mailIds[mid]; BOOL existing = draftId != nil;
    if (!draftId) { draftId = CGXNewOperationID(); _mailIds[mid] = draftId; }
    [_mailId release]; _mailId = [draftId copy];
    [_mail release]; _mail = [[CGXFormViewController alloc] init]; _mail.title = CGXL(@"E-mail"); _mail.delegate = self;
    [self renderMail:@{@"to": @[], @"cc": @[], @"bcc": @[], @"subject": @"", @"body": [CGXMarkdownView readableTextFromMarkdown:CGXContentStripMemoryCitations(r[@"text"] ?: @"")]}];
    [[_host interactionPresenter].navigationController pushViewController:_mail animated:YES];
    if (existing && CGXCanPerformOperation(_core, @"emailDraft.get")) [_core perform:@"emailDraft.get" parameters:@{@"id": draftId} event:nil completion:^(NSDictionary *d, NSError *e) { if (!e && [d[@"id"] isEqual:_mailId]) [self renderMail:d]; }];
}
- (CGXFormRow *)mailField:(NSString *)key title:(NSString *)t text:(NSString *)v long:(BOOL)l { CGXFormRow *r = [CGXFormRow rowWithKind:(l ? CGXFormRowLongText : CGXFormRowText) title:t]; r.text = v; r.placeholder = t; r.userInfo = key; r.identifier = [@"chat.mail." stringByAppendingString:key]; r.maxLength = l ? 32000 : 1000; return r; }
- (void)renderMail:(NSDictionary *)d {
    NSString *(^join)(id) = ^NSString *(id a) { return [a isKindOfClass:NSArray.class] ? [a componentsJoinedByString:@", "] : @""; };
    CGXFormSection *h = [CGXFormSection sectionWithTitle:nil rows:@[[self mailField:@"to" title:CGXL(@"To") text:join(d[@"to"]) long:NO], [self mailField:@"cc" title:CGXL(@"Cc") text:join(d[@"cc"]) long:NO], [self mailField:@"bcc" title:CGXL(@"Bcc") text:join(d[@"bcc"]) long:NO], [self mailField:@"subject" title:CGXL(@"Subject") text:d[@"subject"] long:NO]]];
    CGXFormSection *b = [CGXFormSection sectionWithTitle:CGXL(@"Text") rows:@[[self mailField:@"body" title:CGXL(@"Text") text:d[@"body"] long:YES]]];
    CGXFormRow *open = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Open in Mail")]; open.userInfo = @"open"; open.identifier = @"chat.mail.open";
    CGXFormSection *a = [CGXFormSection sectionWithTitle:nil rows:@[open]]; a.footer = CGXL(@"ChatGPT X only prepares the letter. Mail opens it; you check and send it there.");
    _mail.sections = @[h, b, a];
}
- (NSDictionary *)mailDraft {
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:_mailId, @"id", @"", @"sender", nil];
    NSArray *(^split)(NSString *) = ^NSArray *(NSString *s) { NSMutableArray *a = [NSMutableArray array]; for (NSString *x in [s ?: @"" componentsSeparatedByString:@","]) { NSString *t = [x stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if (t.length) [a addObject:t]; } return a; };
    for (CGXFormSection *s in _mail.sections) for (CGXFormRow *r in s.rows) { NSString *k = r.userInfo; if (![k isKindOfClass:NSString.class]) continue;
        if ([@[@"to", @"cc", @"bcc"] containsObject:k]) d[k] = split(r.text); else if ([@[@"subject", @"body"] containsObject:k]) d[k] = r.text ?: @""; }
    return d;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (f != _mail || ![row.userInfo isEqual:@"open"]) return; [f endEditing];
    NSString *mid = [[_mailId copy] autorelease];
    NSUInteger life = _life;
    [_core perform:@"emailDraft.set" parameters:[self mailDraft] event:nil completion:^(NSDictionary *d, NSError *e) {
        if (life != _life || !_host) return;
        if (e) { [self say:CGXOperationErrorText(e)]; return; } (void)d;
        [_core perform:@"emailDraft.prepare" parameters:@{@"id": mid} event:nil completion:^(NSDictionary *r, NSError *x) {
            if (life != _life || !_host) return; // no Mail handoff after background/teardown
            NSURL *u = [r[@"url"] isKindOfClass:NSString.class] ? [NSURL URLWithString:r[@"url"]] : nil;
            if (x || ![u.scheme.lowercaseString isEqual:@"mailto"] || ![r[@"sent"] isEqual:@NO]) { [self say:x ? CGXOperationErrorText(x) : CGXL(@"The letter could not be prepared.")]; return; }
            if (![UIApplication.sharedApplication canOpenURL:u] || ![UIApplication.sharedApplication openURL:u]) { [self say:CGXL(@"Mail is not set up on this iPhone.")]; return; }
            [self say:CGXL(@"Mail opened with the letter. It is sent only from Mail.")];
        }];
    }];
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row { (void)f; (void)row; }

#pragma mark Code copy, links, full-screen editor

- (BOOL)shouldKitCopyCode:(CGXCodeBlockView *)v row:(NSDictionary *)r {
    if (!CGXCanPerformOperation(_core, @"content.copyCode") || v.blockIndex < 0 || ![r[@"id"] isKindOfClass:NSString.class] || [r[@"id"] length] > 128 || ![r[@"text"] length]) return YES;
    NSString *code = v.code; UIView *hud = [self hud];
    [_core perform:@"content.copyCode" parameters:@{@"messageId": r[@"id"], @"markdown": r[@"text"], @"codeBlockIndex": @(v.blockIndex)} event:nil completion:^(NSDictionary *x, NSError *e) {
        NSString *t = [x[@"text"] isKindOfClass:NSString.class] ? x[@"text"] : nil;
        NSString *(^norm)(NSString *) = ^NSString *(NSString *s) { return [[s stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"] stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet]; };
        // The API counts blocks itself: if it names a different block, copy what the user tapped.
        [UIPasteboard generalPasteboard].string = (!e && t && [norm(t) isEqual:norm(code)]) ? t : code;
        [CGXHUD showText:CGXL(@"Code block copied.") kind:CGXHUDDone inView:hud seconds:0];
    }];
    return NO;
}
- (BOOL)handleLink:(NSURL *)url {
    NSString *share = CGXShareIDFromURL(url);
    if (share && CGXSharedConversationAvailable(_core)) { [[_host interactionPresenter].navigationController pushViewController:CGXCreateSharedConversation(_core, share) animated:YES]; return YES; }
    if (CGXIsChatRoute(url)) { id<CGXChatNavigator> nav = [_host interactionNavigator]; return CGXHandleChatRoute(_core, url, nav, ^{ [nav chatShowHome]; }); } // home: back to this chat, draft kept
    return NO;
}
- (BOOL)openEditorFromText:(NSString *)text {
    // The chat's own draft identity, reserved or not: composer.editor.* is local state keyed by it (7G), so
    // editing never needs messages.newDraft (a network model check) first. messages.newDraft reserves the same ID.
    NSString *draft = [_host interactionDraftRequest][@"draftId"];
    if (![draft isKindOfClass:NSString.class] || !CGXCanPerformAllOperations(_core, @[@"composer.editor.set", @"composer.editor.get"])) return NO;
    CGXComposerView *c = [_host interactionComposer]; NSRange sel = c.textView.selectedRange; NSString *t = text ?: @"";
    if (sel.location == NSNotFound || NSMaxRange(sel) > t.length) sel = NSMakeRange(t.length, 0);
    [_editor invalidate]; [_editor release];
    _editor = [[CGXComposerEditorBinding alloc] initWithCore:_core draftId:draft conversationId:[_host interactionConversationId] text:t selection:sel];
    CGXComposerEditorBinding *binding = _editor; // retained by the block: the completion checks this exact binding
    __block CGXChatTextEditorController *editor = nil;
    editor = [[[CGXChatTextEditorController alloc] initWithTitle:CGXL(@"Message") text:t completion:^(NSString *done) {
        // A different draft, chat or owner by now (or background/teardown), or the field's text changed while
        // the editor was open: nothing is applied or stored.
        if (!_host || binding != _editor) return;
        if (![([_host interactionComposer].text ?: @"") isEqualToString:t]) { [binding invalidate]; return; }
        if (![binding finishText:(done ?: t) selection:editor.selection currentDraft:[_host interactionDraftRequest][@"draftId"] currentConversation:[_host interactionConversationId]]) return;
        if (done) { NSRange r = editor.selection; [_host interactionSetDraftText:done]; if (NSMaxRange(r) <= [_host interactionComposer].textView.text.length) [_host interactionComposer].textView.selectedRange = r; }
    }] autorelease];
    editor.selection = sel;
    [binding openRestoring:^(NSRange r) { editor.selection = r; }];
    [CGXTheme presentFormSheet:[[[UINavigationController alloc] initWithRootViewController:editor] autorelease] fromViewController:[_host interactionPresenter] animated:YES completion:nil];
    return YES;
}

#pragma mark Streaming dictation (only when dictation.streaming is live_verified)

- (BOOL)streamingAvailable { return [CGXOperationTier(@"dictation.streaming") isEqual:@"live_verified"] && CGXCanPerformOperation(_core, @"dictation.stream.start"); }
- (void)startStreaming {
    if (_streaming || ![self streamingAvailable]) return;
    [self stopPlayback]; // one audio owner: the player stops before the microphone opens
    [_streamId release]; _streamId = [CGXNewOperationID() copy]; _streaming = YES;
    CGXComposerView *c = [_host interactionComposer]; c.dictating = YES; c.dictationView.state = CGXDictationRecording; c.dictationView.liveText = @""; c.dictationView.cancelAvailable = YES;
    if (![_stream perform:@"dictation.stream.start" parameters:@{@"recordingId": _streamId, @"language": NSNull.null, @"visible": @YES}]) { _streaming = NO; c.dictating = NO; }
    [_host interactionRender];
}
- (void)stopStreaming { NSUInteger life = _life; if (_streaming && _streamId) [_core perform:@"dictation.stream.stop" parameters:@{@"recordingId": _streamId} event:nil completion:^(NSDictionary *r, NSError *e) { (void)r; if (e && life == _life && _host) [self say:CGXOperationErrorText(e)]; }]; [_host interactionComposer].dictationView.state = CGXDictationRecognising; }
- (void)cancelStreaming {
    if (!_streaming) return; NSString *rid = [[_streamId copy] autorelease]; _streaming = NO; [_stream cancel];
    if (rid) [_core perform:@"dictation.stream.cancel" parameters:@{@"recordingId": rid} event:nil completion:^(NSDictionary *r, NSError *e) { (void)r; (void)e; }];
    [_host interactionComposer].dictating = NO; [_host interactionRender];
}
- (void)streamChanged {
    NSDictionary *t = [_stream.lastEvent[@"payload"] isKindOfClass:NSDictionary.class] ? _stream.lastEvent[@"payload"] : nil; CGXComposerView *c = [_host interactionComposer];
    if (_stream.busy) { if (t && [t[@"recordingId"] isEqual:_streamId]) c.dictationView.liveText = t[@"visible"] ? t[@"text"] : nil; return; }
    if (!_streaming) return; _streaming = NO;
    NSDictionary *f = _stream.result; NSString *text = [f[@"text"] isKindOfClass:NSString.class] ? f[@"text"] : nil;
    if (!_stream.error && [f[@"state"] isEqual:@"completed"] && [f[@"final"] isEqual:@YES] && text.length) {
        NSString *cur = c.text ?: @""; NSRange r = c.textView.selectedRange; if (r.location == NSNotFound || NSMaxRange(r) > cur.length) r = NSMakeRange(cur.length, 0);
        c.dictating = NO; [_host interactionSetDraftText:[cur stringByReplacingCharactersInRange:r withString:text]];
        [self say:CGXL(@"Text inserted into the message field. Send it from the chat when you are ready.")];
    } else {
        c.dictationView.state = CGXDictationFailed; c.dictationView.failureText = _stream.error ? CGXOperationErrorText(_stream.error) : CGXL(@"Nothing was recognised. No text was inserted.");
        c.dictationView.doneButton.enabled = NO;
    }
    [_host interactionRender];
}

#pragma mark Lifecycle

- (void)prepareForBackground {
    // Background cancels local and remote work: a running generation becomes uncertain,
    // streaming stops, polling ends, and the composition's G suspend DISCARDS the player (resetAudio):
    // every playing or paused part shows Stopped and the next Play is a new validated playback.start.
    // Every late callback of the old life is dropped (images, editor, Mail, research stop).
    _life++;
    [_pendingViewer release]; _pendingViewer = nil;
    if (_viewer) { _viewer.delegate = nil; [[_host interactionPresenter] dismissViewControllerAnimated:NO completion:nil]; [_viewer release]; _viewer = nil; }
    [_viewerInfo release]; _viewerInfo = nil;
    [_images invalidate]; [_preview invalidate]; [_editor invalidate]; [_gate invalidate]; // a delayed download/export/preview, status or editor completion of the old life is dropped
    [_pendingExport release]; _pendingExport = nil; // a waiting Save/Send never starts after background
    [self stop]; [self cancelStreaming]; [_poll invalidate]; [_poll release]; _poll = nil;
    [_export cancel]; [_aux cancel]; [_playback cancel];
    for (CGXPlaybackView *v in _players.allValues) if (v.state == CGXPlaybackPlaying || v.state == CGXPlaybackPaused) v.state = CGXPlaybackStopped;
    [_playing release]; _playing = nil; // no resume against a discarded player
}
- (void)detach { [self prepareForBackground]; _runEpoch++; _host = nil; [_sendFinished release]; _sendFinished = nil; _images.delegate = nil; _preview.delegate = nil; for (CGXScopedOperation *c in @[_playback, _export, _stream, _aux]) c.delegate = nil; }
#ifdef CGX_CHAT_ACCEPTANCE
- (NSDictionary *)playbackViewsForFixture { return [[_players copy] autorelease]; }
#endif
- (NSUInteger)playersInWindow { NSUInteger n = 0; for (CGXPlaybackView *v in _players.allValues) if (v.window) n++; return n; }
- (NSDictionary *)diagnostics { return @{@"toolMode": _toolMode ?: @"", @"sendMode": _sendMode[@"operation"] ?: @"", @"run": _runPhase ?: @"", @"runOperation": _runOp ?: @"", @"streaming": @(_streaming), @"players": @(_players.count), @"playersInWindow": @([self playersInWindow]), @"project": @(_projectId != nil), @"imagePreview": [_preview diagnostics] ?: @{}}; }
- (void)dealloc {
    _runEpoch++; _life++; [_pendingViewer release]; [_viewerInfo release]; _viewer.delegate=nil; [_viewer release]; _images.delegate = nil; [_images invalidate]; [_images release]; _preview.delegate = nil; [_preview invalidate]; [_preview release]; [_pendingExport release]; [_editor invalidate]; [_editor release]; [_gate invalidate]; [_gate release]; [_runTask cancel]; [_runTask release]; [_poll invalidate]; [_poll release];
    for (CGXScopedOperation *c in @[_playback, _export, _stream, _aux]) { c.delegate = nil; [c cancel]; }
    for (CGXPlaybackView *v in _players.allValues) v.delegate = nil;
    [_playback release]; [_export release]; [_stream release]; [_aux release]; [_core release]; [_toolMode release]; [_projectId release]; [_project release];
    [_runOp release]; [_runId release]; [_runPrompt release]; [_runText release]; [_runPhase release]; [_runStatus release]; [_runIntent release]; [_runResult release]; [_runError release];
    [_runReconcile release]; [_runTitle release]; [_sendMode release]; [_sendFinished release];
    [_imageAssets release]; [_players release]; [_playing release]; [_streamId release]; [_pendingRow release]; [_pendingClarify release]; [_pendingApproval release]; _inlineClarify.delegate = nil; [_inlineClarify release]; [_inlineClarifyId release]; [_page release]; [_mailId release]; [_mail release]; [_mailIds release];
    [super dealloc];
}
@end
