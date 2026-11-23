// CGXSetupStepsView — a short list of setup steps in the iOS 6 Setup Assistant
// manner, on linen: a 24 pt mark, a bold title and an optional grey second line.
//   Pending  glossy grey circle with the step number; dim title (instructions)
//   Busy     stock grey spinner
//   Done     jade circle with a white check
//   Failed   red circle with «!»; the detail turns red
// Used for pairing a computer (instructions before, progress during). Light/dark,
// VoiceOver (one element per step with its state).
#import <UIKit/UIKit.h>

typedef enum { CGXSetupStepPending = 0, CGXSetupStepBusy, CGXSetupStepDone, CGXSetupStepFailed } CGXSetupStepState;

@interface CGXSetupStep : NSObject
+ (CGXSetupStep *)stepWithTitle:(NSString *)title detail:(NSString *)detail state:(CGXSetupStepState)state;
@property (nonatomic, copy) NSString *title, *detail;
@property (nonatomic, assign) CGXSetupStepState state;
@end

@interface CGXSetupStepsView : UIView
@property (nonatomic, copy) NSArray *steps; // CGXSetupStep; setting re-renders
@property (nonatomic, assign) BOOL dimsPending; // default YES: pending titles in grey (progress); NO for instructions
- (CGFloat)heightForWidth:(CGFloat)width;
@end
