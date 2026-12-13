#import "../screens/common/CGXChatCapabilities.h"
#import "../screens/messages/CGXMessageTextScale.h"
#import "../localization/CGXLocalization.h"
#import "CGXInstalledState.h"
#import "CGXChatScreens.h"
#import "CGXChatFavicons.h"
#import "CGXTheme.h"
#import "CGXRevealController.h"
#import "CGXSelectTextViewController.h"
#import "CGXSourcesSheet.h"
#import "CGXTextSizeSlider.h"
#import "CGXAnswerCardView.h"
#import "CGXHUD.h"
#import "CGXComposerView.h"
#import "../screens/messages/CGXMessagePresentation.h"
#import "../screens/account/CGXAccountFeatureNavigation.h"

void CGXChatApplySavedLook(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    id size = [d objectForKey:CGXChatTextSizePreferenceKey];
    if ([size isKindOfClass:[NSNumber class]]) [CGXTheme setTextSize:(CGXTextSize)MAX(0, MIN(4, [size intValue]))];
#ifdef CGX_PUBLIC_RELEASE
    // Ignore the previous choice without erasing it while the picker is hidden.
    [CGXTheme setAppearance:CGXAppearanceLight];
#else
    id look = [d objectForKey:CGXChatAppearancePreferenceKey];
    if ([look isKindOfClass:[NSNumber class]]) [CGXTheme setAppearance:[look intValue] == 1 ? CGXAppearanceDark : CGXAppearanceLight];
#endif
}
void CGXChatSetAppearance(BOOL dark) {
    [[NSUserDefaults standardUserDefaults] setObject:[NSNumber numberWithInt:dark ? 1 : 0] forKey:CGXChatAppearancePreferenceKey];
    [CGXTheme setAppearance:dark ? CGXAppearanceDark : CGXAppearanceLight];
}
void CGXChatSetTextSize(int size) {
    size = MAX(0, MIN(4, size));
    [[NSUserDefaults standardUserDefaults] setObject:[NSNumber numberWithInt:size] forKey:CGXChatTextSizePreferenceKey];
    [CGXTheme setTextSize:(CGXTextSize)size];
}
NSString *CGXTextSizeName(int size) {
    NSArray *n = [NSArray arrayWithObjects:CGXL(@"Smaller"), CGXL(@"Small"), CGXL(@"Normal"), CGXL(@"Large"), CGXL(@"Larger"), nil];
    return [n objectAtIndex:(NSUInteger)MAX(0, MIN(4, size))];
}

void CGXChatToggleDrawer(UIViewController *controller) {
    CGXRevealController *reveal = controller.rc_revealController;
    if (!reveal && controller.navigationController) reveal = controller.navigationController.rc_revealController;
    [reveal toggleDrawer:nil];
}

// "Select Text": the kit's selection screen. Copy (selection or all)
// goes through the app's content.copy, then UIPasteboard, as before.
@interface CGXChatSelectController : CGXSelectTextViewController <CGXSelectTextViewControllerDelegate> { CGXAPICore *_core; NSString *_messageId; }
@end
@implementation CGXChatSelectController
- (id)initWithCore:(CGXAPICore *)core messageId:(NSString *)identifier text:(NSString *)text {
    if ((self = [super initWithText:text])) { _core = [core retain]; _messageId = [identifier copy]; self.delegate = self; self.showsDoneButton = NO; }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.textView.accessibilityIdentifier = @"chat.message.selection"; }
- (void)selectTextController:(CGXSelectTextViewController *)c copyText:(NSString *)text {
    NSDictionary *p = CGXMessageCopyParameters(_messageId ? _messageId : @"message", text ? text : @"");
    if (!p) return;
    UIView *host = self.view.window;
    [_core perform:@"content.copy" parameters:p event:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) return;
        [UIPasteboard generalPasteboard].string = [r objectForKey:@"text"];
        [CGXHUD showText:CGXL(@"Copied") kind:CGXHUDDone inView:host seconds:0];
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, CGXL(@"Copied"));
    }];
}
- (void)dealloc { self.delegate = nil; [_core release]; [_messageId release]; [super dealloc]; }
@end

UIViewController *CGXChatCreateSelectController(CGXAPICore *core, NSDictionary *message, NSString *readableText) {
    if (![message isKindOfClass:[NSDictionary class]]) return nil;
    NSString *text = readableText.length ? readableText : ([[message objectForKey:@"text"] isKindOfClass:[NSString class]] ? [message objectForKey:@"text"] : @"");
    CGXChatSelectController *c = [[[CGXChatSelectController alloc] initWithCore:core messageId:[message objectForKey:@"id"] text:text] autorelease];
    c.title = CGXL(@"Select in text");
    return c;
}

