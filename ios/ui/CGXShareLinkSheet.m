#import "CGXShareLinkSheet.h"
#import "CGXTheme.h"
#import "CGXButton.h"
#import "CGXHUD.h"
#import "CGXLampView.h"
#import "CGXPartView.h" // +colorForRole: (body / link text that follows the appearance)
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

@interface CGXShareLinkSheet () { CGXButton *_open, *_revoke; BOOL _openAvailable, _revokeAvailable, _preparationRetryAvailable;
    UIScrollView *_scroll;
    UILabel *_intro, *_title, *_meta, *_excerpt, *_switchLabel, *_linkLabel, *_status;
    UIView *_card, *_switchRow, *_linkBox;
    UIImageView *_icon;
    UISwitch *_switch;
    CGXButton *_primary, *_secondary;
    UIActivityIndicatorView *_spinner;
    CGXLampView *_lamp;
}
@end

@implementation CGXShareLinkSheet
@synthesize chatTitle = _chatTitle, chatMeta = _chatMeta, excerpt = _excerptText, includeName = _includeName, showsNameSwitch = _showsNameSwitch,
    state = _state, link = _link, failureText = _failureText, delegate = _delegate;

+ (UINavigationController *)navigationControllerWithSheet:(CGXShareLinkSheet *)sheet {
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:sheet] autorelease];
    [CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
    if (CGXIsPad()) nav.modalPresentationStyle = UIModalPresentationFormSheet; // a form sheet on iPad, full screen on iPhone
    return nav;
}

- (id)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    if ((self = [super initWithNibName:n bundle:b])) {
        _showsNameSwitch = YES;
        self.title = CGXKitL(@"Chat link");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [_open release]; [_revoke release];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scroll release]; [_intro release]; [_title release]; [_meta release]; [_excerpt release]; [_switchLabel release]; [_linkLabel release]; [_status release];
    [_card release]; [_switchRow release]; [_linkBox release]; [_icon release]; [_switch release]; [_primary release]; [_secondary release]; [_spinner release]; [_lamp release];
    [_chatTitle release]; [_chatMeta release]; [_excerptText release]; [_link release]; [_failureText release];
    [super dealloc];
}

static UILabel *CGXSLLabel(UIFont *f, UIColor *c) { UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero]; l.backgroundColor = [UIColor clearColor]; l.font = f; l.textColor = c; return l; }
static UIView *CGXSLBox(void) { UIView *v = [[UIView alloc] initWithFrame:CGRectZero]; v.backgroundColor = [UIColor whiteColor]; v.layer.cornerRadius = 9; v.layer.borderWidth = 1; v.layer.borderColor = CGXHex(0xaebbb4).CGColor; return v; }

