// Actions within one conversation screen (prototype s-chat.js answer «⋯», chat «⋯», «+» sheet).
// The conversation controller owns this helper next to CGXConversationInteractions and calls it from the
// same hooks. Feature-specific generation (GPT chat gpts.send, Work work.send, app mentions
// composer.mentions.send) run as send modes of the conversation interaction coordinator, so streaming, Stop, the unknown-
// result banner and the read-only check are shared. Every other remote change here is one
// explicit user action with one operation ID and a read-only check after an unknown result:
//   answer «⋯»  branch (conversations.branch), save to Library / folder (library.response.*),
//               saved items (library.entity.*, host-bound only), memory used + feedback
//               (memories.citations/feedback/correctCitation), research PDF (research.exportPDF),
//               report (conversations.reportReasons/report)
//   chat «⋯»    lock (locked.*), report, voice conversation (host-bound session only)
//   «+»         Mention an app, Work
//   answer card Work handoff offer (work.handoff.get/accept/decline)
#import "../models/CGXModelCatalog.h"
#import <UIKit/UIKit.h>
#import "../conversation-interactions/CGXConversationInteractions.h"

@class CGXModelCatalog;
@interface CGXConversationFeatureActions : NSObject
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host interactions:(CGXConversationInteractions *)interactions;
@property (nonatomic, retain) CGXModelCatalog *catalog; // the shared model catalog (Auto preference of a new chat)
- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions;
- (BOOL)handlePlusAction:(NSString *)action;          // Returns YES when the action is handled
- (void)setGPT:(NSDictionary *)gpt;                   // a new chat with this GPT (WorkspaceIntegrationGpt): gpts.send for its messages
@property (nonatomic, readonly) NSDictionary *gpt;
- (void)conversationLoaded;                           // history.get finished: GPT mode of a known GPT chat; one Work handoff read
- (void)newChatOpened;                                // empty new chat: the stored Auto preference (local read)
- (NSArray *)moreTitlesForRow:(NSDictionary *)row isLast:(BOOL)last;
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)row;
- (void)configureAnswerRow:(NSDictionary *)row parts:(NSMutableArray *)parts isLast:(BOOL)last measuring:(BOOL)measuring;
- (NSString *)answerRevisionForRow:(NSDictionary *)row isLast:(BOOL)last; // row data that changes what -configureAnswerRow adds (nil: nothing)
// Staged scan pages of the composer (host-bound only): scanDraft.leave asks Keep / Discard first.
// YES: it asked (proceed runs after Discard); NO: nothing staged, the caller proceeds at once.
- (BOOL)confirmLeaving:(void (^)(void))proceed;
- (void)prepareForBackground;   // drops every late callback (life epoch)
- (void)detach;                 // controller teardown
- (NSDictionary *)diagnostics;  // flags and counts only
@end

#ifdef __cplusplus
extern "C" {
#endif
// Chat «⋯» / drawer long press: [{key, title, destructive?}] — lock, report, voice. conversation: {id, title}.
NSArray *CGXAccountFeatureConversationActions(CGXAPICore *core, NSDictionary *conversation);
void CGXRunAccountFeatureConversationAction(UIViewController *host, CGXAPICore *core, NSString *key, NSDictionary *conversation, id<CGXChatNavigator> navigator);
// Owner change (sign-out): GPT chats of this session are forgotten.
void CGXForgetSession(void);
#ifdef __cplusplus
}
#endif
