#import "CGXVoiceViewController.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

static UIImage *CGXOrbImage(BOOL amber) {
    return [CGXTheme imageForKey:(amber ? @"voice-orb-amber" : @"voice-orb") size:CGSizeMake(170, 170) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        CGContextAddEllipseInRect(ctx, r); CGContextClip(ctx);
        NSArray *c = amber ? [NSArray arrayWithObjects:CGXHex(0xfff8e6), CGXHex(0xffd36e), CGXHex(0xe29a0e), CGXHex(0x8a5200), nil]
                           : [NSArray arrayWithObjects:CGXHex(0xf2fff8), CGXHex(0x8fe6b9), CGXHex(0x2fae6c), CGXHex(0x126b40), nil];
        NSMutableArray *cg = [NSMutableArray array];
        for (UIColor *x in c) [cg addObject:(id)x.CGColor];
        CGFloat locs[4] = {0, .25, .6, 1};
        CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(sp, (CFArrayRef)cg, locs);
        CGPoint centre = CGPointMake(r.size.width * .38, r.size.height * .32);
        CGContextDrawRadialGradient(ctx, g, centre, 0, centre, r.size.width * .78, kCGGradientDrawsAfterEndLocation);
        CGGradientRelease(g); CGColorSpaceRelease(sp);
        // inset 0 -8px 20px dark rim at the bottom
        CGXDrawVerticalGradient(ctx, CGRectMake(0, r.size.height * .7, r.size.width, r.size.height * .3), [NSArray arrayWithObjects:CGXHexA(amber ? 0x3c2400 : 0x003c1e, 0), CGXHexA(amber ? 0x3c2400 : 0x003c1e, .45), nil], nil);
        // gloss: the :after highlight
        CGRect gl = CGRectMake(r.size.width * .2, r.size.height * .06, r.size.width * .6, r.size.height * .38);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, gl); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, gl, [NSArray arrayWithObjects:CGXHexA(0xffffff, .7), CGXHexA(0xffffff, 0), nil], nil);
        CGContextRestoreGState(ctx);
    }];
}

@interface CGXVoiceBackdrop : UIView { @public CGFloat glowY; } // glow centre; 0: 38 % of the height
@end
@implementation CGXVoiceBackdrop
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    NSArray *c = [NSArray arrayWithObjects:(id)CGXHex(0x2d6e55).CGColor, (id)CGXHex(0x163a2d).CGColor, (id)CGXHex(0x0b1f17).CGColor, nil];
    CGFloat locs[3] = {0, .55, 1};
    CGColorSpaceRef sp = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColors(sp, (CFArrayRef)c, locs);
    CGFloat cy = glowY > 0 ? glowY : b.size.height * .38;
    CGPoint centre = CGPointMake(b.size.width / 2, cy);
    CGFloat radius = sqrt(b.size.width * b.size.width / 4 + (b.size.height - cy) * (b.size.height - cy));
    CGContextDrawRadialGradient(ctx, g, centre, 0, centre, radius, kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(g); CGColorSpaceRelease(sp);
}
@end

// Round glass button with a label under it (.vb).
@interface CGXVoiceButton : UIControl { @public UIImageView *icon; UILabel *label; BOOL on, red; NSString *glyph; }
@end
@implementation CGXVoiceButton
- (id)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        icon = [[UIImageView alloc] initWithFrame:CGRectMake(19, 19, 26, 26)];
        [self addSubview:icon];
        label = [[UILabel alloc] initWithFrame:CGRectMake(-10, 70, 84, 14)];
        label.backgroundColor = [UIColor clearColor];
        label.font = [UIFont boldSystemFontOfSize:11];
        label.textColor = CGXHexA(0xe6f2ec, .85);
        label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:label];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}
