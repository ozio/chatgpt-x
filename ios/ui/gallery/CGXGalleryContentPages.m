// Gallery pages for the second component batch: Markdown, rich parts, empty chat, HUD/progress.
#import "CGXGalleryPages.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXButton.h"
#import "CGXHUD.h"
#import "CGXProgressView.h"
#import "CGXAnswerCardView.h"
#import "CGXMarkdownView.h"
#import "CGXPartPlaceholderView.h"
#import "CGXImagePartView.h"
#import "CGXImageViewerController.h"
#import "CGXChartPartView.h"
#import "CGXTaskPartView.h"
#import "CGXMailPartView.h"
#import "CGXClarifyPartView.h"
#import "CGXFilePartView.h"
#import "CGXEmptyChatView.h"

static NSString *kMarkdownSample(void) {
    return CGXKitL(@"## Saturday plan\nMorning — **Kremlin** and *Kul Sharif* Mosque, afternoon — Bauman Street. Details at [kazan.travel](https://kazan.travel).\n\n### What to bring\n- comfortable shoes\n- `power bank` 10,000 mAh\n- umbrella: rain is forecast\n\n1. Kremlin — 2 h\n2. Lunch in the Old Quarter\n3. Kazanka embankment\n\n> Mosque entry is free, but a headscarf is required.\n\n| Place | Time | Price |\n|---|---|---|\n| Kremlin | 2 h | 0 ₽ |\n| Chak-Chak Museum | 1 h | 500 ₽ |\n\n```python\n# trip budget\ncosts = [500, 1200, 800]\nprint(\"Total:\", sum(costs))\n```\nHave a nice trip!");
}

static CGXAnswerCardView *CGXCard(NSString *text) {
    CGXAnswerCardView *c = [[[CGXAnswerCardView alloc] initWithFrame:CGRectMake(0, 0, 320, 100)] autorelease];
    c.text = text;
    c.textMode = CGXGalleryHas(CGXGalleryCapMarkdown) ? CGXAnswerTextMarkdown : CGXAnswerTextPlain;
    c.copyCodeEnabled = CGXGalleryHas(CGXGalleryCapCopyCode);
    c.copyMenuEnabled = CGXGalleryHas(CGXGalleryCapHoldMenu);
    return c;
}

#pragma mark - Markdown

@interface CGXGalleryMarkdownPage () <CGXCodeBlockViewDelegate, CGXAnswerCardViewDelegate> { NSTimer *_stream; CGXAnswerCardView *_streaming; NSUInteger _shown; }
@end

@implementation CGXGalleryMarkdownPage
- (void)dealloc { [_stream invalidate]; [_streaming release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_stream invalidate]; _stream = nil; }

