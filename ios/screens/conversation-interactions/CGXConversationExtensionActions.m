#import "../common/CGXOperationAccess.h"
#import "../../core/CGXContent.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXRequestOutcome.h"
#import "CGXConversationExtensionActions.h"
#import "../composer/CGXComposerCatalogController.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXPlaybackView.h"
#import "CGXAnswerCardView.h"
#import "CGXHUD.h"
@interface CGXConversationExtensionActions () <CGXChatModelDelegate, CGXReadAloudBarDelegate> {
    CGXReadAloudBar *_bar; CGXAPICore *_core; id<CGXConversationInteractionHost> _host; CGXScopedOperation *_call;
    NSString *_message, *_asset; NSDictionary *_audio; NSError *_failure; NSTimer *_timer; NSUInteger _life; BOOL _resync;
}
@end
// Read aloud failures with their own advice: a too-long answer is not retried (it would fail again).
static NSString *ReadAloudErrorText(NSError *e) {
    NSString *code = e.userInfo[@"code"];
    if ([code isEqual:@"size_limit"]) return CGXL(@"This answer is too long to read aloud (over 3 minutes).");
    if ([code isEqual:@"timeout"]) return CGXL(@"The voice took too long to prepare. Try again later.");
    return CGXOperationErrorText(e);
}
static BOOL gPlaybackHold;
static NSString *const kComposerCatalogActionPrefix = @"composer-catalog:";
void CGXSetReadAloudPlaybackHold(BOOL hold) { gPlaybackHold = hold; }
// Posted by the playback device after a lock-screen/headset play or pause (CGXMediaPlaybackDidChangeNotification).
static NSString *const kPlaybackChanged = @"CGXMediaPlaybackDidChangeNotification";
@implementation CGXConversationExtensionActions
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host {
    if ((self = [super init])) { _core = [core retain]; _host = host; _call = [[CGXScopedOperation alloc] initWithCore:core]; _call.delegate = self; _bar = [[CGXReadAloudBar alloc] initWithFrame:CGRectZero]; _bar.delegate = self; [_bar setPresented:NO animated:NO];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(playbackChanged:) name:kPlaybackChanged object:nil]; } return self;
}
- (void)say:(NSString *)text { UIViewController *p = [_host interactionPresenter]; CGXSay(p.view.window ?: p.view, text); }
// A finished action ("Copied"): the check HUD, as every other copy in the app.
- (void)sayDone:(NSString *)text { UIViewController *p = [_host interactionPresenter]; [CGXHUD showText:text kind:CGXHUDDone inView:(p.view.window ?: p.view) seconds:0]; }
- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions {
    for (NSArray *entry in @[@[@"suggestions", @"compose.suggestions", CGXL(@"Conversation starters"), @"compose", @(CGXTileGreen)],
                            @[@"autocomplete", @"compose.autocomplete.get", CGXL(@"Complete my draft"), @"compose", @(CGXTileTeal)],
                            @[@"prediction", @"compose.workPrediction.get", CGXL(@"Suggested next request"), @"bag", @(CGXTilePurple)],
                            @[@"skills", @"skills.list", CGXL(@"Skills"), @"book", @(CGXTileOrange)]]) {
        if (!CGXCanPerformOperation(_core, entry[1])) continue;
        NSString *text = [_host interactionComposer].text;
        if ([entry[0] isEqual:@"autocomplete"] && (!text.length || text.length > 512)) continue;
        if ([entry[0] isEqual:@"prediction"] && ![_host interactionConversationId]) continue;
        [items addObject:[CGXActivityItem itemWithTitle:entry[2] glyph:entry[3] tile:(CGXTileColor)[entry[4] integerValue]]];
        [actions addObject:[kComposerCatalogActionPrefix stringByAppendingString:entry[0]]];
    }
}
- (BOOL)handlePlusAction:(NSString *)action {
    if (![action hasPrefix:kComposerCatalogActionPrefix]) return NO;
    if (![_host interactionIdle]) return YES;
    UIViewController *c = CGXComposerCatalogScreen(_core, [action substringFromIndex:kComposerCatalogActionPrefix.length], _host);
    if (c) [[_host interactionPresenter].navigationController pushViewController:c animated:YES]; return YES;
}
- (BOOL)isSpeakingRow:(NSDictionary *)r { return [r[@"id"] isEqual:_message] && [_audio[@"state"] isEqual:@"playing"]; }
- (BOOL)canReadRow:(NSDictionary *)r {
    return CGXCanPerformOperation(_core, @"audio.readAloud") && [_host interactionConversationId] &&
           [r[@"id"] isKindOfClass:NSString.class] && ![r[@"id"] hasPrefix:@"local-"] && ![r[@"id"] hasPrefix:@"tool-"] &&
           [r[@"text"] length] && [r[@"state"] integerValue] == CGXAnswerDone;
}
- (void)copyMarkdownRow:(NSDictionary *)r {
    if (![r[@"text"] isKindOfClass:NSString.class] || !CGXCanPerformOperation(_core, @"chat.copyMarkdown")) return;
    NSUInteger life = _life, gen = CGXOperationContextGeneration(_core);
    [_core perform:@"chat.copyMarkdown" parameters:@{@"markdown":CGXContentStripMemoryCitations(r[@"text"])} event:nil completion:^(NSDictionary *v, NSError *e) {
        if (!_host || life != _life || gen != CGXOperationContextGeneration(_core)) return;
        if (e) [self say:CGXOperationErrorText(e)]; else if ([v[@"markdown"] isKindOfClass:NSString.class]) { UIPasteboard.generalPasteboard.string = v[@"markdown"]; [self sayDone:CGXL(@"Copied")]; }
    }];
}
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)r {
    if (![title isEqual:CGXL(@"Read aloud")]) return NO;
    if (![self canReadRow:r] || ![_host interactionIdle] || _call.busy) return YES;
    if ([r[@"id"] isEqual:_message] && _asset && !_failure) {
        NSString *state = _audio[@"state"];
        NSString *op = [state isEqual:@"playing"] ? @"playback.pause" : [state isEqual:@"paused"] ? @"playback.resume" : @"playback.start";
        [_call perform:op parameters:[op isEqual:@"playback.start"] ? @{@"assetId":_asset} : @{}]; return YES;
    }
    if ([r[@"id"] isEqual:_message] && [_failure.userInfo[@"code"] isEqual:@"size_limit"]) { [self say:ReadAloudErrorText(_failure)]; return YES; } // same answer, same limit: no new request
    [self stopPlayback]; [_message release]; _message = [r[@"id"] copy]; [_asset release]; _asset = nil; [_audio release]; _audio = nil; [_failure release]; _failure = nil;
    [_call perform:@"audio.readAloud" parameters:@{@"conversationId":[_host interactionConversationId], @"messageId":_message}]; [_host interactionRender]; return YES;
}
- (void)chatModelDidChange:(id)m {
    (void)m; if (!_host || (_call.busy && [_call.operation isEqual:@"playback.status"])) return;
    if (!_call.busy && _call.error && [_call.operation isEqual:@"playback.status"] && _asset) { [_host interactionRender]; return; } // passive read (e.g. before the session is bound again): keep the last state, retry on the next tick
    if (!_call.busy) {
        if ([_call.operation isEqual:@"playback.status"]) _resync = NO;
        [_failure release]; _failure = [_call.error retain];
        if (!_call.error) {
            NSDictionary *r = _call.result, *s = [r[@"playback"] isKindOfClass:NSDictionary.class] ? r[@"playback"] : r;
            if ([_call.operation isEqual:@"audio.readAloud"] && [r[@"assetId"] isKindOfClass:NSString.class]) { [_asset release]; _asset = [r[@"assetId"] copy]; }
            if (_asset && ![s[@"assetId"] isEqual:_asset]) { NSMutableDictionary *stopped = [[_audio mutableCopy] autorelease] ?: [NSMutableDictionary dictionary]; stopped[@"state"] = @"stopped"; [_audio release]; _audio = [stopped copy]; }
            else { [_audio release]; _audio = [s copy]; }
        }
        [_timer invalidate]; [_timer release]; _timer = nil;
        if ([_audio[@"state"] isEqual:@"playing"] && !_failure) _timer = [[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES] retain];
    }
    [_host interactionRender];
}
- (void)tick { if (!_call.busy) [_call perform:@"playback.status" parameters:@{}]; }
- (void)startStatusTimer { if (!_timer) _timer = [[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES] retain]; }
- (void)playbackChanged:(NSNotification *)n { (void)n; if (!_asset || !_host) return; _resync = YES; [self startStatusTimer]; [self tick]; }
- (NSString *)answerRevisionForRow:(NSDictionary *)r {
    return [r[@"id"] isEqual:_message] ? [NSString stringWithFormat:@"%@|%@|%@|%d", _audio ?: @{}, _failure.userInfo[@"code"] ?: @"", _asset ?: @"", _call.busy] : nil;
}
- (CGXReadAloudBar *)readAloudBar {
    [_bar setPresented:_message != nil animated:YES]; // the host slides its content with it
    if (_resync && _asset && !_timer) [self startStatusTimer]; // back from the background: read the player state again
    NSString *s = _audio[@"state"]; _bar.state = _failure ? CGXPlaybackFailed : [s isEqual:@"playing"] ? CGXPlaybackPlaying : [s isEqual:@"paused"] ? CGXPlaybackPaused : [s isEqual:@"stopped"] ? CGXPlaybackStopped : CGXPlaybackIdle;
    _bar.position = [_audio[@"position"] doubleValue]; _bar.duration = [_audio[@"duration"] doubleValue]; _bar.rate = [_audio[@"rate"] doubleValue] ?: 1;
    _bar.failureText = _failure ? ReadAloudErrorText(_failure) : nil; _bar.busy = _call.busy; _bar.rateAvailable = CGXCanPerformOperation(_core, @"playback.rate"); return _bar;
}
- (void)play:(NSString *)op parameters:(NSDictionary *)p { if (!_call.busy && [_host interactionIdle]) [_call perform:op parameters:p]; }
- (void)readAloudBarDidTapPlay:(CGXReadAloudBar *)v { (void)v; [self play:[_audio[@"state"] isEqual:@"paused"] ? @"playback.resume" : @"playback.start" parameters:[_audio[@"state"] isEqual:@"paused"] ? @{} : @{@"assetId":_asset ?: @""}]; }
- (void)readAloudBarDidTapPause:(CGXReadAloudBar *)v { (void)v; [self play:@"playback.pause" parameters:@{}]; }
- (void)readAloudBarDidClose:(CGXReadAloudBar *)v { (void)v; [self prepareForBackground]; [_host interactionRender]; }
- (void)readAloudBarDidTapRetry:(CGXReadAloudBar *)v { (void)v; if (_asset) [self play:@"playback.retry" parameters:@{}]; else if (_message && [_host interactionConversationId] && [_host interactionIdle]) {
        if (CGXIsServiceStopSignal(_failure.userInfo[@"code"]) || [_failure.userInfo[@"code"] isEqual:@"size_limit"]) { [self say:ReadAloudErrorText(_failure)]; return; }
        [_failure release]; _failure=nil; [_call perform:@"audio.readAloud" parameters:@{@"conversationId":[_host interactionConversationId],@"messageId":_message}];
    } }
