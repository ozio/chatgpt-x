#import "CGXAnswerCardView.h"
#import "CGXTextStackView.h"
#import "CGXInkFade.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXButton.h"
#import "CGXVisualAnswerView.h"
#import "CGXFollowUpListView.h"
#import "dil/CGXDILScript.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXAnswerCardView () <CGXActionBarDelegate, CGXMarkdownViewDelegate, CGXVisualAnswerViewDelegate, CGXFollowUpListViewDelegate> {
    CGXFollowUpListView *_followUps; // suggested follow-ups, finished answers only
    NSDictionary *_visual;
    CGXVisualAnswerView *_visualView; // nil when there is no visual answer or its script failed
    UILabel *_thinkLabel, *_cutNote;
    CGXTextStackView *_body;
    CGXInkFade *_ink; // plain text only; Markdown fades its own
    NSTimer *_inkTimer;
    UIImageView *_cardBg;
    BOOL _dying; // UIKit can lay a view out again while [super dealloc] tears down its subviews
    CGXMarkdownView *_md;
    UIControl *_thinkRow;
    UIImageView *_twisty;
    UIView *_steps;
    CGXButton *_continue, *_cutAction;
    NSString *_cutActionTitle;
    CGXActionBar *_bar;
    NSTimer *_blink;
    BOOL _cursorOn, _held;
    NSString *_text, *_assistantName, *_reasoningTitle, *_cutNoteText;
    NSArray *_reasoningSteps, *_partViews, *_leadingPartViews;
    BOOL _shimmering;
    id _stepsKey;                          // what the step labels were built from
    NSString *_plainSource, *_plainShown;  // plain mode: the text and its display form
    NSAttributedString *_bodyMeasured; CGFloat _bodyMeasuredWidth, _bodyMeasuredHeight;
    NSUInteger _inkPainted;
}
@end

@implementation CGXAnswerCardView
@synthesize textMode = _textMode, copyCodeEnabled = _copyCodeEnabled, codeDelegate = _codeDelegate, state = _state, showsReasoning = _showsReasoning, reasoningExpanded = _reasoningExpanded, continueAvailable = _continueAvailable, selectMenuEnabled = _selectMenuEnabled, copyMenuEnabled = _copyMenuEnabled, actionBar = _bar, delegate = _delegate, partsWhileRunning = _partsWhileRunning;

static UILabel *CGXLabel(UIFont *font, UIColor *color) {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.backgroundColor = [UIColor clearColor];
    l.font = font;
    l.textColor = color;
    return l;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        _copyMenuEnabled = YES;
        _assistantName = [@"ChatGPT" copy];
        _cutNoteText = [CGXKitL(@"The answer is incomplete") copy];
        // Created here, never inside -layoutSubviews: inserting a subview while UIKit walks
        // this view's subviews (window changes during navigation) crashed on iOS 6.1.4.
        _cardBg = [[UIImageView alloc] initWithFrame:CGRectZero];
        [self addSubview:_cardBg];

        _thinkRow = [[UIControl alloc] initWithFrame:CGRectZero];
        [_thinkRow addTarget:self action:@selector(toggleReasoning) forControlEvents:UIControlEventTouchUpInside];
        _thinkLabel = CGXLabel([UIFont boldSystemFontOfSize:13], [CGXTheme secondaryInkColor]);
        [_thinkRow addSubview:_thinkLabel];
        _twisty = [[UIImageView alloc] initWithImage:[CGXGlyph imageNamed:@"down" size:10 color:[CGXTheme secondaryInkColor]]];
        [_thinkRow addSubview:_twisty];
        _steps = [[UIView alloc] initWithFrame:CGRectZero];
        _steps.userInteractionEnabled = NO;
        [_thinkRow addSubview:_steps];
        [self addSubview:_thinkRow];

        _body = [[CGXTextStackView alloc] initWithFrame:CGRectZero];
        [self addSubview:_body];
        _md = [[CGXMarkdownView alloc] initWithFrame:CGRectZero];
        _md.hidden = YES;
        _md.linkDelegate = self;
        [self addSubview:_md];

        _cutNote = CGXLabel([UIFont boldSystemFontOfSize:12], [CGXTheme warningInkColor]);
        [self addSubview:_cutNote];
        _continue = [[CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Continue answer")] retain];
        [_continue addTarget:self action:@selector(tapContinue) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_continue];
        _cutNote.numberOfLines = 0;
        _cutAction = [[CGXButton buttonWithStyle:CGXButtonStylePill title:@""] retain];
        [_cutAction addTarget:self action:@selector(tapCutAction) forControlEvents:UIControlEventTouchUpInside];
        _cutAction.hidden = YES;
        [self addSubview:_cutAction];

        _followUps = [[CGXFollowUpListView alloc] initWithFrame:CGRectZero];
        _followUps.delegate = self; _followUps.hidden = YES;
        [self addSubview:_followUps];

        _bar = [[CGXActionBar alloc] initWithFrame:CGRectZero];
        _bar.delegate = self;
        [self addSubview:_bar];

        UILongPressGestureRecognizer *lp = [[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)] autorelease];
        [self addGestureRecognizer:lp];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(menuWillHide:) name:UIMenuControllerWillHideMenuNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}

- (void)dealloc {
    _dying = YES;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_blink invalidate];
    _md.linkDelegate = nil;
    _followUps.delegate = nil; [_followUps release];
    _visualView.delegate = nil; [_visualView release]; [_visual release];
    [_body release]; [_cardBg release]; _cardBg = nil; [_md release]; [_thinkLabel release]; [_cutNote release];
    [_thinkRow release]; [_twisty release]; [_steps release];
    [_continue release]; [_cutAction release]; [_cutActionTitle release]; _bar.delegate = nil; [_bar release];
    [_text release]; [_assistantName release]; [_reasoningTitle release]; [_cutNoteText release]; [_ink release];
    [_reasoningSteps release]; [_partViews release]; [_leadingPartViews release];
    [_stepsKey release]; [_plainSource release]; [_plainShown release]; [_bodyMeasured release];
    [super dealloc];
}