- (void)build {
    BOOL rich = CGXGalleryHas(CGXGalleryCapMarkdown);
    [self addCaption:rich ? CGXKitL(@"Markdown") : CGXKitL(@"Plain text without markup")];
    CGXAnswerCardView *c = CGXCard(kMarkdownSample());
    c.codeDelegate = self;
    c.delegate = self; // links: tap a paragraph with a link
    [self addView:c];
    [self addNote:rich ? (CGXGalleryHas(CGXGalleryCapCopyCode) ? CGXKitL(@"Headings, lists, quote, table, links, and code with “Copy”.") : CGXKitL(@"Headings, lists, quote, table, links, and code. “Copy” on code is not in this scenario."))
                       : CGXKitL(@"Without Markdown, formatting symbols are stripped and text reads as plain.")];
    // Escaped punctuation (as answers come back from history): plain characters outside code; code keeps "\\".
    [self addCaption:CGXKitL(@"Escaped punctuation")];
    CGXAnswerCardView *escaped = CGXCard(@"Dessert (tiramisu)\\. Polite forms (desu\\, masu\\)\\. Stars \\*not italic\\*, path C:\\\\temp, code `a\\.b`.\n\n```python\nre.sub(r\"\\.\", \"\", s)\n```");
    escaped.codeDelegate = self; [self addView:escaped];
    [self addNote:CGXKitL(@"Should read: (tiramisu). (desu, masu). *not italic*, C:\\temp; code keeps its backslash.")];
    [self addCaption:CGXKitL(@"Stream with cursor")];
    [_streaming release];
    _streaming = [CGXCard(@"") retain];
    _streaming.state = CGXAnswerStreaming;
    _streaming.codeDelegate = self;
    [self addView:_streaming];
    _shown = 0;
    [_stream invalidate];
    _stream = [NSTimer scheduledTimerWithTimeInterval:.15 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (void)tick {
    NSArray *lines = [kMarkdownSample() componentsSeparatedByString:@"\n"];
    NSUInteger n = MIN(lines.count, 6);
    if (_shown >= n * 6 + 12) _shown = 0;
    _shown++;
    NSUInteger full = MIN(_shown / 6, n);
    NSString *t = [[lines subarrayWithRange:NSMakeRange(0, full)] componentsJoinedByString:@"\n"];
    if (full < n) {
        NSString *next = [lines objectAtIndex:full];
        NSUInteger part = next.length * (_shown % 6) / 6;
        t = [t stringByAppendingFormat:@"%@%@", (full ? @"\n" : @""), [next substringToIndex:part]];
    }
    CGFloat before = [_streaming heightForWidth:320];
    _streaming.text = t;
    if ([_streaming heightForWidth:320] != before) [self relayout];
}

- (void)codeBlockViewDidCopy:(CGXCodeBlockView *)view { CGXGalleryHUD(self.view, CGXKitL(@"Code copied")); }
- (void)answerCard:(CGXAnswerCardView *)card didSelectLinkURL:(NSURL *)url title:(NSString *)title { CGXGalleryAlert(title, url.absoluteString); }
@end

#pragma mark - Rich parts

// A made-up picture for the image parts: a sunset over hills and a lake.
static UIImage *CGXGallerySunset(void) {
    static UIImage *picture;
    if (picture) return picture;
    CGSize size = CGSizeMake(320, 240);
    UIGraphicsBeginImageContextWithOptions(size, YES, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, 320, 150), [NSArray arrayWithObjects:CGXHex(0x3b3f78), CGXHex(0xc4627a), CGXHex(0xf4a85e), CGXHex(0xfbe0a0), nil], nil);
    [CGXHex(0xfff1c4) setFill]; CGContextFillEllipseInRect(ctx, CGRectMake(190, 92, 64, 64));
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 150, 320, 90), [NSArray arrayWithObjects:CGXHex(0xe4a070), CGXHex(0x5a4a7a), nil], nil);
    [CGXHexA(0xfff1c4, .5) setFill]; for (int i = 0; i < 6; i++) CGContextFillRect(ctx, CGRectMake(204 + (i % 2) * 6, 158 + i * 10, 36 - i * 5, 2));
    CGPoint far[] = { {0, 150}, {0, 118}, {60, 96}, {120, 122}, {170, 104}, {230, 136}, {320, 112}, {320, 150} };
    CGContextAddLines(ctx, far, 8); [CGXHex(0x4b3d63) setFill]; CGContextFillPath(ctx);
    CGPoint near[] = { {0, 150}, {0, 136}, {90, 126}, {150, 146}, {150, 150} };
    CGContextAddLines(ctx, near, 5); [CGXHex(0x2c2840) setFill]; CGContextFillPath(ctx);
    picture = [UIGraphicsGetImageFromCurrentImageContext() retain];
    UIGraphicsEndImageContext();
    return picture;
}

@interface CGXGalleryPartsPage () <CGXClarifyPartViewDelegate> {
    NSTimer *_timer; CGXImagePartView *_making, *_offer; CGXTaskPartView *_research; CGXFilePartView *_file; int _tick;
}
@end

@implementation CGXGalleryPartsPage
- (void)dealloc { [NSObject cancelPreviousPerformRequestsWithTarget:self]; [_timer invalidate]; [_making release]; [_offer release]; [_research release]; [_file release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_timer invalidate]; _timer = nil; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(previewLoaded) object:nil]; }

- (void)addPart:(UIView *)part caption:(NSString *)caption text:(NSString *)text {
    [self addCaption:caption];
    CGXAnswerCardView *c = CGXCard(text);
    if ([part isKindOfClass:[CGXPartView class]]) ((CGXPartView *)part).delegate = (id)self;
    c.partViews = [NSArray arrayWithObject:part];
    [self addView:c];
}

- (UIView *)placeholder:(NSString *)glyph tile:(CGXTileColor)tile title:(NSString *)title {
    return [[[CGXPartPlaceholderView alloc] initWithGlyph:glyph tile:tile title:title text:nil] autorelease];
}