- (void)dealloc { [icon release]; [label release]; [glyph release]; [super dealloc]; }
- (void)setGlyph:(NSString *)g title:(NSString *)t on:(BOOL)o red:(BOOL)r {
    [glyph release]; glyph = [g copy]; on = o; red = r;
    icon.image = [CGXGlyph imageNamed:g size:26 color:(o ? CGXHex(0x1d3d2e) : [UIColor whiteColor])];
    label.text = t;
    self.accessibilityLabel = t;
    self.accessibilityTraits = UIAccessibilityTraitButton | (o ? UIAccessibilityTraitSelected : 0);
    [self setNeedsDisplay];
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; icon.alpha = h ? .6 : 1; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect c = CGRectMake(.5, .5, 63, 63);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 2), 6, CGXHexA(0, .4).CGColor);
    CGContextSetFillColorWithColor(ctx, (red ? CGXHex(0xc9200f) : on ? CGXHexA(0xffffff, .85) : CGXHexA(0xffffff, .12)).CGColor);
    CGContextFillEllipseInRect(ctx, c);
    CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx, c); CGContextClip(ctx);
    NSArray *locs = [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:.5], [NSNumber numberWithFloat:.51], [NSNumber numberWithFloat:1], nil];
    if (red) CGXDrawVerticalGradient(ctx, c, [NSArray arrayWithObjects:CGXHex(0xff8c7f), CGXHex(0xd4301f), CGXHex(0xc51c0b), CGXHex(0xb81506), nil], locs);
    else CGXDrawVerticalGradient(ctx, c, [NSArray arrayWithObjects:CGXHexA(0xffffff, .35), CGXHexA(0xffffff, .1), CGXHexA(0xffffff, .02), CGXHexA(0xffffff, .1), nil], locs);
    if (self.highlighted) { CGContextSetFillColorWithColor(ctx, CGXHexA(0, .25).CGColor); CGContextFillRect(ctx, c); }
    CGContextRestoreGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, CGXHexA(0, .6).CGColor);
    CGContextStrokeEllipseInRect(ctx, c);
}
@end

@interface CGXVoiceViewController () {
    CGXVoiceBackdrop *_backdrop;
    UIButton *_orb;
    UILabel *_stateLabel, *_hintLabel, *_noticeLabel;
    UIScrollView *_transcriptScroll;
    UILabel *_transcriptLabel;
    UIView *_noticeBox;
    UIButton *_textButton, *_settingsButton;
    CGXVoiceButton *_mic, *_sound, *_end;
    NSMutableArray *_lines;
    CGFloat _level, _shownLevel;
    BOOL _hasLevel;
}
@end

@implementation CGXVoiceViewController
@synthesize state = _state, muted = _muted, soundOff = _soundOff, showsMuteControls = _showsMuteControls, interruptAvailable = _interruptAvailable,
    showsTranscriptToggle = _showsTranscriptToggle, transcriptShown = _transcriptShown, showsSettings = _showsSettings,
    stateText = _stateText, hintText = _hintText, noticeText = _noticeText, delegate = _delegate;

- (id)initWithNibName:(NSString *)n bundle:(NSBundle *)b {
    if ((self = [super initWithNibName:n bundle:b])) { _lines = [[NSMutableArray alloc] init]; _showsMuteControls = YES; _interruptAvailable = YES; }
    return self;
}

- (void)dealloc {
    [_backdrop release]; [_orb release]; [_stateLabel release]; [_hintLabel release]; [_noticeLabel release];
    [_transcriptScroll release]; [_transcriptLabel release]; [_noticeBox release]; [_textButton release]; [_settingsButton release];
    [_mic release]; [_sound release]; [_end release]; [_lines release];
    [_stateText release]; [_hintText release]; [_noticeText release];
    [super dealloc];
}

static UILabel *CGXVoiceLabel(UIFont *f, UIColor *c) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.backgroundColor = [UIColor clearColor]; l.font = f; l.textColor = c; l.textAlignment = NSTextAlignmentCenter;
    l.shadowColor = [UIColor blackColor]; l.shadowOffset = CGSizeMake(0, -1);
    return l;
}

