// CGXCodeBlockView — fenced code in an answer (app.css .code): dark green panel,
// uppercase language header with optional "Copy", monospaced body
// that scrolls sideways, highlighted by language (CGXCodeHighlight).
#import <UIKit/UIKit.h>

@class CGXCodeBlockView;
@protocol CGXCodeBlockViewDelegate <NSObject>
@optional
- (void)codeBlockViewDidCopy:(CGXCodeBlockView *)view; // text is already on the pasteboard
// "Copy" tapped. Return NO to copy yourself (e.g. the app's content.copyCode); the kit
// then leaves the pasteboard alone and does not call -codeBlockViewDidCopy:.
- (BOOL)codeBlockViewShouldCopy:(CGXCodeBlockView *)view;
@end

@interface CGXCodeBlockView : UIView
- (id)initWithCode:(NSString *)code language:(NSString *)language;
@property (nonatomic, readonly) NSString *code;
@property (nonatomic, assign) BOOL copyEnabled;
// Zero-based position among the non-empty fenced blocks of the Markdown it came from
// (set by CGXMarkdownView); -1 for an empty block or a block made outside Markdown.
@property (nonatomic, assign) NSInteger blockIndex;
@property (nonatomic, assign) id<CGXCodeBlockViewDelegate> delegate;
// A second header action, left of "Copy", in the same light bold type: another view
// of this code (a Mermaid fence's "Diagram"). The button is the action's sender; the
// target is not retained. A nil title removes it.
- (void)setSwitchTitle:(NSString *)title accessibilityLabel:(NSString *)label target:(id)target action:(SEL)action;
- (CGFloat)heightForWidth:(CGFloat)width;
+ (UIFont *)codeFont; // Menlo when present, Courier on iOS 6; scaled with the text size
@end
