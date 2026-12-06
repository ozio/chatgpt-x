// Composer and dictation states (docs/ui-kit.md, «Composer and dictation states»):
// Cancel while recognising (cancelsRecognition), the caller's
// failure note (failureText), tray item taps (composerView:didTapAttachmentAtIndex:)
// with the item's VoiceOver status (CGXComposerAttachment.detail).
// Route: chatgptxkit://page/ComposerStates (old route Priority8). Dictation states need
// CGXGalleryCapDictationRecovery, the tray needs CGXGalleryCapAttachments; without both only a note shows.
#import "CGXGalleryPages.h"
#import "CGXComposerView.h"
#import "CGXTheme.h"

@interface CGXGalleryComposerStatesPage : CGXGalleryPage <CGXComposerViewDelegate> { NSMutableArray *_composers; }
@end

@implementation CGXGalleryComposerStatesPage
- (void)dealloc { for (CGXComposerView *c in _composers) c.delegate = nil; [_composers release]; [super dealloc]; }

- (CGXComposerView *)composer {
    CGXComposerView *c = [[[CGXComposerView alloc] initWithFrame:CGRectMake(0, 0, 320, 46)] autorelease];
    c.showsPlus = YES; c.showsMic = YES; c.stopAvailable = YES; c.delegate = self;
    if (!_composers) _composers = [[NSMutableArray alloc] init];
    [_composers addObject:c];
    return c;
}