#pragma mark - Properties

#define CGX_COPY_SETTER(Name, ivar) - (void)set##Name:(id)v { if (ivar == v || [ivar isEqual:v]) return; [ivar release]; ivar = [v copy]; [self refresh]; }
- (NSString *)text { return _text; }
CGX_COPY_SETTER(Text, _text)
- (NSString *)assistantName { return _assistantName; }
CGX_COPY_SETTER(AssistantName, _assistantName)
- (NSString *)reasoningTitle { return _reasoningTitle; }
CGX_COPY_SETTER(ReasoningTitle, _reasoningTitle)
- (NSString *)cutNoteText { return _cutNoteText; }
CGX_COPY_SETTER(CutNoteText, _cutNoteText)
- (NSString *)cutActionTitle { return _cutActionTitle; }
CGX_COPY_SETTER(CutActionTitle, _cutActionTitle)
- (NSArray *)reasoningSteps { return _reasoningSteps; }
CGX_COPY_SETTER(ReasoningSteps, _reasoningSteps)
#undef CGX_COPY_SETTER

- (NSArray *)followUps { return _followUps.items; }
- (void)setFollowUps:(NSArray *)items { if ([items isEqual:_followUps.items] || (!items.count && !_followUps.items.count)) return; _followUps.items = items; [self setNeedsLayout]; }
- (BOOL)followUpsEnabled { return _followUps.enabled; }
- (void)setFollowUpsEnabled:(BOOL)e { _followUps.enabled = e; }
- (void)followUpList:(CGXFollowUpListView *)list didSelectItemAtIndex:(NSUInteger)index {
    (void)list; if ([_delegate respondsToSelector:@selector(answerCard:didSelectFollowUpAtIndex:)]) [_delegate answerCard:self didSelectFollowUpAtIndex:index];
}
- (NSArray *)leadingPartViews { return _leadingPartViews; }
- (void)setLeadingPartViews:(NSArray *)views {
    if (!views.count && !_leadingPartViews.count) return;
    if (views.count == _leadingPartViews.count) {
        BOOL same = YES; for (NSUInteger i = 0; i < views.count && same; i++) same = [views objectAtIndex:i] == [_leadingPartViews objectAtIndex:i];
        if (same) return;
    }
    for (UIView *v in _leadingPartViews) [v removeFromSuperview];
    [_leadingPartViews release];
    _leadingPartViews = [views copy];
    for (UIView *v in _leadingPartViews) [self addSubview:v];
    [self refresh];
}
- (NSArray *)partViews { return _partViews; }
- (void)setPartViews:(NSArray *)views {
    if (!views.count && !_partViews.count) return;
    if (views.count == _partViews.count) { // the same views again (the chat keeps them per message): nothing to move
        BOOL same = YES; for (NSUInteger i = 0; i < views.count && same; i++) same = [views objectAtIndex:i] == [_partViews objectAtIndex:i];
        if (same) return;
    }
    for (UIView *v in _partViews) [v removeFromSuperview];
    [_partViews release];
    _partViews = [views copy];
    for (UIView *v in _partViews) [self addSubview:v];
    [self refresh];
}
- (void)setState:(CGXAnswerState)s {
    if (s == _state) return;
    BOOL finished = _state == CGXAnswerStreaming && (s == CGXAnswerDone || s == CGXAnswerCut);
    _state = s; _visualView.provisional = _state == CGXAnswerStreaming; [self refresh];
    if (finished && self.window && [self showsBar]) [_bar reveal];
}
- (void)setShowsReasoning:(BOOL)v { if (v == _showsReasoning) return; _showsReasoning = v; [self refresh]; }
- (void)setReasoningExpanded:(BOOL)v { if(_reasoningExpanded==v)return;_reasoningExpanded = v; [self refresh]; }
- (void)setContinueAvailable:(BOOL)v { if (v == _continueAvailable) return; _continueAvailable = v; [self refresh]; }
- (NSSet *)citationURLs { return _md.citationURLs; }
- (void)setCitationURLs:(NSSet *)urls { _md.citationURLs = urls; }
- (NSArray *)pillIcons { return _md.pillIcons; }
- (void)setPillIcons:(NSArray *)icons { _md.pillIcons = icons; }
- (void)redrawSiteIcons { [_visualView redrawSiteIcons]; }
- (NSArray *)pictures { return _md.pictures; }
- (NSArray *)inlinePartViews { return _md.partViews; }
- (void)setInlinePartViews:(NSArray *)v { _md.partViews = v.count ? v : nil; }
- (void)setPictures:(NSArray *)p { _md.pictures = p; }
- (void)markdownViewDidChangeHeight:(CGXMarkdownView *)view {
    [self setNeedsLayout];
    if ([_delegate respondsToSelector:@selector(answerCardDidChangeHeight:)]) [_delegate answerCardDidChangeHeight:self];
}
- (void)markdownView:(CGXMarkdownView *)view didSelectPictures:(NSArray *)items index:(NSUInteger)index {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectPictures:index:)]) [_delegate answerCard:self didSelectPictures:items index:index];
    else { NSDictionary *it = index < items.count ? [items objectAtIndex:index] : nil; if ([it objectForKey:@"image"]) [self markdownView:view didSelectImage:[it objectForKey:@"image"] fullURL:[it objectForKey:@"full"] title:[it objectForKey:@"title"]]; }
}
- (void)markdownView:(CGXMarkdownView *)view didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectImage:fullURL:title:)]) [_delegate answerCard:self didSelectImage:image fullURL:fullURL title:title];
}
- (void)setTextMode:(CGXAnswerTextMode)m { if (m == _textMode) return; _textMode = m; [self refresh]; }
- (void)setCopyCodeEnabled:(BOOL)v { if (v == _copyCodeEnabled) return; _copyCodeEnabled = v; _md.copyCodeEnabled = v; }
- (void)setCodeDelegate:(id<CGXCodeBlockViewDelegate>)d { _codeDelegate = d; _md.codeDelegate = d; }
- (NSDictionary *)visual { return _visual; }
// A visual answer's script holds its state (checkboxes, switches, fields). Scripts are kept by
// their code, the last 24, so an answer scrolled away and back, or measured by another card,
// keeps what the person set instead of starting over.
static CGXDILScript *CGXAnswerScript(NSDictionary *visual) {
    static NSMutableDictionary *scripts; static NSMutableArray *order;
    if (!scripts) { scripts = [NSMutableDictionary new]; order = [NSMutableArray new]; }
    NSString *code = [visual[@"code"] isKindOfClass:[NSString class]] ? visual[@"code"] : nil;
    if (!code.length) return nil;
    CGXDILScript *script = scripts[code];
    if (script) { [order removeObject:code]; [order addObject:code]; return script; }
    script = [[[CGXDILScript alloc] initWithCode:code constants:visual[@"constants"] appData:visual[@"appData"]] autorelease];
    if (!script) return nil;
    scripts[code] = script; [order addObject:code];
    while (order.count > 24) { [scripts removeObjectForKey:order[0]]; [order removeObjectAtIndex:0]; }
    return script;
}
- (void)setVisual:(NSDictionary *)visual {
    if (visual == _visual || [visual isEqual:_visual]) return;
    [_visual release]; _visual = [visual copy];
    _visualView.delegate = nil; [_visualView removeFromSuperview]; [_visualView release]; _visualView = nil;
    CGXDILScript *script = CGXAnswerScript(_visual);
    if (script) {
        CGXVisualAnswerView *v = [[CGXVisualAnswerView alloc] initWithFrame:CGRectZero];
        id appData = _visual[@"appData"];
        v.genui = [appData isKindOfClass:[NSDictionary class]] && [appData[@"opGenui"] isKindOfClass:[NSDictionary class]] ? appData[@"opGenui"] : nil;
        v.widgets = [_visual[@"widgets"] isKindOfClass:[NSDictionary class]] ? _visual[@"widgets"] : nil;
        v.delegate = self; // before the first render: what the tree offers (a chart's "Show larger") asks it
        v.provisional = _state == CGXAnswerStreaming; // a tree that arrives mid-stream shows at once; its page waits
        v.script = script;
        if (v.rendered) { _visualView = v; v.hidden = YES; [self addSubview:v]; }
        else { v.delegate = nil; [v release]; }
    }
    [self refresh];
}
// A visual answer shows as soon as its script renders, while it streams too (a provisional tree);
// the shared script keeps what the person set into the final answer.
- (BOOL)showsVisual { return _visualView != nil && [self usesMarkdown] && (_state == CGXAnswerStreaming || _state == CGXAnswerDone || _state == CGXAnswerCut); }
- (void)visualAnswerView:(CGXVisualAnswerView *)view didExpandChart:(NSDictionary *)chart title:(NSString *)title {
    if ([_delegate respondsToSelector:@selector(answerCard:didExpandChart:title:)]) [_delegate answerCard:self didExpandChart:chart title:title];
}
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectSources:(NSArray *)sources {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectSources:)]) [_delegate answerCard:self didSelectSources:sources];
    else if (sources.count == 1 && [_delegate respondsToSelector:@selector(answerCard:didSelectLinkURL:title:)]) [_delegate answerCard:self didSelectLinkURL:sources[0][@"url"] title:sources[0][@"title"]];
}
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectLinkURL:title:)]) [_delegate answerCard:self didSelectLinkURL:url title:title];
}
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectPictures:(NSArray *)items index:(NSUInteger)index {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectPictures:index:)]) [_delegate answerCard:self didSelectPictures:items index:index];
}
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectImage:fullURL:title:)]) [_delegate answerCard:self didSelectImage:image fullURL:fullURL title:title];
}
- (void)visualAnswerViewDidChangeHeight:(CGXVisualAnswerView *)view {
    [self setNeedsLayout];
    if ([_delegate respondsToSelector:@selector(answerCardDidChangeHeight:)]) [_delegate answerCardDidChangeHeight:self];
}
- (void)themeChanged { [_stepsKey release]; _stepsKey = nil; [_bodyMeasured release]; _bodyMeasured = nil; [_md reload]; [_visualView reload]; [self refresh]; [self setNeedsLayout]; }
- (BOOL)usesMarkdown { return _textMode == CGXAnswerTextMarkdown; }