- (void)readAloudBar:(CGXReadAloudBar *)v didChooseRate:(double)rate { (void)v; [self play:@"playback.rate" parameters:@{@"rate":@(rate)}]; }
- (void)readAloudBarDidChangeHeight:(CGXReadAloudBar *)v { (void)v; [[_host interactionPresenter].view setNeedsLayout]; }
- (void)stopPlayback {
    [_timer invalidate]; [_timer release]; _timer = nil;
    if (_asset && CGXCanPerformOperation(_core, @"playback.stop")) [_core perform:@"playback.stop" parameters:@{} event:nil completion:nil];
    if (_audio) { NSMutableDictionary *s = [[_audio mutableCopy] autorelease]; s[@"state"] = @"stopped"; [_audio release]; _audio = [s copy]; }
}
- (void)prepareForBackground {
    NSString *s = _audio[@"state"];
    if (gPlaybackHold && _message && _asset && !_failure && ([s isEqual:@"playing"] || [s isEqual:@"paused"])) {
        _life++; [_call cancel]; [_timer invalidate]; [_timer release]; _timer = nil; _resync = YES; return; // keeps playing in the background
    }
    _resync = NO; _life++; [_call cancel]; [self stopPlayback]; [_message release]; _message = nil; [_asset release]; _asset = nil; [_audio release]; _audio = nil; [_failure release]; _failure = nil; }
- (void)detach { [NSNotificationCenter.defaultCenter removeObserver:self name:kPlaybackChanged object:nil]; BOOL hold = gPlaybackHold; gPlaybackHold = NO; [self prepareForBackground]; gPlaybackHold = hold; _bar.delegate = nil; _call.delegate = nil; _host = nil; }
- (void)dealloc { [self detach]; [_bar release]; [_call release]; [_core release]; [_message release]; [_asset release]; [_audio release]; [_failure release]; [super dealloc]; }
@end
