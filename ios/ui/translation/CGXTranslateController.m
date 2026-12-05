#import "../common/CGXOperationAccess.h"
#import "../common/CGXChatModelDelegate.h"
#import "CGXTranslation.h"
#import "CGXTranslateController.h"
#import "../../chat/CGXChatScreens.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"
#import "../messages/CGXMessagePresentation.h"
#import "CGXHUD.h"
#import "CGXTheme.h"

static NSArray *CGXTranslationLanguages(void) {
    return @[@{@"name": @"English", @"title": CGXL(@"English")}, @{@"name": @"Russian", @"title": CGXL(@"Russian")},
             @{@"name": @"Ukrainian", @"title": CGXL(@"Ukrainian")}, @{@"name": @"German", @"title": CGXL(@"German")},
             @{@"name": @"French", @"title": CGXL(@"French")}, @{@"name": @"Spanish", @"title": CGXL(@"Spanish")},
             @{@"name": @"Italian", @"title": CGXL(@"Italian")}, @{@"name": @"Portuguese", @"title": CGXL(@"Portuguese")},
             @{@"name": @"Turkish", @"title": CGXL(@"Turkish")}, @{@"name": @"Chinese", @"title": CGXL(@"Chinese")},
             @{@"name": @"Japanese", @"title": CGXL(@"Japanese")}, @{@"name": @"Korean", @"title": CGXL(@"Korean")}];
}
static NSString *CGXDefaultTranslationTargetLanguage(void) {
    NSString *first = [[NSBundle mainBundle] preferredLocalizations].count ? [[NSBundle mainBundle] preferredLocalizations][0] : @"en";
    return [first hasPrefix:@"ru"] ? @"Russian" : @"English";
}
static NSString *CGXTranslationLanguageTitle(NSString *name) { for (NSDictionary *l in CGXTranslationLanguages()) if ([l[@"name"] isEqual:name]) return l[@"title"]; return name; }

