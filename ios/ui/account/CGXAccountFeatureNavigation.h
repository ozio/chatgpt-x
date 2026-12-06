// Account feature navigation and trusted host callbacks.
#import "../account-sessions/CGXAlternateSignIn.h"
#import "../account/CGXAccountSettings.h"
#import "../account/CGXBrowserHandoff.h"
#import "../common/CGXChatNavigator.h"
#import <UIKit/UIKit.h>
#import "../../api/CGXAPICore.h"

// The coordinator (trusted composition host). Secrets, private authorization, account claims and
// file paths never travel through Core parameters; these calls carry only opaque IDs.
@protocol CGXAccountFeatureHost <NSObject>
// One-use PIN binding for exactly one locked.pin.* operation ID: {pin} (verify),
// {pin, pin_confirmation} (create) or {current_pin, new_pin} (change).
- (BOOL)chatBindLockedSecrets:(NSDictionary *)secrets operationId:(NSString *)operationId error:(NSError **)error;
- (void)chatClearLockedAccess; // drop the short server grant (leaving the screen, background)
@optional
// YES only when the host bound this trusted eligibility policy for the CURRENT Core context from
// actual account evidence (6D bindPreferencesPolicy / bindLocationCache, 6C bindAutoContextPolicy).
// policy: webSearch | imageCreation | location | automaticMemoryManagement | autoContext.
// NO / unimplemented: the setting is shown read-only (the provider would refuse the write anyway).
- (BOOL)chatPolicyBound:(NSString *)policy;
// Root contract: right before a policy-bound
// setting write (preferences.setAutoWebSearch, preferences.setImageCreation,
// privacy.locationControls.update, memories.management.update, library.autoContext.update) the
// host binds the recently observed source policy for the current context. nil error: the policy
// is bound (no write happened yet); an error: the write is not attempted. The async form (one
// private owner-matched read for library auto-context) calls back once on main; the screen keeps
// and cancels its task. Use CGXPrepare (CGXAccountFeatureForm.h), which picks the available form.
- (BOOL)chatPrepareOperation:(NSString *)operation error:(NSError **)error;
- (id<CGXAPITask>)chatPrepareOperation:(NSString *)operation completion:(void (^)(NSError *error))completion;
// One-use private account authorization (6D bindAccountAuthorization) for exactly this operation ID
// and command (privacy.exportData | privacy.deleteAccount). NO with error code
// reauthentication_required when the host has no real recent authentication: the screen then offers
// the first-party page and never claims the operation was done.
- (BOOL)chatBindAccountAuthorizationForOperation:(NSString *)operationId command:(NSString *)command error:(NSError **)error;
// PIN reset: authorization is the locked.pin.resetChallenge result {authorizationId, returnURL,
// browserRequired:true, completed:false}. The host opens the first-party reauthentication page and,
// when the exact return arrives, calls 6A acceptResetReturn for this authorizationId; completion
// (main thread, once) says whether the return was accepted. NO: nothing was opened.
- (BOOL)chatBeginPINReset:(NSDictionary *)authorization completion:(void (^)(BOOL accepted, NSError *error))completion;
// research.exportPDF exportToken → one-use local file URLs for the system sheet (6F takeExportURLs).
- (NSArray *)chatTakeExportURLs:(NSString *)token;
// Saved entities of one answer (6C bindSavedEntity done by the host from the actual history
// content): [{referenceId (UUID bound to the descriptor), title, category}]; nil/empty: none.
- (NSArray *)chatSavedEntitiesForConversation:(NSString *)conversationId message:(NSString *)messageId;
// The voice session bound through 6F bindVoiceSession for this conversation, else nil.
- (NSString *)chatVoiceSessionIdForConversation:(NSString *)conversationId;
// The scan draft staged through 6F stageScanPages for the open composer, else nil.
- (NSString *)chatStagedScanDraftId;
@end

#ifdef __cplusplus
extern "C" {
#endif
void CGXSetAccountFeatureHost(id<CGXAccountFeatureHost> host); // not retained; nil when account features are unavailable
BOOL CGXAccountFeatureAvailable(CGXAPICore *core, NSString *operation);      // a granted tier
BOOL CGXAccountFeaturesAvailable(CGXAPICore *core, NSArray *operations);
// Drawer rows: [{key, title, glyph, identifier}] in prototype order, granted reads only.
NSArray *CGXDrawerEntries(CGXAPICore *core);
BOOL CGXIsDrawerKey(id key);
UIViewController *CGXCreateDrawerScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> navigator);
// "Account" rows: [{key, title, glyph, tile}] like CGXAccountSettingsEntries.
NSArray *CGXAccountEntries(CGXAPICore *core);
// An account, privacy or memory key (answers, devices, memories, apps_access, location, apps,
// apps_permissions, voice, models, export, delete_account, locked_settings); unknown keys return nil.
UIViewController *CGXCreateAccountFeatureScreen(CGXAPICore *core, NSString *key);
// Rows for Memory and Privacy: [{key, title, glyph?, identifier}] (granted reads only).
NSArray *CGXMemoryEntries(CGXAPICore *core);
NSArray *CGXPrivacyEntries(CGXAPICore *core);
// Library management destinations [{key, title, glyph, identifier}] and their screens.
NSArray *CGXLibraryEntries(CGXAPICore *core);
UIViewController *CGXCreateLibraryManagementScreen(CGXAPICore *core, NSString *key, id<CGXChatNavigator> navigator);
// Project screens: create/edit/instructions/delete. Each returns nil when not granted.
// "Log in": the first-party browser pages (other sign-in methods, two-step verification).
// [{key, title, operation}] for the sign-in sheet; CGXOpenBrowserHandoff opens one after the tap.
NSArray *CGXSignInHandoffs(CGXAPICore *core);
#ifdef __cplusplus
}
#endif