- (void)build {
    BOOL rich = CGXGalleryHas(CGXGalleryCapRichParts), files = CGXGalleryHas(CGXGalleryCapFileDownloads);
    BOOL pdf = CGXGalleryHas(CGXGalleryCapPDFExport), send = CGXGalleryHas(CGXGalleryCapMailSend);
    [_timer invalidate]; _timer = nil; _tick = 0;
    [_making release]; _making = nil; [_offer release]; _offer = nil; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(previewLoaded) object:nil]; [_research release]; _research = nil; [_file release]; _file = nil;

    // image: rich parts (save/share); opening the viewer comes with image tools
    if (rich) {
        CGXImagePartView *img = [[[CGXImagePartView alloc] init] autorelease];
        img.actionsEnabled = YES;
        [img.saveButton addTarget:self action:@selector(saved) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:img caption:CGXKitL(@"Image") text:CGXKitL(@"Here is the image based on your description:")];
        _making = [[CGXImagePartView alloc] init];
        _making.image = CGXGallerySunset();
        _making.making = YES;
        [self addPart:_making caption:CGXKitL(@"Creating: develops like an instant photo, then the shutter opens") text:nil];
        // Tap-to-show preview: the app downloads only after a tap; the view shows its state.
        _offer = [[CGXImagePartView alloc] init];
        _offer.actionsEnabled = YES; _offer.previewState = CGXImagePreviewOffer;
        [_offer.artButton addTarget:self action:@selector(previewTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:_offer caption:CGXKitL(@"Preview: tap → download → shown") text:CGXKitL(@"Image from chat history:")];
        CGXImagePreviewState states[] = { CGXImagePreviewShown, CGXImagePreviewFailed, CGXImagePreviewUnknown, CGXImagePreviewUnavailable };
        NSString *captions[] = { CGXKitL(@"Shown (real image)"), CGXKitL(@"Failed — tap retries"), CGXKitL(@"Result unknown — no retry"), CGXKitL(@"Preview unavailable") };
        for (int i = 0; i < 4; i++) {
            CGXImagePartView *p = [[[CGXImagePartView alloc] init] autorelease];
            p.actionsEnabled = YES; p.previewState = states[i];
            if (states[i] == CGXImagePreviewShown) { p.image = [CGXTheme appIconImage:57]; p.viewerAvailable = CGXGalleryHas(CGXGalleryCapImageTools); [p.artButton addTarget:self action:@selector(openShownImage:) forControlEvents:UIControlEventTouchUpInside]; }
            if (states[i] == CGXImagePreviewFailed) [p.artButton addTarget:self action:@selector(previewTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self addPart:p caption:captions[i] text:nil];
        }
    } else [self addPart:[self placeholder:@"photo" tile:CGXTilePurple title:CGXKitL(@"Image")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"Image")] text:CGXKitL(@"Here is the image:")];

    // chart
    if (rich) {
        CGXChartPartView *ch = [[[CGXChartPartView alloc] init] autorelease];
        ch.title = CGXKitL(@"Revenue, M RUB");
        ch.values = [NSArray arrayWithObjects:[NSArray arrayWithObjects:CGXKitL(@"Jan"), [NSNumber numberWithFloat:1.2], nil], [NSArray arrayWithObjects:CGXKitL(@"Feb"), [NSNumber numberWithFloat:1.5], nil], [NSArray arrayWithObjects:CGXKitL(@"Mar"), [NSNumber numberWithFloat:1.9], nil], nil];
        ch.code = CGXKitL(@"import matplotlib.pyplot as plt\nplt.bar([\"Jan\",\"Feb\",\"Mar\"], [1.2, 1.5, 1.9])\nplt.title(\"Revenue, M RUB\")");
        ch.codeCopyEnabled = YES;
        [self addPart:ch caption:CGXKitL(@"Chart") text:CGXKitL(@"Sales are growing for the third month in a row:")];
    } else [self addPart:[self placeholder:@"chart" tile:CGXTileTeal title:CGXKitL(@"Chart")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"Chart")] text:nil];

    // research; “Save PDF” comes with PDF export
    if (rich) {
        _research = [[CGXTaskPartView alloc] initWithGlyph:@"research" tile:CGXTileOrange];
        _research.title = CGXKitL(@"Electric bike market in Russia");
        [self addPart:_research caption:CGXKitL(@"Research in progress") text:nil];
        CGXTaskPartView *done = [[[CGXTaskPartView alloc] initWithGlyph:@"research" tile:CGXTileOrange] autorelease];
        done.title = CGXKitL(@"Electric bike market in Russia");
        done.subtitle = CGXKitL(@"Done · 4 min · 33 sources · 8 pp.");
        done.rows = [NSArray arrayWithObjects:[CGXTaskRow stepWithText:CGXKitL(@"Created research plan") lamp:CGXLampOK], [CGXTaskRow stepWithText:CGXKitL(@"Found 33 sources") lamp:CGXLampOK],
                     [CGXTaskRow stepWithText:CGXKitL(@"Compared data and verified dates") lamp:CGXLampOK], [CGXTaskRow stepWithText:CGXKitL(@"Writing report") lamp:CGXLampOK], nil];
        NSMutableArray *b = [NSMutableArray arrayWithObject:[CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Open report")]];
        if (pdf) [b addObject:[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Save PDF")]];
        done.footerButtons = b;
        [self addPart:done caption:pdf ? CGXKitL(@"Done, with PDF") : CGXKitL(@"Done") text:nil];
        [self researchStep];
    } else [self addPart:[self placeholder:@"research" tile:CGXTileOrange title:CGXKitL(@"Research report")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"Research report")] text:nil];

    // app action approval
    if (rich) {
        CGXTaskPartView *ap = [[[CGXTaskPartView alloc] initWithGlyph:@"apps" tile:CGXTilePurple] autorelease];
        ap.title = CGXKitL(@"“Calendar” wants to create an event");
        ap.subtitle = CGXKitL(@"Nothing will happen without your permission");
        ap.rows = [NSArray arrayWithObjects:[CGXTaskRow paramWithKey:CGXKitL(@"What") value:CGXKitL(@"Meeting with Anna")], [CGXTaskRow paramWithKey:CGXKitL(@"When") value:CGXKitL(@"Fri, Nov 14, 15:00")], [CGXTaskRow paramWithKey:CGXKitL(@"Where") value:CGXKitL(@"Cafe “Skazka”")], nil];
        CGXButton *allow = [CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Allow")], *deny = [CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Deny")];
        [allow addTarget:self action:@selector(approve:) forControlEvents:UIControlEventTouchUpInside];
        [deny addTarget:self action:@selector(deny:) forControlEvents:UIControlEventTouchUpInside];
        ap.footerButtons = [NSArray arrayWithObjects:allow, deny, nil];
        [self addPart:ap caption:CGXKitL(@"App action") text:nil];
    } else [self addPart:[self placeholder:@"apps" tile:CGXTilePurple title:CGXKitL(@"App action")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"App action")] text:nil];

    // mail; sending is its own capability
    if (rich) {
        CGXMailPartView *m = [[[CGXMailPartView alloc] init] autorelease];
        m.to = @"landlord@example.com"; m.subject = CGXKitL(@"Faucet repair");
        m.body = CGXKitL(@"Hello!\n\nThe kitchen faucet is leaking. When would be a good time to send a plumber?\n\nThanks, Anna");
        m.sendEnabled = send;
        [self addPart:m caption:send ? CGXKitL(@"Email draft with sending") : CGXKitL(@"Email draft") text:CGXKitL(@"Here is the draft:")];
    } else [self addPart:[self placeholder:@"mail" tile:CGXTileBlue title:CGXKitL(@"Email draft")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"Email draft")] text:nil];

    // clarifying questions
    if (rich) {
        CGXClarifyPartView *q = [[[CGXClarifyPartView alloc] init] autorelease];
        q.questions = [NSArray arrayWithObjects:[CGXClarifyQuestion questionWithText:CGXKitL(@"For what budget?") options:[NSArray arrayWithObjects:CGXKitL(@"Under 50K RUB"), CGXKitL(@"50–100K RUB"), CGXKitL(@"No limit"), nil] multiple:NO],
                       [CGXClarifyQuestion questionWithText:CGXKitL(@"What matters more?") options:[NSArray arrayWithObjects:CGXKitL(@"Range"), CGXKitL(@"Weight"), CGXKitL(@"Price"), nil] multiple:YES], nil];
        [self addPart:q caption:CGXKitL(@"Clarifying questions") text:CGXKitL(@"To pick a bike, let me clarify:")];
    } else [self addPart:[self placeholder:@"sliders" tile:CGXTileGreen title:CGXKitL(@"Clarifying questions")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"Clarifying questions")] text:nil];

    // file download and expiry
    if (files) {
        _file = [[CGXFilePartView alloc] init];
        _file.fileName = CGXKitL(@"Trip budget.xlsx"); _file.detail = CGXKitL(@"820 KB");
        [_file.actionButton addTarget:self action:@selector(fileTap) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:_file caption:CGXKitL(@"File: Download → progress → Open") text:nil];
        CGXFilePartView *ex = [[[CGXFilePartView alloc] init] autorelease];
        ex.fileName = CGXKitL(@"Old report.pdf"); ex.state = CGXFileExpired;
        [self addPart:ex caption:CGXKitL(@"Expired") text:nil];
    } else [self addPart:[self placeholder:@"file" tile:CGXTileBlue title:CGXKitL(@"File")] caption:[NSString stringWithFormat:CGXKitL(@"%@ → placeholder"), CGXKitL(@"File")] text:nil];

    _timer = [NSTimer scheduledTimerWithTimeInterval:.7 target:self selector:@selector(animate) userInfo:nil repeats:YES];
    [self addNote:CGXKitL(@"Parts not in the current scenario are shown with a “saved in conversation” placeholder. Dark card colors are a kit extension.")];
}

