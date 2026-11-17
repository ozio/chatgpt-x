// RCSetupStepsView — a short list of setup steps in the iOS 6 Setup Assistant
// manner, on linen: a 24 pt mark, a bold title and an optional grey second line.
//   Pending  glossy grey circle with the step number; dim title (instructions)
//   Busy     stock grey spinner
//   Done     jade circle with a white check
//   Failed   red circle with «!»; the detail turns red
// Used for pairing a computer (instructions before, progress during). Light/dark,
// VoiceOver (one element per step with its state).
#import <UIKit/UIKit.h>

typedef enum { RCSetupStepPending = 0, RCSetupStepBusy, RCSetupStepDone, RCSetupStepFailed } RCSetupStepState;

@interface RCSetupStep : NSObject
+ (RCSetupStep *)stepWithTitle:(NSString *)title detail:(NSString *)detail state:(RCSetupStepState)state;
@property (nonatomic, copy) NSString *title, *detail;
@property (nonatomic, assign) RCSetupStepState state;
@end

@interface RCSetupStepsView : UIView
@property (nonatomic, copy) NSArray *steps; // RCSetupStep; setting re-renders
@property (nonatomic, assign) BOOL dimsPending; // default YES: pending titles in grey (progress); NO for instructions
- (CGFloat)heightForWidth:(CGFloat)width;
@end
