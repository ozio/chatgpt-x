#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

#import "CGXJournaledMutation.h"
@class CGXHUD;

@interface CGXMutationFeedback : NSObject <CGXChatModelDelegate, UIAlertViewDelegate> {
@public CGXJournaledMutation *write; UIView *hud; NSString *done; void (^finished)(NSDictionary *receipt); CGXHUD *busy;
}
+ (CGXMutationFeedback *)runWithCore:(CGXAPICore *)core op:(NSString *)op params:(NSDictionary *)p intent:(NSString *)intent reconcile:(NSString *)rec view:(UIView *)view done:(NSString *)text finished:(void (^)(NSDictionary *))block;
+ (CGXMutationFeedback *)runWithCore:(CGXAPICore *)core op:(NSString *)op params:(NSDictionary *)p intent:(NSString *)intent reconcile:(NSString *)rec view:(UIView *)view done:(NSString *)text operationId:(NSString *)given finished:(void (^)(NSDictionary *))block;
@end

// One remote write with the stock flow: «Saving…» HUD, done HUD (or «not read back yet»), an
// unknown result asks «Check» (read-only reconcile, never a resend), failures as a text HUD.
// intent: the unresolved latch key (refused while unresolved). NO: nothing was sent.
BOOL CGXRunMutationWithFeedback(UIView *view, CGXAPICore *core, NSString *operation, NSDictionary *parameters, NSString *intent, NSString *reconcile, NSString *doneText, void (^finished)(NSDictionary *receipt));
// The same with the operation ID the trusted host bound private data to (PIN, account authorization).
BOOL CGXRunMutationWithOperationID(UIView *view, CGXAPICore *core, NSString *operation, NSDictionary *parameters, NSString *intent, NSString *reconcile, NSString *doneText, NSString *operationId, void (^finished)(NSDictionary *receipt));

void CGXRetainPresentedFlow(id flow);
void CGXReleasePresentedFlow(id flow);
