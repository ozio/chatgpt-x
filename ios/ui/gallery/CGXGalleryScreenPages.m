// Gallery pages for the shell screens and small elements (second kit pass).
// Offline demos only: every "service" answer is a local timer.
#import "CGXGalleryPages.h"
#import "CGXEmptyChatView.h"
#import "CGXTransition.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXButton.h"
#import "CGXHUD.h"
#import "CGXTextSizeSlider.h"
#import "CGXSegmentedControl.h"
#import "CGXAccountHeaderView.h"
#import "CGXSwipeToDelete.h"
#import "CGXSelectTextViewController.h"
#import "CGXWelcomeViewController.h"
#import "CGXLaunchView.h"
#import "CGXWebFrameController.h"
#import "CGXVoiceViewController.h"
#import "CGXPINViewController.h"
#import <objc/runtime.h>
#import "CGXImageViewerController.h"
#import "CGXScannerViewController.h"
#import "CGXGridViewController.h"
#import "CGXRefreshControl.h"
#import "CGXTranslateViewController.h"
#import "CGXSourcesSheet.h"
#import "CGXShareLinkSheet.h"
#import "CGXReportViewController.h"
#import "CGXSVGView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

static UIImage *CGXDemoArt(unsigned top, unsigned bottom, CGSize size) {
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect r = CGRectMake(0, 0, size.width, size.height);
    CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(top), CGXHex(bottom), nil], nil);
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .55).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(size.width * .62, size.height * .14, size.width * .18, size.width * .18));
    CGContextSetFillColorWithColor(ctx, CGXHexA(0x10301f, .45).CGColor);
    CGContextMoveToPoint(ctx, 0, size.height);
    CGContextAddLineToPoint(ctx, size.width * .35, size.height * .5);
    CGContextAddLineToPoint(ctx, size.width * .6, size.height * .78);
    CGContextAddLineToPoint(ctx, size.width * .8, size.height * .6);
    CGContextAddLineToPoint(ctx, size.width, size.height);
    CGContextFillPath(ctx);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static NSString *CGXDemoAnswer(void) { return CGXKitL(@"For the city, a hybrid or city bike works well.\n\nA step-through frame is comfortable in everyday clothes, an internal gear hub needs less maintenance, and fenders and a rack are usually included.\n\nBudget: from 35,000 ₽ and up."); }

@interface CGXGalleryPage (Shells)
- (CGXButton *)addDemoButton:(NSString *)title action:(SEL)action;
- (UINavigationController *)presentJade:(UIViewController *)vc;
@end

@implementation CGXGalleryPage (Shells)
- (CGXButton *)addDemoButton:(NSString *)title action:(SEL)action {
    CGXButton *b = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:title];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    UIView *wrap = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 52)] autorelease];
    b.frame = CGRectMake(0, 0, 300, 44);
    b.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [wrap addSubview:b];
    [self addInsetView:wrap height:52];
    return b;
}
- (UINavigationController *)presentJade:(UIViewController *)vc {
    UINavigationController *nav = [vc isKindOfClass:[UINavigationController class]] ? (UINavigationController *)vc : [[[UINavigationController alloc] initWithRootViewController:vc] autorelease];
    if (nav != vc) [CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
    [self presentViewController:nav animated:YES completion:nil];
    return nav;
}
@end

static void CGXDemoDismiss(UIViewController *vc) {
    UIViewController *p = vc.presentingViewController;
    while (p.presentingViewController) p = p.presentingViewController;
    [p dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Small elements

@interface CGXGalleryControlsPage () <CGXSwipeToDeleteDelegate, UITableViewDataSource, UITableViewDelegate> {
    UILabel *_preview;
    CGXSwipeToDelete *_swipeLight, *_swipeDark;
    UITableView *_light, *_dark;
    NSMutableArray *_lightRows, *_darkRows;
}
@end

@implementation CGXGalleryControlsPage
- (id)init {
    if ((self = [super init])) {
        _lightRows = [[NSMutableArray alloc] initWithObjects:CGXKitL(@"How to choose a bike"), CGXKitL(@"Weekly menu"), CGXKitL(@"Email to landlord"), nil];
        _darkRows = [[NSMutableArray alloc] initWithObjects:CGXKitL(@"Trip plan to Kazan"), CGXKitL(@"Contract translation"), CGXKitL(@"Gift ideas"), nil];
    }
    return self;
}
- (void)dealloc {
    [_swipeLight detach]; [_swipeDark detach];
    [_swipeLight release]; [_swipeDark release]; _light.dataSource = nil; _dark.dataSource = nil; _light.delegate = nil; _dark.delegate = nil;
    [_light release]; [_dark release]; [_preview release]; [_lightRows release]; [_darkRows release];
    [super dealloc];
}

- (void)build {
    [self addCaption:CGXKitL(@"Text size")];
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 120)] autorelease];
    box.backgroundColor = [CGXTheme cardColor];
    box.layer.cornerRadius = 9; box.layer.borderWidth = 1; box.layer.borderColor = [CGXTheme cardStrokeColor].CGColor;
    [_preview release];
    _preview = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, 268, 50)];
    _preview.backgroundColor = [UIColor clearColor];
    _preview.textColor = [CGXTheme answerTextColor];
    _preview.font = [CGXTheme bodyFontForSize:[CGXTheme textSize]];
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    CGXLabelSetText(_preview, CGXKitL(@"This is how ChatGPT answers and your messages will look."));
    [box addSubview:_preview];
    CGXTextSizeSlider *slider = [[[CGXTextSizeSlider alloc] initWithFrame:CGRectMake(16, 70, 268, 44)] autorelease];
    slider.showsStepName = YES;
    slider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [slider addTarget:self action:@selector(sizeMoved:) forControlEvents:UIControlEventValueChanged];
    [box addSubview:slider];
    [self addInsetView:box height:124];
    [self addNote:CGXKitL(@"The slider only changes the sample on this page; the global size is the toggle in the component list.")];

    [self addCaption:CGXKitL(@"Segments: light and jade")];
    CGXSegmentedControl *light = [[[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Less"), CGXKitL(@"Normal"), CGXKitL(@"More"), nil] style:CGXSegmentedLight] autorelease];
    light.selectedSegmentIndex = 1;
    [light addTarget:self action:@selector(segment:) forControlEvents:UIControlEventValueChanged];
    [self addInsetView:light height:31];
    [self addSpace:10];
    CGXSegmentedControl *three = [[[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"All"), CGXKitL(@"Favorites"), CGXKitL(@"Deleted"), nil] style:CGXSegmentedLight] autorelease];
    [self addInsetView:three height:31];
    [self addSpace:10];
    UIImageView *bar = [[[UIImageView alloc] initWithImage:[CGXTheme navigationBarBackgroundForVariant:CGXBarVariantJade]] autorelease];
    bar.frame = CGRectMake(0, 0, 320, 44);
    bar.userInteractionEnabled = YES;
    CGXSegmentedControl *jade = [[[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"Chats"), CGXKitL(@"Projects"), nil] style:CGXSegmentedJade] autorelease];
    jade.frame = CGRectMake(60, 7, 200, 31);
    jade.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    [bar addSubview:jade];
    [self addView:bar height:44];

    [self addCaption:CGXGalleryHas(CGXGalleryCapAccountPlan) ? CGXKitL(@"Account header with plan") : CGXKitL(@"Account header")];
    CGXAccountHeaderView *h = [[[CGXAccountHeaderView alloc] initWithFrame:CGRectZero] autorelease];
    h.name = CGXKitL(@"Anna Smirnova"); h.email = @"anna@example.com"; h.planTitle = CGXGalleryHas(CGXGalleryCapAccountPlan) ? @"Plus" : nil;
    [self addView:h];
    CGXAccountHeaderView *h2 = [[[CGXAccountHeaderView alloc] initWithFrame:CGRectZero] autorelease];
    h2.name = CGXKitL(@"Ivan"); h2.email = @"ivan@example.com"; h2.planTitle = CGXGalleryHas(CGXGalleryCapAccountPlan) ? @"Free" : nil; h2.showsDisclosure = YES;
    h2.avatarImage = CGXDemoArt(0x8fb8e6, 0x2d6fb8, CGSizeMake(128, 128));
    [h2 addTarget:self action:@selector(headerTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addView:h2];

    BOOL swipe = CGXGalleryHas(CGXGalleryCapChatManagement);
    [self addCaption:swipe ? CGXKitL(@"Swipe to delete") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Swipe to delete")]];
    if (!swipe) { [self addNote:CGXKitL(@"This scenario has no chat deletion: rows do not respond to swiping.")]; }
    [_swipeLight detach]; [_swipeLight release]; _swipeLight = nil;
    [_swipeDark detach]; [_swipeDark release]; _swipeDark = nil;
    [_light release];
    _light = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 320, 160) style:UITableViewStyleGrouped];
    _light.scrollEnabled = NO; _light.dataSource = self; _light.delegate = self;
    [CGXTheme styleGroupedTableView:_light];
    [self addView:_light height:44 * _lightRows.count + 20];
    [self addNote:CGXKitL(@"Dark drawer linen:")];
    [_dark release];
    _dark = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 320, 132) style:UITableViewStylePlain];
    _dark.scrollEnabled = NO; _dark.dataSource = self; _dark.delegate = self;
    _dark.backgroundColor = [CGXTheme linenDarkColor];
    _dark.separatorColor = CGXHexA(0, .35);
    [self addView:_dark height:44 * _darkRows.count];
    if (swipe) {
        _swipeLight = [[CGXSwipeToDelete alloc] initWithTableView:_light]; _swipeLight.delegate = self;
        _swipeDark = [[CGXSwipeToDelete alloc] initWithTableView:_dark]; _swipeDark.delegate = self;
    }
    [self addSpace:12];
}