static UIButton *CGXVoiceBarButton(NSString *title, UIImage *image, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImage *bg = [CGXTheme imageForKey:@"voice-barbtn" size:CGSizeMake(14, 30) capInsets:UIEdgeInsetsMake(6, 6, 6, 6) drawing:^(CGContextRef ctx, CGRect r) {
        CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(r, .5, .5), 5);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHexA(0xffffff, .3), CGXHexA(0xffffff, .08), nil], nil);
        CGContextRestoreGState(ctx);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, CGXHexA(0, .6).CGColor); CGContextStrokePath(ctx);
        CGPathRelease(p);
    }];
    [b setBackgroundImage:bg forState:UIControlStateNormal];
    if (title) { [b setTitle:title forState:UIControlStateNormal]; b.titleLabel.font = [UIFont boldSystemFontOfSize:12]; b.titleLabel.shadowOffset = CGSizeMake(0, -1); [b setTitleShadowColor:[UIColor blackColor] forState:UIControlStateNormal]; }
    if (image) { [b setImage:image forState:UIControlStateNormal]; b.accessibilityLabel = CGXKitL(@"Voice settings"); }
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    CGSize s = title ? [title sizeWithFont:[UIFont boldSystemFontOfSize:12]] : CGSizeMake(20, 20);
    b.frame = CGRectMake(0, 0, ceil(s.width) + 20, 30);
    return b;
}

- (void)loadView {
    _backdrop = [[CGXVoiceBackdrop alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    _backdrop.contentMode = UIViewContentModeRedraw;
    self.view = _backdrop;
    UIView *v = _backdrop;
    _orb = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
    [_orb setImage:CGXOrbImage(NO) forState:UIControlStateNormal];
    _orb.adjustsImageWhenHighlighted = NO;
    _orb.isAccessibilityElement = YES;
    _orb.accessibilityIdentifier = @"chat.voice.orb";
    _orb.frame = CGRectMake(0, 0, 170, 170);
    _orb.layer.shadowColor = CGXHex(0x6ef0aa).CGColor;
    _orb.layer.shadowOpacity = .45; _orb.layer.shadowRadius = 20; _orb.layer.shadowOffset = CGSizeZero;
    [_orb addTarget:self action:@selector(orbTapped) forControlEvents:UIControlEventTouchUpInside];
    [v addSubview:_orb];
    _stateLabel = CGXVoiceLabel([UIFont boldSystemFontOfSize:19], [UIColor whiteColor]);
    _hintLabel = CGXVoiceLabel([UIFont systemFontOfSize:13], CGXHexA(0xe6f2ec, .7));
    [v addSubview:_stateLabel]; [v addSubview:_hintLabel];
    _transcriptScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _transcriptScroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    _transcriptLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _transcriptLabel.backgroundColor = [UIColor clearColor];
    _transcriptLabel.numberOfLines = 0;
    [_transcriptScroll addSubview:_transcriptLabel];
    [v addSubview:_transcriptScroll];
    _noticeBox = [[UIView alloc] initWithFrame:CGRectZero];
    _noticeBox.backgroundColor = CGXHexA(0, .35);
    _noticeBox.layer.cornerRadius = 9;
    _noticeLabel = CGXVoiceLabel([UIFont systemFontOfSize:13], CGXHexA(0xffffff, .85));
    _noticeLabel.textAlignment = NSTextAlignmentLeft;
    _noticeLabel.shadowColor = nil;
    [_noticeBox addSubview:_noticeLabel];
    [v addSubview:_noticeBox];
    _textButton = [CGXVoiceBarButton(CGXKitL(@"Text"), nil, self, @selector(toggleTranscript)) retain];
    _settingsButton = [CGXVoiceBarButton(nil, [CGXGlyph imageNamed:@"sliders" size:20 color:[UIColor whiteColor]], self, @selector(settings)) retain];
    [v addSubview:_textButton]; [v addSubview:_settingsButton];
    _mic = [[CGXVoiceButton alloc] initWithFrame:CGRectMake(0, 0, 64, 86)];
    _sound = [[CGXVoiceButton alloc] initWithFrame:CGRectMake(0, 0, 64, 86)];
    _end = [[CGXVoiceButton alloc] initWithFrame:CGRectMake(0, 0, 64, 86)];
    [_mic addTarget:self action:@selector(toggleMute) forControlEvents:UIControlEventTouchUpInside];
    [_sound addTarget:self action:@selector(toggleSound) forControlEvents:UIControlEventTouchUpInside];
    [_end addTarget:self action:@selector(endTapped) forControlEvents:UIControlEventTouchUpInside];
    [_end setGlyph:@"plus" title:CGXKitL(@"End") on:NO red:YES];
    _end->icon.transform = CGAffineTransformMakeRotation(M_PI_4);
    _end.accessibilityHint = CGXKitL(@"Ends the voice conversation");
    _mic.accessibilityIdentifier = @"chat.voice.microphone";
    _sound.accessibilityIdentifier = @"chat.voice.sound";
    _end.accessibilityIdentifier = @"chat.voice.end";
    [v addSubview:_mic]; [v addSubview:_sound]; [v addSubview:_end];
    [self refresh];
}

- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.navigationController setNavigationBarHidden:YES animated:animated]; [self animateOrb]; }
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; [_orb.layer removeAllAnimations]; }