- (void)researchStep {
    NSArray *steps = [NSArray arrayWithObjects:CGXKitL(@"Created research plan"), CGXKitL(@"Found %d sources"), CGXKitL(@"Compared data and verified dates"), CGXKitL(@"Writing report"), nil];
    int shown = 1 + (_tick / 3) % 4;
    NSMutableArray *rows = [NSMutableArray array];
    for (int i = 0; i < shown; i++)
        [rows addObject:[CGXTaskRow stepWithText:[NSString stringWithFormat:[steps objectAtIndex:i], 11 * shown] lamp:(i < shown - 1 ? CGXLampOK : CGXLampBusy)]];
    _research.subtitle = CGXKitL(@"Research in progress — you can close the app, the report will appear in this chat");
    _research.progress = shown / 4.0;
    _research.rows = rows;
}

- (void)animate {
    _tick++;
    // Develops over eight ticks, the shutter shows the picture, it rests, and starts again.
    int t = _tick % 13;
    if (t <= 7) { if (t == 0) { _making.making = YES; [_making setProgress:0]; } else [_making setProgress:t / 7.0]; }
    else if (t == 8) _making.making = NO;
    if (_research && _tick % 3 == 0) { CGFloat before = [_research heightForWidth:276]; [self researchStep]; if ([_research heightForWidth:276] != before) [self relayout]; }
    if (_file.state == CGXFileDownloading) {
        _file.progress = MIN(1, _file.progress + .25);
        if (_file.progress >= 1) { _file.state = CGXFileSaved; [self relayout]; }
    }
}

