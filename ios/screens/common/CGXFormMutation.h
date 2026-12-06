#import <UIKit/UIKit.h>

@class CGXAPICore, CGXFormViewController;
BOOL CGXRunFormMutation(CGXFormViewController *form, CGXAPICore *core, NSString *operation, NSDictionary *parameters,
                        NSString *intent, NSString *reconcile, NSString *doneText, void (^finished)(NSDictionary *receipt));
