// CGXPlanPartView — the agent's work plan inside a task history (prototype
// css/codex.css .cx-plan, Codex capability «codex.plan»): header "Plan" with the sliders
// glyph and, while proposed, a blue "waiting for approval"; numbered steps in glossy
// circles that turn into jade checks when done (the text dims); while proposed,
// "Change" / "Run the plan" (44 pt, white / green). The view never accepts the
// plan by itself: the app sends the decision and sets `state` when confirmed.
// Light/dark, VoiceOver (each step reads its number and done state).
#import "CGXPartView.h"

typedef enum { CGXPlanProposed = 0, CGXPlanAccepted, CGXPlanFinished } CGXPlanState;

@interface CGXPlanStep : NSObject
+ (id)stepWithText:(NSString *)text done:(BOOL)done;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) BOOL done;
@end

@class CGXPlanPartView;
@protocol CGXPlanPartViewDelegate <NSObject>
@optional
- (void)planPartDidAccept:(CGXPlanPartView *)part;  // "Run the plan"
- (void)planPartDidAskToEdit:(CGXPlanPartView *)part; // "Change": the app focuses its composer
@end

@interface CGXPlanPartView : CGXPartView
@property (nonatomic, copy) NSArray *steps;   // CGXPlanStep
@property (nonatomic, assign) CGXPlanState state;
@property (nonatomic, assign) BOOL busy;      // acceptance sent, waiting for the service
@property (nonatomic, assign) id<CGXPlanPartViewDelegate> planDelegate;
@end
