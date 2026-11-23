#import "../localization/CGXLocalization.h"
#import "CGXChatWelcomeController.h"

@interface CGXChatWelcomeController () <CGXWelcomeViewControllerDelegate>
@end

@implementation CGXChatWelcomeController
@synthesize chatDelegate = _chatDelegate;

- (id)init {
    if ((self = [super init])) {
        self.delegate = self;
        self.appTitle = @"ChatGPT X";
        self.message = nil;
        self.footnote = CGXL(@"Unofficial app. Not affiliated with OpenAI.");
        self.signUpAvailable = NO; // no separate sign-up path in this build
        [self setState:CGXWelcomeChecking text:CGXL(@"Restoring session…")];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.accessibilityIdentifier = @"chat.welcome";
}

- (void)applySessionSummary:(NSDictionary *)summary notice:(NSString *)notice {
    NSString *state = [summary objectForKey:@"state"];
    if (!summary || [state isEqual:@"validating"]) [self setState:CGXWelcomeChecking text:CGXL(@"Restoring session…")];
    else if (notice.length) [self setState:CGXWelcomeError text:notice];
    else if ([state isEqual:@"login_required"] || [state isEqual:@"recovery_required"]) [self setState:CGXWelcomeIdle text:nil];
    else [self setState:CGXWelcomeIdle text:nil];
}

- (void)welcomeDidTapSignIn:(CGXWelcomeViewController *)welcome { (void)welcome; [_chatDelegate welcomeDidRequestSignIn:self]; }
@end