- (void)partViewDidChangeHeight:(CGXPartView *)part { [self relayout]; }
- (void)clarifyPart:(CGXClarifyPartView *)part didFinishWithAnswer:(NSString *)answer { CGXGalleryAlert(CGXKitL(@"Answer will be sent as a message"), answer); }
- (void)saved { CGXGalleryHUD(self.view, CGXKitL(@"Saved to Photos")); }
- (void)previewTapped:(UIButton *)b { if (b != _offer.artButton || _offer.previewState != CGXImagePreviewOffer) { CGXGalleryHUD(self.view, CGXKitL(@"The app would retry the download")); return; } _offer.previewState = CGXImagePreviewLoading; [self performSelector:@selector(previewLoaded) withObject:nil afterDelay:1.5]; }
- (void)openShownImage:(UIButton *)sender { (void)sender; [self presentViewController:[CGXImageViewerController navigationControllerWithImage:[CGXTheme appIconImage:57] caption:CGXKitL(@"Image") delegate:nil] animated:YES completion:nil]; }
- (void)previewLoaded { _offer.image = CGXGallerySunset(); _offer.previewState = CGXImagePreviewShown; }
// Footer buttons are removed on the next run-loop turn, never inside their own action.
- (void)settle:(CGXTaskPartView *)t { t.footerButtons = nil; [self relayout]; }
- (void)approve:(UIButton *)b { CGXTaskPartView *t = (CGXTaskPartView *)b.superview; t.subtitle = CGXKitL(@"Allowed — event created"); [self performSelector:@selector(settle:) withObject:t afterDelay:0]; CGXGalleryHUD(self.view, CGXKitL(@"Event created")); }
- (void)deny:(UIButton *)b { CGXTaskPartView *t = (CGXTaskPartView *)b.superview; t.subtitle = CGXKitL(@"Denied — nothing changed"); [self performSelector:@selector(settle:) withObject:t afterDelay:0]; }
- (void)fileTap {
    if (_file.state == CGXFileReady) { _file.progress = 0; _file.state = CGXFileDownloading; [self relayout]; }
    else if (_file.state == CGXFileSaved) CGXGalleryAlert(CGXKitL(@"Open in…"), CGXKitL(@"System “Open in” menu with iPhone apps."));
}
@end

