// Shared form behavior for account features.
#import "../common/CGXScopedOperation.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../account/CGXAccountFeatureNavigation.h"
#import "CGXAccountFeatureSupport.h"
#import "../../localization/CGXLocalization.h"
#import "CGXFormViewController.h"

id<CGXAccountFeatureHost> CGXCurrentAccountFeatureHost(void);
NSString *CGXText(id value, NSString *fallback);     // a non-empty string, else fallback
NSString *CGXRelativeDate(id value);                  // ISO-8601 / epoch → «сегодня, 14:05» style; nil if unknown
// The trusted host bound this eligibility policy for the current context (CGXAccountFeatureHost
// -chatPolicyBound:). NO when the host does not say so: the setting stays read-only.
BOOL CGXPolicyBound(NSString *policy);
// A policy-bound setting write may be offered: the host can prepare it (chatPrepareOperation…) or
// already says the policy is bound. operation: the write; policy: its CGXPolicyBound key.
BOOL CGXPolicyWritable(NSString *operation, NSString *policy);
// Prepares one policy-bound write through the host, then calls `ready` once on main (nil error: go
// ahead with the write; an error: do not write, show it). The returned task (async host form) is
// owned by the caller: cancel it when the screen goes away (ready is then not called).
id<CGXAPITask> CGXPrepare(NSString *operation, NSString *policy, void (^ready)(NSError *error));
// Confirmation sheet (stock UIActionSheet through CGXShowActionSheet): one destructive or one
// ordinary confirm button + Cancel; `confirmed` runs only after the explicit tap.
void CGXConfirm(UIView *view, NSString *title, NSString *confirmTitle, BOOL destructive, void (^confirmed)(void));
// Text HUD (and VoiceOver announcement).
void CGXSay(UIView *view, NSString *text);

// A grouped form with one read (CGXScopedOperation) and the honest list states:
// loading («Загрузка…»), error (+ «Прочитать снова» when retryable), empty (note).
@interface CGXAccountFeatureForm : CGXFormViewController <CGXFormDelegate, CGXChatModelDelegate> {
@protected CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXScopedOperation *_read; BOOL _loaded;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title;
- (void)load;                 // first appearance and «Прочитать снова»
- (void)render;
- (CGXFormRow *)note:(NSString *)text;
- (CGXFormRow *)button:(NSString *)title info:(id)info identifier:(NSString *)identifier;
- (CGXFormRow *)value:(NSString *)title value:(NSString *)value info:(id)info identifier:(NSString *)identifier;
// Appends the state rows of `call` to rows: loading / error + retry / empty. YES when a state was added.
- (BOOL)addStateOf:(CGXScopedOperation *)call to:(NSMutableArray *)rows empty:(NSString *)empty hasItems:(BOOL)hasItems identifier:(NSString *)identifier;
// The same for a pager: loading / error + «Прочитать снова» (that page) / «Показать ещё» / empty.
// The rows' userInfo is handled by this class (-form:didSelectRow: calls the pager); subclasses
// that override -form:didSelectRow: call super for rows they do not own.
- (BOOL)addStateOfPager:(CGXOperationPager *)pager to:(NSMutableArray *)rows empty:(NSString *)empty identifier:(NSString *)identifier;
// A pager owned by this form (delegate = self, cancelled on dealloc).
- (CGXOperationPager *)pager:(NSString *)operation parameters:(NSDictionary *)parameters tokenKey:(NSString *)tokenKey nextKey:(NSString *)nextKey idKey:(NSString *)idKey;
// A call owned by this form (delegate = self, cancelled on dealloc).
- (CGXScopedOperation *)call;
@end
