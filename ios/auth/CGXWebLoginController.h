#import <UIKit/UIKit.h>
#import "CGXWebSession.h"
@class CGXWebLoginController;
@protocol CGXWebLoginControllerDelegate<NSObject>
- (void)loginControllerCancelled:(CGXWebLoginController *)controller;
@optional
// Main-document navigation for native chrome (host strip, load progress). Read-only.
- (void)loginController:(CGXWebLoginController *)controller didNavigateToURL:(NSURL *)url loading:(BOOL)loading;
@end
@interface CGXWebLoginController:UIViewController<UIWebViewDelegate>{
    CGXWebSession *_session;NSUInteger _generation;
    id<CGXWebLoginControllerDelegate> _delegate;
    UIWebView *_web;UIView *_cover;UILabel *_message;UIButton *_retry;
    UIActivityIndicatorView *_spinner;NSTimer *_timer;
    NSString *_nonce;NSDate *_probeStarted,*_lastAttempt;
    BOOL _waitingForContent; NSUInteger _contentChecks;
    BOOL _onChatGPT,_completionRequested,_stopped,_googleSeen,_submitted;
    NSInteger _webStatus;NSUInteger _documentCount;
}
@property(nonatomic,assign)id<CGXWebLoginControllerDelegate> delegate;
- (id)initWithSession:(CGXWebSession *)session generation:(NSUInteger)generation;
- (void)sessionChanged;
- (void)stop;
- (NSDictionary *)diagnostics;
@end
