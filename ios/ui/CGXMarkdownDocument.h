// CGXMarkdownDocument — an answer's Markdown as a syntax tree, without UIKit (host-testable).
//
// md4c (CommonMark with GFM tables, task lists, strikethrough and autolinks) parses the
// text; this file turns its events into CGXMDNode objects that CGXMarkdownView lays out
// and that the readable text (copy, VoiceOver) is built from. Math never reaches md4c:
// \(…\), \[…\], $$…$$ and the service's $begin:math:…$ markers are cut out first (outside
// code) and come back as math nodes, so a dollar sign in prose stays a dollar sign.
// Raw HTML stays text, except <br> (a line break) and the <sup>/<sub>/<u> tags around text.
#import <Foundation/Foundation.h>

typedef enum {
    CGXMDNodeDocument,
    // Blocks
    CGXMDNodeParagraph, CGXMDNodeHeading, CGXMDNodeQuote, CGXMDNodeList, CGXMDNodeItem,
    CGXMDNodeCode, CGXMDNodeRule, CGXMDNodeTable, CGXMDNodeRow, CGXMDNodeCell, CGXMDNodeMathBlock, CGXMDNodeHTMLBlock,
    // Inline
    CGXMDNodeText, CGXMDNodeSoftBreak, CGXMDNodeHardBreak, CGXMDNodeEmphasis, CGXMDNodeStrong, CGXMDNodeStrike,
    CGXMDNodeUnderline, CGXMDNodeInlineCode, CGXMDNodeLink, CGXMDNodeImage, CGXMDNodeMath
} CGXMDNodeType;

typedef enum { CGXMDAlignNone, CGXMDAlignLeft, CGXMDAlignCenter, CGXMDAlignRight } CGXMDAlign;

@interface CGXMDNode : NSObject {
@public
    CGXMDNodeType type;
    NSMutableArray *children;   // CGXMDNode
    NSString *text;             // Text, InlineCode, Code (the exact body), Math / MathBlock (TeX), HTMLBlock
    NSString *url, *title;      // Link (href), Image (src); title attribute
    NSString *language;         // Code: the first word of the info string ("" when none)
    NSUInteger level;           // Heading 1…6
    NSUInteger start;           // ordered List: its first number
    BOOL ordered, tight;        // List
    int task;                   // Item: 0 not a task, 1 open, 2 done
    BOOL header;                // Row / Cell in the table head
    CGXMDAlign align;           // Cell
    BOOL open;                  // Code fence or MathBlock not closed yet (the text is still arriving)
}
// Read the fields above directly (n->type, n->text): -type and -text would clash with
// Foundation's methods of the same name when the receiver is an `id`.
- (NSArray *)children;
// The node and everything under it as one string: equal signatures render equally.
- (NSString *)signature;
// The inline text as plain characters (emphasis dropped, links by their label, math as TeX).
- (NSString *)plainText;
@end

#ifdef __cplusplus
extern "C" {
#endif
// The tree of `markdown` (never nil; an empty document for nil or empty text).
CGXMDNode *CGXMarkdownParse(NSString *markdown);
// The document as text to read or copy: headings and paragraphs on their own lines, list
// items with "• " or their number, table cells separated by tabs, links as "title (url)",
// code as written, math as its TeX source in \( \) or \[ \].
NSString *CGXMarkdownDocumentReadableText(CGXMDNode *document);
// The same with links by their label alone (the answer card's plain-text mode).
NSString *CGXMarkdownDocumentPlainText(CGXMDNode *document);
// The document as HTML for rich paste targets (copy puts it next to the readable text):
// text escaped (&amp; &lt; &gt; &quot;), tables with <th> and text-align, http(s) and
// mailto links and pictures only, math as its TeX in \( \) or \[ \].
NSString *CGXMarkdownDocumentHTML(CGXMDNode *document);
// YES when the document has a table anywhere (where copying the HTML adds something).
BOOL CGXMarkdownDocumentHasTable(CGXMDNode *document);
#ifdef __cplusplus
}
#endif

// A formula's TeX as iosMath (CGXMathFormula) can typeset it: commands it does not know
// rewritten to near equivalents (\dfrac → \frac, align → aligned, \operatorname → \mathrm,
// \lvert → |, \tag{n} → (n) …) and decorations it cannot draw removed (\color, \cancel,
// \big…). A formula wrapped whole in \boxed{} loses the wrapper and sets *boxed. nil for
// a formula nested deeper than 32 groups: it stays readable text.
NSString *CGXMathTeXForTypesetting(NSString *tex, BOOL *boxed);
