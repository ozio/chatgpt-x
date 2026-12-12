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
#import "CGXSourcesSheet.h"
#import "CGXImageViewerController.h"
#import "CGXChartPartView.h"
#import "CGXTaskPartView.h"
#import "CGXMailPartView.h"
#import "CGXClarifyPartView.h"
#import "CGXFilePartView.h"
#import "CGXEmptyChatView.h"
#import "CGXVisualAnswerView.h"
#import "CGXChartView.h"
#import "CGXChartViewController.h"

static void CGXGalleryInstallPictures(void);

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

#ifdef CGX_MERMAN
@interface CGXGalleryMermaidPage : CGXGalleryPage <CGXAnswerCardViewDelegate> { NSUInteger _sample; }
@end

@implementation CGXGalleryMermaidPage
- (void)build {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"MermaidFixtures" ofType:@"json"];
    NSData *data = path ? [NSData dataWithContentsOfFile:path] : nil;
    NSDictionary *samples = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    NSArray *names = [[samples allKeys] sortedArrayUsingSelector:@selector(compare:)];
    if (!names.count) return;
    NSString *name = names[MIN(_sample, names.count - 1)];
    [self addCaption:name];
    CGXAnswerCardView *card = CGXCard([NSString stringWithFormat:@"```mermaid\n%@\n```", samples[name]]);
    card.delegate = self;
    [self addView:card];
}
- (void)openVariant:(NSNumber *)variant {
    _sample = MAX(0, variant.intValue - 3);
    [self rebuild];
}
- (void)answerCardDidChangeHeight:(CGXAnswerCardView *)card { [self relayout]; }
- (void)answerCard:(CGXAnswerCardView *)card didSelectImage:(UIImage *)image fullURL:(NSURL *)url title:(NSString *)title {
    [self presentViewController:[CGXImageViewerController navigationControllerWithImage:image caption:title delegate:nil]
                       animated:YES completion:nil];
}
@end
#endif

@interface CGXGalleryMarkdownPage () <CGXCodeBlockViewDelegate, CGXAnswerCardViewDelegate, CGXImageViewerControllerDelegate, UIActionSheetDelegate> { NSTimer *_stream; CGXAnswerCardView *_streaming; NSUInteger _shown; NSDictionary *_pressed; CGXAnswerCardView *_refs; }
@end

@implementation CGXGalleryMarkdownPage
- (void)dealloc { [_stream invalidate]; [_streaming release]; [_pressed release]; [_refs release]; [super dealloc]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_stream invalidate]; _stream = nil; }

