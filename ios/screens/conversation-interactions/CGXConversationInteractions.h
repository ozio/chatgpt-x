// Tool modes, playback, previews, editor and other actions scoped to the open conversation.
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatNavigator.h"
#import <UIKit/UIKit.h>
#import "CGXCodeBlockView.h"
#import "CGXComposerView.h"
#import "CGXActivitySheet.h"

@protocol CGXConversationInteractionHost <NSObject>
- (NSString *)interactionConversationId;
- (NSDictionary *)interactionDraftRequest;     // {draftId, conversationId, parentMessageId, modelId, temporary}
- (NSString *)interactionDraftId;               // prepared draft (messages.newDraft succeeded), else nil
- (NSString *)interactionModelId;               // catalog choice or "web-current"
- (NSString *)interactionLastMessageId;         // the branch's last real message ID (parent of a new turn)
- (CGXComposerView *)interactionComposer;
- (BOOL)interactionIdle;                        // session ready, nothing sending/uncertain, no dictation
- (void)interactionSetDraftText:(NSString *)text; // state + composer (the user's draft)
- (void)interactionReload;                      // history.get of this conversation
- (void)interactionRender;
- (void)interactionBeginSend:(NSString *)operation;
- (void)interactionEndSend:(NSError *)error uncertain:(BOOL)uncertain;
- (void)chatOpenConversation:(NSString *)identifier; // a tool created a new conversation
- (void)interactionNewChat;
- (UIViewController *)interactionPresenter;
- (id<CGXChatNavigator>)interactionNavigator;
@end

@interface CGXConversationInteractions : NSObject
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host;
@property (nonatomic, copy) NSString *projectId; // new chat inside a project (projects.newDraft / projects.send)
@property (nonatomic, copy) NSDictionary *project;
// «+» sheet: tool modes and Library. Items/actions are appended to the controller's own.
- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions;
- (BOOL)handlePlusAction:(NSString *)action;  // Returns YES after handling the action.
@property (nonatomic, readonly) NSString *toolMode; // nil | research | analysis | study | image
- (void)clearToolMode;
- (void)refreshModeChip;                    // the composer exists now: show the active tool/send mode chip
// Feature-specific send modes (CGXConversationFeatureActions): another generation operation for the next message(s):
// {operation (gpts.send | work.send | composer.mentions.send), reconcile (its read-only check op),
//  title, glyph, chip (NSNumber CGXChipColor), sticky (NSNumber: kept after a completed message),
//  build: NSDictionary *(^)(NSString *text) → the extra parameters for this text, nil = refuse (the
//  block says why)}. nil clears it. A tool mode and a send mode are exclusive.
@property (nonatomic, copy) NSDictionary *sendMode;
@property (nonatomic, copy) void (^sendFinished)(NSString *operation, NSDictionary *result); // a send mode's completed result (before navigation)
- (BOOL)wantsSend;                          // Send goes to the conversation tool or project dispatcher
- (void)send;                               // the composer text through the tool/project operation
@property (nonatomic, readonly) BOOL running; // a tool/continue/project generation is running
- (BOOL)stop;                               // cancels the running generation (it becomes uncertain)
- (NSArray *)rows;                          // extra rows to append: {kind:user|answer, id, text, ...}
- (void)configureAnswerRow:(NSDictionary *)row card:(id)card parts:(NSMutableArray *)parts isLast:(BOOL)last; // continue pill, image/audio parts, task cards
// measuring: the off-screen height card. Throwaway part views only (persistent players are never
// reparented into it); no image tag/asset entry, player cache or playback state changes.
- (void)configureAnswerRow:(NSDictionary *)row card:(id)card parts:(NSMutableArray *)parts isLast:(BOOL)last measuring:(BOOL)measuring;
// A picture the person sent in this conversation, through the same automatic preview as
// answer images: the cached thumbnail, else nil and (with a view) the image is queued for
// one download while that view is on screen. nil view: a pure read (measuring).
- (UIImage *)sentImageForFile:(NSString *)fileId row:(NSDictionary *)row view:(UIView *)view;
- (BOOL)canExportImagesForRow:(NSDictionary *)row;
- (void)exportImagesForRow:(NSDictionary *)row destination:(NSString *)destination; // photos | share; choose when several images
- (BOOL)continueRow:(NSDictionary *)row;    // CGXAnswerCut "Continue answer"
- (NSArray *)moreTitlesForRow:(NSDictionary *)row isLast:(BOOL)last;
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)row;
// Questions an answer waits for, drawn in that answer: the first call reads them (one
// compose.clarifications.get) and the chat redraws; an action to approve still opens its page.
- (void)openPendingInline:(NSDictionary *)row;
// The questions' view for this answer once read (live), or a stand-in of the same height for the
// measuring card; nil before. pendingRevision changes whenever it changes height or is answered.
- (UIView *)pendingViewForRow:(NSDictionary *)row measuring:(BOOL)measuring;
- (NSUInteger)pendingRevisionForMessageId:(NSString *)messageId;
// The Analysis results page for {observed, state, executions} (tools.dataAnalysis.result's shape).
- (void)showAnalysis:(NSDictionary *)result;
- (BOOL)shouldKitCopyCode:(CGXCodeBlockView *)view row:(NSDictionary *)row; // NO: copied through content.copyCode
- (BOOL)handleLink:(NSURL *)url;            // routes.resolve / shared link; NO: not handled
- (BOOL)openEditorFromText:(NSString *)text; // composer.editor.* around the full-screen editor
- (BOOL)streamingAvailable;
- (void)startStreaming;
- (void)stopStreaming;
- (void)cancelStreaming;
@property (nonatomic, readonly) BOOL streaming;
- (void)stopPlayback;                       // audio focus: before any recording
- (void)prepareForBackground;     // also background/owner change: drops every late callback
- (void)detach;                   // controller teardown: before release (blocks may keep the helper alive)
- (BOOL)runUncertain;
- (void)reconcileRun;
- (NSDictionary *)diagnostics;
#ifdef CGX_CHAT_ACCEPTANCE
- (NSDictionary *)playbackViewsForFixture;
#endif
@end

#ifdef __cplusplus
extern "C" {
#endif
// Trusted composition host only (coordinator): one-use export token → file URLs for the system sheet.
void CGXSetImageExportResolver(NSArray *(^resolver)(NSString *token));
// Route a URL that came from outside (openURL) or from an answer link; YES when handled.
BOOL CGXHandleChatRoute(CGXAPICore *core, NSURL *url, id<CGXChatNavigator> navigator, void (^home)(void));
BOOL CGXIsChatRoute(NSURL *url);          // scheme check only (chatgpt, openai, com.openai.chat, codex)
#ifdef __cplusplus
}
#endif