// "Sources": the kit's sources sheet; a row goes to `open` after the sheet closes.
// A source row of the message (title, host, address, site, excerpt, publication date) as a kit item.
CGXSourceItem *CGXChatSourceItem(NSDictionary *d) {
    CGXSourceItem *s = [CGXSourceItem sourceWithTitle:d[@"title"] host:d[@"host"] URL:[NSURL URLWithString:d[@"url"]]];
    s.site = d[@"site"]; s.snippet = d[@"snippet"];
    if ([d[@"published"] isKindOfClass:NSNumber.class]) s.date = [NSDate dateWithTimeIntervalSince1970:[d[@"published"] doubleValue]];
    return s;
}

@interface CGXChatSourcesActions : NSObject <CGXSourcesSheetDelegate> { @public void (^open)(NSDictionary *); NSArray *sources; CGXSourcesSheet *_sheet; UIView *focus; }
@end
@implementation CGXChatSourcesActions
- (void)sourcesSheet:(CGXSourcesSheet *)sheet didSelectSource:(CGXSourceItem *)source {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    NSDictionary *chosen = nil;
    for (NSDictionary *d in sources) if ([[d objectForKey:@"url"] isEqual:source.URL.absoluteString]) { chosen = d; break; }
    void (^o)(NSDictionary *) = [[open copy] autorelease];
    [open release]; open = nil; // the block retains the presenting conversation
    [sheet dismissViewControllerAnimated:YES completion:^{ if (o && chosen) o(chosen); }];
}
- (void)sourcesSheetDidFinish:(CGXSourcesSheet *)sender {
    [NSNotificationCenter.defaultCenter removeObserver:self]; [open release]; open = nil;
    UIView *back = [[focus retain] autorelease]; [focus release]; focus = nil;
    [sender dismissViewControllerAnimated:YES completion:^{ if (back.window && UIAccessibilityIsVoiceOverRunning()) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, back); }];
}
- (void)iconsLoaded:(NSNotification *)note { NSMutableArray *items=[NSMutableArray array]; for(NSDictionary *d in sources){ CGXSourceItem *s=CGXChatSourceItem(d);s.icon=CGXChatFavicon(d[@"url"],NO);[items addObject:s]; } _sheet.sources=items; [_sheet.tableView reloadData]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [_sheet release]; [open release]; [sources release]; [focus release]; [super dealloc]; }
@end

void CGXChatPresentSources(UIViewController *host, NSArray *sources, void (^open)(NSDictionary *source)) { CGXChatPresentSourcesReturning(host, sources, nil, open); }
void CGXChatPresentSourcesReturning(UIViewController *host, NSArray *sources, UIView *focus, void (^open)(NSDictionary *source)) {
    if (!sources.count) return;
    static CGXChatSourcesActions *current; // the sheet does not retain its delegate
    [current release];
    current = [[CGXChatSourcesActions alloc] init];
    current->open = [open copy];
    current->sources = [sources copy];
    current->focus = [focus retain];
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *d in sources) { CGXSourceItem *s=CGXChatSourceItem(d);s.icon=CGXChatFavicon(d[@"url"],YES);[items addObject:s]; }
    UINavigationController *nav = [CGXSourcesSheet navigationControllerWithSources:items delegate:current];
    current->_sheet=[(CGXSourcesSheet *)nav.topViewController retain];
    [NSNotificationCenter.defaultCenter addObserver:current selector:@selector(iconsLoaded:) name:CGXChatFaviconDidLoadNotification object:nil];
    [CGXTheme presentFormSheet:nav fromViewController:host animated:YES completion:nil];
}