#pragma mark - Empty chat

@interface CGXGalleryEmptyPage () { CGXEmptyChatView *_live; }
@end

@implementation CGXGalleryEmptyPage
- (void)dealloc { [_live release]; [super dealloc]; }

- (void)build {
    [self addCaption:CGXGalleryHas(CGXGalleryCapTemporaryChat) ? CGXKitL(@"New chat (temporary chat toggle)") : CGXKitL(@"New chat")];
    [_live release];
    _live = [[CGXEmptyChatView alloc] initWithFrame:CGRectZero];
    _live.showsTemporaryToggle = CGXGalleryHas(CGXGalleryCapTemporaryChat);
    [_live.temporarySwitch addTarget:self action:@selector(toggled) forControlEvents:UIControlEventValueChanged];
    [self addView:_live];
    [self addCaption:CGXKitL(@"In project")];
    CGXEmptyChatView *p = [[[CGXEmptyChatView alloc] initWithFrame:CGRectZero] autorelease];
    p.message = CGXKitL(@"New chat in project “Vacation”. Its files and instructions are included.");
    [self addView:p];
}

- (void)toggled {
    BOOL t = _live.temporarySwitch.on;
    _live.temporary = t;
    _live.title = t ? CGXKitL(@"Temporary chat") : CGXKitL(@"What can I help with?");
    _live.message = t ? CGXKitL(@"This chat won’t be saved to history or memory. A copy may be kept on servers for up to 30 days.") : CGXKitL(@"Ask anything. The answer appears as it is written.");
    [self relayout];
}
@end

#pragma mark - HUD and progress

@interface CGXGalleryHUDPage () { CGXProgressView *_live; NSTimer *_timer; }
@end

@implementation CGXGalleryHUDPage
- (void)dealloc { [_timer invalidate]; [_live release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_timer invalidate]; _timer = nil; }

- (UIView *)bar:(CGXProgressTint)tint progress:(CGFloat)p indeterminate:(BOOL)ind height:(CGFloat)h {
    UIView *wrap = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, h + 14)] autorelease];
    CGXProgressView *v = [[[CGXProgressView alloc] initWithFrame:CGRectMake(20, 4, 280, h)] autorelease];
    v.tint = tint; v.progress = p; v.indeterminate = ind;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [wrap addSubview:v];
    return wrap;
}

