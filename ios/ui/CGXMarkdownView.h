// CGXMarkdownView — answer body as native views (app.css .md), laid out from the Markdown
// tree (CGXMarkdownDocument, CommonMark with GFM tables, task lists, strikethrough and
// autolinks): paragraphs with bold, italic, struck, inline code, links and source pills;
// headings; nested quotes and lists (any start number, task check marks); rules; tables
// with column alignment that scroll sideways; fenced code (CGXCodeBlockView, SVG drawn);
// formulas; pictures. Text size follows CGXTheme; colours follow the appearance.
#import <UIKit/UIKit.h>
#import "CGXCodeBlockView.h"
@class CGXMarkdownView;
@protocol CGXMarkdownViewDelegate <NSObject>
@optional
// A link was tapped: the link under the finger; a tap beside the links of a paragraph
// with several asks which one (action sheet). Validate the URL before opening it; the
// view only accepts http, https and mailto, cgxcite:N for the source pills that
// CGXContentResolveAnswer writes (N is its citation group) and cgxfollowup:N for the
// suggested follow-ups it places in the text (N into the row's follow-ups).
- (void)markdownView:(CGXMarkdownView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title;
// A picture was tapped (one that is not itself a link): show it in the image viewer.
// `fullURL` is the full-size picture when there is one (load it with the same loader).
- (void)markdownView:(CGXMarkdownView *)view didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title;
// A picture of a reference (one, or a row, grid or carousel) was tapped: the whole group in
// order, for a viewer that pages through it. items: {image (shown, may be absent), full
// (NSURL), title, attribution, page (NSURL), view}. Without this method it goes to the
// single-picture method.
- (void)markdownView:(CGXMarkdownView *)view didSelectPictures:(NSArray *)items index:(NSUInteger)index;
// The view's height changed by itself (a drawn SVG switched to its source or back).
- (void)markdownViewDidChangeHeight:(CGXMarkdownView *)view;
@end

// LaTeX as readable text (fractions as (a)/(b), Greek letters, ×, ≤, ², \\text{…}):
// formulas in answers and visual answers, without a math layout engine.
#ifdef __cplusplus
extern "C"
#endif
NSString *CGXMathReadableText(NSString *tex);

// Draws a small rounded picture over each room kept for one in a UILabel's text: a no-break
// space carrying `attribute`, kerned to `inset` + `side` points. Call from -drawTextInRect:
// after super; `icon` turns the attribute's value into the picture (nil: nothing drawn).
// The text is laid out again with Core Text to find each place.
#ifdef __cplusplus
extern "C"
#endif
void CGXDrawInlineIcons(NSAttributedString *text, CGRect rect, CGFloat width, NSString *attribute, CGFloat side, CGFloat inset, UIImage *(^icon)(id value));
// Source pills are drawn as address tokens: a light glossy capsule with a darker rim behind
// each run of text that has CGXSourceTokenAttribute, line by line, kept inside `height`
// (the label's own). Call before drawing the text; the text keeps a few points of room at
// both ends (kern) for the capsule's round ends.
extern NSString *const CGXSourceTokenAttribute;
// The attributes of a token's text: `font` for it, `body` the text's around it.
#ifdef __cplusplus
extern "C"
#endif
NSDictionary *CGXSourceTokenStyle(UIFont *body, UIFont *font);
#ifdef __cplusplus
extern "C"
#endif
void CGXDrawSourceTokens(NSAttributedString *text, CGRect rect, CGFloat width, CGFloat height);
// The text laid out and painted by Core Text alone (fonts, colours, underlines, kerning,
// line heights), from the top of `rect`, with its source tokens and, when `attribute` and
// `icon` are given, its inline icons: the tokens then sit exactly on the words UIKit would
// otherwise wrap differently. CGXCoreTextHeight is the height of that layout at `width`.
#ifdef __cplusplus
extern "C"
#endif
void CGXDrawCoreText(NSAttributedString *text, CGRect rect, NSString *attribute, CGFloat side, CGFloat inset, UIImage *(^icon)(id value));
#ifdef __cplusplus
extern "C"
#endif
CGFloat CGXCoreTextHeight(NSAttributedString *text, CGFloat width);
// A picture as a photo print on the desk: square corners, a white border and a soft shadow,
// all inside `bounds`. Returns the rectangle left for the picture itself.
#ifdef __cplusplus
extern "C"
#endif
CGRect CGXDrawPhotoPrint(CGRect bounds);

@interface CGXMarkdownView : UIView
@property (nonatomic, copy) NSString *markdown;
@property (nonatomic, copy) NSSet *citationURLs; // source links use compact site labels
// One icon per source pill, cgxcite:N → pillIcons[N] (a UIImage, or NSNull for none): each
// pill keeps room for its site's icon before the name. Another set of icons only redraws.
@property (nonatomic, copy) NSArray *pillIcons;
// The pictures of the answer's content references, for ![](cgx-picture:N) in the text
// (CGXContentResolveAnswer): {layout: carousel / bento / full_width / inline, images:
// [{thumb, full, page, title, attribution, width, height}]}. Loaded with
// +[CGXVisualAnswerView imageLoader]; without a loader they show their placeholder.
@property (nonatomic, copy) NSArray *pictures;
// Views placed where the text has ![](cgx-part:N): partViews[N], once, between blocks and
// as wide as the text (-heightForWidth: or -sizeThatFits:). The caller keeps the views.
@property (nonatomic, copy) NSArray *partViews;
@property (nonatomic, assign) BOOL copyCodeEnabled;   // "Copy" in code headers
@property (nonatomic, assign) BOOL showsCursor;       // streaming: ▌ after the last text
@property (nonatomic, assign) BOOL cursorOn;          // blink phase (cheap: recolours one label)
@property (nonatomic, assign) id<CGXCodeBlockViewDelegate> codeDelegate;
@property (nonatomic, assign) id<CGXMarkdownViewDelegate> linkDelegate; // nil: links are styled only
@property (nonatomic, readonly) NSArray *links; // NSDictionary {title, url} in reading order
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)reload; // re-render after text size or appearance changes
// The picture under a view that -hitTest: found (a long press), or nil: {image (shown),
// full (NSURL: the picture to export, at full size), title, attribution, page (NSURL),
// view}. A picture that is a link, or not shown yet, has none.
- (NSDictionary *)pictureForView:(UIView *)view;
// Markers removed, links by their label (the prototype's plain-text renderer, S.plain).
+ (NSString *)plainTextFromMarkdown:(NSString *)markdown;
// Readable text for Copy and VoiceOver (CGXMarkdownDocumentReadableText): no Markdown
// markers, code kept verbatim, links as "title (url)", source pills by their label,
// list items with "•" or their number, table cells separated by tabs, math as TeX.
+ (NSString *)readableTextFromMarkdown:(NSString *)markdown;
// The answer as HTML when it has a table (nil otherwise): copy puts it beside the readable
// text, so a rich editor gets the table and a plain paste the tab-separated cells.
+ (NSString *)tableHTMLFromMarkdown:(NSString *)markdown;
// The text block under root that carries url as a link (a source pill, a link), for
// VoiceOver to return to after what the link opened closes; nil when none shows it.
+ (UIView *)viewShowingLink:(NSURL *)url inView:(UIView *)root;
@end
