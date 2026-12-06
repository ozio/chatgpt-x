// CGXCodeHighlight — token classes for code in answers, by language, without UIKit
// (host-testable). One pass over the text: comments, strings (with escapes and
// triple quotes), numbers, keywords, types and markup tags, each language with its own
// comment marks and words. Unknown languages get the common C-like rules, so an
// unlabelled block still reads well. Nothing is evaluated; overlapping tokens never occur.
#import <Foundation/Foundation.h>

typedef enum {
    CGXCodeTokenKeyword = 1, CGXCodeTokenString, CGXCodeTokenComment, CGXCodeTokenNumber, CGXCodeTokenType, CGXCodeTokenTag
} CGXCodeToken;

#ifdef __cplusplus
extern "C" {
#endif
// The language a fence info word names, normalised: "py" → "python", "objective-c" →
// "objc", "sh"/"zsh"/"shell"/"console" → "bash", "ts"/"tsx"/"jsx" → "javascript"…
// "" when the word is empty.
NSString *CGXCodeLanguage(NSString *info);
// Tokens of `code` in `language` (any spelling CGXCodeLanguage takes) in text order:
// NSArray of @[NSValue range, NSNumber CGXCodeToken]. Stops after `limit` characters
// (long code keeps its plain colour past it).
NSArray *CGXCodeTokens(NSString *code, NSString *language, NSUInteger limit);
#ifdef __cplusplus
}
#endif