// "Text size": the kit slider over a live sample answer.
@interface CGXChatTextSizeController : UIViewController { CGXTextSizeSlider *_slider; CGXAnswerCardView *_sample; @public CGXAPICore *_core; }
@end
@implementation CGXChatTextSizeController
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:UIScreen.mainScreen.applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme contentBackgroundColor];
    _sample = [[CGXAnswerCardView alloc] initWithFrame:CGRectZero];
    _sample.textMode = CGXAnswerTextMarkdown;
    _sample.copyMenuEnabled = NO;
    _sample.text = CGXL(@"This is how answers look. **Bold**, lists and code follow the same size.");
    [v addSubview:_sample];
    _slider = [[CGXTextSizeSlider alloc] initWithFrame:CGRectZero];
    _slider.showsStepName = YES;
    _slider.value = [CGXTheme textSize];
    _slider.accessibilityIdentifier = @"chat.settings.text_size.slider";
    [_slider addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    [v addSubview:_slider];
    self.view = v;
    self.title = CGXL(@"Text size");
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, y = 16;
    CGFloat sh = [_slider heightForWidth:w - 40];
    _slider.frame = CGRectMake(20, y, w - 40, sh); y += sh + 18;
    CGFloat ch = [_sample heightForWidth:w];
    _sample.frame = CGRectMake(0, y, w, ch);
}
- (void)changed {
    int size = (int)_slider.value;
    if (!_core || !CGXChatSupportsFeature(_core, CGXChatFeatureLargeText)) { CGXChatSetTextSize(size); [self.view setNeedsLayout]; return; }
    // content.scale validates the scale DTO (0.75…3); the kit size follows the returned value.
    [_core perform:@"content.scale" parameters:@{@"scale": @(CGXMessageScaleForTextSize(size))} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (e || ![r[@"scale"] isKindOfClass:[NSNumber class]]) { _slider.value = [CGXTheme textSize]; return; }
        CGXChatSetTextSize(CGXMessageTextSizeForScale([r[@"scale"] doubleValue]));
        [self.view setNeedsLayout];
    }];
}
- (void)dealloc { [_slider release]; [_sample release]; [_core release]; [super dealloc]; }
@end

UIViewController *CGXChatCreateTextSizeController(void) { return [[[CGXChatTextSizeController alloc] init] autorelease]; }
UIViewController *CGXChatCreateTextSizeControllerWithCore(CGXAPICore *core) { CGXChatTextSizeController *c = [[[CGXChatTextSizeController alloc] init] autorelease]; c->_core = [core retain]; return c; }

void CGXChatSignIn(id<CGXChatUIHost> host, CGXAPICore *core, UIView *view) {
    // Every sign-in method (e-mail and password, Google, Apple, phone, codes, password reset,
    // sign-up) is offered by the same ChatGPT page, so the app opens it directly.
    (void)core; (void)view;
    [host chatSignIn];
}

#pragma mark - Choice

@interface CGXChatChoiceController () { NSArray *_options; NSUInteger _selected; NSString *_footer; void (^_choose)(NSUInteger); }
@end
@implementation CGXChatChoiceController
- (id)initWithTitle:(NSString *)title options:(NSArray *)options selected:(NSUInteger)selected footer:(NSString *)footer choose:(void (^)(NSUInteger))choose {
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) { self.title = title; _options = [options copy]; _selected = selected; _footer = [footer copy]; _choose = [choose copy]; }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; [CGXTheme styleGroupedTableView:self.tableView]; self.tableView.accessibilityIdentifier = @"chat.settings.choice"; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { (void)t; (void)s; return (NSInteger)_options.count; }
- (UIView *)tableView:(UITableView *)t viewForFooterInSection:(NSInteger)s {
    (void)s;
    if (!_footer.length) return nil;
    CGFloat w = t.bounds.size.width, h = CGXMeasureText(_footer, [UIFont systemFontOfSize:14], w - 40).height;
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h + 16)] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(20, 6, w - 40, h)] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.font = [UIFont systemFontOfSize:14]; l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [CGXTheme noteTextColor]; l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset];
    CGXLabelSetText(l, _footer);
    [v addSubview:l];
    return v;
}
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s { (void)s; return _footer.length ? CGXMeasureText(_footer, [UIFont systemFontOfSize:14], t.bounds.size.width - 40).height + 16 : 1; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"choice"];
    if (!c) c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"choice"] autorelease];
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:p.row count:(NSInteger)_options.count]];
    c.textLabel.text = [_options objectAtIndex:(NSUInteger)p.row];
    BOOL on = (NSUInteger)p.row == _selected;
    c.accessoryView = on ? [CGXTheme checkmarkAccessoryView] : nil;
    c.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    _selected = (NSUInteger)p.row;
    if (_choose) _choose(_selected);
    [CGXTheme styleGroupedTableView:t];
    if (self.navigationController) [CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[CGXTheme defaultBarVariant]];
    [t reloadData];
}
- (void)dealloc { [_options release]; [_footer release]; [_choose release]; [super dealloc]; }
@end

#pragma mark - Editor

@interface CGXChatTextEditorController () <UITextViewDelegate> { NSString *_text, *_edited; void (^_completion)(NSString *); UITextView *_tv; CGFloat _keyboard; NSRange _selection; }
@end

