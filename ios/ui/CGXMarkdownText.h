// CGXMarkdownText — Foundation-only text helpers of CGXMarkdownView (host-testable).
// Backslash escapes: "\" before ASCII punctuation (!"#$%&'()*+,-./:;<=>?@[\]^_`{|}~) shows the
// character itself and never starts emphasis, code or a link. Inside `inline code` and ``` fences
// a backslash stays literal (code and copyCode/source text are never changed).
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
BOOL CGXMarkdownIsRule(NSString *line); // a standalone thematic separator, outside fences
BOOL CGXMarkdownEscapable(unichar c);                                   // ASCII punctuation
NSRange CGXMarkdownFindUnescaped(NSString *s, NSString *token, NSRange range); // token not preceded by an odd run of '\'
NSString *CGXMarkdownUnescape(NSString *s);                             // "\." → "." (text outside code only)
NSString *CGXMarkdownPlainText(NSString *markdown);                     // +[CGXMarkdownView plainTextFromMarkdown:]
NSString *CGXMarkdownReadableText(NSString *markdown);                  // +[CGXMarkdownView readableTextFromMarkdown:]
// One compiled expression per pattern and options for the life of the process (thread-safe;
// NSRegularExpression is immutable). Compiling is the expensive part on an A5.
NSRegularExpression *CGXCachedRegex(NSString *pattern, NSRegularExpressionOptions options);
#ifdef __cplusplus
}
#endif
