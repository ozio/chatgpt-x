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
//   and the components Link, Cite (a compact source link), Entity (its name) and
//   __chatgptClientDefinedWidget (a chart, CGXChartView).
// Unknown tags show their children. Light and dark, the five text sizes, VoiceOver.
#import <UIKit/UIKit.h>
@class CGXDILScript, CGXVisualAnswerView;

@protocol CGXVisualAnswerViewDelegate <NSObject>
@optional
// A link or a source was tapped. Validate before opening; only http(s) is passed.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title;
// A checkbox or button changed the answer; its height may differ now: relayout.
- (void)visualAnswerViewDidChangeHeight:(CGXVisualAnswerView *)view;
// A button copied text (GenUI.copy). Without this the view copies to the
// pasteboard itself and shows a "Copied" HUD.
- (void)visualAnswerView:(CGXVisualAnswerView *)view didCopyText:(NSString *)text;
@end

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
// invocationId → client-defined widget data ({widget_type, content}), e.g. a chart.
@property (nonatomic, copy) NSDictionary *widgets;
@property (nonatomic, readonly) BOOL rendered;
@property (nonatomic, assign) id<CGXVisualAnswerViewDelegate> delegate;
- (CGFloat)heightForWidth:(CGFloat)width;
- (NSString *)readableText; // the visible text in reading order (VoiceOver, tests)
- (void)reload;             // re-render after text size or appearance changes
@end
