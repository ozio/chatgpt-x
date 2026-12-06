#import "../screens/models/CGXModelCatalog.h"
#import <UIKit/UIKit.h>
#import "../api/CGXAPICore.h"
@class CGXChatConversationController,CGXModelCatalog,CGXConversationInteractions;
// Implemented by CGXChatRootController (drawer, new chat, sign-in, account).
@protocol CGXChatConversationHost <NSObject>
- (void)conversationRequestsNewChat:(CGXChatConversationController *)controller;
- (void)conversationRequestsSignIn:(CGXChatConversationController *)controller;
- (void)conversationDidChange:(CGXChatConversationController *)controller; // identifier/title/busy changed
@optional
- (id)conversationNavigator;                                   // Conversation navigation (CGXChatNavigator)
- (NSDictionary *)conversationInfo:(NSString *)identifier;     // history row + pin state {currentNode, archived, pinned}
@end
@interface CGXChatConversationController:UIViewController
- (id)initWithCore:(CGXAPICore*)core conversationId:(NSString*)identifier;
@property(nonatomic,assign)id<CGXChatConversationHost> host;
@property(nonatomic,copy)NSString *conversationTitle; // from history; nil for a new chat
@property(nonatomic,readonly)NSString *conversationId;
@property(nonatomic,retain)CGXModelCatalog *catalog; // shared models.list/models.select state, set by the root
@property(nonatomic,readonly)BOOL temporary;         // temporary chat: never read back from history
- (void)prepareForBackground;
- (void)applySessionReady:(BOOL)ready;
- (void)applySessionSummary:(NSDictionary*)summary;
// Interrupted ordinary send (snapshot from the host; schema in CGXChatConversationState).
- (BOOL)matchesRecoverySnapshot:(NSDictionary*)snapshot;  // same operation as this screen's send
- (BOOL)restoreRecoverySnapshot:(NSDictionary*)snapshot;  // only into an empty screen: question + partial answer
- (BOOL)resumeRecoverySnapshot:(NSDictionary*)snapshot;   // once per activation: history check (messages.reconcile), never a new Send
- (BOOL)setDictationLimitMS:(NSUInteger)milliseconds; // development acceptance only
- (void)setProject:(NSDictionary*)project;  // new chat in a project (projects.newDraft / projects.send)
- (void)setGPT:(NSDictionary*)gpt;          // New chat with a GPT (gpts.send for its messages)
- (BOOL)attachLibraryDraft:(NSDictionary*)draft item:(NSDictionary*)item; // library.attach Draft of this chat's draft
- (NSString*)interactionDraftId;
- (void)composeRouteText:(NSString*)text;
- (void)invalidateConversationInteractions;                      // owner/credential context change (host)   // never sent; an existing draft is kept
- (NSDictionary*)diagnostics;
#ifdef CGX_CHAT_ACCEPTANCE
- (CGXConversationInteractions *)conversationInteractionsForFixture;
- (UIView *)messageMeasurementCardForFixture;
- (NSDictionary*)acceptanceAction:(NSDictionary*)action; // development acceptance only
- (BOOL)acceptanceInject:(NSDictionary*)conversation;  // synthetic conversation, no network
#endif
@end
