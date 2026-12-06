#import <UIKit/UIKit.h>

@class CGXAPICore;

typedef void (^CGXSettingsMutationResult)(NSString *outcome, NSDictionary *receipt);
NSString *CGXSettingYesNo(id value);
UIView *CGXSettingsHUDView(UIViewController *controller);
BOOL CGXRunSettingsMutation(UIView *view, CGXAPICore *core, NSString *operation, NSDictionary *parameters,
                            NSString *intent, NSString *reconcile, NSString *done, CGXSettingsMutationResult finished);