- (void)loadView {
    _scroll = [[UIScrollView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    _scroll.alwaysBounceVertical = YES;
    self.view = _scroll;
    _intro = CGXSLLabel([UIFont systemFontOfSize:13], [CGXTheme noteTextColor]);
    [_scroll addSubview:_intro];
    _card = CGXSLBox();
    _icon = [[UIImageView alloc] initWithImage:[CGXTheme appIconImage:29]];
    _icon.layer.cornerRadius = 6; _icon.clipsToBounds = YES;
    _title = CGXSLLabel([UIFont boldSystemFontOfSize:16], [CGXTheme inkColor]);
    _meta = CGXSLLabel([UIFont systemFontOfSize:12], [CGXTheme secondaryInkColor]);
    _excerpt = CGXSLLabel([UIFont systemFontOfSize:14], CGXHex(0x3f4d47));
    for (UIView *v in [NSArray arrayWithObjects:_icon, _title, _meta, _excerpt, nil]) [_card addSubview:v];
    _card.isAccessibilityElement = YES;
    [_scroll addSubview:_card];
    _switchRow = CGXSLBox();
    _switchLabel = CGXSLLabel([UIFont boldSystemFontOfSize:16], [CGXTheme inkColor]);
    _switchLabel.numberOfLines = 0; CGXLabelSetText(_switchLabel, CGXKitL(@"Show my name")); // wraps at XL
    _switch = [[UISwitch alloc] initWithFrame:CGRectZero];
    [_switch addTarget:self action:@selector(switched) forControlEvents:UIControlEventValueChanged];
    _switch.accessibilityLabel = _switchLabel.text;
    [_switchRow addSubview:_switchLabel]; [_switchRow addSubview:_switch];
    [_scroll addSubview:_switchRow];
    _linkBox = CGXSLBox();
    _linkBox.backgroundColor = CGXHex(0xf3f6f4);
    _linkLabel = CGXSLLabel([UIFont systemFontOfSize:15], [CGXTheme linkColor]);
    _linkLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _linkLabel.textAlignment = NSTextAlignmentCenter;
    [_linkBox addSubview:_linkLabel];
    [_scroll addSubview:_linkBox];
    _status = CGXSLLabel([UIFont systemFontOfSize:13], [CGXTheme noteTextColor]);
    _status.textAlignment = NSTextAlignmentCenter;
    [_scroll addSubview:_status];
    _lamp = [[CGXLampView alloc] initWithDiameter:8];
    [_scroll addSubview:_lamp];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
    _spinner.hidesWhenStopped = YES;
    _primary = [[CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Create link")] retain];
    [_primary addTarget:self action:@selector(primaryTapped) forControlEvents:UIControlEventTouchUpInside];
    [_primary addSubview:_spinner];
    _secondary = [[CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Send…")] retain];
    [_secondary addTarget:self action:@selector(secondaryTapped) forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:_primary]; [_scroll addSubview:_secondary];
    _open = [[CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Open snapshot")] retain];
    [_open addTarget:self action:@selector(openTapped) forControlEvents:UIControlEventTouchUpInside];
    _revoke = [[CGXButton buttonWithStyle:CGXButtonStyleLargeRed title:CGXKitL(@"Delete link")] retain];
    [_revoke addTarget:self action:@selector(revokeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:_open]; [_scroll addSubview:_revoke];
    _primary.accessibilityIdentifier = @"chat.share.primary"; _secondary.accessibilityIdentifier = @"chat.share.send";
    _open.accessibilityIdentifier = @"chat.share.open"; _revoke.accessibilityIdentifier = @"chat.share.revoke"; _status.accessibilityIdentifier = @"chat.share.status";
    _status.numberOfLines = 0;
    [self themeChanged];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Done") style:UIBarButtonItemStyleDone target:self action:@selector(done)] autorelease];
}

- (void)themeChanged {
    if (![self isViewLoaded]) return;
    _scroll.backgroundColor = [CGXTheme contentBackgroundColor];
    for (UILabel *l in [NSArray arrayWithObjects:_intro, _status, nil]) { l.textColor = [CGXTheme noteTextColor]; l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset]; }
    // Boxes and their text follow the appearance (answer-card palette) and the body text step;
    // at M every font is the size it always had (16/12/14/16/15/13 pt).
    for (UIView *b in [NSArray arrayWithObjects:_card, _switchRow, nil]) { b.backgroundColor = [CGXTheme cardColor]; b.layer.borderColor = [CGXTheme cardStrokeColor].CGColor; }
    _linkBox.backgroundColor = [CGXTheme cardHeldColor]; _linkBox.layer.borderColor = [CGXTheme cardStrokeColor].CGColor;
    _title.textColor = _switchLabel.textColor = [CGXTheme answerTextColor]; _meta.textColor = [CGXTheme answerSecondaryColor];
    _excerpt.textColor = [CGXPartView colorForRole:CGXPartTextBody]; _linkLabel.textColor = [CGXPartView colorForRole:CGXPartTextLink];
    CGFloat pt = [CGXTheme bodyFont].pointSize;
    _title.font = _switchLabel.font = [UIFont boldSystemFontOfSize:pt]; _meta.font = [UIFont systemFontOfSize:pt - 4]; _excerpt.font = [UIFont systemFontOfSize:pt - 2];
    _linkLabel.font = [UIFont systemFontOfSize:pt - 1]; _intro.font = [UIFont systemFontOfSize:pt - 3];
    _status.font = [UIFont systemFontOfSize:pt - 3]; // the status (preparing, errors) follows the text size: M = 13 pt as before
    [self refresh];
}

- (void)refresh {
    if (![self isViewLoaded]) return;
    CGXLabelSetText(_intro, CGXKitL(@"Anyone with the link can read this conversation. Messages added after the link is created are not included."));
    _title.text = _chatTitle.length ? _chatTitle : CGXKitL(@"Conversation");
    _meta.text = _chatMeta;
    CGXLabelSetText(_excerpt, _excerptText);
    _excerpt.numberOfLines = 3;
    _card.accessibilityLabel = [NSString stringWithFormat:@"%@. %@. %@", _title.text, _chatMeta ? _chatMeta : @"", _excerptText ? _excerptText : @""];
    _switch.on = _includeName;
    _switchRow.hidden = !_showsNameSwitch;
    _switch.enabled = _state == CGXShareLinkIdle || _state == CGXShareLinkFailed;
    BOOL retryRead = _state == CGXShareLinkPreparationFailed && _preparationRetryAvailable && [_delegate respondsToSelector:@selector(shareLinkSheetRetryPreparation:)];
    _linkBox.hidden = _state != CGXShareLinkCreated;
    _linkLabel.text = _link;
    _linkBox.isAccessibilityElement = YES;
    _linkBox.accessibilityLabel = [CGXKitL(@"Link: ") stringByAppendingString:_link ? _link : @""];
    NSString *status = nil;
    _lamp.hidden = YES;
    switch (_state) {
        case CGXShareLinkIdle: [_primary setTitle:CGXKitL(@"Create link") forState:UIControlStateNormal]; _primary.enabled = YES; [_spinner stopAnimating]; break;
        case CGXShareLinkCreating: [_primary setTitle:CGXKitL(@"Creating link…") forState:UIControlStateNormal]; _primary.enabled = NO; [_spinner startAnimating]; break;
        case CGXShareLinkCreated: [_primary setTitle:CGXKitL(@"Copy link") forState:UIControlStateNormal]; _primary.enabled = _link.length > 0; [_spinner stopAnimating];
            status = _includeName ? CGXKitL(@"Your name is visible in the link.") : CGXKitL(@"Your name is not shown."); break;
        case CGXShareLinkFailed: [_primary setTitle:CGXKitL(@"Retry") forState:UIControlStateNormal]; _primary.enabled = YES; [_spinner stopAnimating];
            status = _failureText.length ? _failureText : CGXKitL(@"The link could not be created. Nothing was published."); _lamp.hidden = NO; _lamp.state = CGXLampError; break;
        case CGXShareLinkPreparing: [_primary setTitle:CGXKitL(@"Checking the chat…") forState:UIControlStateNormal]; _primary.enabled = NO; [_spinner startAnimating];
            status = CGXKitL(@"Reading the latest version of the chat. Nothing is published."); _lamp.hidden = NO; _lamp.state = CGXLampBusy; break;
        case CGXShareLinkPreparationFailed: [_primary setTitle:(retryRead ? CGXKitL(@"Check again") : CGXKitL(@"Create link")) forState:UIControlStateNormal]; _primary.enabled = retryRead; [_spinner stopAnimating];
            status = _failureText.length ? _failureText : CGXKitL(@"Could not check the chat. Nothing was published."); _lamp.hidden = NO; _lamp.state = CGXLampError; break;
    }
    _primary.accessibilityHint = _state == CGXShareLinkPreparationFailed && retryRead ? CGXKitL(@"Reads the chat again. No link is created") : nil;
    _primary.alpha = 1; // stays readable while creating (the spinner shows progress)
    _secondary.hidden = _state != CGXShareLinkCreated;
    _open.hidden = _state != CGXShareLinkCreated || !_openAvailable || !_link.length;
    _revoke.hidden = _state != CGXShareLinkCreated || !_revokeAvailable || !_link.length;
    _status.textColor = (_state == CGXShareLinkFailed || _state == CGXShareLinkPreparationFailed) ? [CGXTheme errorInkColor] : [CGXTheme noteTextColor];
    CGXLabelSetText(_status, status);
    _status.hidden = !status.length;
    [self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, bw = w - 18, y = 12;
    CGFloat ih = CGXMeasureText(_intro.text, _intro.font, w - 28).height;
    _intro.frame = CGRectMake(14, y, w - 28, ih); y += ih + 12;
    CGFloat eh = MIN(CGXMeasureText(_excerpt.text, _excerpt.font, bw - 20).height, 3 * ceil(_excerpt.font.lineHeight));
    CGFloat th = ceil(_title.font.lineHeight), mh = ceil(_meta.font.lineHeight), hh = MAX(29, th + mh); // header: icon or title + meta
    CGFloat ch = 10 + hh + (eh ? 8 + eh : 0) + 10;
    _card.frame = CGRectMake(9, y, bw, ch);
    _icon.frame = CGRectMake(10, 10, 29, 29);
    _title.frame = CGRectMake(47, 9, bw - 57, th);
    _meta.frame = CGRectMake(47, 9 + th - 1, bw - 57, mh);
    _excerpt.frame = CGRectMake(10, 10 + hh + 8, bw - 20, eh);
    y += ch + 12;
    if (!_switchRow.hidden) {
        CGRect sf = _switch.frame; CGFloat lw = bw - 10 - sf.size.width - 16;
        CGFloat lh = CGXMeasureText(_switchLabel.text, _switchLabel.font, lw).height, rh = MAX(44, ceil(lh) + 16);
        _switchRow.frame = CGRectMake(9, y, bw, rh);
        sf.origin = CGPointMake(bw - 10 - sf.size.width, round((rh - sf.size.height) / 2)); _switch.frame = sf;
        _switchLabel.frame = CGRectMake(10, round((rh - lh) / 2), lw, ceil(lh));
        y += rh + 14;
    }
    if (!_linkBox.hidden) { _linkBox.frame = CGRectMake(9, y, bw, 40); _linkLabel.frame = CGRectMake(10, 0, bw - 20, 40); y += 40 + 12; }
    _primary.frame = CGRectMake(9, y, bw, 44);
    _spinner.center = CGPointMake(26, 22);
    y += 44 + 10;
    if (!_secondary.hidden) { _secondary.frame = CGRectMake(9, y, bw, 44); y += 44 + 10; }
    if (!_open.hidden) { _open.frame = CGRectMake(9, y, bw, 44); y += 44 + 10; }
    if (!_revoke.hidden) { _revoke.frame = CGRectMake(9, y, bw, 44); y += 44 + 10; }
    if (!_status.hidden) {
        CGFloat sh = CGXMeasureText(_status.text, _status.font, w - 48).height;
        _status.frame = CGRectMake(24, y, w - 48, sh);
        _lamp.center = CGPointMake(16, y + 8);
        y += sh + 10;
    }
    _scroll.contentSize = CGSizeMake(w, y + 10);
}

#define CGX_SETTER(name, ivar) - (void)name:(NSString *)v { [ivar release]; ivar = [v copy]; [self refresh]; }
CGX_SETTER(setChatTitle, _chatTitle)
CGX_SETTER(setChatMeta, _chatMeta)
CGX_SETTER(setExcerpt, _excerptText)
CGX_SETTER(setLink, _link)
CGX_SETTER(setFailureText, _failureText)
#undef CGX_SETTER
- (void)setIncludeName:(BOOL)v { _includeName = v; [self refresh]; }
- (void)setShowsNameSwitch:(BOOL)v { _showsNameSwitch = v; [self refresh]; }
- (BOOL)openAvailable { return _openAvailable; }
- (void)setOpenAvailable:(BOOL)v { _openAvailable = v; [self refresh]; }
- (BOOL)revokeAvailable { return _revokeAvailable; }
- (void)setRevokeAvailable:(BOOL)v { _revokeAvailable = v; [self refresh]; }
- (BOOL)preparationRetryAvailable { return _preparationRetryAvailable; }
- (void)setPreparationRetryAvailable:(BOOL)v { _preparationRetryAvailable = v; [self refresh]; }
- (void)openTapped { if ([_delegate respondsToSelector:@selector(shareLinkSheet:openLink:)]) [_delegate shareLinkSheet:self openLink:_link]; }
- (void)revokeTapped { if ([_delegate respondsToSelector:@selector(shareLinkSheet:revokeLink:)]) [_delegate shareLinkSheet:self revokeLink:_link]; }
- (void)setState:(CGXShareLinkState)s {
    _state = s; [self refresh];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, s == CGXShareLinkCreated ? CGXKitL(@"Link created") : s == CGXShareLinkFailed ? CGXKitL(@"Could not create the link") :
                                    s == CGXShareLinkPreparing ? CGXKitL(@"Checking the chat") : s == CGXShareLinkPreparationFailed ? CGXKitL(@"Could not check the chat") : nil);
}

- (void)switched { _includeName = _switch.on; [self refresh]; }
- (void)primaryTapped {
    if (_state == CGXShareLinkCreated) {
        if ([_delegate respondsToSelector:@selector(shareLinkSheet:copyLink:)]) { [_delegate shareLinkSheet:self copyLink:_link]; return; }
        [UIPasteboard generalPasteboard].string = _link;
        [CGXHUD showText:CGXKitL(@"Link copied") kind:CGXHUDDone inView:(self.view.window ? self.view.window : self.view) seconds:0];
        return;
    }
    if (_state == CGXShareLinkCreating || _state == CGXShareLinkPreparing) return;
    if (_state == CGXShareLinkPreparationFailed) { // a read again, never a create
        if (_preparationRetryAvailable && [_delegate respondsToSelector:@selector(shareLinkSheetRetryPreparation:)]) [_delegate shareLinkSheetRetryPreparation:self];
        return;
    }
    [_delegate shareLinkSheet:self createLinkIncludingName:_includeName];
}
- (void)secondaryTapped { if ([_delegate respondsToSelector:@selector(shareLinkSheet:shareLink:)]) [_delegate shareLinkSheet:self shareLink:_link]; }
- (void)done {
    if ([_delegate respondsToSelector:@selector(shareLinkSheetDidFinish:)]) [_delegate shareLinkSheetDidFinish:self];
    else [self.presentingViewController dismissViewControllerAnimated:YES completion:nil];
}
@end
