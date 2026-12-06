#import <UIKit/UIKit.h>
#import "CGXWelcomeViewController.h"
@class CGXChatWelcomeController;
@protocol CGXChatWelcomeDelegate <NSObject>
- (void)welcomeDidRequestSignIn:(CGXChatWelcomeController *)controller;
@end
// Launch / signed-out screen (the kit's CGXWelcomeViewController): restoring the
// saved session, or "Log in" with the service page in the kit's web frame.
@interface CGXChatWelcomeController : CGXWelcomeViewController
@property (nonatomic, assign) id<CGXChatWelcomeDelegate> chatDelegate;
- (void)applySessionSummary:(NSDictionary *)summary notice:(NSString *)notice;
@end