- (void)build {
    BOOL rich = CGXGalleryHas(CGXGalleryCapMarkdown);
#ifdef CGX_MERMAN
    if (rich) {
        [self addCaption:CGXKitL(@"Mermaid diagram")];
        CGXAnswerCardView *diagram = CGXCard(@"```mermaid\nflowchart LR\n  A[Draft] -->|review| B{Approved}\n  B --> C((Done))\n  B --> A\n```");
        diagram.delegate = self; diagram.codeDelegate = self; [self addView:diagram];
        CGXAnswerCardView *fallback = CGXCard(@"```mermaid\nflowchart LR\n  A[unfinished\n```");
        fallback.codeDelegate = self; [self addView:fallback];
    }
#endif
    [self addCaption:rich ? CGXKitL(@"Markdown") : CGXKitL(@"Plain text without markup")];
    CGXAnswerCardView *c = CGXCard(kMarkdownSample());
    c.codeDelegate = self;
    c.delegate = self; // links: tap a paragraph with a link
    [self addView:c];
    [self addNote:rich ? (CGXGalleryHas(CGXGalleryCapCopyCode) ? CGXKitL(@"Headings, lists, quote, table, links, and code with “Copy”.") : CGXKitL(@"Headings, lists, quote, table, links, and code. “Copy” on code is not in this scenario."))
                       : CGXKitL(@"Without Markdown, formatting symbols are stripped and text reads as plain.")];
    if (rich) {
        [self addCaption:CGXKitL(@"Wide table")];
        CGXAnswerCardView *wide = CGXCard(CGXKitL(@"| Method | Legal risk | What you need | Cost | Accuracy | Period | Data kept |\n|---|---|---|---|---|---|---|\n| Count people by hand on the street | Minimal | Do not block passers-by | Free | Medium | One day | Counts only |\n| Film the street by hand, extract counts at once | Low | Privacy notice, no storage | Low | High | A week | Counts, times |\n| Camera on a tripod on the pavement | Medium | Police approval, depending on conditions | Medium | High | Two weeks | Counts, direction |\n| Camera on a building facade | Medium | Owner's permission, possible extra approvals | High | Very high | Months | Hourly totals |"));
        wide.delegate = self; [self addView:wide];
        [self addNote:CGXKitL(@"Columns take the width their text needs; a table wider than the answer scrolls sideways, with a fade on the cut edge.")];
        [self addCaption:CGXKitL(@"Nested lists, headings, quotes")];
        CGXAnswerCardView *nested = CGXCard(CGXKitL(@"# Packing list\n\n* Documents\n  * passport\n  * tickets\n    + printed copy\n* Clothes — ~~sandals~~ boots\n\n3) Check in online\n4) Leave by 7:00\n   with the bags already in the car\n\n#### Note\n> Trains fill up on Fridays.\n>\n> Buy tickets a week ahead."));
        [self addView:nested];
        [self addNote:CGXKitL(@"Indented items nest; numbering starts where the answer starts it; ~~text~~ is struck through; a quote keeps its paragraphs.")];
        [self addCaption:CGXKitL(@"Formulas")];
        [self addView:CGXCard(CGXKitL(@"The share of tourists is \\(\\frac{1240}{6900} \\approx 18\\%\\), the area of a circle is $begin:math:text$S = \\pi r^2$end:math:text$.\n\n$$\\sum_{i=1}^{n} i = \\frac{n(n+1)}{2}$$\n\nA formula copies as its LaTeX source."))];
        [self addView:CGXCard(CGXKitL(@"The roots of \\(ax^2 + bx + c = 0\\) are\n\n$$\\boxed{x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}}$$\n\n$$f(x) = \\begin{cases} x^2 & x \\ge 0 \\\\ -x & x < 0 \\end{cases}$$\n\n$$(x+y)^n = \\sum_{k=0}^{n} \\binom{n}{k} x^k y^{n-k} = x^n + n x^{n-1} y + \\frac{n(n-1)}{2} x^{n-2} y^2 + \\cdots + y^n$$\n\nAn unfinished formula stays text: \\(\\frac{1}{2\\)."))];
        [self addNote:CGXKitL(@"Formulas are typeset with iosMath in Latin Modern Math, inline in the line and display formulas centred; a display formula wider than the answer scrolls sideways. A formula iosMath cannot take, or one still arriving, reads as text. VoiceOver reads each formula as text.")];
        [self addCaption:CGXKitL(@"Picture in an answer (svg)")];
        NSString *svg = [NSString stringWithFormat:@"%@\n\n```svg\n<svg viewBox=\"0 0 340 170\" width=\"100%%\" xmlns=\"http://www.w3.org/2000/svg\"><rect x=\"110\" y=\"6\" width=\"120\" height=\"34\" rx=\"8\" fill=\"#8b939b\" fill-opacity=\".12\" stroke=\"#8b939b\"/><text x=\"170\" y=\"28\" font-size=\"12\" fill=\"currentColor\" text-anchor=\"middle\">%@</text><path d=\"M170 40V58M166 54L170 59L174 54\" fill=\"none\" stroke=\"#8b939b\" stroke-width=\"1.5\"/><circle cx=\"170\" cy=\"84\" r=\"22\" fill=\"#16a34a\" fill-opacity=\".1\" stroke=\"#16a34a\"/><path d=\"M160 84l7 7 13-14\" fill=\"none\" stroke=\"#16a34a\" stroke-width=\"2.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/><path d=\"M150 96Q66 96 66 131\" fill=\"none\" stroke=\"#dc2626\" stroke-dasharray=\"4 3\"/><path d=\"M190 96Q274 96 274 131\" fill=\"none\" stroke=\"#16a34a\" stroke-dasharray=\"4 3\"/><rect x=\"6\" y=\"132\" width=\"120\" height=\"32\" rx=\"8\" fill=\"#dc2626\" fill-opacity=\".06\" stroke=\"#dc2626\" stroke-opacity=\".55\"/><text x=\"66\" y=\"153\" font-size=\"11\" font-weight=\"600\" fill=\"#dc2626\" text-anchor=\"middle\">%@</text><rect x=\"214\" y=\"132\" width=\"120\" height=\"32\" rx=\"8\" fill=\"#16a34a\" fill-opacity=\".06\" stroke=\"#16a34a\" stroke-opacity=\".6\"/><text x=\"274\" y=\"153\" font-size=\"11\" font-weight=\"600\" fill=\"#16a34a\" text-anchor=\"middle\">%@</text></svg>\n```\n\n%@", CGXKitL(@"How a photo is checked:"), CGXKitL(@"Photo"), CGXKitL(@"Rejected"), CGXKitL(@"Kept"), CGXKitL(@"Only the counts are stored.")];
        CGXAnswerCardView *picture = CGXCard(svg); picture.delegate = self; picture.codeDelegate = self; [self addView:picture];
        [self addNote:CGXKitL(@"An ```svg block is drawn natively: shapes, paths with arcs, dashes, text; currentColor follows the theme. Show code switches to its source, with Copy, and back. One that cannot be read stays code.")];
        [self addCaption:CGXKitL(@"Tasks, nested quotes, aligned columns")];
        CGXAnswerCardView *tasks = CGXCard([NSString stringWithFormat:@"- [x] %@\n- [ ] %@\n  - [ ] %@\n\n> %@\n> > %@\n\n| %@ | %@ | %@ |\n|:---|:---:|---:|\n| %@ | 12 000 | 1 700 ₽ |\n| %@ | 6 500 | 2 \\| 3 |\n\n~~~js\nconst total = 1700 + 2300; // ```\n~~~",
            CGXKitL(@"Book the hotel"), CGXKitL(@"Buy tickets"), CGXKitL(@"the train back"), CGXKitL(@"Plan B:"), CGXKitL(@"if it rains, the museums."),
            CGXKitL(@"Day"), CGXKitL(@"Steps"), CGXKitL(@"Cost"), CGXKitL(@"Saturday"), CGXKitL(@"Sunday")]);
        tasks.codeDelegate = self; [self addView:tasks];
        [self addNote:CGXKitL(@"Task items show a box or a check; a quote inside a quote gets a second bar; columns follow the table's :--- alignment, and \\| is a bar inside a cell. A ~~~ fence ends only at ~~~.")];
        CGXGalleryInstallPictures();
        [self addCaption:CGXKitL(@"Sources and pictures")];
        NSString *pill = @"[\u00a0%@\u00a0](cgxcite:%d)";
        NSString *sourced = [NSString stringWithFormat:@"%@ %@. %@ %@.\n\n![](cgx-picture:0)\n\n%@ ![](cgx-picture:1) %@\n\n![](cgx-picture:2)",
            CGXKitL(@"Kazan stands where the Kazanka meets the Volga"), [NSString stringWithFormat:pill, @"kazan.travel +1", 0],
            CGXKitL(@"Its Kremlin is a World Heritage site"), [NSString stringWithFormat:pill, @"unesco.org", 1],
            CGXKitL(@"The embankment at dusk"), CGXKitL(@"is a favourite walk.")];
        CGXAnswerCardView *refs = CGXCard(sourced);
        refs.pillIcons = @[[CGXSourceRowView tileForSource:[CGXSourceItem sourceWithTitle:nil host:@"kazan.travel" URL:nil]], [CGXSourceRowView tileForSource:[CGXSourceItem sourceWithTitle:nil host:@"unesco.org" URL:nil]]];
        NSDictionary *(^img)(NSString *, NSString *, int, int) = ^NSDictionary *(NSString *file, NSString *title, int w, int h) {
            NSString *u = [@"https://gallery.invalid/" stringByAppendingString:file];
            return @{@"thumb": u, @"full": u, @"title": title, @"attribution": @"kazan.travel", @"page": @"https://kazan.travel/sights", @"width": @(w), @"height": @(h)};
        };
        refs.pictures = @[@{@"layout": @"bento", @"images": @[img(@"kremlin.png", CGXKitL(@"Kazan Kremlin"), 800, 600), img(@"river.png", CGXKitL(@"The Kazanka river"), 900, 600), img(@"night.png", CGXKitL(@"Kazan at night"), 600, 800)]},
                          @{@"layout": @"inline", @"images": @[img(@"river.png", CGXKitL(@"The Kazanka river"), 1200, 600)]},
                          @{@"layout": @"carousel", @"images": @[img(@"kremlin.png", CGXKitL(@"Kazan Kremlin"), 800, 600), img(@"river.png", CGXKitL(@"The Kazanka river"), 600, 800), img(@"kremlin2.png", CGXKitL(@"Kazan Kremlin"), 1600, 900), img(@"river2.png", CGXKitL(@"The Kazanka river"), 800, 800)]}];
        refs.delegate = self; [self addView:refs]; [_refs release]; _refs = [refs retain];
        [self addNote:CGXKitL(@"A source pill shows the first site's icon and name and how many more; a tap opens that group's sources. Search pictures sit where the answer puts them: a grid, one picture with its caption, a carousel that scrolls sideways. A picture that does not load keeps its place.")];
        [self addNote:CGXKitL(@"A long press on a picture offers Open, Save to Photos, Copy, Share and the page it comes from. The viewer offers Save, Copy and Share once the full-size picture has loaded, never for the thumbnail alone.")];
        [self addCaption:CGXKitL(@"Markdown pictures")];
        CGXAnswerCardView *md = CGXCard([NSString stringWithFormat:@"![%@](https://gallery.invalid/kremlin.png)![%@](https://gallery.invalid/river.png)\n\n[![%@](https://gallery.invalid/night.png)](https://kazan.travel)\n\n![%@](http://gallery.invalid/plain.png)",
            CGXKitL(@"Kazan Kremlin"), CGXKitL(@"The Kazanka river"), CGXKitL(@"Kazan at night"), CGXKitL(@"A picture over plain http is not loaded")]);
        md.delegate = self; [self addView:md];
        [self addNote:CGXKitL(@"Pictures side by side share a row; a picture inside a link opens the link; one that cannot be shown keeps its description.")];
        [self addCaption:CGXKitL(@"Parts in their place")];
        CGXAnswerCardView *placed = CGXCard([NSString stringWithFormat:@"%@\n\n![](cgx-part:0)\n\n%@", CGXKitL(@"Here is the plan of the old town."), CGXKitL(@"The museum is on the corner of the square.")]);
        placed.inlinePartViews = @[[[[CGXPartPlaceholderView alloc] initWithGlyph:@"photo" tile:CGXTileBlue title:CGXKitL(@"Image") text:nil] autorelease]];
        placed.partViews = @[[[[CGXPartPlaceholderView alloc] initWithGlyph:@"file" tile:CGXTileGray title:CGXKitL(@"Answer element") text:nil] autorelease]];
        [self addView:placed];
        [self addNote:CGXKitL(@"A picture between two paragraphs of an answer stays between them; parts with no place in the text follow it.")];
        CGXAnswerCardView *linked = CGXCard([NSString stringWithFormat:@"%@\n\n- Apple\n- Banana\n\n[%@](sandbox:/mnt/data/fruits.csv)\n\n![](cgx-part:0)", CGXKitL(@"Saved the list of fruits."), CGXKitL(@"Download fruits.csv")]);
        linked.delegate = self;
        CGXFilePartView *linkedFile = [[[CGXFilePartView alloc] init] autorelease]; linkedFile.fileName = @"fruits.csv"; linkedFile.detail = CGXKitL(@"Code sandbox");
        linked.inlinePartViews = @[linkedFile];
        [self addView:linked];
        [self addNote:CGXKitL(@"A file the answer links goes right under the paragraph with its link.")];
        [self addCaption:CGXKitL(@"Suggested follow-ups")];
        CGXAnswerCardView *follow = CGXCard([NSString stringWithFormat:@"%@ [%@](cgxfollowup:0)", CGXKitL(@"The Kremlin is open every day from eight in the morning."), CGXKitL(@"What else is worth seeing nearby?")]);
        follow.followUps = @[CGXKitL(@"Plan a day in Kazan"), CGXKitL(@"Which dishes should I try there?"), CGXKitL(@"How do I get from the airport to the Kremlin by public transport, and how long does it take in the evening rush hour on a weekday?")];
        follow.delegate = self; [self addView:follow];
        CGXAnswerCardView *older = CGXCard([NSString stringWithFormat:@"%@ %@", CGXKitL(@"An earlier answer."), CGXKitL(@"What else is worth seeing nearby?")]);
        older.followUps = @[CGXKitL(@"Plan a day in Kazan")]; older.followUpsEnabled = NO; [self addView:older];
        [self addNote:CGXKitL(@"Suggestions sit under a finished answer, or in its text with a dotted line. A tap puts the question in the message field and never sends it. Only the latest answer offers them; older ones show them grey.")];
    }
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
- (void)answerCard:(CGXAnswerCardView *)card didSelectFollowUpAtIndex:(NSUInteger)index { CGXGalleryAlert(CGXKitL(@"Added to the message"), index < card.followUps.count ? card.followUps[index] : nil); }
- (void)answerCard:(CGXAnswerCardView *)card didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title {
    [self presentViewController:[CGXImageViewerController navigationControllerWithImage:image caption:title delegate:nil] animated:YES completion:nil];
}
// A picture of a group: the viewer pages through the whole group ("2 of 3", swipe or arrows).
- (void)answerCardDidChangeHeight:(CGXAnswerCardView *)card { [self relayout]; }
- (void)answerCard:(CGXAnswerCardView *)card didSelectPictures:(NSArray *)items index:(NSUInteger)index {
    UINavigationController *nav = [CGXImageViewerController navigationControllerWithImage:[[items objectAtIndex:index] objectForKey:@"image"] caption:nil delegate:nil];
    CGXImageViewerController *v = (CGXImageViewerController *)nav.topViewController;
    v.copyAvailable = YES; v.previewOnly = YES; v.delegate = self;
    CGXVisualImageLoader load = [CGXVisualAnswerView imageLoader];
    v.loadItem = ^(CGXImageViewerController *viewer, NSUInteger k) { NSURL *full = [[viewer.items objectAtIndex:k] objectForKey:@"full"]; if (!full || !load) return; [viewer retain]; load(full, 2048, ^(UIImage *big) { [viewer setImage:big forItemAtIndex:k]; [viewer release]; }); };
    v.index = index; v.items = items;
    [self presentViewController:nav animated:YES completion:nil];
}
// The app saves, copies and shares the full-size picture; here each action only says so.
// open=3: the long-press sheet of the first search picture; open=4: the viewer on it (its
// full-size picture loads, then the Action button offers Save, Copy, Share and the page);
// open=5: the viewer's action sheet. Scroll to the pictures with y=.
static UIView *CGXGalleryFindView(UIView *v, Class cls) {
    if ([v isKindOfClass:cls]) return v;
    for (UIView *s in v.subviews) { UIView *f = CGXGalleryFindView(s, cls); if (f) return f; }
    return nil;
}
- (void)openVariant:(NSNumber *)n {
    CGXMarkdownView *md = (CGXMarkdownView *)CGXGalleryFindView(_refs, [CGXMarkdownView class]);
    UIView *frame = CGXGalleryFindView(md, NSClassFromString(@"CGXMDPictureFrame"));
    NSDictionary *picture = frame ? [md pictureForView:frame] : nil;
    if (!picture) { if ([n intValue] < 300) [self performSelector:@selector(openVariant:) withObject:@([n intValue] + 100) afterDelay:.5]; return; } // the picture is still loading
    n = @([n intValue] % 100);
    if ([n intValue] == 3) [self answerCard:_refs didLongPressPicture:picture];
    else { [(UIControl *)frame sendActionsForControlEvents:UIControlEventTouchUpInside]; if ([n intValue] == 5) [self performSelector:@selector(showViewerActions) withObject:nil afterDelay:1.2]; }
}
- (void)showViewerActions {
    UIViewController *top = [(UINavigationController *)self.presentedViewController topViewController];
    if ([top isKindOfClass:[CGXImageViewerController class]]) [top performSelector:@selector(showActions:) withObject:nil];
}
- (void)imageViewerDidTapSave:(CGXImageViewerController *)v { [v showHUDText:CGXKitL(@"Saved to Photos") kind:CGXHUDDone seconds:0]; }
- (void)imageViewerDidTapCopy:(CGXImageViewerController *)v { [v showHUDText:CGXKitL(@"Copied") kind:CGXHUDDone seconds:0]; }
- (void)imageViewerDidTapShare:(CGXImageViewerController *)v { [v showHUDText:CGXKitL(@"Share") kind:CGXHUDTextOnly seconds:0]; }
- (void)imageViewer:(CGXImageViewerController *)v didTapPage:(NSURL *)page { [self dismissViewControllerAnimated:YES completion:nil]; CGXGalleryAlert(CGXKitL(@"Open Source Page"), page.absoluteString); }
- (void)imageViewerDidFinish:(CGXImageViewerController *)v { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)answerCard:(CGXAnswerCardView *)card didLongPressPicture:(NSDictionary *)picture {
    UIView *view = [picture objectForKey:@"view"];
    [_pressed release]; _pressed = [picture copy];
    UIActionSheet *s = [[[UIActionSheet alloc] initWithTitle:[picture objectForKey:@"title"] delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:CGXKitL(@"Open"), CGXKitL(@"Save to Photos"), CGXKitL(@"Copy"), CGXKitL(@"Share…"), nil] autorelease];
    if ([picture objectForKey:@"page"]) [s addButtonWithTitle:CGXKitL(@"Open Source Page")];
    if (!CGXIsPad()) s.cancelButtonIndex = [s addButtonWithTitle:CGXKitL(@"Cancel")];
    if (CGXIsPad()) [s showFromRect:view.bounds inView:view animated:YES]; else [s showInView:self.view.window];
}
- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)i {
    NSDictionary *p = [_pressed autorelease]; _pressed = nil;
    if (i < 0 || i == sheet.cancelButtonIndex) return;
    if (i == 0) { [(UIControl *)[p objectForKey:@"view"] sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    CGXGalleryHUD(self.view, [sheet buttonTitleAtIndex:i]);
}
@end

#pragma mark - Rich parts

// A made-up picture for the image parts: a sunset over hills and a lake.
// A static chart as an analysis run returns it: a wide PNG on white paper, axes and bars.
static UIImage *CGXGalleryStaticChart(void) {
    static UIImage *picture;
    if (picture) return picture;
    CGSize size = CGSizeMake(480, 300);
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor whiteColor] setFill]; CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));
    [CGXHex(0x333333) setFill]; CGContextFillRect(ctx, CGRectMake(48, 30, 1.5, 230)); CGContextFillRect(ctx, CGRectMake(48, 259, 400, 1.5));
    CGFloat values[] = { 1.2, 1.5, 1.9, 1.7, 2.4 };
    [CGXHex(0xdddddd) setFill]; for (int i = 1; i <= 4; i++) CGContextFillRect(ctx, CGRectMake(50, 259 - i * 50, 398, 1));
    [CGXHex(0x1f77b4) setFill]; for (int i = 0; i < 5; i++) { CGFloat h = values[i] * 90; CGContextFillRect(ctx, CGRectMake(70 + i * 76, 259 - h, 48, h)); }
    picture = [UIGraphicsGetImageFromCurrentImageContext() retain];
    UIGraphicsEndImageContext();
    return picture;
}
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
    NSTimer *_timer; CGXImagePartView *_making, *_makingUnknown, *_offer; CGXTaskPartView *_research; CGXFilePartView *_file; int _tick;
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
    [_making release]; _making = nil; [_makingUnknown release]; _makingUnknown = nil; [_offer release]; _offer = nil; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(previewLoaded) object:nil]; [_research release]; _research = nil; [_file release]; _file = nil;

    // image: rich parts (save/share); opening the viewer comes with image tools
    if (rich) {
        CGXImagePartView *img = [[[CGXImagePartView alloc] init] autorelease];
        img.actionsEnabled = YES;
        [img.saveButton addTarget:self action:@selector(saved) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:img caption:CGXKitL(@"Image") text:CGXKitL(@"Here is the image based on your description:")];
        _making = [[CGXImagePartView alloc] init];
        _making.image = CGXGallerySunset();
        _making.making = YES;
        [self addPart:_making caption:CGXKitL(@"Creating: a progress bar over the placeholder") text:nil];
        _makingUnknown = [[CGXImagePartView alloc] init];
        _makingUnknown.making = YES; _makingUnknown.progressUnknown = YES;
        [self addPart:_makingUnknown caption:CGXKitL(@"Creating with no estimate at all: the bar is a barber pole") text:nil];
        // Tap-to-show preview: the app downloads only after a tap; the view shows its state.
        _offer = [[CGXImagePartView alloc] init];
        _offer.actionsEnabled = YES; _offer.previewState = CGXImagePreviewOffer;
        [_offer.artButton addTarget:self action:@selector(previewTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:_offer caption:CGXKitL(@"Preview: tap → download → shown") text:CGXKitL(@"Image from chat history:")];
        CGXImagePreviewState states[] = { CGXImagePreviewShown, CGXImagePreviewFailed, CGXImagePreviewUnknown, CGXImagePreviewUnavailable, CGXImagePreviewDeleted, CGXImagePreviewBlocked };
        NSString *captions[] = { CGXKitL(@"Shown (real image)"), CGXKitL(@"Failed — tap retries"), CGXKitL(@"Result unknown — no retry"), CGXKitL(@"Preview unavailable"), CGXKitL(@"Deleted — no retry, no picture kept"), CGXKitL(@"Blocked by the service — no retry") };
        for (int i = 0; i < 6; i++) {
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
        // Static fallback: a chart that is only a picture keeps its whole shape and its title.
        CGXImagePartView *still = [[[CGXImagePartView alloc] init] autorelease];
        still.fitsImage = YES; still.image = CGXGalleryStaticChart(); still.caption = CGXKitL(@"Revenue, M RUB");
        still.previewState = CGXImagePreviewShown; still.viewerAvailable = CGXGalleryHas(CGXGalleryCapImageTools);
        [still.artButton addTarget:self action:@selector(openStaticChart:) forControlEvents:UIControlEventTouchUpInside];
        [self addPart:still caption:CGXKitL(@"Static chart: the whole picture, its title under it") text:nil];
        // A code run's card carries the picture the run drew (mediaViews), under its last output.
        CGXTaskPartView *run = [[[CGXTaskPartView alloc] initWithGlyph:@"terminal" tile:CGXTileGreen] autorelease];
        run.title = CGXKitL(@"Code run"); run.subtitle = [NSString stringWithFormat:@"%@ · %@", CGXKitL(@"Done"), @"plt.bar(months, revenue)"];
        CGXImagePartView *drawn = [[[CGXImagePartView alloc] init] autorelease];
        drawn.fitsImage = YES; drawn.image = CGXGalleryStaticChart(); drawn.previewState = CGXImagePreviewShown; drawn.viewerAvailable = CGXGalleryHas(CGXGalleryCapImageTools);
        [drawn.artButton addTarget:self action:@selector(openStaticChart:) forControlEvents:UIControlEventTouchUpInside];
        run.mediaViews = [NSArray arrayWithObject:drawn];
        run.footerButtons = [NSArray arrayWithObject:[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Code and output")]];
        [self addPart:run caption:CGXKitL(@"Code run with the picture it drew") text:nil];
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
    if (_makingUnknown) [_makingUnknown setProgress:.9 * (1 - exp(-(_tick % 40) / 8.0))];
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
- (void)openStaticChart:(UIButton *)sender { (void)sender; [self presentViewController:[CGXImageViewerController navigationControllerWithImage:CGXGalleryStaticChart() caption:CGXKitL(@"Revenue, M RUB") delegate:nil] animated:YES completion:nil]; }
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
    if (!CGXIsPad()) {
        [self addCaption:CGXKitL(@"Keyboard up (iPhone): compact, no Temporary chat row")];
        CGXEmptyChatView *k = [[[CGXEmptyChatView alloc] initWithFrame:CGRectZero] autorelease];
        k.showsTemporaryToggle = CGXGalleryHas(CGXGalleryCapTemporaryChat); k.compact = YES;
        [self addView:k];
    }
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

#pragma mark - Visual answers

// A script in the shape answers send (model_dil_v2): written for the gallery.
static NSString *const kVisualScript =
    @"function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}\n"
    @"DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const steps=__dilSafe(()=>([__dilConstants[\"s0\"],__dilConstants[\"s1\"],__dilConstants[\"s2\"]]),[]);\n"
    @"const [done,setDone]=DIL.useState([true,false,false],{key:\"done\"})\n"
    @"const places=[{n:__dilConstants[\"m0\"],v:46,c:\"#2f9e6a\"},{n:__dilConstants[\"m1\"],v:31,c:\"#3b82c4\"},{n:__dilConstants[\"m2\"],v:23,c:\"#d39a2c\"}]\n"
    @"return __dil.jsx(__dil.Fragment,null,__dil.jsx(\"text\",null,__dilConstants[\"i0\"],__dil.jsx(\"bold\",null,__dil.jsx(Entity,{\"value\":__dilConstants[\"city\"],\"__resolutionId\":\"entity1\"})),__dilConstants[\"i1\"],__dilSafe(()=>(__dil.jsx(Cite,{\"refs\":[\"a\",\"b\"],\"__resolutionId\":\"cite1\"})),null)),\n"
    @"__dil.jsx(\"title\",{\"size\":\"lg\"},__dilConstants[\"t1\"]),\n"
    @"__dil.jsx(\"card\",{\"gap\":3},__dil.jsx(\"caption\",null,__dilConstants[\"cap\"]),\n"
    @" __dil.jsx(\"grid\",{\"columns\":2,\"gap\":3},__dil.jsx(\"grid-item\",null,__dil.jsx(\"caption\",null,__dilConstants[\"k0\"]),__dil.jsx(\"title\",{\"size\":\"2xl\",\"tabularNums\":true},(1240).toLocaleString(__dilConstants[\"locale\"]))),__dil.jsx(\"grid-item\",null,__dil.jsx(\"caption\",null,__dilConstants[\"k1\"]),__dil.jsx(\"title\",{\"size\":\"2xl\",\"tabularNums\":true},`${(18.04).toFixed(1)}%`))),\n"
    @" __dil.jsx(\"divider\",{\"color\":\"subtle\"}),\n"
    @" __dilSafe(()=>(places.map((p)=>__dil.jsx(\"box\",{\"gap\":1},__dil.jsx(\"row\",{\"align\":\"center\"},__dil.jsx(\"box\",{\"size\":\"10px\",\"radius\":\"full\",\"background\":p.c}),__dil.jsx(\"text\",{\"size\":\"sm\"},p.n),__dil.jsx(\"spacer\",null),__dil.jsx(\"text\",{\"size\":\"sm\",\"weight\":\"medium\",\"tabularNums\":true},p.v,\"%\")),__dil.jsx(\"box\",{\"height\":8,\"radius\":\"full\",\"background\":\"surface-tertiary\",\"clip\":true},__dil.jsx(\"box\",{\"height\":\"100%\",\"width\":`${p.v*2}%`,\"background\":p.c,\"radius\":\"full\"}))))),[]),\n"
    @" __dil.jsx(\"__chatgptClientDefinedWidget\",{\"key\":\"cdw:0\",\"invocationId\":\"chart1\"})),\n"
    @"__dil.jsx(\"title\",{\"size\":\"md\"},__dilConstants[\"t2\"]),\n"
    @"__dil.jsx(\"box\",{\"gap\":2},__dil.jsx(\"caption\",null,done.filter(Boolean).length,__dilConstants[\"of\"],steps.length),__dilSafe(()=>(steps.map((s,i)=>__dil.jsx(\"checkbox\",{\"key\":i,\"checked\":done[i],\"onChange\":v=>setDone(old=>old.map((x,j)=>i===j?v:x))},s))),[]),\n"
    @" __dil.jsx(\"button\",{\"variant\":\"outline\",\"block\":true,\"onClick\":()=>GenUI.copy(steps.filter((_,i)=>!done[i]).join(\"\\n\"))},__dil.jsx(\"icon\",{\"name\":\"copy\",\"size\":\"sm\"}),__dilConstants[\"copy\"])),\n"
    @"__dil.jsx(\"row\",{\"align\":\"start\",\"gap\":2},__dil.jsx(\"icon\",{\"name\":\"check-circle\",\"color\":\"success\",\"size\":\"sm\"}),__dil.jsx(\"text\",{\"color\":\"success\"},__dilConstants[\"ok\"])),\n"
    @"__dil.jsx(\"row\",{\"align\":\"start\",\"gap\":2},__dil.jsx(\"icon\",{\"name\":\"alert-triangle\",\"color\":\"warning\",\"size\":\"sm\"}),__dil.jsx(\"text\",{\"color\":\"warning\"},__dilConstants[\"warn\"])),\n"
    @"__dil.jsx(\"table\",null,__dil.jsx(\"table-row\",null,__dil.jsx(\"table-cell\",{\"header\":true},__dil.jsx(\"text\",null,__dilConstants[\"h0\"])),__dil.jsx(\"table-cell\",{\"header\":true,\"align\":\"end\"},__dil.jsx(\"text\",null,__dilConstants[\"h1\"]))),__dil.jsx(\"table-row\",null,__dil.jsx(\"table-cell\",null,__dil.jsx(\"text\",null,__dilConstants[\"m0\"])),__dil.jsx(\"table-cell\",{\"align\":\"end\"},__dil.jsx(\"text\",{\"color\":\"success\"},__dilConstants[\"free\"]))),__dil.jsx(\"table-row\",null,__dil.jsx(\"table-cell\",null,__dil.jsx(\"text\",null,__dilConstants[\"m1\"])),__dil.jsx(\"table-cell\",{\"align\":\"end\"},__dil.jsx(\"text\",null,__dilConstants[\"p1\"])))),\n"
    @"__dil.jsx(\"math\",{\"value\":\"\\\\frac{1240}{6900} \\\\approx 18\\\\%\"}),\n"
    @"__dil.jsx(\"text\",null,__dilConstants[\"im0\"],__dil.jsx(\"math\",{\"value\":\"S = \\\\pi r^2\"}),__dilConstants[\"im1\"],__dil.jsx(\"s\",null,__dilConstants[\"im2\"]),__dilConstants[\"im3\"]),\n"
    @"__dil.jsx(\"row\",{\"justify\":\"center\"},__dil.jsx(\"svg\",{\"viewBox\":\"0 0 220 64\",\"width\":\"220px\"},__dil.jsx(\"rect\",{\"x\":2,\"y\":2,\"width\":216,\"height\":60,\"rx\":12,\"fill\":\"#2f9e6a\",\"fillOpacity\":0.1,\"stroke\":\"#2f9e6a\"}),__dil.jsx(\"path\",{\"d\":\"M24 44 L44 20 L64 44 Z\",\"fill\":\"#2f9e6a\",\"opacity\":0.7}),__dil.jsx(\"text\",{\"x\":130,\"y\":38,\"fontSize\":15,\"fontWeight\":600,\"fill\":\"currentColor\",\"textAnchor\":\"middle\"},__dilConstants[\"svg\"]))),\n"
    @"__dil.jsx(\"blockquote\",null,__dil.jsx(\"text\",null,__dilConstants[\"q\"])),\n"
    @"__dil.jsx(\"text\",null,__dilConstants[\"more\"],__dil.jsx(Link,{\"url\":\"https://kazan.travel\",\"__resolutionId\":\"link1\"},__dilConstants[\"lt\"])));},{\"key\":\"body:0\"}));\n"
    @"";

// A chart legend as answers lay it out: one row of colour swatches and names.
static NSString *const kVisualLegendScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"const e=(k,col)=>__dil.jsx(\"row\",{\"gap\":2,\"align\":\"center\"},__dil.jsx(\"box\",{\"size\":\"12px\",\"background\":col,\"radius\":\"sm\"}),__dil.jsx(\"text\",null,c[k]));\n"
    @"return __dil.jsx(\"column\",{\"gap\":2},__dil.jsx(\"title\",{\"size\":\"sm\"},c[\"t\"]),\n"
    @"__dil.jsx(\"row\",{\"gap\":4,\"align\":\"center\"},e(\"a\",\"#5b74c9\"),e(\"b\",\"#9a6cc4\"),e(\"c\",\"#2f9e6a\")),\n"
    @"__dil.jsx(\"row\",{\"gap\":2},__dil.jsx(\"text\",null,c[\"l\"]),__dil.jsx(\"text\",{\"weight\":\"bold\"},c[\"r\"])));},{\"key\":\"body:0\"}));\n";

static NSDictionary *CGXGalleryVisual(NSString *code) {
    NSDictionary *constants = @{@"i0": CGXKitL(@"Museum visits in "), @"city": CGXKitL(@"Kazan"), @"i1": CGXKitL(@" grew this spring."),
        @"t1": CGXKitL(@"Museum visits in April"), @"cap": CGXKitL(@"Sample data, not real counts"), @"k0": CGXKitL(@"Visitors a day"),
        @"k1": CGXKitL(@"Share of tourists"), @"m0": CGXKitL(@"Kremlin"), @"m1": CGXKitL(@"Chak-Chak Museum"), @"m2": CGXKitL(@"Old Tatar Quarter"),
        @"t2": CGXKitL(@"Before the trip"), @"of": CGXKitL(@" of "), @"s0": CGXKitL(@"Buy train tickets"), @"s1": CGXKitL(@"Book a hotel"),
        @"s2": CGXKitL(@"Pack an umbrella"), @"copy": CGXKitL(@"Copy what is left"), @"ok": CGXKitL(@"Entry to the Kremlin grounds is free."),
        @"warn": CGXKitL(@"Rain is forecast on Saturday."), @"h0": CGXKitL(@"Place"), @"h1": CGXKitL(@"Ticket"), @"free": CGXKitL(@"free"),
        @"p1": @"500 ₽", @"svg": CGXKitL(@"Kazan Kremlin"), @"q": CGXKitL(@"Plan the Kremlin for the morning: fewer people."),
        @"im0": CGXKitL(@"A circle's area is "), @"im1": CGXKitL(@"; the route is "), @"im2": CGXKitL(@"closed"), @"im3": CGXKitL(@" open again."), @"more": CGXKitL(@"Opening hours: "), @"lt": @"kazan.travel", @"locale": CGXKitL(@"en-US")};
    NSDictionary *appData = @{@"opGenui": @{@"componentResults": @{
        @"cite1": @{@"componentName": @"Cite", @"status": @"resolved", @"state": @{@"items": @[
            @{@"url": @"https://kazan.travel/en/museums", @"source_name": @"Visit Kazan", @"title": CGXKitL(@"Museums of Kazan")},
            @{@"url": @"https://en.wikipedia.org/wiki/Kazan_Kremlin", @"source_name": @"Wikipedia", @"title": CGXKitL(@"Kazan Kremlin")}]}},
        @"link1": @{@"componentName": @"Link", @"status": @"resolved", @"state": @{@"url": @"https://kazan.travel", @"title": @"kazan.travel"}},
        @"entity1": @{@"componentName": @"Entity", @"status": @"resolved", @"state": @{@"value": CGXKitL(@"Kazan")}}}}};
    NSMutableArray *data = [NSMutableArray array];
    NSArray *weekday = @[@120, @340, @520, @610, @480, @260], *weekend = @[@210, @560, @830, @910, @720, @390];
    for (NSUInteger i = 0; i < weekday.count; i++) [data addObject:@{@"time": [NSString stringWithFormat:@"%lu:00", (unsigned long)(10 + i * 2)], @"a": weekday[i], @"b": weekend[i]}];
    NSDictionary *chart = @{@"widget_type": @"charts_widget_v2", @"content": @{@"chartType": @"line", @"xKey": @"time",
        @"series": @[@{@"dataKey": @"a", @"label": CGXKitL(@"Weekdays")}, @{@"dataKey": @"b", @"label": CGXKitL(@"Weekends")}], @"data": data,
        @"axes": @[@{@"id": @"y", @"dimension": @"y", @"domain": @[@0, @1000], @"ticks": @[@{@"value": @0, @"label": @"0"}, @{@"value": @250, @"label": @"250"}, @{@"value": @500, @"label": @"500"}, @{@"value": @750, @"label": @"750"}, @{@"value": @1000, @"label": @"1000"}]}]}};
    return @{@"code": code, @"constants": constants, @"appData": appData, @"widgets": @{@"chart1": chart}};
}

// Pictures: AsyncImage resolved by __resolutionId to image records, as answers send
// them, and one that could not be loaded (the "image unavailable" mark).
static NSString *const kVisualPicturesScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"return __dil.jsx(__dil.Fragment,null,__dil.jsx(\"text\",null,c[\"p0\"]),\n"
    @"__dil.jsx(\"row\",{\"gap\":2},__dil.jsx(AsyncImage,{\"query\":\"Kazan Kremlin\",\"aspectRatio\":\"4/3\",\"__resolutionId\":\"img1\"}),__dil.jsx(AsyncImage,{\"query\":\"Kazan river\",\"aspectRatio\":\"4/3\",\"__resolutionId\":\"img2\"})),\n"
    @"__dil.jsx(AsyncImage,{\"query\":\"Kazan at night\",\"aspectRatio\":\"16/9\",\"__resolutionId\":\"img3\"}),\n"
    @"__dil.jsx(\"text\",{\"size\":\"sm\",\"color\":\"secondary\"},c[\"p1\"]));},{\"key\":\"body:0\"}));\n";

// A component kind this client does not know, with the fallback the answer carries for it.
static NSString *const kVisualMarkdownScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"return __dil.jsx(\"card\",{\"gap\":2},__dil.jsx(\"title\",{\"size\":\"md\"},c[\"t\"]),\n"
    @"__dil.jsx(\"markdown\",{\"content\":c[\"md\"]}));},{\"key\":\"body:0\"}));\n";
static NSString *const kVisualCarouselScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"const tile=(t,d,col)=>__dil.jsx(\"card\",{\"gap\":1,\"padding\":\"md\",\"background\":\"surface\",\"border\":true,\"radius\":\"lg\"},__dil.jsx(\"icon\",{\"name\":\"star\",\"color\":col}),__dil.jsx(\"title\",{\"size\":\"sm\"},t),__dil.jsx(\"text\",{\"color\":\"secondary\"},d));\n"
    @"return __dil.jsx(\"column\",{\"gap\":3},__dil.jsx(\"title\",{\"size\":\"md\"},c[\"t\"]),\n"
    @"__dil.jsx(\"carousel\",null,tile(c[\"a\"],c[\"ad\"],\"success\"),tile(c[\"b\"],c[\"bd\"],\"info\"),tile(c[\"c\"],c[\"cd\"],\"warning\")),\n"
    @"__dil.jsx(\"flow\",{\"gap\":2},[\"f1\",\"f2\",\"f3\",\"f4\",\"f5\"].map(k=>__dil.jsx(\"row\",{\"paddingX\":\"md\",\"paddingY\":\"xs\",\"background\":\"subtle\",\"radius\":\"full\"},__dil.jsx(\"text\",{\"size\":\"sm\"},c[k])))));},{\"key\":\"body:0\"}));\n";
static NSString *const kVisualWidgetFallbackScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"return __dil.jsx(\"column\",{\"gap\":3},__dil.jsx(\"title\",{\"size\":\"md\"},c[\"t\"]),\n"
    @"__dil.jsx(\"__chatgptClientDefinedWidget\",{\"key\":\"cdw:0\",\"invocationId\":\"pie1\"}),\n"
    @"__dil.jsx(\"__chatgptClientDefinedWidget\",{\"key\":\"cdw:1\",\"invocationId\":\"gone\"}));},{\"key\":\"body:0\"}));\n";
static NSString *const kVisualInputsScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"const [bags,setBags]=DIL.useState(false,{key:\"bags\"});const [cls,setCls]=DIL.useState(\"eco\",{key:\"cls\"});\n"
    @"const [days,setDays]=DIL.useState(3,{key:\"days\"});const [city,setCity]=DIL.useState(\"kzn\",{key:\"city\"});const [note,setNote]=DIL.useState(\"\",{key:\"note\"});\n"
    @"const total=(cls===\"eco\"?4000:9000)+days*3500+(bags?1500:0);\n"
    @"return __dil.jsx(\"card\",{\"gap\":3},__dil.jsx(\"title\",{\"size\":\"md\"},c[\"t\"]),\n"
    @"__dil.jsx(\"select\",{\"label\":c[\"cl\"],\"value\":cls,\"options\":[{\"label\":c[\"eco\"],\"value\":\"eco\"},{\"label\":c[\"biz\"],\"value\":\"biz\"}],\"onChange\":v=>setCls(v)}),\n"
    @"__dil.jsx(\"select\",{\"label\":c[\"ci\"],\"value\":city,\"options\":[{\"label\":c[\"kzn\"],\"value\":\"kzn\"},{\"label\":c[\"spb\"],\"value\":\"spb\"},{\"label\":c[\"nn\"],\"value\":\"nn\"},{\"label\":c[\"ekb\"],\"value\":\"ekb\"},{\"label\":c[\"sochi\"],\"value\":\"sochi\"}],\"onChange\":v=>setCity(v)}),\n"
    @"__dil.jsx(\"slider\",{\"label\":c[\"d\"]+\": \"+days,\"min\":1,\"max\":10,\"step\":1,\"value\":days,\"onChange\":v=>setDays(v)}),\n"
    @"__dil.jsx(\"switch\",{\"label\":c[\"b\"],\"checked\":bags,\"onChange\":v=>setBags(v)}),\n"
    @"__dil.jsx(\"input\",{\"label\":c[\"n\"],\"placeholder\":c[\"np\"],\"value\":note,\"onChange\":v=>setNote(v)}),\n"
    @"__dil.jsx(\"divider\",null),__dil.jsx(\"text\",{\"weight\":\"bold\"},c[\"tot\"]+\" \"+total.toLocaleString(c[\"locale\"])+\" ₽\"+(note?\" · \"+note:\"\")));},{\"key\":\"body:0\"}));\n";
static NSString *const kVisualFallbackScript =
    @"DIL.render(__dil.jsx(()=>{const c=DIL.useConstants();\n"
    @"return __dil.jsx(\"column\",{\"gap\":2},__dil.jsx(\"title\",{\"size\":\"md\"},c[\"t\"]),\n"
    @"__dil.jsx(\"checkbox\",{\"checked\":true},c[\"cb\"]),\n"
    @"__dil.jsx(\"FutureTimeline\",{\"events\":3,\"fallback\":__dil.jsx(\"text\",null,c[\"fb\"])}),\n"
    @"__dil.jsx(\"FutureMap\",{\"fallback\":c[\"fb2\"]}));},{\"key\":\"body:0\"}));\n";

// Drawn stand-ins for the pictures (the gallery loads nothing from the network).
static UIImage *CGXGalleryPicture(NSUInteger kind, CGFloat maxPixels) {
    CGSize size = CGSizeMake(MIN(640, maxPixels), floor(MIN(640, maxPixels) * .75f));
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [(kind == 1 ? CGXHex(0x9fd0e8) : CGXHex(0xf3c98b)) setFill]; CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));
    [CGXHex(0xfff3d6) setFill];
    CGContextFillEllipseInRect(ctx, CGRectMake(size.width * .72f, size.height * .14f, size.height * .16f, size.height * .16f));
    UIBezierPath *hills = [UIBezierPath bezierPath];
    [hills moveToPoint:CGPointMake(0, size.height * .7f)];
    [hills addQuadCurveToPoint:CGPointMake(size.width * .5f, size.height * .62f) controlPoint:CGPointMake(size.width * .25f, size.height * .5f)];
    [hills addQuadCurveToPoint:CGPointMake(size.width, size.height * .66f) controlPoint:CGPointMake(size.width * .75f, size.height * .74f)];
    [hills addLineToPoint:CGPointMake(size.width, size.height)]; [hills addLineToPoint:CGPointMake(0, size.height)]; [hills closePath];
    [(kind == 1 ? CGXHex(0x3f7f9c) : CGXHex(0x4f8f5f)) setFill]; [hills fill];
    [CGXHex(0xf7f7f2) setFill]; // towers
    for (int i = 0; i < 3; i++) {
        CGFloat x = size.width * (.22f + i * .14f), w = size.width * .05f, h = size.height * (.24f + (i == 1 ? .1f : 0)), base = size.height * .64f;
        CGContextFillRect(ctx, CGRectMake(x, base - h, w, h));
        UIBezierPath *roof = [UIBezierPath bezierPath];
        [roof moveToPoint:CGPointMake(x - w * .2f, base - h)]; [roof addLineToPoint:CGPointMake(x + w / 2, base - h - w * 1.4f)];
        [roof addLineToPoint:CGPointMake(x + w * 1.2f, base - h)]; [roof closePath]; [roof fill];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
// Serves the gallery's own https://gallery.invalid/ pictures after a short delay (the
// frame shows its loading state first); any other URL goes to the app's loader.
static void CGXGalleryInstallPictures(void) {
    static BOOL installed; if (installed) return; installed = YES;
    CGXVisualImageLoader previous = [[CGXVisualAnswerView imageLoader] copy]; // kept for the app's life
    [CGXVisualAnswerView setImageLoader:^(NSURL *url, CGFloat maxPixels, CGXVisualImageDone done) {
        if (![url.host isEqual:@"gallery.invalid"]) { if (previous) previous(url, maxPixels, done); else done(nil); return; }
        NSUInteger kind = [url.lastPathComponent hasPrefix:@"night"] ? 2 : [url.lastPathComponent hasPrefix:@"river"] ? 1 : 0;
        CGXVisualImageDone later = [[done copy] autorelease];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ later(kind == 2 ? nil : CGXGalleryPicture(kind, maxPixels)); });
    }];
}
static NSDictionary *CGXGalleryPicturesVisual(void) {
    NSDictionary *(^record)(NSString *, NSString *) = ^NSDictionary *(NSString *file, NSString *title) {
        NSString *u = [@"https://gallery.invalid/" stringByAppendingString:file];
        return @{@"componentName": @"AsyncImage", @"status": @"resolved", @"state": @{@"images": @[@{@"url": @"https://kazan.travel", @"content_url": u, @"thumbnail_url": u, @"title": title}]}};
    };
    NSDictionary *results = @{@"img1": record(@"kremlin.png", CGXKitL(@"Kazan Kremlin")), @"img2": record(@"river.png", CGXKitL(@"The Kazanka river")),
                              @"img3": record(@"night.png", CGXKitL(@"Kazan at night"))};
    return @{@"code": kVisualPicturesScript, @"constants": @{@"p0": CGXKitL(@"Kazan from the river and from the Kremlin walls:"), @"p1": CGXKitL(@"The last picture could not be loaded.")},
             @"appData": @{@"opGenui": @{@"componentResults": results}}};
}

@interface CGXGalleryVisualPage () <CGXAnswerCardViewDelegate> @end
@implementation CGXGalleryVisualPage
- (void)build {
    // Cite pills start with the site's icon: the gallery loads nothing, so each site's drawn tile.
    [CGXVisualAnswerView setSiteIconProvider:^UIImage *(NSURL *url) { return [CGXSourceRowView tileForSource:[CGXSourceItem sourceWithTitle:url.host host:url.host URL:nil]]; }];
    [self addCaption:CGXKitL(@"Visual answer")];
    CGXAnswerCardView *c = CGXCard(CGXKitL(@"## Museum visits in April\nThe layout script did not run, so the answer's **Markdown version** is shown."));
    c.visual = CGXGalleryVisual(kVisualScript);
    c.state = CGXAnswerDone; c.delegate = self;
    c.actionBar.actions = CGXAnswerActionCopy | CGXAnswerActionMore;
    [self addView:c];
    [self addNote:CGXKitL(@"The answer's script runs on the phone and is laid out natively: cards, figures, meters, a chart (touch it), a checklist whose button copies what is left, a table, a formula, a picture, a quote and links. Without Markdown the card shows the answer's text.")];
    [self addCaption:CGXKitL(@"When the script cannot run")];
    CGXAnswerCardView *f = CGXCard(CGXKitL(@"## Museum visits in April\nThe layout script did not run, so the answer's **Markdown version** is shown."));
    f.visual = CGXGalleryVisual(@"DIL.render(__dil.jsx(()=>{ return (;");
    f.state = CGXAnswerDone;
    [self addView:f];
    [self addNote:CGXKitL(@"A script that does not parse or fails shows the Markdown the answer carries for older clients.")];
    [self addCaption:CGXKitL(@"Unknown components")];
    CGXAnswerCardView *fb = CGXCard(CGXKitL(@"Trip plan: tickets are bought."));
    fb.visual = @{@"code": kVisualFallbackScript, @"constants": @{@"t": CGXKitL(@"Trip plan"), @"cb": CGXKitL(@"Buy train tickets"),
        @"fb": CGXKitL(@"Timeline: 3 events from May 2 to May 5."), @"fb2": CGXKitL(@"Map: Kazan Kremlin, Bauman Street.")}};
    fb.state = CGXAnswerDone;
    [self addView:fb];
    [self addNote:CGXKitL(@"A component this client does not know shows the fallback the answer carries for it, in its place among the known ones.")];
    [self addCaption:CGXKitL(@"Parts that cannot be drawn")];
    CGXAnswerCardView *wf = CGXCard(CGXKitL(@"Where the budget goes."));
    wf.visual = @{@"code": kVisualWidgetFallbackScript, @"constants": @{@"t": CGXKitL(@"Where the budget goes")},
        @"widgets": @{@"pie1": @{@"widget_type": @"charts_widget_v2", @"content": @{@"chartType": @"pie", @"title": CGXKitL(@"Trip budget"), @"nameKey": @"k", @"dataKey": @"v",
            @"data": @[@{@"k": CGXKitL(@"Tickets"), @"v": @18000}, @{@"k": CGXKitL(@"Hotel"), @"v": @24000}, @{@"k": CGXKitL(@"Food"), @"v": @9000}]}}}};
    wf.state = CGXAnswerDone;
    [self addView:wf];
    [self addNote:CGXKitL(@"A chart of a kind this client cannot draw shows its data as a table under its title; a part whose data never arrived says so. A picture that failed to load tries again when touched.")];
    [self addCaption:CGXKitL(@"Inputs")];
    CGXAnswerCardView *inp = CGXCard(CGXKitL(@"Trip cost calculator."));
    inp.visual = @{@"code": kVisualInputsScript, @"constants": @{@"t": CGXKitL(@"Trip cost"), @"cl": CGXKitL(@"Class"), @"eco": CGXKitL(@"Economy"), @"biz": CGXKitL(@"Business"),
        @"ci": CGXKitL(@"City"), @"kzn": CGXKitL(@"Kazan (the city)"), @"spb": CGXKitL(@"Saint Petersburg"), @"nn": CGXKitL(@"Nizhny Novgorod"), @"ekb": CGXKitL(@"Yekaterinburg"), @"sochi": CGXKitL(@"Sochi"),
        @"d": CGXKitL(@"Days"), @"b": CGXKitL(@"Checked baggage"), @"n": CGXKitL(@"Note"), @"np": CGXKitL(@"For example, with a child"), @"tot": CGXKitL(@"Total:"), @"locale": CGXKitL(@"en-US")}};
    inp.state = CGXAnswerDone; inp.delegate = self;
    [self addView:inp];
    [self addNote:CGXKitL(@"Inputs run the answer's own handlers: a select of a few short options is a segmented control, a longer one opens a sheet; a slider reports when released; a switch; a text field reports when editing ends.")];
    [self addCaption:CGXKitL(@"Markdown in a layout")];
    CGXAnswerCardView *mdc = CGXCard(CGXKitL(@"Packing list."));
    // Simulate a stream update that extends the text without changing the program.
    mdc.visual = @{@"code": kVisualMarkdownScript, @"constants": @{@"t": CGXKitL(@"Packing list"), @"md": @""}};
    mdc.visual = @{@"code": kVisualMarkdownScript, @"constants": @{@"t": CGXKitL(@"Packing list"), @"md": CGXKitL(@"- **Documents**: passport, tickets\n- *Clothes* for rain\n- Charger, see `power bank`")}};
    mdc.state = CGXAnswerDone;
    [self addView:mdc];
    [self addNote:CGXKitL(@"A Markdown component is drawn like an ordinary answer: lists, emphasis and code spans inside the layout.")];
    [self addCaption:CGXKitL(@"Carousel and flow")];
    CGXAnswerCardView *car = CGXCard(CGXKitL(@"Three walks in Kazan."));
    car.visual = @{@"code": kVisualCarouselScript, @"constants": @{@"t": CGXKitL(@"Three walks in Kazan"),
        @"a": CGXKitL(@"Kremlin"), @"ad": CGXKitL(@"Two hours, the towers and the embankment."), @"b": CGXKitL(@"Old Tatar Quarter"), @"bd": CGXKitL(@"Wooden houses and tea rooms."),
        @"c": CGXKitL(@"Bauman Street"), @"cd": CGXKitL(@"Shops, music and the bell tower."),
        @"f1": CGXKitL(@"History"), @"f2": CGXKitL(@"Food"), @"f3": CGXKitL(@"Architecture"), @"f4": CGXKitL(@"With children"), @"f5": CGXKitL(@"Evening")}};
    car.state = CGXAnswerDone;
    [self addView:car];
    [self addNote:CGXKitL(@"A carousel scrolls sideways, with the next card showing at the edge and dots under it; a flow puts its items side by side and wraps them onto new lines.")];
    [self addCaption:CGXKitL(@"Rows on a narrow screen")];
    CGXAnswerCardView *legend = CGXCard(CGXKitL(@"Active members by year."));
    legend.visual = @{@"code": kVisualLegendScript, @"constants": @{@"t": CGXKitL(@"Active members by year"), @"a": CGXKitL(@"Founders"), @"b": CGXKitL(@"2018 recruits"),
        @"c": CGXKitL(@"Fourth generation"), @"l": CGXKitL(@"Members who left before the hiatus"), @"r": CGXKitL(@"Returned for the anniversary concert")}};
    legend.state = CGXAnswerDone;
    [self addView:legend];
    [self addNote:CGXKitL(@"Items in a row shrink no narrower than their longest word; when even that does not fit, the row wraps onto another line instead of breaking a word.")];
    [self addCaption:CGXKitL(@"Pictures")];
    CGXGalleryInstallPictures();
    CGXAnswerCardView *pics = CGXCard(CGXKitL(@"Kazan from the river and from the Kremlin walls."));
    pics.visual = CGXGalleryPicturesVisual();
    pics.state = CGXAnswerDone; pics.delegate = self;
    [self addView:pics];
    [self addNote:CGXKitL(@"Pictures in an answer come from its image search results: each is a photo print, the thumbnail in a white border, and opens the picture when touched. A picture that cannot be loaded leaves its frame with a mark and the picture's description.")];
    [self addCaption:CGXKitL(@"Bar chart")];
    CGXChartView *bars = [[[CGXChartView alloc] initWithFrame:CGRectZero] autorelease];
    bars.chart = @{@"chartType": @"bar", @"xKey": @"d", @"series": @[@{@"dataKey": @"v", @"label": CGXKitL(@"Visitors a day")}],
                   @"data": @[@{@"d": CGXKitL(@"Mon"), @"v": @320}, @{@"d": CGXKitL(@"Tue"), @"v": @280}, @{@"d": CGXKitL(@"Wed"), @"v": @410}, @{@"d": CGXKitL(@"Thu"), @"v": @390}, @{@"d": CGXKitL(@"Fri"), @"v": @620}, @{@"d": CGXKitL(@"Sat"), @"v": @910}, @{@"d": CGXKitL(@"Sun"), @"v": @870}]};
    [self addInsetView:bars height:[bars heightForWidth:self.view.bounds.size.width - 20]];
    [self addCaption:CGXKitL(@"Formats, bands and scrolling")];
    // Thirty days of two series: revenue in euros, a target band and a reference line; the
    // plot shows ten days at a time and opens at the last one.
    NSMutableArray *days = [NSMutableArray array];
    for (int i = 0; i < 30; i++) [days addObject:@{@"d": [NSString stringWithFormat:@"%d", i + 1], @"shop": @(1800 + 900 * sin(i / 3.0) + i * 40), @"web": (i == 11 ? (id)[NSNull null] : @(1200 + 600 * cos(i / 4.0) + i * 55))}];
    CGXChartView *rev = [[[CGXChartView alloc] initWithFrame:CGRectZero] autorelease];
    rev.chart = @{@"chartType": @"line", @"xKey": @"d", @"valueFormat": @{@"style": @"currency", @"currency": @"EUR"}, @"visiblePoints": @10,
                  @"series": @[@{@"dataKey": @"shop", @"label": CGXKitL(@"Shop")}, @{@"dataKey": @"web", @"label": CGXKitL(@"Website")}],
                  @"bands": @[@{@"from": @2000, @"to": @2600, @"label": CGXKitL(@"Target"), @"color": @"success"}],
                  @"referenceLines": @[@{@"x": @"15", @"label": CGXKitL(@"Sale")}], @"data": days};
    [self addInsetView:rev height:[rev heightForWidth:self.view.bounds.size.width - 20]];
    [self addNote:CGXKitL(@"Values follow the answer's format (currency, percent, units). A band marks a target range, a dashed line an event. Tap a legend entry to hide its series. Long series scroll sideways and open at the latest day; a missing day leaves a gap.")];
}
- (void)answerCardDidChangeHeight:(CGXAnswerCardView *)card { [self relayout]; }
- (void)answerCard:(CGXAnswerCardView *)card didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title {
    [self presentViewController:[CGXImageViewerController navigationControllerWithImage:image caption:title delegate:nil] animated:YES completion:nil];
}
- (void)answerCard:(CGXAnswerCardView *)card didSelectLinkURL:(NSURL *)url title:(NSString *)title { CGXGalleryAlert(title, url.absoluteString); }
// open=3: the first chart's "Show larger" page.
- (void)openVariant:(NSNumber *)n {
    // open=5: the first answer still streaming: its tree is shown (provisional), "Show larger" waits, dimmed.
    if ([n intValue] == 5) { CGXAnswerCardView *card = (CGXAnswerCardView *)CGXGalleryFindView(self.view, [CGXAnswerCardView class]); card.state = CGXAnswerStreaming; [self relayout];
        UIView *box = CGXGalleryFindView(card, NSClassFromString(@"CGXVChartBox")); UIView *sv = box.superview; while (sv && ![sv isKindOfClass:[UIScrollView class]]) sv = sv.superview;
        if (box && sv) [(UIScrollView *)sv scrollRectToVisible:CGRectInset([box convertRect:box.bounds toView:sv], 0, -20) animated:NO];
        return; }
    // open=6: the page opens, the reader there hides the first series and picks the second
    // point, closes it: the inline chart shows the same (changes flow back).
    if ([n intValue] == 6) { [self openVariant:@3]; [self performSelector:@selector(changeChartPage) withObject:nil afterDelay:1.2]; return; }
    if ([n intValue] != 3 && [n intValue] != 4) return;
    UIView *box = CGXGalleryFindView(self.view, NSClassFromString(@"CGXVChartBox"));
    CGXButton *b = (CGXButton *)CGXGalleryFindView(box, [CGXButton class]);
    // open=4: as if the reader hid the second series and chose a point first; the page keeps both.
    CGXChartView *chart = (CGXChartView *)CGXGalleryFindView(box, [CGXChartView class]);
    if ([n intValue] == 4) chart.viewState = @{@"hidden": @[[chart.chart[@"series"] lastObject][@"dataKey"] ?: @""], @"selected": @3};
    [b sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (void)changeChartPage {
    CGXChartView *page = (CGXChartView *)CGXGalleryFindView(self.presentedViewController.view, [CGXChartView class]);
    page.viewState = @{@"hidden": @[[page.chart[@"series"] firstObject][@"dataKey"] ?: @""], @"selected": @1};
    [self performSelector:@selector(closeChartPage) withObject:nil afterDelay:1.0];
}
- (void)closeChartPage {
    [self dismissViewControllerAnimated:YES completion:^{
        UIView *box = CGXGalleryFindView(self.view, NSClassFromString(@"CGXVChartBox")); UIView *sv = box.superview; while (sv && ![sv isKindOfClass:[UIScrollView class]]) sv = sv.superview;
        if (box && sv) [(UIScrollView *)sv scrollRectToVisible:CGRectInset([box convertRect:box.bounds toView:sv], 0, -20) animated:NO];
    }];
}
- (void)answerCard:(CGXAnswerCardView *)card didExpandChart:(NSDictionary *)chart title:(NSString *)title {
    [CGXTheme presentFormSheet:[CGXChartViewController navigationControllerWithChart:chart title:title] fromViewController:self animated:YES completion:nil];
}
@end