- (NSString *)defaultState {
    switch (_state) {
        case CGXVoiceListening: return _muted ? CGXKitL(@"Microphone off") : CGXKitL(@"Listening");
        case CGXVoiceSending: return CGXKitL(@"Sending…");
        case CGXVoiceThinking: return CGXKitL(@"Thinking…");
        case CGXVoiceSpeaking: return CGXKitL(@"Speaking");
        case CGXVoiceReconnecting: return CGXKitL(@"Poor connection");
        default: return CGXKitL(@"Voice mode unavailable");
    }
}
- (NSString *)defaultHint {
    switch (_state) {
        case CGXVoiceListening: return _muted ? CGXKitL(@"Turn on the microphone to continue") : CGXKitL(@"Speak. When you finish, tap the orb.");
        case CGXVoiceSpeaking: return _interruptAvailable ? CGXKitL(@"Tap the orb to interrupt") : nil;
        case CGXVoiceReconnecting: return CGXKitL(@"Reconnecting… Your last phrase is saved and will be sent once.");
        case CGXVoiceError: return CGXKitL(@"You can continue by text in the same chat.");
        default: return nil;
    }
}

- (void)refresh {
    if (![self isViewLoaded]) return;
    _stateLabel.text = _stateText.length ? _stateText : [self defaultState];
    CGXLabelSetText(_hintLabel, _hintText.length ? _hintText : [self defaultHint]);
    [_orb setImage:CGXOrbImage(_state == CGXVoiceReconnecting) forState:UIControlStateNormal];
    _orb.layer.shadowColor = (_state == CGXVoiceReconnecting ? CGXHex(0xffc850) : CGXHex(0x6ef0aa)).CGColor;
    _orb.alpha = (_state == CGXVoiceListening && _muted) || _state == CGXVoiceError ? .45 : 1;
    _orb.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"Voice: %@"), _stateLabel.text];
    _orb.accessibilityHint = _state == CGXVoiceListening && !_muted ? CGXKitL(@"Finishes the phrase and sends it") : (_state == CGXVoiceSpeaking && _interruptAvailable ? CGXKitL(@"Interrupts the answer") : nil);
    _textButton.hidden = !_showsTranscriptToggle;
    _settingsButton.hidden = !_showsSettings;
    _mic.hidden = _sound.hidden = !_showsMuteControls;
    [_mic setGlyph:@"mic" title:(_muted ? CGXKitL(@"Mic off") : CGXKitL(@"Microphone")) on:_muted red:NO];
    [_sound setGlyph:(_soundOff ? @"speakerOff" : @"speaker") title:(_soundOff ? CGXKitL(@"Sound off") : CGXKitL(@"Sound")) on:_soundOff red:NO];
    CGXLabelSetText(_noticeLabel, _noticeText);
    _noticeBox.hidden = !_noticeText.length;
    _transcriptScroll.hidden = _noticeText.length || !_transcriptShown;
    [self renderTranscript];
    [self animateOrb];
    [self.view setNeedsLayout];
}

- (BOOL)followsLevel { return _hasLevel && (_state == CGXVoiceListening || _state == CGXVoiceSpeaking) && !(_state == CGXVoiceListening && _muted); }

