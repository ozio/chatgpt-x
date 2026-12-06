// CGXMarkdownText — compiled regular expressions shared by the kit (code highlighting,
// SVG transforms, LaTeX as readable text). Markdown itself is parsed by md4c
// (CGXMarkdownDocument).
#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
// One compiled expression per pattern and options for the life of the process (thread-safe;
// NSRegularExpression is immutable). Compiling is the expensive part on an A5.
NSRegularExpression *CGXCachedRegex(NSString *pattern, NSRegularExpressionOptions options);
#ifdef __cplusplus
}
#endif
