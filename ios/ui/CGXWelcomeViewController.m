#import "CGXWelcomeViewController.h"
#import "CGXTheme.h"
#import "CGXButton.h"
#import "CGXLampView.h"
#import "CGXLaunchView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

@interface CGXWelcomeViewController () {
    UIImageView *_logo, *_light; // _light: the launch screen's glow and vignette, around the logo
    CGSize _lightSize;
    UILabel *_titleLabel, *_messageLabel, *_statusLabel, *_footLabel;
    CGXLampView *_lamp;
    UIActivityIndicatorView *_spinner;
    CGXButton *_signIn;
}
@end

@implementation CGXWelcomeViewController
@synthesize state = _state, statusText = _statusText, appTitle = _appTitle, message = _message, footnote = _footnote, delegate = _delegate;

+ (UIImage *)logoImage {
    if (CGXIsPad()) {
        return [CGXTheme imageForKey:@"welcome-mark-pad" size:CGSizeMake(154, 156) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect b) {
            (void)ctx; (void)b;
            [CGXTheme drawBrandMark:CGXBrandMarkEmbossedWhite inRect:CGRectMake(2, 0, 150, 150) grey:NO];
        }];
    }
    return [CGXTheme imageForKey:@"welcome-mark" size:CGSizeMake(108, 110) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect b) {
        (void)ctx; (void)b;
        [CGXTheme drawBrandMark:CGXBrandMarkEmbossedWhite inRect:CGRectMake(2, 0, 104, 104) grey:NO];
    }];
}

+ (CGFloat)logoTopForHeight:(CGFloat)height {
    if (CGXIsPad()) return height > 800 ? 190 : 110;
    return height > 500 ? 56 : 30;
}

static UILabel *CGXWelcomeLabel(UIFont *font, UIColor *color) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.backgroundColor = [UIColor clearColor];
    l.font = font;
    l.textColor = color;
    l.textAlignment = NSTextAlignmentCenter;
    l.shadowColor = CGXHexA(0, .65);
    l.shadowOffset = CGSizeMake(0, -1);
    return l;
}

- (id)initWithNibName:(NSString *)nib bundle:(NSBundle *)bundle {
    if ((self = [super initWithNibName:nib bundle:bundle])) {
        _appTitle = [@"ChatGPT X" copy];
        _message = nil;
        _footnote = [CGXKitL(@"Unofficial app. Not affiliated with OpenAI.") copy];
        self.wantsFullScreenLayout = NO;
    }
    return self;
}

- (void)dealloc {
    [_logo release]; [_light release]; [_titleLabel release]; [_messageLabel release]; [_statusLabel release]; [_footLabel release];
    [_lamp release]; [_spinner release]; [_signIn release];
    [_statusText release]; [_appTitle release]; [_message release]; [_footnote release];
    [super dealloc];
}

- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme drawerBackgroundColor];
    self.view = v;
    _light = [[UIImageView alloc] initWithFrame:v.bounds];
    _light.isAccessibilityElement = NO;
    [v addSubview:_light];
    _logo = [[UIImageView alloc] initWithImage:[CGXWelcomeViewController logoImage]];
    _logo.isAccessibilityElement = NO;
    [v addSubview:_logo];
    BOOL pad = CGXIsPad();
    _titleLabel = CGXWelcomeLabel([UIFont boldSystemFontOfSize:(pad ? 34 : 28)], [UIColor whiteColor]);
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _messageLabel = CGXWelcomeLabel([UIFont systemFontOfSize:(pad ? 18 : 15)], CGXHexA(0xe6f2ec, .8));
    _statusLabel = CGXWelcomeLabel([UIFont boldSystemFontOfSize:(pad ? 15 : 14)], CGXHexA(0xe6f2ec, .9));
    _footLabel = CGXWelcomeLabel([UIFont systemFontOfSize:(pad ? 13 : 12)], CGXHexA(0xe6f2ec, .6));
    for (UILabel *l in [NSArray arrayWithObjects:_titleLabel, _messageLabel, _statusLabel, _footLabel, nil]) [v addSubview:l];
    _lamp = [[CGXLampView alloc] initWithDiameter:9];
    [v addSubview:_lamp];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    _spinner.hidesWhenStopped = YES;
    [v addSubview:_spinner];
    _signIn = [[CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Log in")] retain];
    [_signIn addTarget:self action:@selector(signIn) forControlEvents:UIControlEventTouchUpInside];
    _signIn.accessibilityHint = CGXKitL(@"Opens the ChatGPT login page");
    [v addSubview:_signIn];
    [self refresh];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
}

- (NSString *)defaultStatus {
    switch (_state) {
        case CGXWelcomeChecking: return CGXKitL(@"Checking the saved login…");
        case CGXWelcomeError: return CGXKitL(@"Could not log in. Try again.");
        case CGXWelcomeSignedOut: return CGXKitL(@"You logged out.");
        default: return nil;
    }
}

- (void)refresh {
    if (![self isViewLoaded]) return;
    _titleLabel.text = _appTitle;
    CGXLabelSetText(_messageLabel, _message);
    CGXLabelSetText(_footLabel, _footnote);
    NSString *status = _statusText.length ? _statusText : [self defaultStatus];
    CGXLabelSetText(_statusLabel, status);
    _statusLabel.hidden = !status.length;
    BOOL checking = _state == CGXWelcomeChecking;
    if (checking) [_spinner startAnimating]; else [_spinner stopAnimating];
    _lamp.hidden = !(_state == CGXWelcomeError || _state == CGXWelcomeSignedOut);
    _lamp.state = _state == CGXWelcomeError ? CGXLampError : CGXLampInfo;
    _statusLabel.textColor = _state == CGXWelcomeError ? CGXHex(0xffd0c8) : CGXHexA(0xe6f2ec, .9);
    _signIn.hidden = checking;
    [self.view setNeedsLayout];
    if (status.length) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _statusLabel);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    BOOL pad = CGXIsPad(), tall = h > 500;
    CGRect lf = _logo.frame; lf.origin = CGPointMake(round((w - lf.size.width) / 2), [CGXWelcomeViewController logoTopForHeight:h]); _logo.frame = lf;
    CGSize vs = self.view.bounds.size;
    if (!CGSizeEqualToSize(vs, _lightSize) && vs.height > 0) {
        _lightSize = vs; // the mark's centre in its canvas: (77, 75) on the iPad, (54, 52) on the iPhone
        _light.image = [CGXLaunchView lightImageForSize:vs centre:CGPointMake(CGRectGetMidX(lf), lf.origin.y + (pad ? 75 : 52))];
    }
    _light.frame = self.view.bounds;
    CGFloat y = CGRectGetMaxY(lf) + (pad ? 22 : 14);
    _titleLabel.frame = CGRectMake(20, y, w - 40, pad ? 40 : 34); y += pad ? 48 : 40;
    CGFloat msgW = pad ? MIN(480, w - 60) : (w - 60);
    CGFloat mh = CGXMeasureText(_messageLabel.text, _messageLabel.font, msgW).height;
    _messageLabel.frame = CGRectMake(round((w - msgW) / 2), y, msgW, mh);
    CGFloat footW = pad ? MIN(480, w - 48) : (w - 48);
    CGFloat fh = CGXMeasureText(_footLabel.text, _footLabel.font, footW).height;
    CGFloat footBottom = pad ? 40 : 16;
    _footLabel.frame = CGRectMake(round((w - footW) / 2), h - footBottom - fh, footW, fh);
    CGFloat btnW = pad ? MIN(360, w - 40) : (w - 40);
    CGFloat btnX = round((w - btnW) / 2);
    CGFloat by = pad ? (h - (h > 800 ? 150 : 110) - 44) : (h - 16 - fh - (tall ? 30 : 18) - 44);
    _signIn.frame = CGRectMake(btnX, by, btnW, 44);
    CGFloat statusW = pad ? MIN(420, w - 70) : btnW;
    if (_state == CGXWelcomeChecking) {
        CGFloat sh = _statusLabel.hidden ? 0 : CGXMeasureText(_statusLabel.text, _statusLabel.font, statusW).height;
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        _spinner.center = CGPointMake(w / 2, by + 6);
        _statusLabel.frame = CGRectMake(round((w - statusW) / 2), by + 26, statusW, sh);
    } else {
        // The lamp sits just before the text and the two are centred together; a
        // status that wraps keeps its lines left-aligned so the lamp marks the first.
        CGFloat lampW = _lamp.hidden ? 0 : 9 + 7;
        CGSize ts = _statusLabel.hidden ? CGSizeZero : CGXMeasureText(_statusLabel.text, _statusLabel.font, statusW - lampW);
        CGFloat tw = ceil(MIN(ts.width + 2, statusW - lampW));
        BOOL wraps = ts.height > _statusLabel.font.lineHeight * 1.5;
        _statusLabel.textAlignment = wraps ? NSTextAlignmentLeft : NSTextAlignmentCenter;
        CGFloat gx = round((w - lampW - tw) / 2);
        _statusLabel.frame = CGRectMake(gx + lampW, by - 14 - ts.height, tw, ts.height);
        _lamp.center = CGPointMake(gx + 4.5, round(_statusLabel.frame.origin.y + _statusLabel.font.lineHeight / 2));
    }
}

- (BOOL)shouldAutorotate { return CGXIsPad(); }
- (NSUInteger)supportedInterfaceOrientations { return CGXIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait; }

- (void)setState:(CGXWelcomeState)state { _state = state; [self refresh]; }
- (void)setState:(CGXWelcomeState)state text:(NSString *)text { _state = state; [_statusText release]; _statusText = [text copy]; [self refresh]; }
- (void)setStatusText:(NSString *)t { [_statusText release]; _statusText = [t copy]; [self refresh]; }
- (void)setAppTitle:(NSString *)t { [_appTitle release]; _appTitle = [t copy]; [self refresh]; }
- (void)setMessage:(NSString *)t { [_message release]; _message = [t copy]; [self refresh]; }
- (void)setFootnote:(NSString *)t { [_footnote release]; _footnote = [t copy]; [self refresh]; }

- (void)signIn { [_delegate welcomeDidTapSignIn:self]; }
@end