- (CGFloat)level { return _level; }
// Fast to swell, slow to settle, like a VU needle; the shown level then scales the
// orb and brightens its glow. Plain property sets: no animation to fight.
- (void)setLevel:(CGFloat)v {
    if (v < 0) { _level = 0; if (_hasLevel) { _hasLevel = NO; if ([self isViewLoaded]) [self animateOrb]; } return; }
    v = v > 1 ? 1 : v;
    BOOL first = !_hasLevel;
    _hasLevel = YES; _level = v;
    if (first && [self isViewLoaded]) [self animateOrb];
    if (![self isViewLoaded] || ![self followsLevel]) return;
    _shownLevel += (v - _shownLevel) * (v > _shownLevel ? .55 : .18);
    CGFloat k = 1 + .12 * _shownLevel;
    _orb.transform = CGAffineTransformMakeScale(k, k);
    _orb.layer.shadowOpacity = .45 + .4 * _shownLevel;
    _orb.layer.shadowRadius = 20 + 10 * _shownLevel;
}

- (void)animateOrb {
    // UIView repeat/autoreverse only: QuartzCore is not linked (no CAAnimation classes).
    [_orb.layer removeAllAnimations];
    _orb.transform = CGAffineTransformIdentity;
    _orb.layer.shadowOpacity = .45; _orb.layer.shadowRadius = 20;
    _shownLevel = 0;
    if (!self.view.window && ![self isViewLoaded]) return;
    if ([self followsLevel]) return; // -setLevel: moves the orb
    if (_state != CGXVoiceThinking && _state != CGXVoiceSpeaking && _state != CGXVoiceReconnecting) return;
    BOOL speak = _state == CGXVoiceSpeaking;
    CGFloat from = speak ? .96 : 1, to = speak ? 1.08 : 1.06;
    _orb.transform = CGAffineTransformMakeScale(from, from);
    [UIView animateWithDuration:(speak ? .5 : (_state == CGXVoiceReconnecting ? .6 : .8)) delay:0
                        options:UIViewAnimationOptionRepeat | UIViewAnimationOptionAutoreverse | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseInOut
                     animations:^{ _orb.transform = CGAffineTransformMakeScale(to, to); } completion:nil];
}