- (void)build {
    for (CGXComposerView *c in _composers) c.delegate = nil;
    [_composers removeAllObjects];
    BOOL recovery = CGXGalleryHas(CGXGalleryCapDictationRecovery), attachments = CGXGalleryHas(CGXGalleryCapAttachments);
    if (!recovery && !attachments) { [self addNote:CGXKitL(@"These states are not in this scenario (dictation cancel/retry, attachments).")]; [self addSpace:20]; return; }

    if (recovery) {
        [self addCaption:CGXKitL(@"Recognizing… with “Cancel” (cancelsRecognition)")];
        CGXComposerView *recognising = [self composer];
        recognising.dictating = YES; recognising.dictationView.cancelAvailable = YES; recognising.dictationView.cancelsRecognition = YES;
        recognising.dictationView.state = CGXDictationRecognising;
        [recognising.dictationView.cancelButton addTarget:self action:@selector(cancelTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addView:recognising];
        [self addNote:CGXKitL(@"“Cancel” stops the app's recognition and deletes the recording; “Done” is hidden until the result.")];

        [self addCaption:CGXKitL(@"Failure with the caller's explanation (failureText)")];
        CGXComposerView *unknown = [self composer];
        unknown.dictating = YES; unknown.dictationView.cancelAvailable = YES; unknown.dictationView.state = CGXDictationFailed;
        unknown.dictationView.failureText = CGXKitL(@"The result is unknown. It is not retried, so the recording is not uploaded twice.");
        unknown.dictationView.doneButton.enabled = NO;
        [self addView:unknown];
        CGXComposerView *plain = [self composer];
        plain.dictating = YES; plain.dictationView.cancelAvailable = YES; plain.dictationView.state = CGXDictationFailed;
        [self addView:plain];
        [self addNote:CGXKitL(@"Without failureText: the kit's standard line and an active “Retry”.")];
    }
    if (!attachments) { [self addSpace:20]; return; }

    [self addCaption:CGXKitL(@"Tapping an attachment (didTapAttachmentAtIndex, detail)")];
    CGXComposerView *tray = [self composer];
    CGXComposerAttachment *ready = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Report.pdf") glyph:@"file" image:nil];
    ready.detail = CGXKitL(@"Ready to send · 820 KB");
    CGXComposerAttachment *uploading = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Photo.jpg") glyph:@"photo" image:nil];
    uploading.progress = .4; uploading.detail = CGXKitL(@"Uploading · 40%");
    CGXComposerAttachment *unknownUpload = [CGXComposerAttachment attachmentWithTitle:CGXKitL(@"Scan.png") glyph:@"photo" image:nil];
    unknownUpload.failed = YES; unknownUpload.detail = CGXKitL(@"The upload result is unknown. It is not retried automatically.");
    tray.attachments = [NSArray arrayWithObjects:ready, uploading, unknownUpload, nil];
    tray.trayNote = CGXKitL(@"Tap a file for its status, retry or replace. ✕ removes the file from the message.");
    tray.text = CGXKitL(@"What is in these files?");
    [self addView:tray];
    [self addSpace:20];
}

- (void)cancelTapped:(UIButton *)b { CGXGalleryHUD(b, CGXKitL(@"Recognition cancelled, recording deleted")); }
- (void)composerView:(CGXComposerView *)view didTapAttachmentAtIndex:(NSUInteger)index {
    CGXComposerAttachment *a = index < view.attachments.count ? [view.attachments objectAtIndex:index] : nil;
    CGXGalleryAlert(a.title ? a.title : @"", a.detail ? a.detail : @"");
}
- (void)composerView:(CGXComposerView *)view didRemoveAttachmentAtIndex:(NSUInteger)index {
    NSMutableArray *a = [[view.attachments mutableCopy] autorelease];
    if (index < a.count) [a removeObjectAtIndex:index];
    view.attachments = a;
}
- (void)composerView:(CGXComposerView *)view didChangeHeight:(CGFloat)height { (void)view; (void)height; if (self.isViewLoaded) [self relayout]; }
@end

// CGXChecklistViewController (model picker: family / mode / thinking effort). Taps
// simulate the app: the list turns busy, then the check moves. Route:
// chatgptxkit://page/Checklist (needs CGXGalleryCapModelPicker); open=3 holds the busy state, open=4 shows a
// flat one-section list without headers.
#import "CGXChecklistViewController.h"

@interface CGXGalleryChecklistPage : CGXChecklistViewController <CGXChecklistDelegate> { NSUInteger _family, _mode, _effort; BOOL _isDefault, _flat; }
@end

@implementation CGXGalleryChecklistPage
- (id)init {
    if ((self = [super init])) {
        self.delegate = self; _isDefault = YES; _effort = 0;
        self.busyAccessibilityLabel = CGXKitL(@"Choosing…");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(scenarioChanged:) name:CGXGalleryScenarioDidChangeNotification object:nil];
        [self bind];
    }
    return self;
}
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [[NSNotificationCenter defaultCenter] removeObserver:self]; self.delegate = nil; [super dealloc]; }
- (void)scenarioChanged:(NSNotification *)n { (void)n; [self bind]; }
- (NSArray *)families { return [NSArray arrayWithObjects:CGXKitL(@"Family A"), CGXKitL(@"Family B"), nil]; }
- (NSArray *)modes { return [NSArray arrayWithObjects:CGXKitL(@"Instant"), CGXKitL(@"Thinking"), CGXKitL(@"Pro"), nil]; }
- (NSArray *)efforts { return [NSArray arrayWithObjects:CGXKitL(@"Medium"), CGXKitL(@"High"), CGXKitL(@"Extra High"), nil]; }
- (CGXChecklistSection *)section:(NSString *)title titles:(NSArray *)titles checked:(NSInteger)checked {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < titles.count; i++) [rows addObject:[CGXChecklistRow rowWithTitle:[titles objectAtIndex:i] detail:nil checked:(NSInteger)i == checked]];
    return [CGXChecklistSection sectionWithTitle:title rows:rows];
}
- (void)bind {
    if (!CGXGalleryHas(CGXGalleryCapModelPicker)) {
        // An empty section carries the footer: the checklist shows footer text under its last section.
        self.sections = [NSArray arrayWithObject:[CGXChecklistSection sectionWithTitle:nil rows:[NSArray array]]];
        self.footerText = CGXKitL(@"Model choice is not in this scenario.");
        return;
    }
    self.footerText = CGXKitL(@"“Default” uses the account’s default model and the service’s default thinking effort.");
    if (_flat) { self.sections = [NSArray arrayWithObject:[self section:nil titles:[self families] checked:(NSInteger)_family]]; return; }
    NSMutableArray *s = [NSMutableArray array];
    NSString *def = [NSString stringWithFormat:@"%@ · %@", [[self families] objectAtIndex:0], [[self modes] objectAtIndex:0]];
    [s addObject:[CGXChecklistSection sectionWithTitle:nil rows:[NSArray arrayWithObject:[CGXChecklistRow rowWithTitle:CGXKitL(@"Default") detail:def checked:_isDefault]]]];
    [s addObject:[self section:CGXKitL(@"Model family") titles:[self families] checked:_isDefault ? -1 : (NSInteger)_family]];
    [s addObject:[self section:CGXKitL(@"Mode") titles:[self modes] checked:_isDefault ? -1 : (NSInteger)_mode]];
    if (!_isDefault && _mode == 1) {
        CGXChecklistSection *e = [self section:CGXKitL(@"Thinking effort") titles:[[NSArray arrayWithObject:CGXKitL(@"Default")] arrayByAddingObjectsFromArray:[self efforts]] checked:(NSInteger)_effort];
        [(CGXChecklistRow *)[e.rows objectAtIndex:0] setDetail:[[self efforts] objectAtIndex:0]];
        [s addObject:e];
    }
    self.sections = s;
}
- (void)checklist:(CGXChecklistViewController *)list didSelectRow:(NSUInteger)row inSection:(NSUInteger)section {
    (void)list;
    if (_flat) { _family = row; [self bind]; return; }
    if (section == 0) _isDefault = YES;
    else if (section == 1) { _isDefault = NO; _family = row; }
    else if (section == 2) { _isDefault = NO; if (row != _mode) _effort = 0; _mode = row; } // another mode: effort back to its default
    else _effort = row;
    self.busy = YES; // the app's models.select runs; the check moves when it is confirmed
    [self performSelector:@selector(applied) withObject:nil afterDelay:.8];
}
- (void)applied { self.busy = NO; [self bind]; }
- (void)openVariant:(NSNumber *)variant {
    if ([variant intValue] == 3) { _isDefault = NO; _mode = 1; _effort = 2; [self bind]; self.busy = YES; }
    else if ([variant intValue] == 4) { _flat = YES; [self bind]; }
}
@end
