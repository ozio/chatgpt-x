#import <UIKit/UIKit.h>

@class CGXAPICore;

UIViewController *CGXCreateConnectorSettings(CGXAPICore *core, NSString *connectorId);
UIViewController *CGXCreateAppsSettings(CGXAPICore *core);
UIViewController *CGXCreateAppPermissionsSettings(CGXAPICore *core);