- (void)renderTranscript {
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.lineBreakMode = NSLineBreakByWordWrapping; ps.paragraphSpacing = 6;
    for (NSArray *l in _lines) {
        if (s.length) [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\n"] autorelease]];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[[l objectAtIndex:0] stringByAppendingString:@": "] attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:14], NSFontAttributeName, CGXHex(0x8fe6b9), NSForegroundColorAttributeName, nil]] autorelease]];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[l objectAtIndex:1] attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont systemFontOfSize:14], NSFontAttributeName, CGXHexA(0xe6f2ec, .9), NSForegroundColorAttributeName, nil]] autorelease]];
    }
    [s addAttribute:NSParagraphStyleAttributeName value:ps range:NSMakeRange(0, s.length)];
    _transcriptLabel.attributedText = s;
    _transcriptScroll.accessibilityLabel = s.string;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
    CGFloat k = h > 500 ? 1 : .82; // iPhone 4: compress vertically
    CGRect tf = _textButton.frame; tf.origin = CGPointMake(6, 7); _textButton.frame = tf;
    CGRect sf = _settingsButton.frame; sf.origin = CGPointMake(w - 6 - sf.size.width, 7); _settingsButton.frame = sf;
    CGFloat hh = CGXMeasureText(_hintLabel.text, _hintLabel.font, w - 48).height;
    CGFloat y, buttonsTop, ty, aw;
    if (CGXIsPad()) {
        // iPad: the orb, the labels, a transcript of fixed height and the buttons make
        // one block in the middle of the screen, with the free space above and below.
        CGFloat th = 200, block = 170 + 30 + 28 + MAX(hh, 17) + 20 + th + 24 + 86;
        CGFloat top = MAX(54, round((h - block) / 2));
        _orb.center = CGPointMake(w / 2, top + 85);
        y = top + 170 + 30;
        ty = y + 28 + MAX(hh, 17) + 20;
        buttonsTop = ty + th + 24;
        aw = MIN(520, w - 80);
    } else {
        _orb.center = CGPointMake(w / 2, round(76 * k + 85));
        y = round(270 * k);
        buttonsTop = h - 26 - 86;
        ty = y + 28 + MAX(hh, 17) + 14;
        aw = w - 28;
    }
    CGFloat glow = CGXIsPad() ? _orb.center.y : 0;
    if (_backdrop->glowY != glow) { _backdrop->glowY = glow; [_backdrop setNeedsDisplay]; }
    _stateLabel.frame = CGRectMake(20, y, w - 40, 24);
    _hintLabel.frame = CGRectMake(24, y + 28, w - 48, hh);
    CGRect area = CGRectMake(round((w - aw) / 2), ty, aw, MAX(0, buttonsTop - 10 - ty));
    _transcriptScroll.frame = area;
    CGFloat lh = _lines.count ? ceil([_transcriptLabel.attributedText boundingRectWithSize:CGSizeMake(area.size.width, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height) + 4 : 0;
    _transcriptLabel.frame = CGRectMake(0, 0, area.size.width, lh);
    _transcriptScroll.contentSize = CGSizeMake(area.size.width, lh);
    if (lh > area.size.height) _transcriptScroll.contentOffset = CGPointMake(0, lh - area.size.height);
    CGFloat nh = CGXMeasureText(_noticeLabel.text, _noticeLabel.font, area.size.width - 20).height;
    _noticeBox.frame = CGRectMake(area.origin.x, ty, aw, nh + 20);
    _noticeLabel.frame = CGRectMake(10, 10, area.size.width - 20, nh);
    NSArray *buttons = _showsMuteControls ? [NSArray arrayWithObjects:_mic, _sound, _end, nil] : [NSArray arrayWithObject:_end];
    CGFloat total = buttons.count * 64 + (buttons.count - 1) * 24, x = round((w - total) / 2);
    for (UIView *b in buttons) { b.frame = CGRectMake(x, buttonsTop, 64, 86); x += 88; }
}

- (void)setState:(CGXVoiceState)s { _state = s; [self refresh]; UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _stateLabel.text); }
- (void)setMuted:(BOOL)m { _muted = m; [self refresh]; }
- (void)setSoundOff:(BOOL)m { _soundOff = m; [self refresh]; }
- (void)setShowsMuteControls:(BOOL)v { _showsMuteControls = v; [self refresh]; }
- (void)setInterruptAvailable:(BOOL)v { _interruptAvailable = v; [self refresh]; }
- (void)setShowsTranscriptToggle:(BOOL)v { _showsTranscriptToggle = v; [self refresh]; }
- (void)setTranscriptShown:(BOOL)v { _transcriptShown = v; [self refresh]; }
- (void)setShowsSettings:(BOOL)v { _showsSettings = v; [self refresh]; }
- (void)setStateText:(NSString *)t { [_stateText release]; _stateText = [t copy]; [self refresh]; }
- (void)setHintText:(NSString *)t { [_hintText release]; _hintText = [t copy]; [self refresh]; }
- (void)setNoticeText:(NSString *)t { [_noticeText release]; _noticeText = [t copy]; [self refresh]; }

- (void)appendTranscriptLine:(NSString *)text speaker:(NSString *)speaker {
    if (!text.length) return;
    [_lines addObject:[NSArray arrayWithObjects:(speaker ? speaker : @""), text, nil]];
    [self refresh];
}
- (void)clearTranscript { [_lines removeAllObjects]; [self refresh]; }

- (void)orbTapped { [_delegate voiceDidTapOrb:self]; }
- (void)endTapped { [_delegate voiceDidEnd:self]; }
- (void)toggleTranscript { self.transcriptShown = !_transcriptShown; }
- (void)settings { if ([_delegate respondsToSelector:@selector(voiceDidTapSettings:)]) [_delegate voiceDidTapSettings:self]; }
- (void)toggleMute { self.muted = !_muted; if ([_delegate respondsToSelector:@selector(voice:didChangeMuted:)]) [_delegate voice:self didChangeMuted:_muted]; }
- (void)toggleSound { self.soundOff = !_soundOff; if ([_delegate respondsToSelector:@selector(voice:didChangeSoundOff:)]) [_delegate voice:self didChangeSoundOff:_soundOff]; }
@end