#pragma mark - Content

- (NSAttributedString *)bodyText {
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    CGFloat lh = [CGXTheme bodyLineHeight:YES];
    ps.minimumLineHeight = lh; ps.maximumLineHeight = lh;
    NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:[CGXTheme bodyFont], NSFontAttributeName, [CGXTheme answerTextColor], NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil];
    // Converting Markdown to plain text runs a dozen expressions over the whole answer: once per
    // text, not on every layout pass and ink tick.
    NSString *source = _text ? _text : @"";
    if (_textMode == CGXAnswerTextPlain) source = [@"plain:" stringByAppendingString:source];
    if (!_plainShown || ![source isEqualToString:_plainSource]) {
        NSString *t = _text ? _text : @"";
        if (_textMode == CGXAnswerTextPlain) t = [CGXMarkdownView plainTextFromMarkdown:t];
        [_plainSource release]; _plainSource = [source copy];
        [_plainShown release]; _plainShown = [CGXDisplayText(t) copy];
    }
    NSString *t = _plainShown;
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:t attributes:a] autorelease];
    if (_state == CGXAnswerStreaming) {
        if (!_ink) _ink = [[CGXInkFade alloc] init];
        [_ink noteText:t];
        _inkPainted = [_ink signature];
        NSMutableDictionary *c = [[a mutableCopy] autorelease];
        [c setObject:(_cursorOn ? CGXHex(0x2fae6c) : [UIColor clearColor]) forKey:NSForegroundColorAttributeName];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"▌" attributes:c] autorelease]];
    }
    return s;
}

