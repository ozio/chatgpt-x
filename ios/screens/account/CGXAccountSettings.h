#import <UIKit/UIKit.h>

@class CGXAPICore;

NSArray *CGXAccountSettingsEntries(CGXAPICore *core);
UIViewController *CGXCreateAccountSettingsScreen(CGXAPICore *core, NSString *key);
