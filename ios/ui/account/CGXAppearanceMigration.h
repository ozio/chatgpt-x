#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

// Import the previous explicit appearance when the current preferences store is absent.
BOOL CGXMigrateChatAppearance(CGXAPICore *core, NSString *preferencesPath, id explicitChoice);