- (BOOL)showsBody { return _text.length > 0 || _state == CGXAnswerStreaming; }
// One reasoning row: "Thinking" (or the app's status) shimmering while the answer
// is being prepared, the reasoning title ("Thought for 4 s") once it is done.
- (BOOL)showsThinkRow { return _state == CGXAnswerThinking || (_showsReasoning && _reasoningTitle.length); }
- (BOOL)showsBar { return (_state == CGXAnswerDone || _state == CGXAnswerCut) && !_bar.isEmpty; }

- (void)refresh {
    UIColor *secondary = [CGXTheme answerSecondaryColor];
    _thinkLabel.textColor = secondary;
    _twisty.image = [CGXGlyph imageNamed:@"down" size:10 color:secondary];
    BOOL running = _state == CGXAnswerThinking;
    _thinkLabel.text = _reasoningTitle.length ? _reasoningTitle : (running ? CGXKitL(@"Thinking") : @"");
    _twisty.hidden = !_reasoningSteps.count;
    _thinkRow.enabled = _reasoningSteps.count > 0;
    _twisty.transform = CGAffineTransformMakeRotation(_reasoningExpanded ? 0 : -M_PI_2);
    _thinkRow.accessibilityLabel = _thinkLabel.text;
    _thinkRow.accessibilityValue=_reasoningSteps.count?(_reasoningExpanded?CGXKitL(@"Expanded"):CGXKitL(@"Collapsed")):nil;
    _thinkRow.isAccessibilityElement = YES;
    _thinkRow.accessibilityTraits = _reasoningSteps.count ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
    _thinkRow.hidden = ![self showsThinkRow];
    _cutNote.text = _cutNoteText;
    BOOL cutAction = _state == CGXAnswerCut && _cutActionTitle.length;
    _cutNote.hidden = !(_state == CGXAnswerCut && (!_continueAvailable || cutAction));
    _continue.hidden = !(_state == CGXAnswerCut && _continueAvailable && !cutAction);
    _cutAction.hidden = !cutAction;
    if (cutAction && ![[_cutAction titleForState:UIControlStateNormal] isEqual:_cutActionTitle]) { [_cutAction setTitle:_cutActionTitle forState:UIControlStateNormal]; [_cutAction sizeToFit]; }
    // Inset numbered steps, using the existing answer-card palette.
    _steps.backgroundColor=[CGXTheme cardHeldColor];_steps.layer.cornerRadius=6;
    _steps.layer.borderColor=[CGXTheme cardStrokeColor].CGColor;_steps.layer.borderWidth=.5;
    // steps: rebuilt only when they, the expansion or the text size changed (a refresh runs on
    // every state change, several times a second while an answer streams)
    _steps.hidden = !_reasoningExpanded;
    id stepsKey = _reasoningExpanded ? [NSArray arrayWithObjects:_reasoningSteps ? _reasoningSteps : [NSArray array], [NSNumber numberWithFloat:[CGXTheme bodyFont].pointSize], nil] : [NSNull null];
    if (![stepsKey isEqual:_stepsKey]) {
    [_stepsKey release]; _stepsKey = [stepsKey retain];
    for (UIView *v in _steps.subviews) [v removeFromSuperview];
    if (_reasoningExpanded) {
        NSUInteger number=0;
        for (NSString *step in _reasoningSteps) {
            UILabel *l = [CGXLabel([UIFont systemFontOfSize:MAX(11,[CGXTheme bodyFont].pointSize-3)], [CGXTheme answerTextColor]) autorelease];
            l.numberOfLines = 0;
            CGXLabelSetText(l, step);
            [_steps addSubview:l];
            UILabel *mark=[CGXLabel([UIFont boldSystemFontOfSize:11],[CGXTheme jadeColor])autorelease];
            mark.text=[NSString stringWithFormat:@"%lu",(unsigned long)++number];mark.textAlignment=NSTextAlignmentCenter;
            mark.backgroundColor=[CGXTheme cardColor];mark.layer.cornerRadius=9;mark.layer.borderColor=[CGXTheme cardStrokeColor].CGColor;mark.layer.borderWidth=.5;
            mark.isAccessibilityElement=NO;[_steps addSubview:mark];
        }
    }
    }
    [self updateTimers];
    [self setNeedsLayout]; // no -drawRect: here or in the bar; nothing to redraw
}

