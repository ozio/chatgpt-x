// Presentation and request validation for app, voice and model settings.
#import "../common/CGXJournaledMutation.h"
#import "../common/CGXChatModelDelegate.h"
#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

#ifdef __cplusplus
extern "C" {
#endif
#pragma mark Apps and connectors
// connectors.catalog base parameters (the pager adds pageToken): {query} trimmed; "" is the
// service's home list. nil: longer than 240 characters.
NSDictionary *CGXAppsCatalogParameters(NSString *query);
// The plugin actions its state allows, in display order, mirroring the provider's own refusals:
// install (not installed, status ENABLED, policy not NOT_AVAILABLE, no computer app needed),
// enable (installed and off, status ENABLED, policy not NOT_AVAILABLE), disable (installed and on),
// remove (installed, policy not INSTALLED_BY_DEFAULT).
NSArray *CGXAppActions(NSDictionary *plugin);
// action install|enable|disable|remove → {operation, parameters {pluginId, confirm:YES}, intent "<op>:<pluginId>"}; nil when the state refuses it.
NSDictionary *CGXAppMutation(NSString *action, NSDictionary *plugin);
// A service status / policy word (ENABLED, NOT_AVAILABLE, REAUTH_REQUIRED…) as a short human label; nil when absent.
NSString *CGXServiceLabel(id value);
// Connector permission policies. Default: always_ask, ask_before_writes, review_important_actions.
// Per link: those, full_access and NSNull (use the default).
NSArray *CGXDefaultPolicies(void);
NSArray *CGXLinkPolicies(void);
NSString *CGXPolicyLabel(id policy);        // «Always ask»…; NSNull/nil → «Use default»; unknown → nil
NSDictionary *CGXDefaultPolicyParameters(id policy);                 // {policy} or nil
NSDictionary *CGXLinkPolicyParameters(NSString *linkId, id policy);  // {linkId, policy (NSNull: default)} or nil
NSDictionary *CGXDisconnectParameters(NSString *linkId);             // {linkId, confirm:YES} or nil
// Apps → Connections: connectors.installed with the explicit opt-in {pageToken:null, includeConnections:YES},
// and its source connections [{id, connectorId, authStatus, privacyControl}] validated and deduplicated by id.
NSDictionary *CGXConnectionsParameters(void);
NSArray *CGXConnections(NSDictionary *page);

#pragma mark Receipts
// WorkspaceIntegrationMutation / ConversationConfigurationMutation: confirmed (state completed and confirmed:true), unconfirmed
// (completed without confirmation, or state uncertain: unknown, never a resend), rejected (the
// service refused it: nothing was changed). A local op's own state DTO (no state/confirmed): result.
NSString *CGXReceiptOutcome(NSDictionary *receipt);

#pragma mark Voice
NSString *CGXVoiceModeName(id mode);                                   // Standard / Advanced / Wingman; nil unknown
NSDictionary *CGXVoiceCatalogParameters(NSDictionary *settings);       // voice.catalog.list {mode, language} from voice.settings.get
NSDictionary *CGXVoiceSelectParameters(NSDictionary *catalog, NSString *voiceId);  // {catalogId, voiceId}: the voice is in that catalogue
NSDictionary *CGXVoicePreviewParameters(NSDictionary *catalog, NSString *voiceId); // + a new operationId; nil unless previewAvailable
NSDictionary *CGXVoiceModeParameters(id mode, NSDictionary *settings); // voice.modes.select {mode, language (current)}
NSDictionary *CGXVoiceLanguageParameters(id language, NSDictionary *languages); // {language} listed by voice.languages.list
NSString *CGXVoiceLanguageName(NSString *identifier, NSLocale *locale); // «auto» → Automatic; locale display name; else the ID
NSArray *CGXVoiceLanguages(NSDictionary *languages, NSLocale *locale); // [{id, title}]: auto first, then by title
// voice.usage.get notices: [{kind warning|exceeded, id, title, text (plain), hint, switchToStandard, resetsAfter?}].
NSArray *CGXVoiceNotices(NSDictionary *usage);
NSString *CGXPlainMarkdown(NSString *markdown);                         // emphasis/heading/code marks and link targets removed
NSString *CGXPlaybackText(NSDictionary *playback);                      // «Playing · 0:03 of 0:10»; nil when idle

#pragma mark Models
NSString *CGXLaneName(id lane);                                         // Auto, Instant, Thinking, Thinking mini, Pro
// modelControls.catalog → [{familyId, title, versions:[ConversationConfigurationModel]}] in service order.
NSArray *CGXModelFamilies(NSDictionary *catalog);
// modelControls.select parameters (the write adds operationId): {versionId (familyId), lane,
// thinkingEffort (NSNull: the model's default), temporary:NO}; nil when the effort is not one of the model's.
NSDictionary *CGXModelSelectParameters(NSDictionary *model, id effort);
NSDictionary *CGXAutoPreferenceParameters(BOOL prefersAuto);            // {prefersAuto, temporary:NO}
NSString *CGXSelectionText(NSDictionary *selection, NSDictionary *catalog); // «GPT-5 · Thinking · Extended»

#pragma mark Sign-in handoffs
NSArray *CGXSignInHandoffCandidates(void);   // the six [{key, title, operation}] in sheet order
// The page of a handoff DTO: https://chatgpt.com/… (no user, password or port) with completed exactly NO; else nil.
NSURL *CGXSignInHandoffURL(NSDictionary *handoff);
#ifdef __cplusplus
}
#endif

// One settings write (6B connectors.* / 6F voice.* / modelControls.*) over CGXJournaledMutation: one
// immutable operation ID, never resent. outcome:
//   idle | running | checking | confirmed | unconfirmed (applied or not is not proven yet: only
//   -check, the read-only reconcile, is offered) | rejected (nothing changed) | uncertain |
//   failed (proven not sent) | blocked (service stop signal)
// confirmed/rejected release the intent's unresolved latch; unconfirmed/uncertain keep it, and
// the operation ID stays known for this intent so a later screen can still -checkIntent:.
@interface CGXSettingsWrite : NSObject <CGXChatModelDelegate>
- (id)initWithCore:(CGXAPICore *)core reconcile:(NSString *)reconcileOperation;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSString *outcome, *operation, *intent, *operationId;
@property (nonatomic, readonly) NSDictionary *receipt;
@property (nonatomic, readonly) NSError *error;
- (BOOL)perform:(NSString *)operation parameters:(NSDictionary *)parameters intent:(NSString *)intent; // NO: nothing was sent
- (BOOL)check;                            // unconfirmed/uncertain: reconcile with the same operation ID
- (BOOL)checkIntent:(NSString *)intent;   // an earlier unresolved write of this intent (this session): its reconcile
- (void)cancel;                           // a running write stays uncertain
@end
