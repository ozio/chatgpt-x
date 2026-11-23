// CGXWelcomeViewController — first launch / signed-out screen (app.css .welcome):
// dark linen, the bare white embossed brand mark, «ChatGPT X», large green
// «Войти» (and dark «Создать аккаунт» when available) and a short footnote
// (by default: an unofficial app, not affiliated with OpenAI).
// States: idle; checking (spinner + status, buttons hidden: restoring a saved
// login); error (amber/red lamp + text above the buttons); signed out (note).
#import <UIKit/UIKit.h>

typedef enum {
    CGXWelcomeIdle = 0,
    CGXWelcomeChecking,   // «Проверяю сохранённый вход…»
    CGXWelcomeError,      // statusText in the error line, buttons stay
    CGXWelcomeSignedOut   // «Вы вышли…» note, buttons stay
} CGXWelcomeState;

@class CGXWelcomeViewController;
@protocol CGXWelcomeViewControllerDelegate <NSObject>
- (void)welcomeDidTapSignIn:(CGXWelcomeViewController *)welcome;
@optional
- (void)welcomeDidTapSignUp:(CGXWelcomeViewController *)welcome;
@end

@interface CGXWelcomeViewController : UIViewController
@property (nonatomic, assign) CGXWelcomeState state;
@property (nonatomic, copy) NSString *statusText;    // nil: the default text of the state
@property (nonatomic, copy) NSString *appTitle;      // «ChatGPT X»
@property (nonatomic, copy) NSString *message;       // optional line under the title (nil: none)
@property (nonatomic, copy) NSString *footnote;      // bottom note
@property (nonatomic, assign) BOOL signUpAvailable;  // «Создать аккаунт»
@property (nonatomic, assign) id<CGXWelcomeViewControllerDelegate> delegate;
- (void)setState:(CGXWelcomeState)state text:(NSString *)text;
+ (UIImage *)logoImage; // 108×110 canvas: bare white embossed mark (104 pt, centre 54,52)
+ (CGFloat)logoTopForHeight:(CGFloat)height; // logo top in a view of this height (CGXLaunchView rises to it)
@end