- (void)didMoveToWindow { [super didMoveToWindow]; [self updateTimers]; }

- (void)updateTimers {
    BOOL wantBlink = _state == CGXAnswerStreaming && self.window;
    if (wantBlink && !_blink) {
        _cursorOn = YES;
        _blink = [NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(blinkTick) userInfo:nil repeats:YES];
    } else if (!wantBlink && _blink) { [_blink invalidate]; _blink = nil; }
    if (!wantBlink) [_ink reset];
    BOOL wantInk = wantBlink && ![self usesMarkdown] && [_ink isFading];
    if (wantInk && !_inkTimer) _inkTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 20 target:self selector:@selector(inkTick) userInfo:nil repeats:YES];
    else if (!wantInk && _inkTimer) { [_inkTimer invalidate]; _inkTimer = nil; }
    [self setShimmer:_state == CGXAnswerThinking && self.window];
}
// A light band runs over the "Thinking" label (the lock screen's "slide to unlock"):
// a gradient mask whose locations move from left to right. QuartzCore is not linked,
// so its classes are looked up at run time (UIKit loads them).
- (void)setShimmer:(BOOL)on {
    if (on == _shimmering && (!on || _thinkLabel.layer.mask)) { if (on) _thinkLabel.layer.mask.frame = CGRectInset(_thinkLabel.bounds, -2, -4); return; }
    _shimmering = on;
    if (!on) { _thinkLabel.layer.mask = nil; return; }
    CAGradientLayer *m = [NSClassFromString(@"CAGradientLayer") layer];
    m.startPoint = CGPointMake(0, .5); m.endPoint = CGPointMake(1, .5);
    m.colors = [NSArray arrayWithObjects:(id)CGXHexA(0, .4).CGColor, (id)CGXHexA(0, 1).CGColor, (id)CGXHexA(0, .4).CGColor, nil];
    m.locations = [NSArray arrayWithObjects:[NSNumber numberWithFloat:-.4], [NSNumber numberWithFloat:-.2], [NSNumber numberWithFloat:0], nil];
    m.frame = CGRectInset(_thinkLabel.bounds, -2, -4);
    CABasicAnimation *a = [NSClassFromString(@"CABasicAnimation") animationWithKeyPath:@"locations"];
    a.fromValue = m.locations;
    a.toValue = [NSArray arrayWithObjects:[NSNumber numberWithFloat:1], [NSNumber numberWithFloat:1.2], [NSNumber numberWithFloat:1.4], nil];
    a.duration = 1.7; a.repeatCount = HUGE_VALF;
    [m addAnimation:a forKey:@"shimmer"];
    _thinkLabel.layer.mask = m;
}
- (void)removeFromSuperview { [_blink invalidate]; _blink = nil; [_inkTimer invalidate]; _inkTimer = nil; [super removeFromSuperview]; }
- (void)inkTick { if ([_ink signature] != _inkPainted) { [self paintBody]; [self showInk]; } [self updateTimers]; }
- (void)showInk {
    if (_state != CGXAnswerStreaming || [self usesMarkdown] || !_ink) return;
    [_body layoutIfNeeded];
    NSUInteger offset = 0; UILabel *label = [_body lastLabel:&offset];
    [_ink showInLabel:label textOffset:offset host:self];
}
// Plain text while streaming: the pieces still fading are hidden in the label and slide in
// on their own layers (CGXInkFade).
- (void)paintBody {
    NSAttributedString *s = [self bodyText];
    _body.attributedText = _state == CGXAnswerStreaming && _ink ? [_ink hide:s] : s;
}
- (void)blinkTick {
    _cursorOn = !_cursorOn;
    if ([self usesMarkdown]) _md.cursorOn = _cursorOn;
    else [self paintBody];
}

