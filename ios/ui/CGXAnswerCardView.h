// CGXAnswerCardView — an assistant answer (app.css .msg.asst .card): white card
// without a name (every answer is the assistant's), a reasoning row ("Thinking"
// shimmers like "slide to unlock" while the answer is prepared; expandable steps), body text,
// part views (e.g. CGXPartPlaceholderView), cut-off note or "Continue answer",
// and an CGXActionBar. Long press: system Copy (+ "Select Text" when enabled).
#import <UIKit/UIKit.h>
#import "CGXActionBar.h"
#import "CGXMarkdownView.h"

typedef enum {
    CGXAnswerDone = 0,   // finished: action bar, long-press menu
    CGXAnswerThinking,   // reasoning running (busy lamp) or waiting dots
    CGXAnswerStreaming,  // text arriving, blinking cursor
    CGXAnswerCut         // interrupted: note, or Continue pill when available
} CGXAnswerState;

typedef enum {
    CGXAnswerTextRaw = 0,  // text shown as is (default)
    CGXAnswerTextPlain,    // Markdown markers removed
    CGXAnswerTextMarkdown  // CGXMarkdownView (lists, code, tables…)
} CGXAnswerTextMode;

@class CGXAnswerCardView;
@protocol CGXAnswerCardViewDelegate <NSObject>
@optional
- (void)answerCard:(CGXAnswerCardView *)card didSelectAction:(CGXAnswerAction)action;
- (void)answerCardDidToggleReasoning:(CGXAnswerCardView *)card; // height changed: relayout
- (void)answerCardDidTapContinue:(CGXAnswerCardView *)card;
// The cut note's own action (cutActionTitle) was tapped, for example "Check".
- (void)answerCardDidTapCutAction:(CGXAnswerCardView *)card;
- (void)answerCardDidRequestSelect:(CGXAnswerCardView *)card;
// Long-press Copy. Implement to route the copy yourself (e.g. through the app's
// content.copy); otherwise the card puts -readableText on the pasteboard.
- (void)answerCardDidRequestCopy:(CGXAnswerCardView *)card;
// A link in the Markdown body was tapped. Validate before opening.
- (void)answerCard:(CGXAnswerCardView *)card didSelectLinkURL:(NSURL *)url title:(NSString *)title;
// A visual answer's Cite pill: the sources it stands for ({url (NSURL), title, site?, snippet?}).
- (void)answerCard:(CGXAnswerCardView *)card didSelectSources:(NSArray *)sources;
// A visual answer's chart asked for its own page ("Show larger").
- (void)answerCard:(CGXAnswerCardView *)card didExpandChart:(NSDictionary *)chart title:(NSString *)title;
// The visual answer changed its height (a checkbox or button in it): relayout.
- (void)answerCardDidChangeHeight:(CGXAnswerCardView *)card;
// A picture in the visual answer was tapped (CGXVisualAnswerView): show it in the
// image viewer; `fullURL` is the full-size picture to load, when there is one.
- (void)answerCard:(CGXAnswerCardView *)card didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title;
// A picture of a group in the text: CGXMarkdownView's markdownView:didSelectPictures:index:.
- (void)answerCard:(CGXAnswerCardView *)card didSelectPictures:(NSArray *)items index:(NSUInteger)index;
// A long press on a picture (in the text or the visual answer), instead of the Copy callout:
// its actions. picture: CGXMarkdownView's -pictureForView: ({image, full, title,
// attribution, page, view}).
- (void)answerCard:(CGXAnswerCardView *)card didLongPressPicture:(NSDictionary *)picture;
// A suggested follow-up under the answer was tapped (followUps[index]): put its prompt in
// the message field. Only called while followUpsEnabled.
- (void)answerCard:(CGXAnswerCardView *)card didSelectFollowUpAtIndex:(NSUInteger)index;
@end