- (void)sizeMoved:(CGXTextSizeSlider *)s { _preview.font = [CGXTheme bodyFontForSize:s.value]; CGXLabelSetText(_preview, _preview.text); }
- (void)segment:(CGXSegmentedControl *)s { CGXGalleryHUD(self.view, [s.items objectAtIndex:(NSUInteger)s.selectedSegmentIndex]); }
- (void)headerTapped { CGXGalleryHUD(self.view, CGXKitL(@"Profile")); }

- (NSMutableArray *)rowsFor:(UITableView *)t { return t == _light ? _lightRows : _darkRows; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return (NSInteger)[self rowsFor:t].count; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil] autorelease];
    c.textLabel.text = [[self rowsFor:t] objectAtIndex:(NSUInteger)ip.row];
    if (t == _light) [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:ip.row count:(NSInteger)_lightRows.count]];
    else { c.textLabel.textColor = CGXHex(0xe6f2ec); c.textLabel.font = [UIFont systemFontOfSize:15]; c.textLabel.backgroundColor = [UIColor clearColor]; c.backgroundColor = [UIColor clearColor]; c.selectionStyle = UITableViewCellSelectionStyleGray; }
    return c;
}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)c forRowAtIndexPath:(NSIndexPath *)ip { if (t == _dark) c.backgroundColor = [UIColor clearColor]; }
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)ip { [t deselectRowAtIndexPath:ip animated:YES]; }
- (void)swipeToDelete:(CGXSwipeToDelete *)s deleteRowAtIndexPath:(NSIndexPath *)ip {
    UITableView *t = s == _swipeLight ? _light : _dark;
    NSMutableArray *rows = [self rowsFor:t];
    if ((NSUInteger)ip.row >= rows.count) return;
    [rows removeObjectAtIndex:(NSUInteger)ip.row];
    [t deleteRowsAtIndexPaths:[NSArray arrayWithObject:ip] withRowAnimation:UITableViewRowAnimationFade];
    CGXGalleryHUD(self.view, CGXKitL(@"Deleted"));
    [self performSelector:@selector(rebuild) withObject:nil afterDelay:.35];
}
@end

#pragma mark - Select text

@interface CGXGallerySelectPage () <CGXSelectTextViewControllerDelegate>
@end
@implementation CGXGallerySelectPage
- (void)build {
    BOOL select = CGXGalleryHas(CGXGalleryCapHoldMenu);
    [self addCaption:select ? CGXKitL(@"“Select Text”") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"“Select Text”")]];
    [self addNote:CGXKitL(@"Hold an answer → “Select Text”. Plain text without markup, matching the chat size and appearance; “Copy” copies the selection or all text.")];
    if (!select) return;
    [self addDemoButton:CGXKitL(@"Open “Selection”") action:@selector(open)];
    [self addDemoButton:CGXKitL(@"Via custom copy handler") action:@selector(openRouted)];
}
- (void)open { [self presentViewController:[CGXSelectTextViewController navigationControllerWithText:CGXDemoAnswer() delegate:nil] animated:YES completion:nil]; }
- (void)openRouted { [self presentViewController:[CGXSelectTextViewController navigationControllerWithText:CGXDemoAnswer() delegate:self] animated:YES completion:nil]; }
- (void)selectTextController:(CGXSelectTextViewController *)c copyText:(NSString *)text {
    [UIPasteboard generalPasteboard].string = text;
    [CGXHUD showText:[NSString stringWithFormat:CGXKitL(@"Copied: %d chars"), (int)text.length] kind:CGXHUDDone inView:c.view.window seconds:0];
}
@end

#pragma mark - Welcome and sign-in page frame

#pragma mark - Flip demo (logout → sign-in)

// Container showing the kit card flip: a chat front side with “Log out”, the
// signed-out welcome on the back; “Log in” flips back. Offline.
@interface CGXGalleryFlipDemo : UIViewController <CGXWelcomeViewControllerDelegate> { UINavigationController *_chat; CGXWelcomeViewController *_welcome; }
@end
@implementation CGXGalleryFlipDemo
- (void)dealloc { _welcome.delegate = nil; [_chat release]; [_welcome release]; [super dealloc]; }
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [UIColor blackColor];
    self.view = v;
    UIViewController *front = [[[UIViewController alloc] init] autorelease];
    front.title = CGXKitL(@"New chat");
    front.view.backgroundColor = [CGXTheme contentBackgroundColor];
    CGXEmptyChatView *empty = [[[CGXEmptyChatView alloc] initWithFrame:CGRectMake(0, 60, 320, 260)] autorelease];
    empty.title = CGXKitL(@"What can I help with?"); empty.message = CGXKitL(@"Demo: “Log out” flips the screen like a card.");
    empty.frame = CGRectMake(0, 40, 320, [empty heightForWidth:320]);
    [front.view addSubview:empty];
    CGXButton *out = [CGXButton buttonWithStyle:CGXButtonStyleLargeRed title:CGXKitL(@"Log out")];
    out.frame = CGRectMake(10, 340, 300, 44);
    [out addTarget:self action:@selector(signOut) forControlEvents:UIControlEventTouchUpInside];
    [front.view addSubview:out];
    front.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Close") style:UIBarButtonItemStyleBordered target:self action:@selector(close)] autorelease];
    _chat = [[UINavigationController alloc] initWithRootViewController:front];
    [CGXTheme styleNavigationBar:_chat.navigationBar variant:CGXBarVariantJade];
    _welcome = [[CGXWelcomeViewController alloc] init];
    _welcome.delegate = self;
    [_welcome setState:CGXWelcomeSignedOut text:nil];
    CGXFlipChildViewControllers(self, nil, _chat, CGXFlipFromRight, nil);
}
- (void)signOut { CGXFlipChildViewControllers(self, _chat, _welcome, CGXFlipFromLeft, nil); }
- (void)welcomeDidTapSignIn:(CGXWelcomeViewController *)w { CGXFlipChildViewControllers(self, _welcome, _chat, CGXFlipFromRight, nil); }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - Launch demo

