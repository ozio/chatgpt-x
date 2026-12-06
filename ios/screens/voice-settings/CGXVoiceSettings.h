#import <UIKit/UIKit.h>

@class CGXAPICore;

UIViewController *CGXCreateVoiceSession(CGXAPICore *core, NSString *conversationId);
UIViewController *CGXCreateVoicePreferences(CGXAPICore *core);