#pragma mark - Layout

static CGFloat CGXViewHeight(UIView *v, CGFloat width) {
    if ([v respondsToSelector:@selector(heightForWidth:)]) return [(id)v heightForWidth:width];
    return [v sizeThatFits:CGSizeMake(width, 10000)].height;
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(BOOL)apply {
    BOOL pad = CGXIsPad();
    CGFloat colW = MIN(width, [CGXTheme readingColumnMaxWidth]);
    CGFloat colX = floor((width - colW) / 2);
    CGFloat margin = pad ? 22 : 10, padX = pad ? 16 : 12;
    CGFloat cardX = colX + margin, cardW = colW - margin * 2, x = cardX + padX, w = cardW - padX * 2, y = pad ? 12 : 9;
    if ([self showsThinkRow]) {
        CGFloat rowH = 3 + 16 + 3;
        CGFloat tw = ceil([_thinkLabel.text sizeWithFont:_thinkLabel.font].width);
        tw = MIN(tw, w - 14);
        CGFloat stepsH = 0;
        if (_reasoningExpanded) {
            stepsH = 10;
            NSArray *sv = _steps.subviews;
            for (NSUInteger i = 0; i + 1 < sv.count; i += 2) {
                UILabel *l = [sv objectAtIndex:i];
                CGFloat lh = ceil(CGXMeasureText(l.text,l.font,MAX(1,w-44)).height),rh=MAX(20,lh);
                if(apply){l.frame=CGRectMake(34,stepsH,w-44,lh);[[sv objectAtIndex:i+1]setFrame:CGRectMake(8,stepsH,18,18)];}
                stepsH+=rh+(i+2<sv.count?10:0);
            }
            stepsH += 10;
        }
        if (apply) {
            _thinkRow.frame = CGRectMake(x, y, w, rowH + stepsH);
            _thinkLabel.frame = CGRectMake(0, 3, tw, 16);
            if (_shimmering) _thinkLabel.layer.mask.frame = CGRectInset(_thinkLabel.bounds, -2, -4);
            _twisty.frame = CGRectMake(tw + 2, 3 + 4, 10, 10);
            _steps.frame = CGRectMake(0, rowH, w, stepsH);
        }
        // While thinking there is nothing under the row yet.
        y += rowH + stepsH + ([self showsBody] || _partViews.count || _leadingPartViews.count ? 6 : 0);
    }
    BOOL partsShown = _partsWhileRunning || (_state != CGXAnswerThinking && _state != CGXAnswerStreaming);
    if (partsShown) {
        for (UIView *v in _leadingPartViews) {
            CGFloat ph = CGXViewHeight(v, w);
            if (apply) { v.hidden = NO; v.frame = CGRectMake(x, y, w, ph); }
            y += ph + 10;
        }
    } else if (apply) for (UIView *v in _leadingPartViews) v.hidden = YES;
    BOOL visual = [self showsVisual];
    if (visual) {
        CGFloat vh = [_visualView heightForWidth:w];
        if (apply) _visualView.frame = CGRectMake(x, y, w, vh); // a new size lays it out again
        y += vh;
    } else if ([self showsBody] && [self usesMarkdown]) {
        _md.markdown = _text ? _text : @"";
        _md.showsCursor = _state == CGXAnswerStreaming;
        CGFloat mh = [_md heightForWidth:w];
        if (apply) { _md.frame = CGRectMake(x, y, w, mh); [_md setNeedsLayout]; }
        y += mh;
    } else if ([self showsBody]) {
        NSAttributedString *at = [self bodyText];
        // Measured once per text and width (ink only changes colours, which keep the size).
        CGFloat bh = _bodyMeasuredHeight;
        if (!_bodyMeasured || _bodyMeasuredWidth != w || ![_bodyMeasured.string isEqualToString:at.string]) {
            bh = 0;
            for (NSAttributedString *chunk in [CGXTextStackView chunksOfAttributedString:at]) bh += ceil([chunk boundingRectWithSize:CGSizeMake(w, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height);
            [_bodyMeasured release]; _bodyMeasured = [at copy]; _bodyMeasuredWidth = w; _bodyMeasuredHeight = bh;
        }
        if (apply) { _body.attributedText = _state == CGXAnswerStreaming && _ink ? [_ink hide:at] : at; _body.frame = CGRectMake(x, y, w, bh); [self updateTimers]; }
        y += bh;
    }
    _body.hidden = ![self showsBody] || [self usesMarkdown] || visual;
    _md.hidden = ![self showsBody] || ![self usesMarkdown] || visual;
    _visualView.hidden = !visual;
    if (_partsWhileRunning || (_state != CGXAnswerThinking && _state != CGXAnswerStreaming)) {
        for (UIView *v in _partViews) {
            CGFloat ph = CGXViewHeight(v, w);
            if (apply) { v.hidden = NO; v.frame = CGRectMake(x, y + 8, w, ph); }
            y += 8 + ph + 2;
        }
    } else if (apply) for (UIView *v in _partViews) v.hidden = YES;
    if (_state == CGXAnswerCut) {
        BOOL cutAction = _cutActionTitle.length > 0;
        if (_continueAvailable && !cutAction) { if (apply) { CGRect f = _continue.frame; f.origin = CGPointMake(x, y + 8); _continue.frame = f; } y += 8 + 26; }
        else {
            // The note wraps: an error about this answer can take two or three lines.
            CGFloat nh = MAX(15, ceil([(_cutNoteText ?: @"") sizeWithFont:_cutNote.font constrainedToSize:CGSizeMake(w, 1000) lineBreakMode:NSLineBreakByWordWrapping].height));
            if (apply) _cutNote.frame = CGRectMake(x, y + 6, w, nh); y += 6 + nh;
            if (cutAction) { if (apply) { CGRect f = _cutAction.frame; f.origin = CGPointMake(x, y + 8); f.size.height = 26; _cutAction.frame = f; } y += 8 + 26; }
        }
    }
    BOOL follow = _followUps.items.count && _state == CGXAnswerDone;
    _followUps.hidden = !follow;
    if (follow) { CGFloat fh = [_followUps heightForWidth:w]; if (apply) _followUps.frame = CGRectMake(x, y + 6, w, fh); y += 6 + fh; }
    BOOL bar = [self showsBar];
    _bar.hidden = !bar;
    CGFloat bh = [CGXActionBar height] - 1;
    // The strip closes the card; its first glyph sits under the text.
    if (apply) _bar.leading = MAX(0, padX - 1 - floor(([CGXActionBar buttonWidth] - 16) / 2));
    if (bar) { if (apply) _bar.frame = CGRectMake(cardX + 1, y + (pad ? 12 : 9), cardW - 2, bh); y += (pad ? 12 : 9) + bh + 1; }
    else y += (pad ? 12 : 10);
    return y + (pad ? 14 : 12);
}

- (CGFloat)heightForWidth:(CGFloat)width { return [self layoutForWidth:width apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)size { CGFloat w = size.width > 0 ? size.width : 320; return CGSizeMake(w, [self heightForWidth:w]); }
- (void)layoutSubviews { [super layoutSubviews]; if (_dying) return; [self layoutForWidth:self.bounds.size.width apply:YES]; [self updateCardBackground]; [self showInk]; }

// The card is a stretchable image, not drawRect: a long answer's card can be
// taller than the iPhone 5 GPU texture limit, where a drawn layer is not shown.
+ (UIImage *)cardImageHeld:(BOOL)held {
    BOOL dark = [CGXTheme isDark];
    NSString *key = [NSString stringWithFormat:@"answer-card-%d-%d", held, dark];
    return [CGXTheme imageForKey:key size:CGSizeMake(30, 33) capInsets:UIEdgeInsetsMake(13, 13, 16, 13) drawing:^(CGContextRef ctx, CGRect r) {
        CGRect card = CGRectMake(.5, .5, 29, 29);
        CGPathRef p = CGXCreateRoundedRectPath(card, 10);
        CGContextSaveGState(ctx);
        if (!dark) CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, CGXHexA(0, .12).CGColor); // dark: box-shadow none
        CGContextAddPath(ctx, p);
        CGContextSetFillColorWithColor(ctx, (held ? [CGXTheme cardHeldColor] : [CGXTheme cardColor]).CGColor);
        CGContextFillPath(ctx);
        CGContextRestoreGState(ctx);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, [CGXTheme cardStrokeColor].CGColor);
        CGContextSetLineWidth(ctx, 1);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }];
}
- (void)updateCardBackground {
    if (_dying) return;
    BOOL pad = CGXIsPad();
    CGFloat w = self.bounds.size.width;
    CGFloat colW = MIN(w, [CGXTheme readingColumnMaxWidth]);
    CGFloat colX = floor((w - colW) / 2);
    CGFloat margin = pad ? 22 : 10, bottomGap = pad ? 14 : 12;
    CGRect f = CGRectMake(colX + margin, 0, MAX(0, colW - margin * 2), MAX(0, self.bounds.size.height - bottomGap + 3));
    // iOS 6.1.4 (device): a stretchable image in a UIImageView smaller than its caps
    // (a card that has no size yet) crashed later in UIKit. Show it only when it fits.
    BOOL fits = f.size.width >= 30 && f.size.height >= 33;
    _cardBg.frame = f;
    _cardBg.image = fits ? [CGXAnswerCardView cardImageHeld:_held] : nil;
}

#pragma mark - Actions and menu

- (void)toggleReasoning {
    _reasoningExpanded = !_reasoningExpanded;
    [self refresh];
    if ([_delegate respondsToSelector:@selector(answerCardDidToggleReasoning:)]) [_delegate answerCardDidToggleReasoning:self];
}
- (void)tapCutAction { if ([_delegate respondsToSelector:@selector(answerCardDidTapCutAction:)]) [_delegate answerCardDidTapCutAction:self]; }
- (void)tapContinue { if ([_delegate respondsToSelector:@selector(answerCardDidTapContinue:)]) [_delegate answerCardDidTapContinue:self]; }
- (void)actionBar:(CGXActionBar *)bar didSelectAction:(CGXAnswerAction)action {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectAction:)]) [_delegate answerCard:self didSelectAction:action];
}

