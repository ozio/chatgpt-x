#import <UIKit/UIKit.h>

@class CGXAPICore;

NSArray *CGXSettingsRows(CGXAPICore *core);
NSArray *CGXSettingsPrivacyEntries(CGXAPICore *core);
UIViewController *CGXCreateSettings(CGXAPICore *core, NSString *key);
