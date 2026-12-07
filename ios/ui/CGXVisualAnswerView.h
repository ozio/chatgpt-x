// CGXVisualAnswerView — a "visual answer" laid out natively: the element tree a
// model_dil_v2 script renders (CGXDILScript), as the official app shows it instead
// of plain Markdown. Covers the tags answers use:
//   text (size xs…xl, weight, colour token or #hex, textAlign, inline spans),
//   title (sm…3xl), caption, bold/italic/code spans, math (LaTeX shown as text),
//   box (padding, gap, background token or #hex, radius sm…xl/full, border, clip,
//   width/height/size in px or %, flex, align), row (gap, align, justify, spacer),
//   grid/grid-item (columns), card, divider, spacer, icon (CGXGlyph or drawn
//   marks), list/list-item (bullet, number, none), table/table-row/table-cell
//   (the Markdown table: wide tables scroll), blockquote, svg (CGXSVGView),
//   checkbox and button (handlers run in the script; the view re-renders),
//   and the components Link, Cite (a compact source link), Entity (its name),
//   AsyncImage / Image / image (a picture in a rounded frame, see +setImageLoader:)
//   and __chatgptClientDefinedWidget (a chart, CGXChartView).
// Unknown tags show their children. Light and dark, the five text sizes, VoiceOver.
#import <UIKit/UIKit.h>
@class CGXDILScript, CGXVisualAnswerView;

@protocol CGXVisualAnswerViewDelegate <NSObject>
@optional
// A link or a source was tapped. Validate before opening; only http(s) is passed.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title;
// A Cite pill was tapped: the sources it stands for, each {url (NSURL), title, site?,
// snippet?, published?}. Without this the pill opens its link (a chooser for several).
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectSources:(NSArray *)sources;
// "Show larger" under a chart: its data (the widget content) and title, for its own page
// (CGXChartViewController). Without this method the button is not shown.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didExpandChart:(NSDictionary *)chart title:(NSString *)title;
// A checkbox or button changed the answer; its height may differ now: relayout.
- (void)visualAnswerViewDidChangeHeight:(CGXVisualAnswerView *)view;
// A button copied text (GenUI.copy). Without this the view copies to the
// pasteboard itself and shows a "Copied" HUD.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didCopyText:(NSString *)text;
// A picture was tapped: open it in the image viewer. `image` is what the frame
// shows (maybe a thumbnail); `fullURL`, when there is one, is the full-size
// picture, an allowed asset URL (load it with the same loader).
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectImage:(UIImage *)image fullURL:(NSURL *)fullURL title:(NSString *)title;
// A picture of a gallery (a box whose children each show one picture): its pictures in reading order, each
// {image?, full?, title?, view}, opened at index, as CGXMarkdownView's picture groups.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectPictures:(NSArray *)items index:(NSUInteger)index;
@end

// Loads a remote picture for the view. Called on the main thread with an https URL
// the answer's own data allows (see -genui), and the largest side in pixels it needs;
// call `done` on the main thread, once, with nil when it failed. The app installs it;
// without a loader pictures show their "image unavailable" mark.
typedef void (^CGXVisualImageDone)(UIImage *image);
typedef void (^CGXVisualImageLoader)(NSURL *url, CGFloat maxPixels, CGXVisualImageDone done);

@interface CGXVisualAnswerView : UIView
// Runs the script and shows its tree. The view keeps the script (state for
// checkboxes) and runs its handlers. -rendered is NO when it failed: show the
// answer's fallback Markdown instead.
@property (nonatomic, retain) CGXDILScript *script;
// Or a tree given directly (no handlers): @{type, props, children} / NSString.
@property (nonatomic, copy) NSArray *nodes;
// appData.opGenui.componentResults: what Cite, Link and Entity resolve to
// (by their __resolutionId): {componentName, state: {...}, safe_urls}.
@property (nonatomic, copy) NSDictionary *components;
// The whole appData.opGenui: componentResults (sets -components), componentData,
// modelDataBindings, modelDataBindingSafeUrls. Pictures resolve through it, and
// only the asset URLs it approves are loaded, as in the official renderer.
@property (nonatomic, copy) NSDictionary *genui;
// invocationId → client-defined widget data ({widget_type, content}), e.g. a chart.
@property (nonatomic, copy) NSDictionary *widgets;
@property (nonatomic, readonly) BOOL rendered;
// A provisional tree: the answer is still streaming. Local controls (checkboxes,
// switches, fields) work and keep their values into the final answer; what leaves the
// answer for a page of its own ("Show larger") waits, dimmed, until this is NO.
@property (nonatomic, assign) BOOL provisional;
@property (nonatomic, assign) id<CGXVisualAnswerViewDelegate> delegate;
- (CGFloat)heightForWidth:(CGFloat)width;
- (NSString *)readableText; // the visible text in reading order (VoiceOver, tests)
- (void)reload;             // re-render after text size or appearance changes
// The picture under a view that -hitTest: found (a long press), or nil: {image, full, title, view}.
- (NSDictionary *)pictureForView:(UIView *)view;
+ (void)setImageLoader:(CGXVisualImageLoader)loader;
+ (NSDictionary *)imageDiagnostics; // picture frames by outcome: url, untrusted, loading, pending, failed, no_record (diagnostics)
+ (CGXVisualImageLoader)imageLoader;
// A Cite pill starts with its first source's site icon when the app installs a provider:
// called while drawing, on the main thread, with the source's https URL; return the icon now
// (a cached favicon or a drawn tile) or nil. After an icon arrives call -redrawSiteIcons.
+ (void)setSiteIconProvider:(UIImage *(^)(NSURL *url))provider;
- (void)redrawSiteIcons;
@end