// The kit launch screen over the screen ChatGPT X starts on: a chat (signed in)
// or the welcome screen (signed out). Appears without animation, like the system
// launch image it matches. Offline.
@interface CGXGalleryLaunchDemo : UIViewController <CGXWelcomeViewControllerDelegate> {
    UIViewController *_under; CGXLaunchView *_launch; CGXLaunchFinish _finish; NSTimeInterval _after; BOOL _status;
}
- (id)initWithFinish:(CGXLaunchFinish)finish after:(NSTimeInterval)after status:(BOOL)status;
@end
@implementation CGXGalleryLaunchDemo
- (id)initWithFinish:(CGXLaunchFinish)finish after:(NSTimeInterval)after status:(BOOL)status {
    if ((self = [super init])) { _finish = finish; _after = after; _status = status; }
    return self;
}
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_under release]; [_launch release]; [super dealloc]; }
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [UIColor blackColor];
    self.view = v;
    if (_finish == CGXLaunchFinishWelcome) {
        CGXWelcomeViewController *w = [[[CGXWelcomeViewController alloc] init] autorelease];
        w.delegate = self;
        w.state = CGXWelcomeIdle;
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:w];
        nav.navigationBarHidden = YES;
        _under = nav;
    } else {
        UIViewController *front = [[[UIViewController alloc] init] autorelease];
        front.title = CGXKitL(@"New chat");
        front.view.backgroundColor = [CGXTheme contentBackgroundColor];
        CGXEmptyChatView *empty = [[[CGXEmptyChatView alloc] initWithFrame:CGRectMake(0, 60, 320, 260)] autorelease];
        empty.title = CGXKitL(@"What can I help with?"); empty.message = CGXKitL(@"Demo: the launch screen fades into the chat.");
        empty.frame = CGRectMake(0, 40, 320, [empty heightForWidth:320]);
        [front.view addSubview:empty];
        front.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Close") style:UIBarButtonItemStyleBordered target:self action:@selector(close)] autorelease];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:front];
        [CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
        _under = nav;
    }
    [self addChildViewController:_under];
    _under.view.frame = v.bounds;
    _under.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v addSubview:_under.view];
    [_under didMoveToParentViewController:self];
    _launch = [[CGXLaunchView alloc] initWithFrame:v.bounds];
    _launch.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [v addSubview:_launch];
    if (_status) [_launch showStatusAfterDelay:1.5];
    [self performSelector:@selector(finishLaunch) withObject:nil afterDelay:_after];
}
- (void)finishLaunch { [_launch finish:_finish completion:nil]; }
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)welcomeDidTapSignIn:(CGXWelcomeViewController *)w { (void)w; [self close]; }
@end

@interface CGXGalleryWelcomePage () <CGXWelcomeViewControllerDelegate, CGXWebFrameControllerDelegate> { CGXWebFrameController *_frame; NSTimer *_timer; }
@end
@implementation CGXGalleryWelcomePage
- (void)dealloc { [_timer invalidate]; [_frame release]; [super dealloc]; }
- (void)build {
    [self addCaption:CGXKitL(@"Welcome and sign-in")];
    [self addNote:CGXKitL(@"First launch and logging out. The logo is the white embossed mark without a tile (CGXBrandMarkEmbossedWhite).")];
    [self addDemoButton:CGXKitL(@"Welcome") action:@selector(open)];
    [self addDemoButton:CGXKitL(@"Checking saved login") action:@selector(openChecking)];
    [self addDemoButton:CGXKitL(@"Login error") action:@selector(openError)];
    [self addDemoButton:CGXKitL(@"After logout") action:@selector(openSignedOut)];
    [self addDemoButton:CGXKitL(@"Logout: flip to sign-in") action:@selector(openFlip)];
    [self addCaption:CGXKitL(@"Launch")];
    [self addNote:CGXKitL(@"CGXLaunchView matches the launch image (Default*.png): only the white mark in the centre, no text or spinner. It leaves once the app knows what to show: fades into the chat or raises the mark to its place on the welcome screen.")];
    [self addDemoButton:CGXKitL(@"Launch → chat") action:@selector(openLaunchChat)];
    [self addDemoButton:CGXKitL(@"Launch → welcome (long restore)") action:@selector(openLaunchWelcome)];
    [self addDemoButton:CGXKitL(@"Launch without transition (10 s)") action:@selector(openLaunchHold)];
    [self addCaption:CGXKitL(@"Sign-in page frame")];
    [self addNote:CGXKitL(@"The real service page is the app’s WebView; here a schematic is shown instead.")];
    [self addDemoButton:CGXKitL(@"Sign-in page") action:@selector(openWithDrawer)];
    [self addDemoButton:CGXKitL(@"Sign-in page with error") action:@selector(openFrameError)];
}
- (void)showWelcome:(CGXWelcomeState)state {
    CGXWelcomeViewController *w = [[[CGXWelcomeViewController alloc] init] autorelease];
    w.delegate = self;
    w.state = state;
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:w] autorelease];
    nav.navigationBarHidden = YES;
    [self presentViewController:nav animated:YES completion:nil];
    if (state == CGXWelcomeChecking) { [_timer invalidate]; _timer = [NSTimer scheduledTimerWithTimeInterval:2.5 target:self selector:@selector(checked:) userInfo:w repeats:NO]; }
}
- (void)checked:(NSTimer *)t { _timer = nil; [(CGXWelcomeViewController *)t.userInfo setState:CGXWelcomeIdle]; }
- (void)open { [self showWelcome:CGXWelcomeIdle]; }
- (void)openChecking { [self showWelcome:CGXWelcomeChecking]; }
- (void)openError { [self showWelcome:CGXWelcomeError]; }
- (void)openSignedOut { [self showWelcome:CGXWelcomeSignedOut]; }
- (void)showLaunch:(CGXLaunchFinish)finish after:(NSTimeInterval)after status:(BOOL)status {
    [self presentViewController:[[[CGXGalleryLaunchDemo alloc] initWithFinish:finish after:after status:status] autorelease] animated:NO completion:nil];
}
- (void)openLaunchChat { [self showLaunch:CGXLaunchFinishContent after:1 status:NO]; }
- (void)openLaunchWelcome { [self showLaunch:CGXLaunchFinishWelcome after:3.5 status:YES]; }
- (void)openLaunchHold { [self showLaunch:CGXLaunchFinishContent after:10 status:NO]; }
- (void)openFlip { [self presentViewController:[[[CGXGalleryFlipDemo alloc] init] autorelease] animated:YES completion:nil]; }
- (void)openVariant:(NSNumber *)n {
    switch (n.intValue) { case 3: [self openChecking]; break; case 4: [self openError]; break; case 5: [self openSignedOut]; break; case 6: [self openFlip]; break; case 8: [self openLaunchHold]; break; case 9: [self openLaunchWelcome]; break; default: [self openFrameError]; }
}
- (UIView *)schematicPage {
    UIView *p = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 400)] autorelease];
    p.backgroundColor = [UIColor whiteColor];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(20, 40, 280, 120)] autorelease];
    l.font = [UIFont systemFontOfSize:15]; l.textColor = CGXHex(0x888888); l.textAlignment = NSTextAlignmentCenter;
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    CGXLabelSetText(l, CGXKitL(@"Here the app displays its service sign-in page (WebView). After logging in, you return to ChatGPT X."));
    [p addSubview:l];
    return p;
}
- (void)showFrame:(BOOL)error from:(UIViewController *)host {
    [_frame release];
    _frame = [[CGXWebFrameController alloc] initWithContentView:[self schematicPage] title:CGXKitL(@"Log In")];
    _frame.delegate = self;
    _frame.host = @"auth.openai.com";
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:_frame] autorelease];
    [CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
    [(host ? host : self) presentViewController:nav animated:YES completion:nil];
    [_frame setProgress:.1 animated:NO];
    [_frame setProgress:.3 animated:YES];
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:.9 target:self selector:@selector(loaded:) userInfo:[NSNumber numberWithBool:error] repeats:NO];
}
- (void)loaded:(NSTimer *)t {
    _timer = nil;
    [_frame setProgress:1 animated:YES];
    if ([t.userInfo boolValue]) [_frame showErrorText:CGXKitL(@"The page did not load. Check your connection.") actionTitle:CGXKitL(@"Retry")];
}
- (void)openWithDrawer { [self showFrame:NO from:nil]; }
- (void)openFrameError { [self showFrame:YES from:nil]; }
- (void)welcomeDidTapSignIn:(CGXWelcomeViewController *)w { [self showFrame:NO from:w]; }
- (void)webFrameDidCancel:(CGXWebFrameController *)f { [_timer invalidate]; _timer = nil; CGXDemoDismiss(f); }
- (void)webFrameDidTapErrorAction:(CGXWebFrameController *)f { [f hideError]; [f setProgress:.3 animated:YES]; [_timer invalidate]; _timer = [NSTimer scheduledTimerWithTimeInterval:.9 target:self selector:@selector(loaded:) userInfo:[NSNumber numberWithBool:NO] repeats:NO]; }
@end