// iOS 6.1.4 (physical QA80/QA81): this attributed (WebKit) text view reads an empty last paragraph back
// with one extra "\n" (Select All + Backspace read "\n"; one Return at the end of a 167-character draft
// read ORIGINAL+"\n\n"), and an assigned "\n" only ends a paragraph. The editor keeps the intended text:
// the original, then every edit UIKit reports applied to it; Done returns it through the kit's
// CGXTextViewIntendedText (CGXComposerView.h), and a draft whose last paragraph is empty opens with
// CGXTextViewStoredText. Nothing is trimmed or normalised. (tests/chat-keyboard/editor.m)

@implementation CGXChatTextEditorController
- (NSRange)selection {
    if (!_tv) return _selection;
    NSUInteger n = [CGXTextViewIntendedText(_tv.text, _edited) length]; NSRange r = _tv.selectedRange; // never past the intended text
    if (r.location == NSNotFound || r.location > n) return NSMakeRange(n, 0);
    if (NSMaxRange(r) > n) r.length = n - r.location;
    return r;
}
- (void)setSelection:(NSRange)r { _selection = r; if (_tv && r.location != NSNotFound && NSMaxRange(r) <= _tv.text.length) _tv.selectedRange = r; }
- (id)initWithTitle:(NSString *)title text:(NSString *)text completion:(void (^)(NSString *))completion {
    if ((self = [super init])) {
        self.title = title;
        _text = [text copy];
        _completion = [completion copy]; _selection = NSMakeRange(text.length, 0);
        _edited = [(text ? text : @"") copy]; // intended text: the original until UIKit reports an edit
    }
    return self;
}
- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:UIScreen.mainScreen.applicationFrame] autorelease];
    v.backgroundColor = [CGXTheme paperBackgroundColor];
    _tv = [[UITextView alloc] initWithFrame:v.bounds];
    _tv.backgroundColor = [CGXTheme paperBackgroundColor];
    _tv.keyboardAppearance = [CGXTheme isDark] ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _tv.font = CGXTextViewFont([UIFont systemFontOfSize:17]);
    _tv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    // iOS 6 -setText: turns line breaks into spaces; the attributed setter keeps them.
    // An empty draft takes the plain setter: no line breaks to keep, and no attributed empty paragraph.
    if (_text.length) _tv.attributedText = [[[NSAttributedString alloc] initWithString:CGXTextViewStoredText(_text) attributes:CGXTextViewAttributes(_tv.font, [CGXTheme inkColor])] autorelease];
    else { _tv.text = @""; _tv.textColor = [CGXTheme inkColor]; }
    _tv.delegate = self;
    _tv.accessibilityIdentifier = @"chat.composer.expanded";
    [v addSubview:_tv];
    self.view = v;
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXL(@"Cancel") style:UIBarButtonItemStyleBordered target:self action:@selector(cancel)] autorelease];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXL(@"Done") style:UIBarButtonItemStyleDone target:self action:@selector(done)] autorelease];
}
- (BOOL)shouldAutorotate { return YES; }
- (NSUInteger)supportedInterfaceOrientations { return CGXIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait; }
- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[CGXTheme defaultBarVariant]]; }
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [_tv becomeFirstResponder]; if (_selection.location != NSNotFound && NSMaxRange(_selection) <= _tv.text.length) _tv.selectedRange = _selection; }
- (void)keyboard:(NSNotification *)n {
    NSValue *v = [n.userInfo objectForKey:UIKeyboardFrameEndUserInfoKey];
    if (!v) return;
    CGRect overlap = CGRectIntersection(self.view.bounds, [self.view convertRect:v.CGRectValue fromView:nil]);
    _keyboard = CGRectIsNull(overlap) ? 0 : overlap.size.height;
    _tv.frame = CGRectMake(0, 0, self.view.bounds.size.width, self.view.bounds.size.height - _keyboard);
}
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    NSString *edited = CGXTextViewEditedText(textView.text, _edited, range, text);
    [_edited release]; _edited = [edited copy];
    return YES;
}
- (void)finish:(NSString *)text {
    void (^c)(NSString *) = [[_completion copy] autorelease];
    [_completion release]; _completion = nil;
    _selection = self.selection; [_tv resignFirstResponder];
    [self dismissViewControllerAnimated:YES completion:nil];
    if (c) c(text);
}
- (void)cancel { [self finish:nil]; }
- (void)done { [self finish:CGXTextViewIntendedText(_tv.text, _edited)]; }
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; _tv.delegate = nil; [_text release]; [_edited release]; [_completion release]; [_tv release]; [super dealloc]; }
@end
