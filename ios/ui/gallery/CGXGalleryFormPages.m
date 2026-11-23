// Settings form and playback pages (docs/ui-kit.md, «Settings form and playback»).
//  • CGXGalleryFormPage — CGXFormViewController: value (+ lamp, second line, disclosure, busy),
//    switch, text, long text, note, check, button and destructive button; busy state;
//    route chatgptxkit://page/Form (open=3: busy, open=4: read-only state with notes);
//    needs CGXGalleryCapAccountSettings.
//  • CGXGalleryPlaybackPage — CGXPlaybackView states, CGXClarifyPartView structured answers
//    (own answer hidden per question), CGXShareLinkSheet with «Открыть снимок» / «Удалить ссылку»,
//    CGXCodeBlockView with blockIndex and app-side copy, CGXDrawerController long press;
//    route chatgptxkit://page/Playback (old route Priority7); needs CGXGalleryCapReadAloud.
#import "CGXGalleryPages.h"
#import "CGXFormViewController.h"
#import "CGXPlaybackView.h"
#import "CGXReadAloudBar.h"
#import "CGXClarifyPartView.h"
#import "CGXShareLinkSheet.h"
#import "CGXCodeBlockView.h"
#import "CGXDrawerController.h"
#import "CGXTheme.h"

@interface CGXGalleryFormPage : CGXFormViewController <CGXFormDelegate> { BOOL _readOnly; }
@end
@implementation CGXGalleryFormPage
- (id)init {
    if ((self = [super init])) { self.delegate = self; self.title = CGXKitL(@"Form"); [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(bind) name:CGXGalleryScenarioDidChangeNotification object:nil]; [self bind]; }
    return self;
}
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [[NSNotificationCenter defaultCenter] removeObserver:self]; self.delegate = nil; [super dealloc]; }
- (void)bind {
    if (!CGXGalleryHas(CGXGalleryCapAccountSettings)) { self.headerText = CGXKitL(@"Settings screens are not in this scenario."); self.sections = [NSArray array]; return; }
    self.headerText = _readOnly ? CGXKitL(@"Read only: the service values and where to change them.") : nil;
    CGXFormRow *v = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Saved memory")]; v.value = CGXKitL(@"On"); v.showsLamp = YES; v.lamp = CGXLampOK;
    CGXFormRow *two = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Plus")]; two.value = CGXKitL(@"3000 JPY"); two.subtitle = CGXKitL(@"Month: 3000 JPY · year: 30000 JPY");
    CGXFormRow *dis = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Privacy center")]; dis.value = CGXKitL(@"Safari"); dis.disclosure = YES; dis.glyph = @"shield"; dis.tile = CGXTileBlue;
    CGXFormRow *busy = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXKitL(@"Checking the file…")]; busy.busy = YES;
    CGXFormRow *sw = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXKitL(@"Use personalization")]; sw.on = YES; sw.subtitle = CGXKitL(@"Instructions apply to new chats."); sw.enabled = !_readOnly;
    CGXFormRow *text = [CGXFormRow rowWithKind:CGXFormRowText title:CGXKitL(@"Occupation")]; text.text = CGXKitL(@"Engineer"); text.maxLength = 1500; text.enabled = !_readOnly;
    CGXFormRow *longText = [CGXFormRow rowWithKind:CGXFormRowLongText title:CGXKitL(@"Instructions")]; longText.text = [NSString stringWithFormat:@"%@\n%@", CGXKitL(@"Answer in Russian."), CGXKitL(@"Short and to the point.")]; longText.enabled = !_readOnly;
    CGXFormRow *note = [CGXFormRow rowWithKind:CGXFormRowNote title:CGXKitL(@"Shown for reference. You can change this in the web version.")];
    CGXFormRow *c1 = [CGXFormRow rowWithKind:CGXFormRowCheck title:CGXKitL(@"Light")]; c1.checked = YES; CGXFormRow *c2 = [CGXFormRow rowWithKind:CGXFormRowCheck title:CGXKitL(@"Dark")];
    CGXFormRow *b = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Save instructions")]; b.enabled = !_readOnly;
    CGXFormRow *red = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXKitL(@"Clear temporary files")]; red.destructive = YES;
    CGXFormSection *s1 = [CGXFormSection sectionWithTitle:CGXKitL(@"Values") rows:[NSArray arrayWithObjects:v, two, dis, busy, nil]];
    CGXFormSection *s2 = [CGXFormSection sectionWithTitle:CGXKitL(@"Input") rows:(_readOnly ? [NSArray arrayWithObjects:sw, note, nil] : [NSArray arrayWithObjects:sw, text, longText, b, nil])]; s2.footer = CGXKitL(@"Up to 1,500 characters. The service may have its own limits.");
    CGXFormSection *s3 = [CGXFormSection sectionWithTitle:CGXKitL(@"Choice") rows:[NSArray arrayWithObjects:c1, c2, nil]];
    self.sections = [NSArray arrayWithObjects:s1, s2, s3, [CGXFormSection sectionWithTitle:nil rows:[NSArray arrayWithObject:red]], nil];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    (void)f;
    if (row.kind == CGXFormRowCheck) { for (CGXFormSection *s in self.sections) for (CGXFormRow *r in s.rows) if (r.kind == CGXFormRowCheck) r.checked = r == row; self.busy = YES; [self performSelector:@selector(done) withObject:nil afterDelay:.6]; return; }
    CGXGalleryHUD(self.view, row.title);
}
- (void)done { self.busy = NO; self.sections = self.sections; }
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row { (void)f; CGXGalleryHUD(self.view, row.on ? CGXKitL(@"On") : CGXKitL(@"Off")); }
- (void)openVariant:(NSNumber *)n { if ([n intValue] == 3) self.busy = YES; else if ([n intValue] == 4) { _readOnly = YES; [self bind]; } }
@end