- (void)build {
    [self addCaption:@"CGXHUD"];
    struct { NSString *t; SEL s; } b[] = {{CGXKitL(@"“Copied”"), @selector(hudDone)}, {CGXKitL(@"Busy → done"), @selector(hudBusy)}, {CGXKitL(@"Text only"), @selector(hudText)}};
    for (int i = 0; i < 3; i++) {
        CGXButton *btn = [CGXButton buttonWithStyle:(i == 0 ? CGXButtonStyleLargeGreen : CGXButtonStyleLarge) title:b[i].t];
        [btn addTarget:self action:b[i].s forControlEvents:UIControlEventTouchUpInside];
        [self addInsetView:btn height:44];
        [self addSpace:10];
    }
    [self addCaption:@"CGXProgressView"];
    [self addView:[self bar:CGXProgressGreen progress:.3 indeterminate:NO height:9] height:23];
    [self addView:[self bar:CGXProgressAmber progress:.7 indeterminate:NO height:9] height:23];
    [self addView:[self bar:CGXProgressGreen progress:0 indeterminate:YES height:9] height:23];
    UIView *w = [self bar:CGXProgressGreen progress:0 indeterminate:NO height:9];
    [_live release]; _live = [[w.subviews lastObject] retain];
    [self addView:w height:23];
    [self addView:[self bar:CGXProgressGreen progress:.5 indeterminate:NO height:6] height:20];
    [self addNote:CGXKitL(@"Green and amber, barber-pole for indeterminate, live bar fills in 3 s. 6 pt is the size in the attachment tray.")];
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:.35 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (void)tick { [_live setProgress:(_live.progress >= 1 ? 0 : _live.progress + .12) animated:_live.progress < 1]; }
- (void)open { [self hudBusy]; } // route open=1: capture a HUD without touch
- (void)openVariant:(NSNumber *)n { if ([n intValue] == 3) [self hudDone]; } // open=3: "Copied", its check drawing itself
- (void)hudDone { [CGXHUD showText:CGXKitL(@"Copied") kind:CGXHUDDone inView:self.view.window seconds:0]; }
- (void)hudText { [CGXHUD showText:CGXKitL(@"Voice unavailable offline") kind:CGXHUDTextOnly inView:self.view.window seconds:1.6]; }
- (void)hudBusy {
    CGXHUD *h = [CGXHUD showText:CGXKitL(@"Saving…") kind:CGXHUDBusy inView:self.view.window seconds:0];
    [h performSelector:@selector(finishWithText:) withObject:CGXKitL(@"PDF saved") afterDelay:1.5];
}
@end

#pragma mark - iPad layout

// The form sheet the iPad page presents: a gallery page with Done.
@interface CGXGalleryPadSheet : CGXGalleryPage @end
@implementation CGXGalleryPadSheet
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CGXKitL(@"Form sheet");
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Done") style:UIBarButtonItemStyleDone target:self action:@selector(done)] autorelease];
}
- (void)build {
    [self addCaption:CGXKitL(@"Form sheet")];
    [self addNote:CGXKitL(@"Account, settings and other secondary screens open like this on the iPad: 540 × 620 pt over a dim, with the conversation still behind. On the iPhone the same call presents full screen.")];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

@interface CGXGalleryPadPage () { UIView *_shareButton; } // weak: rebuilt with the page
@end
@implementation CGXGalleryPadPage
- (void)build {
    BOOL pad = [CGXTheme isPad];
    [self addCaption:CGXKitL(@"Reading column")];
    CGXAnswerCardView *card = [[[CGXAnswerCardView alloc] initWithFrame:CGRectZero] autorelease];
    card.text = CGXKitL(@"On the iPad, messages and answers keep to a 700 pt column in the middle of the screen, so lines stay short enough to read in landscape. On the iPhone they use the full width.");
    [self addView:card];
    [self addNote:[NSString stringWithFormat:CGXKitL(@"This device: %@, column %@."), pad ? @"iPad" : @"iPhone", pad ? CGXKitL(@"700 pt") : CGXKitL(@"full width")]];
    [self addCaption:CGXKitL(@"Presentation")];
    CGXButton *sheet = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Form sheet")];
    [sheet addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:sheet height:44];
    [self addSpace:10];
    CGXButton *share = [CGXButton buttonWithStyle:CGXButtonStyleLarge title:CGXKitL(@"Share")];
    [share addTarget:self action:@selector(share:) forControlEvents:UIControlEventTouchUpInside];
    [self addInsetView:share height:44];
    _shareButton = share;
    [self addNote:CGXKitL(@"CGXTheme presentFormSheet: and presentActivityController: pick the iPad or iPhone form. The “+” menu and action sheets open as popovers from their button on the iPad. The chat list column is on the “Side drawer” page in landscape, its bar on “Title and lamp”.")];
}
- (void)open {
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:[[[CGXGalleryPadSheet alloc] init] autorelease]] autorelease];
    [CGXTheme presentFormSheet:nav fromViewController:self animated:YES completion:nil];
}
- (void)share:(UIView *)anchor {
    UIActivityViewController *a = [[[UIActivityViewController alloc] initWithActivityItems:[NSArray arrayWithObject:CGXKitL(@"Kazan in a weekend")] applicationActivities:nil] autorelease];
    [CGXTheme presentActivityController:a fromViewController:self anchorView:anchor];
}
- (void)openVariant:(NSNumber *)n { if ([n intValue] == 3) [self share:_shareButton]; } // chatgptxkit://page/Pad?open=3
@end