#pragma mark - Voice

@interface CGXGalleryVoicePage () <CGXVoiceViewControllerDelegate> { CGXVoiceViewController *_voice; NSTimer *_timer, *_levels; NSUInteger _turn; double _t; }
@end
@implementation CGXGalleryVoicePage
- (void)dealloc { [_timer invalidate]; [_levels invalidate]; [_voice release]; [super dealloc]; }
// A made-up voice for the orb: syllables about four a second under a slower phrase
// swell, quieter for the user than for the answer, silent in the other states.
- (void)levelTick {
    if (!_voice.presentingViewController && _t > 1) { [_levels invalidate]; _levels = nil; return; } // closed by any route
    _t += 1.0 / 30;
    BOOL speaking = _voice.state == CGXVoiceSpeaking;
    double syllable = pow(MAX(0, sin(_t * 2 * M_PI * 4.3)), 2), phrase = .55 + .45 * sin(_t * 2 * M_PI * .6);
    _voice.level = (speaking || _voice.state == CGXVoiceListening) ? (speaking ? .9 : .6) * syllable * phrase + .05 * (double)arc4random_uniform(100) / 100 : 0;
}
- (void)build {
    BOOL voice = CGXGalleryHas(CGXGalleryCapVoice);
    [self addCaption:voice ? CGXKitL(@"Turn-by-turn voice") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Voice")]];
    [self addNote:CGXKitL(@"Record → answer → read aloud. Tap the orb to finish your phrase; tap during the answer to interrupt. The transcript and limits appear when the scenario includes them.")];
    if (!voice) return;
    [self addDemoButton:CGXKitL(@"Voice conversation") action:@selector(open)];
    [self addDemoButton:CGXKitL(@"Thinking") action:@selector(openThinking)];
    [self addDemoButton:CGXKitL(@"Speaking") action:@selector(openSpeaking)];
    [self addDemoButton:CGXKitL(@"Poor connection") action:@selector(openReconnecting)];
    if (CGXGalleryHas(CGXGalleryCapVoiceTranscript)) [self addDemoButton:CGXKitL(@"Limit reached") action:@selector(openLimit)];
}
- (void)showVoice:(CGXVoiceState)s {
    [_voice release];
    _voice = [[CGXVoiceViewController alloc] init];
    _voice.delegate = self;
    _voice.showsTranscriptToggle = CGXGalleryHas(CGXGalleryCapVoiceTranscript);
    _voice.showsSettings = CGXGalleryHas(CGXGalleryCapVoiceTranscript);
    _voice.transcriptShown = CGXGalleryHas(CGXGalleryCapVoiceTranscript);
    _voice.state = s;
    _turn = 0;
    if (s == CGXVoiceSpeaking || s == CGXVoiceThinking) { [_voice appendTranscriptLine:CGXKitL(@"What is the weather in Kazan tomorrow?") speaker:CGXKitL(@"You")]; if (s == CGXVoiceSpeaking) [_voice appendTranscriptLine:CGXKitL(@"Around freezing and sleet tomorrow.") speaker:@"ChatGPT"]; }
    _voice.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [_levels invalidate]; _t = 0;
    _levels = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 target:self selector:@selector(levelTick) userInfo:nil repeats:YES];
    [self presentViewController:_voice animated:YES completion:nil];
}
- (void)open { [self showVoice:CGXVoiceListening]; }
- (void)openThinking { [self showVoice:CGXVoiceThinking]; }
- (void)openSpeaking { [self showVoice:CGXVoiceSpeaking]; }
- (void)openReconnecting { [self showVoice:CGXVoiceReconnecting]; }
- (void)openLimit { [self showVoice:CGXVoiceError]; _voice.stateText = CGXKitL(@"Limit reached"); _voice.noticeText = CGXKitL(@"Voice mode limit reached. Resets tomorrow at 03:00. You can continue by text in the same chat."); }
- (void)openVariant:(NSNumber *)n { switch (n.intValue) { case 3: [self openThinking]; break; case 4: [self openSpeaking]; break; case 5: [self openReconnecting]; break; case 6: [self open]; _voice.muted = YES; break; default: [self openLimit]; } }
- (void)step:(NSTimer *)t {
    _timer = nil;
    NSArray *q = [NSArray arrayWithObjects:CGXKitL(@"What is the weather in Kazan tomorrow?"), CGXKitL(@"What should I wear?"), CGXKitL(@"Thanks!"), nil];
    NSArray *a = [NSArray arrayWithObjects:CGXKitL(@"Around freezing and sleet tomorrow."), CGXKitL(@"A warm jacket and waterproof shoes."), CGXKitL(@"You’re welcome! Have a nice day."), nil];
    switch (_voice.state) {
        case CGXVoiceSending: [_voice appendTranscriptLine:[q objectAtIndex:_turn % 3] speaker:CGXKitL(@"You")]; _voice.state = CGXVoiceThinking; _timer = [NSTimer scheduledTimerWithTimeInterval:1.4 target:self selector:@selector(step:) userInfo:nil repeats:NO]; break;
        case CGXVoiceThinking: [_voice appendTranscriptLine:[a objectAtIndex:_turn % 3] speaker:@"ChatGPT"]; _turn++; _voice.state = CGXVoiceSpeaking; _timer = [NSTimer scheduledTimerWithTimeInterval:3.2 target:self selector:@selector(step:) userInfo:nil repeats:NO]; break;
        case CGXVoiceSpeaking: _voice.state = CGXVoiceListening; break;
        default: break;
    }
}
- (void)voiceDidTapOrb:(CGXVoiceViewController *)v {
    if (v.state == CGXVoiceListening && !v.muted) { v.state = CGXVoiceSending; [_timer invalidate]; _timer = [NSTimer scheduledTimerWithTimeInterval:.9 target:self selector:@selector(step:) userInfo:nil repeats:NO]; }
    else if (v.state == CGXVoiceSpeaking) { [_timer invalidate]; _timer = nil; v.state = CGXVoiceListening; }
    else if (v.state == CGXVoiceReconnecting) v.state = CGXVoiceListening;
}
- (void)voiceDidEnd:(CGXVoiceViewController *)v { [_timer invalidate]; _timer = nil; [_levels invalidate]; _levels = nil; [self dismissViewControllerAnimated:YES completion:^{ CGXGalleryHUD(self.view, CGXKitL(@"Conversation saved in chat")); }]; }
- (void)voiceDidTapSettings:(CGXVoiceViewController *)v { CGXGalleryHUD(v.view, CGXKitL(@"Voice and language")); }
@end

#pragma mark - PIN