// Local translation: system language catalogue (translation.languages), the chosen pair
// (translation.configure / swapLanguages use ISO codes; translation.translate uses English names),
// and copy/share payloads (translation.copy / translation.share).
static NSString *CGXEnglishLanguageName(NSString *code) { return [[[[NSLocale alloc] initWithLocaleIdentifier:@"en"] autorelease] displayNameForKey:NSLocaleLanguageCode value:code]; }
@interface CGXTranslateController () <CGXTranslateViewControllerDelegate, CGXChatModelDelegate> { CGXAPICore *_core; CGXTranslation *_translation; NSString *_source, *_target; NSArray *_catalog; NSDictionary *_titles; }
@end
@implementation CGXTranslateController
@synthesize translation = _translation;
- (id)initWithCore:(CGXAPICore *)core text:(NSString *)text {
    if ((self = [super init])) {
        _core = [core retain]; _translation = [[CGXTranslation alloc] initWithCore:core]; _translation.delegate = self;
        _target = [CGXDefaultTranslationTargetLanguage() copy];
        self.delegate = self; self.sourceText = text ?: @"";
        self.languagesEditable = YES; self.shareAvailable = YES;
        self.title = CGXL(@"Translation");
        [self renderLanguages];
    }
    return self;
}
- (NSString *)titleFor:(NSString *)name { return _titles[name] ?: CGXTranslationLanguageTitle(name); }
- (void)renderLanguages { self.sourceLanguage = _source ? [self titleFor:_source] : CGXL(@"Detect language"); self.targetLanguage = [self titleFor:_target]; }
- (BOOL)usesCatalog { return CGXCanPerformOperation(_core, @"translation.languages") && CGXCanPerformOperation(_core, @"translation.configure"); }
// translation.configure / swapLanguages result {sourceLanguage: code|auto, targetLanguage: code} → the pair shown and sent.
- (void)applyPair:(NSDictionary *)r {
    NSString *src = r[@"sourceLanguage"], *dst = r[@"targetLanguage"]; NSString *dstName = [dst isKindOfClass:NSString.class] ? CGXEnglishLanguageName(dst) : nil;
    if (!dstName) return;
    NSMutableDictionary *t = [[_titles mutableCopy] autorelease] ?: [NSMutableDictionary dictionary];
    for (NSDictionary *l in _catalog) { NSString *n = CGXEnglishLanguageName(l[@"code"]); if (n && ([l[@"code"] isEqual:src] || [l[@"code"] isEqual:dst])) t[n] = l[@"name"]; }
    [_titles release]; _titles = [t copy];
    [_source release]; _source = [src isEqual:@"auto"] ? nil : [CGXEnglishLanguageName(src) copy]; [_target release]; _target = [dstName copy];
    [self renderLanguages];
}
- (NSString *)codeFor:(NSString *)name { for (NSDictionary *l in _catalog) if ([CGXEnglishLanguageName(l[@"code"]) isEqual:name]) return l[@"code"]; return nil; }
- (void)viewDidLoad { [super viewDidLoad]; self.view.accessibilityIdentifier = @"chat.translate"; }
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) [_translation cancel];
}
- (void)translate:(CGXTranslateViewController *)c translateText:(NSString *)text {
    (void)c; self.sourceText = text;
    if ([_translation translate:text from:_source to:_target] || _translation.busy) return;
    NSString *why = _translation.refusal;
    self.errorText = [why isEqual:@"not_repeated"] ? CGXL(@"This exact translation may already have run, so it is not sent again. Change the text or the language.")
        : [why isEqual:@"restricted"] ? CGXChatErrorText(CGXAPIError(@"service_challenge", @"none")) : CGXL(@"Enter up to 16,000 characters to translate.");
}
- (void)chatModelDidChange:(id)model {
    (void)model;
    self.busy = _translation.busy;
    self.resultText = _translation.result;
    if (_translation.busy || _translation.result) self.errorText = nil;
    else if ([_translation.issue isEqual:@"cancelled"]) self.errorText = CGXL(@"The translation was interrupted. It is not repeated automatically.");
    else if (_translation.issue) self.errorText = [CGXChatErrorText(CGXAPIError(_translation.issue, _translation.uncertain ? @"possible" : @"none")) stringByAppendingString:_translation.uncertain ? CGXL(@" It is not repeated automatically.") : @""];
    if (_translation.result) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, CGXL(@"Translation ready"));
}
- (void)chooseLanguage:(BOOL)source {
    if ([self usesCatalog]) { [self chooseFromCatalog:source]; return; }
    NSArray *langs = CGXTranslationLanguages(); NSMutableArray *titles = [NSMutableArray array]; NSUInteger selected = 0, n = 0;
    if (source) { [titles addObject:CGXL(@"Detect language")]; n = 1; }
    for (NSDictionary *l in langs) { [titles addObject:l[@"title"]]; if ([l[@"name"] isEqual:source ? _source : _target]) selected = n; n++; }
    CGXChatChoiceController *c = [[[CGXChatChoiceController alloc] initWithTitle:(source ? CGXL(@"Source language") : CGXL(@"Target language")) options:titles selected:selected footer:nil choose:^(NSUInteger i) {
        NSString *name = source && i == 0 ? nil : langs[i - (source ? 1 : 0)][@"name"];
        if (source) { [_source release]; _source = [name copy]; } else if (name) { [_target release]; _target = [name copy]; }
        [self renderLanguages];
    }] autorelease];
    [self.navigationController pushViewController:c animated:YES];
}
- (void)chooseFromCatalog:(BOOL)source {
    if (!_catalog) {
        [_core perform:@"translation.languages" parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) {
            if (e || ![r[@"items"] isKindOfClass:NSArray.class] || ![r[@"items"] count]) { [CGXHUD showText:e ? CGXOperationErrorText(e) : CGXL(@"No languages available.") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6]; return; }
            [_catalog release]; _catalog = [r[@"items"] copy]; if (self.view.window) [self chooseFromCatalog:source];
        }];
        return;
    }
    NSMutableArray *titles = [NSMutableArray array]; NSUInteger selected = 0, n = 0; NSString *current = source ? [self codeFor:_source] : [self codeFor:_target];
    if (source) { [titles addObject:CGXL(@"Detect language")]; n = 1; }
    for (NSDictionary *l in _catalog) { [titles addObject:l[@"name"]]; if ([l[@"code"] isEqual:current]) selected = n; n++; }
    NSArray *catalog = [[_catalog retain] autorelease];
    CGXChatChoiceController *c = [[[CGXChatChoiceController alloc] initWithTitle:(source ? CGXL(@"Source language") : CGXL(@"Target language")) options:titles selected:selected footer:nil choose:^(NSUInteger i) {
        NSString *code = source && i == 0 ? @"auto" : catalog[i - (source ? 1 : 0)][@"code"];
        NSString *src = source ? code : ([self codeFor:_source] ?: @"auto"), *dst = source ? ([self codeFor:_target] ?: @"en") : code;
        [_core perform:@"translation.configure" parameters:@{@"sourceLanguage": src, @"targetLanguage": dst} event:nil completion:^(NSDictionary *r, NSError *e) {
            if (e) [CGXHUD showText:CGXOperationErrorText(e) kind:CGXHUDTextOnly inView:self.view.window seconds:1.6]; else [self applyPair:r]; }];
    }] autorelease];
    [self.navigationController pushViewController:c animated:YES];
}
- (void)translateDidTapSourceLanguage:(CGXTranslateViewController *)c { (void)c; [self chooseLanguage:YES]; }
- (void)translateDidTapTargetLanguage:(CGXTranslateViewController *)c { (void)c; [self chooseLanguage:NO]; }
- (void)translateDidSwapLanguages:(CGXTranslateViewController *)c {
    (void)c;
    if (!_source) { [self renderLanguages]; return; } // «Определить» cannot become a target
    if ([self usesCatalog] && CGXCanPerformOperation(_core, @"translation.swapLanguages") && [self codeFor:_source] && [self codeFor:_target]) {
        // The pair must exist in the local store first (configure), then swap returns the new pair.
        [_core perform:@"translation.configure" parameters:@{@"sourceLanguage": [self codeFor:_source], @"targetLanguage": [self codeFor:_target]} event:nil completion:^(NSDictionary *r, NSError *e) { (void)r;
            if (e) { [self renderLanguages]; return; }
            [_core perform:@"translation.swapLanguages" parameters:@{} event:nil completion:^(NSDictionary *x, NSError *f) { if (!f) [self applyPair:x]; else [self renderLanguages]; }]; }];
        return;
    }
    NSString *s = [[_source retain] autorelease]; [_source release]; _source = [_target copy]; [_target release]; _target = [s copy];
    [self renderLanguages];
}
- (void)translate:(CGXTranslateViewController *)c copyResult:(NSString *)text {
    (void)c; UIView *host = self.view.window;
    if (CGXCanPerformOperation(_core, @"translation.copy") && text.length) { // G: the exact Unicode text; the pasteboard write stays this explicit UIKit action
        [_core perform:@"translation.copy" parameters:@{@"text": text} event:nil completion:^(NSDictionary *r, NSError *e) { if (e || ![r[@"text"] isKindOfClass:NSString.class]) return; [UIPasteboard generalPasteboard].string = r[@"text"]; [CGXHUD showText:CGXL(@"Copied") kind:CGXHUDDone inView:host seconds:0]; }];
        return;
    }
    NSDictionary *p = CGXMessageCopyParameters(@"translation", text ?: @""); if (!p) return;
    [_core perform:@"content.copy" parameters:p event:nil completion:^(NSDictionary *r, NSError *e) {
        if (e) return; [UIPasteboard generalPasteboard].string = r[@"text"];
        [CGXHUD showText:CGXL(@"Copied") kind:CGXHUDDone inView:host seconds:0];
    }];
}
- (void)translate:(CGXTranslateViewController *)c shareResult:(NSString *)text {
    (void)c; if (!text.length) return;
    if (CGXCanPerformOperation(_core, @"translation.share")) { // G prepares the text/plain payload; the system sheet is the real handoff
        [_core perform:@"translation.share" parameters:@{@"text": text} event:nil completion:^(NSDictionary *r, NSError *e) { if (e || ![r[@"text"] isKindOfClass:NSString.class] || !self.view.window) return;
            [CGXTheme presentActivityController:[[[UIActivityViewController alloc] initWithActivityItems:@[r[@"text"]] applicationActivities:nil] autorelease] fromViewController:self anchorView:nil]; }];
        return;
    }
    [CGXTheme presentActivityController:[[[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil] autorelease] fromViewController:self anchorView:nil];
}
- (void)dealloc { self.delegate = nil; _translation.delegate = nil; [_translation cancel]; [_translation release]; [_core release]; [_source release]; [_target release]; [_catalog release]; [_titles release]; [super dealloc]; }
@end
