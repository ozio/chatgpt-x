#import <UIKit/UIKit.h>
#import "CGXWebLoginController.h"
@interface CGXWebRootController:UIViewController<CGXWebSessionDelegate,CGXWebLoginControllerDelegate>{
    CGXWebSession *_session;CGXWebLoginController *_login;NSDictionary *_lastLogin;
    UILabel *_heading,*_message,*_requirements;UIButton *_signIn,*_signOut,*_retry,*_renew;UIActivityIndicatorView *_spinner;
    NSTimer *_renewalTimer;BOOL _started,_active;NSUInteger _events,_signOuts,_cancellations;
}
- (id)initWithSession:(CGXWebSession *)session;
- (void)start;
- (void)activate;
- (void)deactivate;
- (void)writeReceipt;
@end