@interface CGXGalleryPlaybackPage : CGXGalleryPage <CGXReadAloudBarDelegate, CGXPlaybackViewDelegate, CGXClarifyPartViewDelegate, CGXShareLinkSheetDelegate, CGXCodeBlockViewDelegate, CGXDrawerControllerDelegate> { CGXPlaybackView *_live; CGXReadAloudBar *_mini; NSTimer *_timer; }
@end
@implementation CGXGalleryPlaybackPage
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_timer invalidate]; _live.delegate = nil; [_live release]; _mini.delegate=nil; [_mini release]; [super dealloc]; }
- (void)readAloudBarDidTapPlay:(CGXReadAloudBar *)bar { bar.state=CGXPlaybackPlaying; }
- (void)readAloudBarDidTapPause:(CGXReadAloudBar *)bar { bar.state=CGXPlaybackPaused; }
- (void)readAloudBarDidTapRetry:(CGXReadAloudBar *)bar { bar.state=CGXPlaybackPlaying; }
// Close slides the strip up behind its top edge; the gallery brings it back to show the slide-in.
- (void)readAloudBarDidClose:(CGXReadAloudBar *)bar { [bar setPresented:NO animated:YES]; [self performSelector:@selector(representReadAloudBar:) withObject:bar afterDelay:1.2]; }
- (void)representReadAloudBar:(CGXReadAloudBar *)bar { [bar setPresented:YES animated:YES]; }
- (void)readAloudBar:(CGXReadAloudBar *)bar didChooseRate:(double)rate { bar.rate=rate; }
- (void)readAloudBarDidChangeHeight:(CGXReadAloudBar *)bar { (void)bar; [self relayout]; }
- (CGXPlaybackView *)player:(CGXPlaybackState)state position:(NSTimeInterval)p {
    CGXPlaybackView *v = [[[CGXPlaybackView alloc] initWithFrame:CGRectMake(0, 0, 300, 120)] autorelease]; v.title = CGXKitL(@"Note.wav"); v.state = state; v.position = p; v.duration = 90; v.delegate = self; return v;
}
- (void)build {
    [_timer invalidate]; _timer = nil;
    if (!CGXGalleryHas(CGXGalleryCapReadAloud)) { [self addNote:CGXKitL(@"These elements are not in this scenario.")]; [self addSpace:20]; return; }
    [self addCaption:CGXKitL(@"Read aloud mini player")];
    [_mini release]; _mini=[[CGXReadAloudBar alloc]initWithFrame:CGRectZero]; _mini.state=CGXPlaybackPlaying; _mini.position=12; _mini.duration=90; _mini.delegate=self; [self addView:_mini]; [self addSpace:10];
    CGXReadAloudBar *miniPaused=[[[CGXReadAloudBar alloc]initWithFrame:CGRectZero]autorelease]; miniPaused.state=CGXPlaybackPaused; miniPaused.position=31; miniPaused.duration=90; miniPaused.rate=1.5; miniPaused.delegate=self; [self addView:miniPaused]; [self addSpace:10];
    CGXReadAloudBar *miniLoading=[[[CGXReadAloudBar alloc]initWithFrame:CGRectZero]autorelease]; miniLoading.busy=YES; miniLoading.delegate=self; [self addView:miniLoading]; [self addSpace:10];
    CGXReadAloudBar *miniFailed=[[[CGXReadAloudBar alloc]initWithFrame:CGRectZero]autorelease]; miniFailed.state=CGXPlaybackFailed; miniFailed.delegate=self; [self addView:miniFailed];
    [self addCaption:CGXKitL(@"Playback (CGXPlaybackView)")];
    [_live release]; _live = [[self player:CGXPlaybackIdle position:0] retain]; [self addInsetView:_live height:[_live heightForWidth:300]];
    CGXPlaybackView *paused = [self player:CGXPlaybackPaused position:31]; paused.rate = 1.5; [self addInsetView:paused height:[paused heightForWidth:300]];
    CGXPlaybackView *failed = [self player:CGXPlaybackFailed position:0]; failed.failureText = CGXKitL(@"The file is no longer on this iPhone."); [self addInsetView:failed height:[failed heightForWidth:300]];
    [self addNote:CGXKitL(@"The app reports the state: the view never pretends to play.")];
    [self addCaption:CGXKitL(@"Clarifying questions: per-question answers")];
    CGXClarifyPartView *c = [[[CGXClarifyPartView alloc] initWithFrame:CGRectMake(0, 0, 300, 200)] autorelease];
    CGXClarifyQuestion *q1 = [CGXClarifyQuestion questionWithText:CGXKitL(@"Who is the text for?") options:[NSArray arrayWithObjects:CGXKitL(@"For me"), CGXKitL(@"For colleagues"), nil] multiple:NO]; q1.requiresAnswer = YES;
    CGXClarifyQuestion *q2 = [CGXClarifyQuestion questionWithText:CGXKitL(@"How long?") options:[NSArray arrayWithObjects:CGXKitL(@"Short"), CGXKitL(@"In detail"), nil] multiple:NO]; q2.ownAnswerHidden = YES;
    c.questions = [NSArray arrayWithObjects:q1, q2, nil]; c.delegate = self; [self addInsetView:c height:[c heightForWidth:300]];
    [self addNote:CGXKitL(@"The second question takes no own answer (allowFreeText NO).")];
    [self addCaption:CGXKitL(@"Code: the app copies it (blockIndex)")];
    CGXCodeBlockView *code = [[[CGXCodeBlockView alloc] initWithCode:@"print(\"hello\")" language:@"python"] autorelease]; code.copyEnabled = YES; code.blockIndex = 0; code.delegate = self;
    [self addInsetView:code height:[code heightForWidth:300]];
    [self addCaption:CGXKitL(@"Link and chat actions")];
    CGXButton *share = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Link created: open, delete")]; [share addTarget:self action:@selector(showShare) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:share height:44];
    CGXButton *drawer = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Drawer: press and hold a row")]; [drawer addTarget:self action:@selector(showDrawer) forControlEvents:UIControlEventTouchUpInside]; [self addInsetView:drawer height:44];
    [self addSpace:20];
}
- (void)playbackViewDidTapPlay:(CGXPlaybackView *)v { v.state = CGXPlaybackPlaying; if (v == _live && !_timer) _timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick) userInfo:nil repeats:YES]; }
- (void)tick { _live.position = MIN(_live.duration, _live.position + _live.rate); if (_live.position >= _live.duration) { _live.state = CGXPlaybackStopped; [_timer invalidate]; _timer = nil; } }
- (void)playbackViewDidTapPause:(CGXPlaybackView *)v { v.state = CGXPlaybackPaused; if (v == _live) { [_timer invalidate]; _timer = nil; } }
- (void)playbackViewDidTapStop:(CGXPlaybackView *)v { v.state = CGXPlaybackStopped; v.position = 0; if (v == _live) { [_timer invalidate]; _timer = nil; } }
- (void)playbackViewDidTapRetry:(CGXPlaybackView *)v { v.state = CGXPlaybackIdle; v.failureText = nil; }
- (void)playbackView:(CGXPlaybackView *)v didChooseRate:(double)rate { v.rate = rate; }
- (void)partViewDidChangeHeight:(CGXPartView *)p { (void)p; [self relayout]; }
- (void)clarifyPart:(CGXClarifyPartView *)part didFinishWithSelections:(NSArray *)s { (void)part; CGXGalleryAlert(CGXKitL(@"Answers"), [s description]); }
- (BOOL)codeBlockViewShouldCopy:(CGXCodeBlockView *)v { CGXGalleryHUD(self.view, [NSString stringWithFormat:CGXKitL(@"Block %ld is copied by the app"), (long)v.blockIndex]); return NO; }
- (void)showShare {
    CGXShareLinkSheet *s = [[[CGXShareLinkSheet alloc] init] autorelease]; s.chatTitle = CGXKitL(@"Conversation"); s.showsNameSwitch = NO; s.delegate = self;
    s.state = CGXShareLinkCreated; s.link = @"https://chatgpt.com/share/00000000-0000-4000-8000-000000000000"; s.openAvailable = YES; s.revokeAvailable = YES;
    [self presentViewController:[CGXShareLinkSheet navigationControllerWithSheet:s] animated:YES completion:nil];
}
- (void)shareLinkSheet:(CGXShareLinkSheet *)s createLinkIncludingName:(BOOL)n { (void)n; s.state = CGXShareLinkCreated; }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s openLink:(NSString *)l { (void)l; CGXGalleryHUD(s.view, CGXKitL(@"Open snapshot")); }
- (void)shareLinkSheet:(CGXShareLinkSheet *)s revokeLink:(NSString *)l { (void)l; s.revokeAvailable = NO; s.openAvailable = NO; CGXGalleryHUD(s.view, CGXKitL(@"Link deleted")); }
- (void)showDrawer {
    CGXDrawerController *d = [[[CGXDrawerController alloc] init] autorelease]; d.delegate = self; d.accountName = CGXKitL(@"Account");
    CGXDrawerItem *pinned = [CGXDrawerItem itemWithTitle:CGXKitL(@"Pinned chat") glyph:@"pin" style:CGXDrawerRowChat]; pinned.actionsAvailable = YES;
    CGXDrawerItem *chat = [CGXDrawerItem itemWithTitle:CGXKitL(@"Ordinary chat") glyph:nil style:CGXDrawerRowChat]; chat.actionsAvailable = YES;
    d.sections = [NSArray arrayWithObjects:[CGXDrawerSection sectionWithTitle:CGXKitL(@"Pinned") items:[NSArray arrayWithObject:pinned]], [CGXDrawerSection sectionWithTitle:CGXKitL(@"Today") items:[NSArray arrayWithObject:chat]], nil];
    [self.navigationController pushViewController:d animated:YES];
}
- (void)drawer:(CGXDrawerController *)d didLongPressItem:(CGXDrawerItem *)item { (void)d; CGXGalleryAlert(item.title, CGXKitL(@"Rename · Pin · Archive · Delete")); }
- (void)openVariant:(NSNumber *)n { if ([n intValue] == 3) [self showShare]; else if ([n intValue] == 4) [self showDrawer]; }
@end