@interface CGXGalleryPINPage () <CGXPINViewControllerDelegate>
@end
@implementation CGXGalleryPINPage
- (void)build {
    BOOL locked = CGXGalleryHas(CGXGalleryCapLockedChats);
    [self addCaption:locked ? CGXKitL(@"Locked chats") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Locked chats")]];
    [self addNote:CGXKitL(@"The app stores and verifies the PIN; the kit only shows the keypad. In this demo the valid PIN is 1234.")];
    if (!locked) return;
    [self addDemoButton:CGXKitL(@"Enter PIN") action:@selector(open)];
    [self addDemoButton:CGXKitL(@"Create PIN") action:@selector(openSet)];
    [self addDemoButton:CGXKitL(@"Too many attempts") action:@selector(openLocked)];
    [self addDemoButton:CGXKitL(@"Checking with the service") action:@selector(openChecking)];
    [self addDemoButton:CGXKitL(@"Locked for 5 min") action:@selector(openLongLock)];
}
- (CGXPINViewController *)show:(CGXPINMode)mode {
    CGXPINViewController *p = [[[CGXPINViewController alloc] initWithMode:mode] autorelease];
    p.delegate = self;
    p.message = mode == CGXPINModeUnlock ? CGXKitL(@"Chats locked with a PIN are hidden from the list and search.") : CGXKitL(@"4 digits. A forgotten PIN cannot be recovered — only reset along with locked chats.");
    [self presentJade:p];
    return p;
}
- (void)open { [self show:CGXPINModeUnlock]; }
- (void)openSet { [self show:CGXPINModeSet]; }
- (void)openLocked { CGXPINViewController *p = [self show:CGXPINModeUnlock]; [p view]; [p lockForSeconds:30]; }
// checking: the app verifies asynchronously (locked.pin.verify); the demo answers after 1.5 s.
- (void)openChecking { CGXPINViewController *p = [self show:CGXPINModeUnlock]; p.titleText = CGXKitL(@"Enter PIN"); objc_setAssociatedObject(p, "async", @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
- (void)openLongLock { CGXPINViewController *p = [self show:CGXPINModeUnlock]; [p view]; [p lockForSeconds:300]; }
- (void)openVariant:(NSNumber *)n { if (n.intValue == 3) [self openSet]; else if (n.intValue == 4) { CGXPINViewController *p = [self show:CGXPINModeUnlock]; [p view]; [p showError:CGXKitL(@"Wrong PIN")]; } else [self openLocked]; }
- (BOOL)pinController:(CGXPINViewController *)c checkPIN:(NSString *)pin {
    if (objc_getAssociatedObject(c, "async")) {
        c.checking = YES; BOOL ok = [pin isEqualToString:@"1234"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (ok) [self dismissViewControllerAnimated:YES completion:^{ CGXGalleryHUD(self.view, CGXKitL(@"Unlocked")); }]; else [c showError:CGXKitL(@"Wrong PIN")];
        });
        return YES;
    }
    if ([pin isEqualToString:@"1234"]) { [self dismissViewControllerAnimated:YES completion:^{ CGXGalleryHUD(self.view, CGXKitL(@"Unlocked")); }]; return YES; }
    if (c.failures + 1 >= 3) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [c lockForSeconds:30]; }); // privacy.locked_retry_limits
    return NO;
}
- (void)pinController:(CGXPINViewController *)c didSetPIN:(NSString *)pin { [self dismissViewControllerAnimated:YES completion:^{ CGXGalleryHUD(self.view, CGXKitL(@"PIN set")); }]; }
- (void)pinControllerDidCancel:(CGXPINViewController *)c { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

#pragma mark - Image viewer and scanner

@interface CGXGalleryMediaPage () <CGXImageViewerControllerDelegate, CGXScannerViewControllerDelegate, UIActionSheetDelegate> { CGXScannerViewController *_scanner; NSMutableArray *_pages; }
@end
@implementation CGXGalleryMediaPage
- (void)dealloc { [_scanner release]; [_pages release]; [super dealloc]; }
- (void)build {
    BOOL viewer = CGXGalleryHas(CGXGalleryCapImageViewer), scanner = CGXGalleryHas(CGXGalleryCapScanner);
    [self addCaption:viewer ? CGXKitL(@"Image viewer") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Image viewer")]];
    [self addNote:CGXKitL(@"Double-tap zooms in, single-tap hides the bars. “Edit” comes with image tools.")];
    if (viewer) [self addDemoButton:CGXKitL(@"Open image") action:@selector(open)];
    [self addCaption:scanner ? CGXKitL(@"Document scanner") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Scanner")]];
    [self addNote:CGXKitL(@"The app manages the camera and pages; without a camera, the viewfinder layout is shown.")];
    if (scanner) [self addDemoButton:CGXKitL(@"Scan") action:@selector(openWithDrawer)];
}
- (void)open {
    [self presentViewController:[CGXImageViewerController navigationControllerWithImage:CGXDemoArt(0x7fd7c4, 0x1e6f8a, CGSizeMake(640, 640)) caption:CGXKitL(@"Watercolor: lighthouse on a cliff at sunset") delegate:self] animated:YES completion:nil];
    CGXImageViewerController *v = (CGXImageViewerController *)[(UINavigationController *)self.presentedViewController topViewController];
    v.editAvailable = CGXGalleryHas(CGXGalleryCapImageTools);
}
// Save: busy HUD over the image, then the check (the app resolves it when Photos answers).
- (void)imageViewerDidTapSave:(CGXImageViewerController *)v { [v showHUDText:CGXKitL(@"Saving to Photos…") kind:CGXHUDBusy seconds:0]; [v performSelector:@selector(finishHUDWithText:) withObject:CGXKitL(@"Saved to Photos") afterDelay:1.2]; }
- (void)imageViewerDidTapShare:(CGXImageViewerController *)v { CGXGalleryHUD(v.view, CGXKitL(@"Share…")); }
- (void)imageViewerDidTapEdit:(CGXImageViewerController *)v { CGXGalleryHUD(v.view, CGXKitL(@"What would you like to change?")); }
- (void)openWithDrawer {
    [_pages release]; _pages = [[NSMutableArray alloc] init];
    UINavigationController *nav = [CGXScannerViewController navigationControllerWithDelegate:self];
    [_scanner release]; _scanner = [(CGXScannerViewController *)nav.topViewController retain];
    [self presentViewController:nav animated:YES completion:nil];
}
- (void)openVariant:(NSNumber *)n { [self openWithDrawer]; for (int i = 0; i < 3; i++) [self scannerDidTapShutter:_scanner]; _scanner.selectedPage = 1; }
- (void)scannerDidTapShutter:(CGXScannerViewController *)s { [_pages addObject:[NSNull null]]; s.pages = _pages; }
- (void)scannerDidCancel:(CGXScannerViewController *)s { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)scannerDidSave:(CGXScannerViewController *)s {
    if (!_pages.count) { [CGXHUD showText:CGXKitL(@"Capture at least one page") kind:CGXHUDTextOnly inView:s.view.window seconds:0]; return; }
    [self dismissViewControllerAnimated:YES completion:^{ CGXGalleryHUD(self.view, CGXKitL(@"PDF ready")); }];
}
- (void)scanner:(CGXScannerViewController *)s didSelectPageAtIndex:(NSUInteger)i {
    UIActionSheet *a = [[[UIActionSheet alloc] initWithTitle:[NSString stringWithFormat:CGXKitL(@"Page %d"), (int)i + 1] delegate:self cancelButtonTitle:CGXKitL(@"Cancel") destructiveButtonTitle:CGXKitL(@"Delete page") otherButtonTitles:CGXKitL(@"Retake"), CGXKitL(@"Rotate"), nil] autorelease];
    a.tag = (NSInteger)i;
    [a showInView:s.view];
}
- (void)actionSheet:(UIActionSheet *)a clickedButtonAtIndex:(NSInteger)b {
    if (b == a.destructiveButtonIndex && a.tag < (NSInteger)_pages.count) { [_pages removeObjectAtIndex:(NSUInteger)a.tag]; _scanner.pages = _pages; _scanner.selectedPage = -1; }
}
@end

#pragma mark - Grids

@interface CGXGalleryGridsPage () <CGXGridViewControllerDelegate>
@end
@implementation CGXGalleryGridsPage
- (void)build {
    [self addCaption:CGXKitL(@"Drawer sections")];
    [self addNote:CGXKitL(@"Images and GPTs, the library, and its folders, favorites, and grid appear when the scenario includes them.")];
    if (CGXGalleryHas(CGXGalleryCapImagesAndGPTs)) [self addDemoButton:CGXKitL(@"Images") action:@selector(open)];
    if (CGXGalleryHas(CGXGalleryCapImagesAndGPTs)) [self addDemoButton:CGXKitL(@"Images: first page") action:@selector(openRollLoading)];
    if (CGXGalleryHas(CGXGalleryCapImagesAndGPTs)) [self addDemoButton:CGXKitL(@"Images: error") action:@selector(openRollError)];
    if (CGXGalleryHas(CGXGalleryCapImagesAndGPTs)) [self addDemoButton:@"GPT" action:@selector(openGPT)];
    if (CGXGalleryHas(CGXGalleryCapLibrary)) [self addDemoButton:CGXKitL(@"Library") action:@selector(openWithDrawer)];
    if (CGXGalleryHas(CGXGalleryCapLibraryOrganize)) [self addDemoButton:CGXKitL(@"Library grid") action:@selector(openLibraryGrid)];
    if (CGXGalleryHas(CGXGalleryCapLibrary)) [self addDemoButton:CGXKitL(@"Empty library") action:@selector(openEmpty)];
}
- (void)refreshDemo:(CGXRefreshControl*)sender { [sender performSelector:@selector(endRefreshing) withObject:nil afterDelay:.8]; }
- (void)push:(CGXGridViewController *)g { g.delegate = self;CGXRefreshControl*r=[[[CGXRefreshControl alloc]init]autorelease];[r addTarget:self action:@selector(refreshDemo:)forControlEvents:UIControlEventValueChanged];(void)g.view;[r attachToTableView:g.tableView inViewController:g];g.tableView.alwaysBounceVertical=YES; [self.navigationController pushViewController:g animated:YES]; }
// The camera roll (Images). Demo photos; userInfo is the item's number, so a square
// that gets its preview fades it in.
- (NSMutableArray *)rollPhotos:(NSUInteger)count from:(NSUInteger)first {
    unsigned c[8][2] = {{0x7fd7c4, 0x1e6f8a}, {0xf5b46a, 0xd06a10}, {0xc6a1e6, 0x7a45b0}, {0x8fb8e6, 0x2d6fb8}, {0x7fdcab, 0x1e9656}, {0xffd36e, 0xe29a0e}, {0xef8378, 0xb81506}, {0xa9b6af, 0x5f6f67}};
    NSMutableArray *items = [NSMutableArray array];
    for (NSUInteger i = first; i < first + count; i++) {
        NSUInteger k = i % 8, flip = (i / 8) % 2;
        CGXGridItem *it = [CGXGridItem itemWithImage:CGXDemoArt(c[k][flip], c[k][1 - flip], CGSizeMake(150, 150)) title:[NSString stringWithFormat:CGXKitL(@"Image %d"), (int)i + 1]];
        it.userInfo = [NSNumber numberWithUnsignedInteger:i];
        [items addObject:it];
    }
    return items;
}
- (CGXGridViewController *)roll {
    return [[[CGXGridViewController alloc] initWithStyle:CGXGridStyleImages title:CGXKitL(@"Images")] autorelease];
}
// Photos, an SVG drawn natively, the preview being fetched (spinner), previews still
// coming (grey: tap one to watch it load and fade in), a picture with no preview (its
// file icon), and the count under the grid.
- (void)open {
    CGXGridViewController *g = [self roll];
    NSMutableArray *items = [self rollPhotos:12 from:0];
    NSString *svg = @"<svg viewBox=\"0 0 120 90\"><rect x=\"8\" y=\"50\" width=\"18\" height=\"32\" rx=\"2\" fill=\"#2d6fb8\"/><rect x=\"34\" y=\"30\" width=\"18\" height=\"52\" rx=\"2\" fill=\"#1e9656\"/><rect x=\"60\" y=\"40\" width=\"18\" height=\"42\" rx=\"2\" fill=\"#e29a0e\"/><rect x=\"86\" y=\"14\" width=\"18\" height=\"68\" rx=\"2\" fill=\"#b81506\"/><line x1=\"4\" y1=\"84\" x2=\"116\" y2=\"84\" stroke=\"currentColor\" stroke-width=\"2\"/></svg>";
    CGXGridItem *vector = [CGXGridItem itemWithImage:[CGXSVGView imageWithSVG:svg side:110 background:[CGXTheme cardColor]] title:@"chart.svg"];
    vector.userInfo = @"chart.svg";
    [items insertObject:vector atIndex:5];
    for (NSUInteger i = 12; i < 19; i++) {
        CGXGridItem *p = [CGXGridItem itemWithTitle:[NSString stringWithFormat:CGXKitL(@"Image %d"), (int)i + 1] subtitle:nil glyph:@"photo" tile:CGXTileBlue];
        p.photoPlaceholder = YES; p.loading = i == 12; p.userInfo = [NSNumber numberWithUnsignedInteger:i];
        [items addObject:p];
    }
    CGXGridItem *other = [CGXGridItem itemWithTitle:@"scan.heic" subtitle:nil glyph:@"file" tile:CGXTileBlue];
    other.fileIcon = YES; other.userInfo = @"scan.heic";
    [items addObject:other];
    g.sections = [NSArray arrayWithObject:[CGXGridSection sectionWithTitle:nil items:items]];
    g.footerText = CGXKitCountL(@"%lu images", items.count);
    [self push:g];
}
// Before the first page: two rows of grey squares and the spinner.
- (void)openRollLoading { CGXGridViewController *g = [self roll]; g.loadingMore = YES; g.sections = [NSArray array]; g.emptyGlyph = @"images"; [self push:g]; }
// A later page failed: the error and "Try again" under the grid; trying loads the rest.
- (void)openRollError {
    CGXGridViewController *g = [self roll];
    g.sections = [NSArray arrayWithObject:[CGXGridSection sectionWithTitle:nil items:[self rollPhotos:12 from:0]]];
    g.footerText = CGXKitL(@"Couldn’t load more images. Check your connection.");
    g.footerActionTitle = CGXKitL(@"Try again");
    [self push:g];
}
- (void)gridDidTapFooterAction:(CGXGridViewController *)g {
    g.footerText = nil; g.footerActionTitle = nil; g.loadingMore = YES;
    [self performSelector:@selector(rollLoaded:) withObject:g afterDelay:1.5];
}
- (void)rollLoaded:(CGXGridViewController *)g {
    NSMutableArray *items = [NSMutableArray arrayWithArray:[[g.sections objectAtIndex:0] items]];
    [items addObjectsFromArray:[self rollPhotos:9 from:items.count]];
    g.sections = [NSArray arrayWithObject:[CGXGridSection sectionWithTitle:nil items:items]];
    g.loadingMore = NO; g.footerText = CGXKitCountL(@"%lu images", items.count);
}
// A grey square tapped: it loads for a moment, then its preview fades in.
- (void)rollDevelop:(NSArray *)pair {
    CGXGridViewController *g = [pair objectAtIndex:0]; CGXGridItem *it = [pair objectAtIndex:1];
    NSUInteger i = [it.userInfo unsignedIntegerValue];
    it.image = [[[self rollPhotos:1 from:i] objectAtIndex:0] image]; it.loading = NO; it.photoPlaceholder = NO;
    [g reloadData];
}
- (void)openGPT {
    CGXGridViewController *g = [[[CGXGridViewController alloc] initWithStyle:CGXGridStyleGPT title:@"GPT"] autorelease];
    g.searchPlaceholder = CGXKitL(@"Search GPTs");
    g.segmentTitles = [NSArray arrayWithObjects:CGXKitL(@"Popular"), CGXKitL(@"Study"), CGXKitL(@"Work"), nil];
    CGXGridItem *mine = [CGXGridItem itemWithTitle:CGXKitL(@"My Chef") subtitle:CGXKitL(@"Recipes from what’s in your fridge") glyph:@"star" tile:CGXTileOrange];
    CGXGridItem *a = [CGXGridItem itemWithTitle:CGXKitL(@"Math Tutor") subtitle:CGXKitL(@"Explains step by step without giving away the answer") glyph:@"book" tile:CGXTileBlue];
    a.detail = CGXKitL(@"By example.com");
    CGXGridItem *b = [CGXGridItem itemWithTitle:CGXKitL(@"Email Editor") subtitle:CGXKitL(@"Polite, concise, and to the point") glyph:@"mail" tile:CGXTileGreen];
    b.detail = CGXKitL(@"By community");
    g.sections = [NSArray arrayWithObjects:[CGXGridSection sectionWithTitle:CGXKitL(@"My GPTs") items:[NSArray arrayWithObject:mine]], [CGXGridSection sectionWithTitle:CGXKitL(@"Featured") items:[NSArray arrayWithObjects:a, b, nil]], nil];
    [self push:g];
}
- (NSArray *)libraryItems {
    CGXGridItem *f1 = [CGXGridItem itemWithTitle:CGXKitL(@"Lease agreement.pdf") subtitle:CGXKitL(@"1.2 MB · yesterday") glyph:@"file" tile:CGXTileRed];
    CGXGridItem *f2 = [CGXGridItem itemWithTitle:CGXKitL(@"Trip budget.xlsx") subtitle:CGXKitL(@"84 KB · 3 days ago") glyph:@"chart" tile:CGXTileGreen];
    CGXGridItem *f3 = [CGXGridItem itemWithImage:CGXDemoArt(0xc6a1e6, 0x7a45b0, CGSizeMake(200, 200)) title:CGXKitL(@"Passport scan.jpg")];
    f3.subtitle = CGXKitL(@"640 KB · a week ago");
    CGXGridItem *f4 = [CGXGridItem itemWithTitle:CGXKitL(@"Notes.txt") subtitle:CGXKitL(@"2 KB · a month ago") glyph:@"file" tile:CGXTileGray];
    f1.fileIcon = f2.fileIcon = f3.fileIcon = f4.fileIcon = YES; f3.glyph = @"photo";
    return [NSArray arrayWithObjects:f1, f2, f3, f4, nil];
}
- (CGXGridViewController *)library {
    CGXGridViewController *g = [[[CGXGridViewController alloc] initWithStyle:CGXGridStyleLibrary title:CGXKitL(@"Library")] autorelease];
    g.searchPlaceholder = CGXKitL(@"Search library");
    if (CGXGalleryHas(CGXGalleryCapLibraryOrganize)) g.segmentTitles = [NSArray arrayWithObjects:CGXKitL(@"All"), CGXKitL(@"Favorites"), CGXKitL(@"Deleted"), nil];
    NSMutableArray *sections = [NSMutableArray array];
    if (CGXGalleryHas(CGXGalleryCapLibraryOrganize)) {
        CGXGridItem *fo = [CGXGridItem itemWithTitle:CGXKitL(@"Documents") subtitle:nil glyph:@"folder" tile:CGXTileBlue];
        fo.value = @"12"; fo.showsDisclosure = YES;
        [sections addObject:[CGXGridSection sectionWithTitle:CGXKitL(@"Folders") items:[NSArray arrayWithObject:fo]]];
    }
    [sections addObject:[CGXGridSection sectionWithTitle:CGXKitL(@"Files") items:[self libraryItems]]];
    g.sections = sections;
    return g;
}
- (void)openWithDrawer { [self push:[self library]]; }
- (void)openLibraryGrid { CGXGridViewController *g = [self library]; g.sections = [NSArray arrayWithObject:[CGXGridSection sectionWithTitle:nil items:[self libraryItems]]]; g.showsGrid = YES; [self push:g]; }
- (void)openEmpty {
    CGXGridViewController *g = [[[CGXGridViewController alloc] initWithStyle:CGXGridStyleLibrary title:CGXKitL(@"Library")] autorelease];
    g.emptyGlyph = @"library"; g.emptyTitle = CGXKitL(@"Nothing here yet"); g.emptyText = CGXKitL(@"Files you send in chats will appear here.");
    g.sections = [NSArray array];
    [self push:g];
}
- (void)openVariant:(NSNumber *)n { switch (n.intValue) { case 3: [self openGPT]; break; case 4: [self openLibraryGrid]; break; case 6: [self openRollLoading]; break; case 7: [self openRollError]; break; default: [self openEmpty]; } } // 5: empty library
- (void)grid:(CGXGridViewController *)g didSelectItem:(CGXGridItem *)item {
    if (g.style == CGXGridStyleImages && item.photoPlaceholder && !item.loading && [item.userInfo isKindOfClass:[NSNumber class]]) {
        item.loading = YES; [g reloadData];
        [self performSelector:@selector(rollDevelop:) withObject:[NSArray arrayWithObjects:g, item, nil] afterDelay:1.2];
        return;
    }
    if (g.style == CGXGridStyleImages) { if (!item.image) return; [self presentViewController:[CGXImageViewerController navigationControllerWithImage:item.image caption:item.title delegate:nil] animated:YES completion:nil]; return; }
    CGXGalleryHUD(g.view, item.title);
}
- (void)grid:(CGXGridViewController *)g didSelectSegment:(NSInteger)i { CGXGalleryHUD(g.view, [g.segmentTitles objectAtIndex:(NSUInteger)i]); }
@end

#pragma mark - Translate

@interface CGXGalleryTranslatePage () <CGXTranslateViewControllerDelegate, UIActionSheetDelegate> { CGXTranslateViewController *_tr; }
@end
@implementation CGXGalleryTranslatePage
- (void)dealloc { [_tr release]; [super dealloc]; }
- (void)build {
    BOOL translate = CGXGalleryHas(CGXGalleryCapTranslate);
    [self addCaption:translate ? CGXKitL(@"Translate") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Translate")]];
    [self addNote:CGXKitL(@"Without language selection and “Copy / Share”, the pair is fixed: “Detect → English”.")];
    if (!translate) return;
    [self addDemoButton:CGXKitL(@"Open “Translate”") action:@selector(openPlain)];
    [self addDemoButton:CGXKitL(@"With completed translation") action:@selector(open)];
}
- (CGXTranslateViewController *)make {
    [_tr release];
    _tr = [[CGXTranslateViewController alloc] init];
    _tr.delegate = self;
    _tr.languagesEditable = CGXGalleryHas(CGXGalleryCapTranslateOptions);
    _tr.shareAvailable = CGXGalleryHas(CGXGalleryCapTranslateOptions);
    _tr.sourceText = CGXKitL(@"Please postpone the rent payment by five days.");
    [self.navigationController pushViewController:_tr animated:YES];
    return _tr;
}
- (void)openPlain { [self make]; }
- (void)open { CGXTranslateViewController *t = [self make]; t.detectedText = CGXKitL(@"Detected: Russian"); t.resultText = @"I would like to postpone the rent payment by five days."; }
- (void)openVariant:(NSNumber *)n { CGXTranslateViewController *t = [self make]; t.busy = YES; }
- (void)translate:(CGXTranslateViewController *)t translateText:(NSString *)text {
    t.busy = YES;
    if ([t.sourceLanguage isEqualToString:CGXKitL(@"Detect")]) t.detectedText = CGXKitL(@"Detected: Russian");
    [self performSelector:@selector(finish) withObject:nil afterDelay:.9];
}
- (void)finish { _tr.busy = NO; _tr.resultText = [_tr.targetLanguage isEqualToString:@"Deutsch"] ? @"Ich möchte die Mietzahlung um fünf Tage verschieben." : @"I would like to postpone the rent payment by five days."; }
- (void)pick:(BOOL)source {
    UIActionSheet *a = [[[UIActionSheet alloc] initWithTitle:(source ? CGXKitL(@"Translate from") : CGXKitL(@"Translate to")) delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    if (source) [a addButtonWithTitle:CGXKitL(@"Detect")];
    for (NSString *l in [NSArray arrayWithObjects:CGXKitL(@"Russian"), @"English", @"Deutsch", @"Français", CGXKitL(@"Tatar"), nil]) [a addButtonWithTitle:l];
    a.cancelButtonIndex = [a addButtonWithTitle:CGXKitL(@"Cancel")];
    a.tag = source;
    [a showInView:_tr.view];
}
- (void)translateDidTapSourceLanguage:(CGXTranslateViewController *)t { [self pick:YES]; }
- (void)translateDidTapTargetLanguage:(CGXTranslateViewController *)t { [self pick:NO]; }
- (void)translateDidSwapLanguages:(CGXTranslateViewController *)t { if ([t.targetLanguage isEqualToString:CGXKitL(@"Detect")]) t.targetLanguage = CGXKitL(@"Russian"); }
- (void)actionSheet:(UIActionSheet *)a clickedButtonAtIndex:(NSInteger)i {
    if (i == a.cancelButtonIndex) return;
    NSString *l = [a buttonTitleAtIndex:i];
    if (a.tag) _tr.sourceLanguage = l; else _tr.targetLanguage = l;
    _tr.resultText = nil;
}
- (void)translate:(CGXTranslateViewController *)t shareResult:(NSString *)text { CGXGalleryHUD(t.view, CGXKitL(@"Share…")); }
@end

#pragma mark - Sheets

@interface CGXGallerySheetsPage () <CGXSourcesSheetDelegate, CGXShareLinkSheetDelegate, UIAlertViewDelegate> { CGXShareLinkSheet *_share; CGXSourceItem *_pending; }
@end
@implementation CGXGallerySheetsPage
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_share release]; [_pending release]; [super dealloc]; }
- (void)build {
    BOOL sources = CGXGalleryHas(CGXGalleryCapWebSearch), sharing = CGXGalleryHas(CGXGalleryCapSharing);
    [self addCaption:sources ? CGXKitL(@"“Sources”") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"“Sources”")]];
    if (sources) [self addDemoButton:CGXKitL(@"Answer sources") action:@selector(open)];
    [self addCaption:sharing ? CGXKitL(@"“Share link”") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Chat link")]];
    [self addNote:CGXKitL(@"The app creates the link. Shown here are the button states: create → creating → copy, or error with retry.")];
    if (!sharing) return;
    [self addDemoButton:CGXKitL(@"Share link") action:@selector(openWithDrawer)];
    [self addDemoButton:CGXKitL(@"Link already created") action:@selector(openCreated)];
    [self addDemoButton:CGXKitL(@"Could not create") action:@selector(openFailed)];
    [self addNote:CGXKitL(@"First the app reads the chat (read-only), then offers “Create link”. Retrying after an error is read-only again.")];
    [self addDemoButton:CGXKitL(@"Checking chat → create") action:@selector(openPreparing)];
    [self addDemoButton:CGXKitL(@"Could not check chat") action:@selector(openPreparationFailed)];
}
+ (NSArray *)demoSources {
    // The first two carry what a search answer gives: the publisher, a date and an excerpt.
    CGXSourceItem *guide = [CGXSourceItem sourceWithTitle:CGXKitL(@"How to choose a city bike: complete guide") host:@"velo-guide.example" URL:[NSURL URLWithString:@"https://velo-guide.example/city"]];
    guide.site = @"Velo Guide"; guide.date = [NSDate dateWithTimeIntervalSinceNow:-6 * 86400];
    guide.snippet = CGXKitL(@"Frame size matters more than the brand: stand over the bike, check the reach to the bars and take a short ride on a hill before you buy.");
    CGXSourceItem *hubs = [CGXSourceItem sourceWithTitle:CGXKitL(@"Internal gear hubs — pros and cons") host:@"www.bike-lab.example" URL:[NSURL URLWithString:@"https://www.bike-lab.example/hubs"]];
    hubs.date = [NSDate dateWithTimeIntervalSince1970:1700000000];
    hubs.snippet = CGXKitL(@"Hubs need little care and shift at a standstill, but weigh more than a derailleur.");
    return [NSArray arrayWithObjects: guide, hubs,
            [CGXSourceItem sourceWithTitle:CGXKitL(@"2026 hybrid bike ratings") host:@"ratings.example" URL:[NSURL URLWithString:@"https://ratings.example/hybrid"]], nil];
}
- (void)open { [CGXTheme presentFormSheet:[CGXSourcesSheet navigationControllerWithSources:[CGXGallerySheetsPage demoSources] delegate:self] fromViewController:self animated:YES completion:nil]; } // as the app shows it
- (void)sourcesSheet:(CGXSourcesSheet *)s didSelectSource:(CGXSourceItem *)src {
    [_pending release]; _pending = [src retain];
    UIAlertView *a = [[[UIAlertView alloc] initWithTitle:CGXKitL(@"Open in Safari?") message:src.host delegate:self cancelButtonTitle:CGXKitL(@"Cancel") otherButtonTitles:CGXKitL(@"Open"), nil] autorelease];
    [a show];
}
- (void)alertView:(UIAlertView *)a clickedButtonAtIndex:(NSInteger)i { if (i != a.cancelButtonIndex) CGXGalleryHUD(self.view, CGXKitL(@"Demo: Safari is not opened")); }
- (CGXShareLinkSheet *)showShare:(CGXShareLinkState)state {
    [_share release];
    _share = [[CGXShareLinkSheet alloc] init];
    _share.delegate = self;
    _share.chatTitle = CGXKitL(@"How to choose a bike");
    _share.chatMeta = CGXKitL(@"6 messages · today, 14:20");
    _share.excerpt = CGXKitL(@"For the city, a hybrid or city bike works well: a step-through frame, an internal gear hub…");
    _share.state = state;
    if (state == CGXShareLinkCreated) _share.link = @"https://chatgpt.com/share/6f2e…a91c";
    [self presentViewController:[CGXShareLinkSheet navigationControllerWithSheet:_share] animated:YES completion:nil];
    return _share;
}
- (void)openWithDrawer { [self showShare:CGXShareLinkIdle]; }
- (void)openCreated { [self showShare:CGXShareLinkCreated]; }
- (void)openFailed { [self showShare:CGXShareLinkFailed]; }
- (void)openPreparing { [self showShare:CGXShareLinkPreparing]; [self performSelector:@selector(prepared) withObject:nil afterDelay:1.2]; }
- (void)openPreparationFailed { [self showShare:CGXShareLinkPreparationFailed].preparationRetryAvailable = YES; }
- (void)prepared { if (_share.state == CGXShareLinkPreparing) _share.state = CGXShareLinkIdle; }
- (void)shareLinkSheetRetryPreparation:(CGXShareLinkSheet *)s { s.state = CGXShareLinkPreparing; [self performSelector:@selector(prepared) withObject:nil afterDelay:1.2]; }
- (void)openVariant:(NSNumber *)n { switch (n.intValue) { case 3: [self openCreated]; break; case 4: [self openFailed]; break; case 5: [self openPreparing]; break; case 6: [self openPreparationFailed]; break; default: [self showShare:CGXShareLinkCreating]; } }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s createLinkIncludingName:(BOOL)include { s.state = CGXShareLinkCreating; [self performSelector:@selector(created) withObject:nil afterDelay:.9]; }
- (void)created { _share.link = @"https://chatgpt.com/share/6f2e…a91c"; _share.state = CGXShareLinkCreated; }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s shareLink:(NSString *)link { CGXGalleryHUD(s.view, CGXKitL(@"Mail, Messages…")); }
@end

#pragma mark - Research report

@interface CGXGalleryReportPage () <CGXReportViewControllerDelegate>
@end
@implementation CGXGalleryReportPage
- (void)build {
    BOOL report = CGXGalleryHas(CGXGalleryCapRichParts);
    [self addCaption:report ? CGXKitL(@"Research report") : [NSString stringWithFormat:CGXKitL(@"%@ — not in this scenario"), CGXKitL(@"Report")]];
    [self addNote:CGXKitL(@"Opens from the research card: “Open report”. “Save PDF” comes with PDF export.")];
    if (report) [self addDemoButton:CGXKitL(@"Open report") action:@selector(open)];
}
- (void)open {
    NSString *md = CGXKitL(@"### Summary\nThe market is growing for the third year in a row: demand is shifting to city models with a **500–700 Wh** battery.\n\n### Key figures\n- sales: +18% YoY\n- average price: 92,000 ₽\n- online sales share: 41%\n\n### What matters to buyers\n1. Range of at least 60 km\n2. Removable battery\n3. Service nearby\n\n> Data from public retailer reports and industry reviews.");
    CGXReportViewController *r = [[[CGXReportViewController alloc] initWithTitle:CGXKitL(@"Electric bike market in Russia") markdown:md] autorelease];
    r.meta = CGXKitL(@"Done · 12 min · 3 sources · 9 pp.");
    r.sources = [CGXGallerySheetsPage demoSources];
    r.savePDFAvailable = CGXGalleryHas(CGXGalleryCapPDFExport);
    r.delegate = self;
    [self.navigationController pushViewController:r animated:YES];
}
- (void)report:(CGXReportViewController *)r didSelectSource:(CGXSourceItem *)s { CGXGalleryHUD(r.view, s.host); }
- (void)reportDidTapSavePDF:(CGXReportViewController *)r { CGXGalleryHUD(r.view, CGXKitL(@"PDF saved to Library")); }
- (void)reportDidTapShare:(CGXReportViewController *)r { CGXGalleryHUD(r.view, CGXKitL(@"Share…")); }
@end
