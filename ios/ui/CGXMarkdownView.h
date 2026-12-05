// CGXMarkdownView — answer body as native views (app.css .md): paragraphs with
// bold/italic/inline code/links, ## and ### headings, bullet and numbered lists,
// quotes, thematic rules, tables and fenced code (CGXCodeBlockView). Text size follows CGXTheme;
// colours follow the appearance. Use +plainTextFromMarkdown: for plain text.
#import <UIKit/UIKit.h>
#import "CGXCodeBlockView.h"
@class CGXMarkdownView;
@protocol CGXMarkdownViewDelegate <NSObject>
@optional
// A link was tapped. A tap on a paragraph/list item/cell with one link selects it;
// with several, the view first asks which one (action sheet). Validate the URL
// before opening it; the view only accepts http, https and mailto.
- (void)markdownView:(CGXMarkdownView *)view didSelectLinkURL:(NSURL *)url title:(NSString *)title;
@end

// LaTeX as readable text (fractions as (a)/(b), Greek letters, ×, ≤, ², \\text{…}):
// formulas in answers and visual answers, without a math layout engine.
#ifdef __cplusplus
extern "C"
#endif
NSString *CGXMathReadableText(NSString *tex);

@interface CGXMarkdownView : UIView
@property (nonatomic, copy) NSString *markdown;
@property (nonatomic, copy) NSSet *citationURLs; // source links use compact site labels
@property (nonatomic, assign) BOOL copyCodeEnabled;   // "Копировать" in code headers
@property (nonatomic, assign) BOOL showsCursor;       // streaming: ▌ after the last text
@property (nonatomic, assign) BOOL cursorOn;          // blink phase (cheap: recolours one label)
@property (nonatomic, assign) id<CGXCodeBlockViewDelegate> codeDelegate;
@property (nonatomic, assign) id<CGXMarkdownViewDelegate> linkDelegate; // nil: links are styled only
@property (nonatomic, readonly) NSArray *links; // NSDictionary {title, url} in reading order
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)reload; // re-render after text size or appearance changes
// Markers removed, as the prototype's plain-text renderer (S.plain).
+ (NSString *)plainTextFromMarkdown:(NSString *)markdown;
// Readable text for Copy: no Markdown markers, code kept verbatim, links as
// "title (url)", list bullets "•", table cells separated by tabs.
+ (NSString *)readableTextFromMarkdown:(NSString *)markdown;
@end