- (BOOL)canBecomeFirstResponder { return YES; }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (action == @selector(copy:)) return YES;
    if (action == @selector(rc_select:)) return _selectMenuEnabled;
    return NO;
}
- (NSString *)readableText {
    NSString *t = _text ? _text : @"";
    return _textMode == CGXAnswerTextRaw ? t : [CGXMarkdownView readableTextFromMarkdown:t];
}
- (void)copy:(id)sender {
    if ([_delegate respondsToSelector:@selector(answerCardDidRequestCopy:)]) [_delegate answerCardDidRequestCopy:self];
    else [UIPasteboard generalPasteboard].string = [self readableText];
}
- (void)markdownView:(CGXMarkdownView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title {
    if ([_delegate respondsToSelector:@selector(answerCard:didSelectLinkURL:title:)]) [_delegate answerCard:self didSelectLinkURL:url title:title];
}
- (void)rc_select:(id)sender { if ([_delegate respondsToSelector:@selector(answerCardDidRequestSelect:)]) [_delegate answerCardDidRequestSelect:self]; }

- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || _state == CGXAnswerThinking) return;
    if ([_delegate respondsToSelector:@selector(answerCard:didLongPressPicture:)]) {
        UIView *hit = [self hitTest:[g locationInView:self] withEvent:nil];
        NSDictionary *picture = [_md pictureForView:hit] ?: [_visualView pictureForView:hit];
        if (picture) { [_delegate answerCard:self didLongPressPicture:picture]; return; }
    }
    if (!_copyMenuEnabled || _state == CGXAnswerStreaming) return;
    [self becomeFirstResponder];
    _held = YES; [self updateCardBackground];
    UIMenuController *m = [UIMenuController sharedMenuController];
    m.menuItems = _selectMenuEnabled ? [NSArray arrayWithObject:[[[UIMenuItem alloc] initWithTitle:CGXKitL(@"Select Text") action:@selector(rc_select:)] autorelease]] : nil;
    CGPoint pt = [g locationInView:self];
    [m setTargetRect:CGRectMake(pt.x, pt.y, 1, 1) inView:self];
    [m setMenuVisible:YES animated:YES];
}
static void CGXDiscardLabelBitmaps(UIView *v) {
    if ([v isKindOfClass:[UILabel class]]) { if (v.layer.contents) { v.layer.contents = nil; [v setNeedsDisplay]; } return; }
    for (UIView *s in v.subviews) CGXDiscardLabelBitmaps(s);
}
- (void)discardRenderedText { if (!self.window) CGXDiscardLabelBitmaps(self); }
- (void)menuWillHide:(NSNotification *)n { if (_held) { _held = NO; [self updateCardBackground]; } }
@end