@interface CGXAnswerCardView : UIView
@property (nonatomic, assign) CGXAnswerState state;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) CGXAnswerTextMode textMode;
@property (nonatomic, assign) BOOL copyCodeEnabled;      // "Copy" on code blocks
@property (nonatomic, assign) id<CGXCodeBlockViewDelegate> codeDelegate;
@property (nonatomic, copy) NSString *assistantName;    // "ChatGPT"; VoiceOver only: every answer is the assistant's, so no name is drawn
@property (nonatomic, assign) BOOL showsReasoning;      // reasoning status row
@property (nonatomic, copy) NSString *reasoningTitle;   // "Thinking" / "Thought for 4 s · searched the web"
@property (nonatomic, copy) NSArray *reasoningSteps;    // NSString list, shown when expanded
@property (nonatomic, assign) BOOL reasoningExpanded;
@property (nonatomic, copy) NSArray *partViews;         // views with -heightForWidth: or sizeThatFits:
// Parts that come before the body (work the answer did first, such as a code run), under the
// header and above the text; shown and hidden like partViews. Not also in partViews.
@property (nonatomic, copy) NSArray *leadingPartViews;
// YES: partViews show while the answer is thinking or streaming too (an image being made);
// by default they appear only when it is done.
@property (nonatomic, assign) BOOL partsWhileRunning;
@property (nonatomic, assign) BOOL continueAvailable;   // Cut: pill instead of the note
@property (nonatomic, copy) NSString *cutNoteText;      // "The answer is incomplete"
// Cut: a small pill under the note for what this answer's problem needs, for
// example "Check" when its send result is unknown. The note stays (and wraps)
// and "Continue answer" is not offered while it is set.
@property (nonatomic, copy) NSString *cutActionTitle;
@property (nonatomic, assign) BOOL copyMenuEnabled;     // long-press callout, default YES
@property (nonatomic, assign) BOOL selectMenuEnabled;   // adds "Select Text"
@property (nonatomic, copy) NSSet *citationURLs;
// Site icons of the source pills (CGXMarkdownView pillIcons).
@property (nonatomic, copy) NSArray *pillIcons;
- (void)redrawSiteIcons; // a site icon arrived: the visual answer's Cite pills draw it
// Pictures of the answer's references for ![](cgx-picture:N) (CGXMarkdownView.pictures);
// a tap on one calls answerCard:didSelectImage:fullURL:title:.
@property (nonatomic, copy) NSArray *pictures;
// Part views the text places itself, ![](cgx-part:N) → inlinePartViews[N] (NSNull for none);
// CGXMarkdownView.partViews. Views here must not also be in partViews.
@property (nonatomic, copy) NSArray *inlinePartViews;
// A visual answer (metadata.model_dil_v2): {code, constants, appData, widgets}.
// In Markdown mode a finished answer shows it natively (CGXVisualAnswerView); when
// the script does not run, the card shows -text (the answer's fallback Markdown).
// Copy and Select always use -text.
@property (nonatomic, copy) NSDictionary *visual;
// Suggested follow-ups (NSString labels) under a finished answer, above the action bar
// (CGXFollowUpListView). followUpsEnabled NO (an older answer) shows them grey, untappable.
@property (nonatomic, copy) NSArray *followUps;
@property (nonatomic, assign) BOOL followUpsEnabled;
@property (nonatomic, readonly) BOOL showsVisual;
@property (nonatomic, readonly) CGXActionBar *actionBar; // configure actions/sources/pager on it
@property (nonatomic, assign) id<CGXAnswerCardViewDelegate> delegate;
// What Copy copies: the answer without Markdown markers (code kept verbatim,
// links as "title (url)"); the raw text in CGXAnswerTextRaw mode.
- (NSString *)readableText;
- (CGFloat)heightForWidth:(CGFloat)width; // full row incl. 12 pt gap below
// Memory: drops the text bitmaps of a card that is off screen (they are drawn
// again when it comes back). The app calls it for cards kept for scrolling back.
- (void)discardRenderedText;
@end
