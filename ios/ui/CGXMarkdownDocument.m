#import "CGXMarkdownDocument.h"
#include "md4c.h"
#include "entity.h"

// Math stand-ins: U+E300 n U+E301 inline, U+E302 n U+E303 display (n = index into the
// formulas cut out of the source). They are private-use characters md4c passes through.
static const unichar CGXMDMathInline = 0xE300, CGXMDMathInlineEnd = 0xE301, CGXMDMathDisplay = 0xE302, CGXMDMathDisplayEnd = 0xE303;

@implementation CGXMDNode
- (id)init { if ((self = [super init])) children = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [children release]; [text release]; [url release]; [title release]; [language release]; [super dealloc]; }
- (NSArray *)children { return children; }
static CGXMDNode *CGXMDMake(CGXMDNodeType t) { CGXMDNode *n = [[[CGXMDNode alloc] init] autorelease]; n->type = t; return n; }

static void CGXMDSign(CGXMDNode *n, NSMutableString *o) {
    [o appendFormat:@"(%d", n->type];
    if (n->level) [o appendFormat:@" h%lu", (unsigned long)n->level];
    if (n->ordered) [o appendFormat:@" o%lu%@", (unsigned long)n->start, n->tight ? @"t" : @""]; else if (n->type == CGXMDNodeList) [o appendString:n->tight ? @" ut" : @" u"];
    if (n->task) [o appendFormat:@" k%d", n->task];
    if (n->header) [o appendString:@" H"];
    if (n->align) [o appendFormat:@" a%d", n->align];
    if (n->open) [o appendString:@" open"];
    if (n->language) [o appendFormat:@" l%lu:%@", (unsigned long)n->language.length, n->language];
    if (n->url) [o appendFormat:@" u%lu:%@", (unsigned long)n->url.length, n->url];
    if (n->title) [o appendFormat:@" t%lu:%@", (unsigned long)n->title.length, n->title];
    if (n->text) [o appendFormat:@" x%lu:%@", (unsigned long)n->text.length, n->text];
    for (CGXMDNode *c in n->children) CGXMDSign(c, o);
    [o appendString:@")"];
}
- (NSString *)signature { NSMutableString *o = [NSMutableString string]; CGXMDSign(self, o); return o; }

static void CGXMDPlain(CGXMDNode *n, NSMutableString *o) {
    switch (n->type) {
        case CGXMDNodeText: case CGXMDNodeInlineCode: [o appendString:n->text ?: @""]; return;
        case CGXMDNodeSoftBreak: [o appendString:@" "]; return;
        case CGXMDNodeHardBreak: [o appendString:@"\n"]; return;
        case CGXMDNodeMath: [o appendFormat:@"\\(%@\\)", n->text ?: @""]; return;
        case CGXMDNodeMathBlock: [o appendFormat:@"\\[%@\\]", n->text ?: @""]; return;
        default: for (CGXMDNode *c in n->children) CGXMDPlain(c, o);
    }
}
- (NSString *)plainText { NSMutableString *o = [NSMutableString string]; CGXMDPlain(self, o); return o; }
@end

#pragma mark - Math

static BOOL CGXMDLineStart(NSString *s, NSUInteger i) {
    while (i > 0) { unichar c = [s characterAtIndex:i - 1]; if (c == '\n') return YES; if (c != ' ' && c != '\t') return NO; i--; }
    return YES;
}
// Where `closer` occurs from `from` on, not past a blank line unless `blocks` (display math may span them).
static NSUInteger CGXMDFindCloser(NSString *s, NSString *closer, NSUInteger from, BOOL blocks) {
    NSRange r = [s rangeOfString:closer options:0 range:NSMakeRange(from, s.length - from)];
    if (r.location == NSNotFound) return NSNotFound;
    if (!blocks && [s rangeOfString:@"\n\n" options:0 range:NSMakeRange(from, r.location - from)].location != NSNotFound) return NSNotFound;
    return r.location;
}
// A fence line: up to any indentation, then three or more backticks or tildes. Returns the run
// (character and length) or 0.
static NSUInteger CGXMDFence(NSString *s, NSUInteger lineStart, unichar *mark) {
    NSUInteger i = lineStart, n = s.length;
    while (i < n && ([s characterAtIndex:i] == ' ' || [s characterAtIndex:i] == '\t')) i++;
    if (i >= n) return 0;
    unichar c = [s characterAtIndex:i];
    if (c != '`' && c != '~') return 0;
    NSUInteger k = i; while (k < n && [s characterAtIndex:k] == c) k++;
    if (k - i < 3) return 0;
    *mark = c; return k - i;
}

// The source with every formula outside code replaced by a stand-in; the formulas go to
// `tex` (and their original spelling to `raw`, for a stand-in that ends up inside code).
static NSString *CGXMDCutMath(NSString *s, NSMutableArray *tex, NSMutableArray *raw, NSMutableIndexSet *open) {
    if ([s rangeOfString:@"\\("].location == NSNotFound && [s rangeOfString:@"\\["].location == NSNotFound && [s rangeOfString:@"$$"].location == NSNotFound && [s rangeOfString:@"$begin:math:"].location == NSNotFound) return s;
    NSMutableString *o = [NSMutableString stringWithCapacity:s.length];
    NSUInteger i = 0, n = s.length; unichar fence = 0; NSUInteger fenceLength = 0;
    while (i < n) {
        if (i == 0 || [s characterAtIndex:i - 1] == '\n') { // fences are recognised per line
            unichar mark = 0; NSUInteger run = CGXMDFence(s, i, &mark);
            NSRange eol = [s rangeOfString:@"\n" options:0 range:NSMakeRange(i, n - i)];
            NSUInteger end = eol.location == NSNotFound ? n : NSMaxRange(eol);
            if (fence) {
                if (run >= fenceLength && mark == fence) { NSString *rest = [[s substringWithRange:NSMakeRange(i, end - i)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; if ([[rest stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:[NSString stringWithCharacters:&mark length:1]]] length] == 0) fence = 0; }
                [o appendString:[s substringWithRange:NSMakeRange(i, end - i)]]; i = end; continue;
            }
            if (run) { fence = mark; fenceLength = run; [o appendString:[s substringWithRange:NSMakeRange(i, end - i)]]; i = end; continue; }
        }
        unichar c = [s characterAtIndex:i];
        if (c == '`') { // a code span is copied as it is
            NSUInteger k = i; while (k < n && [s characterAtIndex:k] == '`') k++;
            NSString *ticks = [s substringWithRange:NSMakeRange(i, k - i)];
            NSUInteger close = CGXMDFindCloser(s, ticks, k, NO);
            NSUInteger end = close == NSNotFound ? k : close + ticks.length;
            [o appendString:[s substringWithRange:NSMakeRange(i, end - i)]]; i = end; continue;
        }
        if (c == '\\' && i + 1 < n && [s characterAtIndex:i + 1] == '\\') { [o appendString:@"\\\\"]; i += 2; continue; }
        NSString *opener = nil, *closer = nil; BOOL display = NO;
        if (c == '\\' && i + 1 < n && [s characterAtIndex:i + 1] == '(') { opener = @"\\("; closer = @"\\)"; }
        else if (c == '\\' && i + 1 < n && [s characterAtIndex:i + 1] == '[') { opener = @"\\["; closer = @"\\]"; display = YES; }
        else if (c == '$' && i + 1 < n && [s characterAtIndex:i + 1] == '$') { opener = @"$$"; closer = @"$$"; display = YES; }
        else if (c == '$' && [s rangeOfString:@"$begin:math:text$" options:NSAnchoredSearch range:NSMakeRange(i, n - i)].location == i) { opener = @"$begin:math:text$"; closer = @"$end:math:text$"; }
        else if (c == '$' && [s rangeOfString:@"$begin:math:display$" options:NSAnchoredSearch range:NSMakeRange(i, n - i)].location == i) { opener = @"$begin:math:display$"; closer = @"$end:math:display$"; display = YES; }
        if (!opener) { [o appendFormat:@"%C", c]; i++; continue; }
        NSUInteger body = i + opener.length, close = CGXMDFindCloser(s, closer, body, display);
        BOOL unclosed = close == NSNotFound;
        // A display formula that opens a line and has not closed yet is still arriving: it
        // runs to the end of the text. Anything else unclosed is ordinary text.
        if (unclosed && !(display && CGXMDLineStart(s, i))) { [o appendString:opener]; i = body; continue; }
        NSUInteger end = unclosed ? n : close;
        NSString *formula = [[s substringWithRange:NSMakeRange(body, end - body)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!formula.length && !unclosed) { [o appendString:[s substringWithRange:NSMakeRange(i, close + closer.length - i)]]; i = close + closer.length; continue; }
        NSUInteger index = tex.count;
        [tex addObject:formula];
        [raw addObject:[s substringWithRange:NSMakeRange(i, (unclosed ? n : close + closer.length) - i)]];
        if (unclosed) [open addIndex:index];
        [o appendFormat:@"%C%lu%C", (unichar)(display ? CGXMDMathDisplay : CGXMDMathInline), (unsigned long)index, (unichar)(display ? CGXMDMathDisplayEnd : CGXMDMathInlineEnd)];
        i = unclosed ? n : close + closer.length;
    }
    return o;
}

#pragma mark - md4c events

typedef struct {
    NSMutableArray *stack;      // CGXMDNode, the document at the bottom
    NSArray *tex, *raw;
    NSIndexSet *open;
    BOOL head;                  // inside the table head
} CGXMDContext;

static NSString *CGXMDString(const MD_CHAR *text, MD_SIZE size) {
    NSString *s = [[[NSString alloc] initWithBytes:text length:size encoding:NSUTF8StringEncoding] autorelease];
    return s ?: @"�";
}
static NSString *CGXMDAttribute(const MD_ATTRIBUTE *a) { return a && a->text ? CGXMDString(a->text, a->size) : nil; }
static CGXMDNode *CGXMDTop(CGXMDContext *x) { return [x->stack lastObject]; }

static void CGXMDAppendText(CGXMDContext *x, NSString *s) {
    if (!s.length) return;
    CGXMDNode *top = CGXMDTop(x), *last = [top->children lastObject];
    if (last && last->type == CGXMDNodeText) { NSString *joined = [last->text stringByAppendingString:s]; [last->text release]; last->text = [joined copy]; return; }
    CGXMDNode *t = CGXMDMake(CGXMDNodeText); t->text = [s copy]; [top->children addObject:t];
}
// Text with math stand-ins: text runs and math nodes (a display formula stays inline here
// and is lifted out of its paragraph afterwards).
static void CGXMDAppendProse(CGXMDContext *x, NSString *s) {
    NSUInteger i = 0, n = s.length, from = 0;
    while (i < n) {
        unichar c = [s characterAtIndex:i];
        if (c != CGXMDMathInline && c != CGXMDMathDisplay) { i++; continue; }
        unichar endMark = c == CGXMDMathInline ? CGXMDMathInlineEnd : CGXMDMathDisplayEnd;
        NSUInteger k = i + 1; while (k < n && [s characterAtIndex:k] >= '0' && [s characterAtIndex:k] <= '9') k++;
        if (k >= n || [s characterAtIndex:k] != endMark || k == i + 1) { i++; continue; }
        NSUInteger index = (NSUInteger)[[s substringWithRange:NSMakeRange(i + 1, k - i - 1)] integerValue];
        if (index >= x->tex.count) { i++; continue; }
        CGXMDAppendText(x, [s substringWithRange:NSMakeRange(from, i - from)]);
        CGXMDNode *m = CGXMDMake(c == CGXMDMathInline ? CGXMDNodeMath : CGXMDNodeMathBlock);
        m->text = [[x->tex objectAtIndex:index] copy]; m->open = [x->open containsIndex:index];
        [CGXMDTop(x)->children addObject:m];
        i = from = k + 1;
    }
    CGXMDAppendText(x, [s substringFromIndex:from]);
}
// Inside code a stand-in goes back to what was written.
static NSString *CGXMDRestoreMath(CGXMDContext *x, NSString *s) {
    if (!x->raw.count) return s;
    NSMutableString *o = nil;
    for (NSUInteger index = 0; index < x->raw.count; index++)
        for (int d = 0; d < 2; d++) {
            NSString *mark = [NSString stringWithFormat:@"%C%lu%C", (unichar)(d ? CGXMDMathDisplay : CGXMDMathInline), (unsigned long)index, (unichar)(d ? CGXMDMathDisplayEnd : CGXMDMathInlineEnd)];
            if ([(o ?: s) rangeOfString:mark].location == NSNotFound) continue;
            if (!o) o = [[s mutableCopy] autorelease];
            [o replaceOccurrencesOfString:mark withString:[x->raw objectAtIndex:index] options:0 range:NSMakeRange(0, o.length)];
        }
    return o ?: s;
}

static NSString *CGXMDCodepoint(unsigned cp) {
    if (cp == 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return @"�";
    if (cp < 0x10000) { unichar c = (unichar)cp; return [NSString stringWithCharacters:&c length:1]; }
    cp -= 0x10000; unichar pair[2] = {(unichar)(0xD800 + (cp >> 10)), (unichar)(0xDC00 + (cp & 0x3FF))};
    return [NSString stringWithCharacters:pair length:2];
}
static NSString *CGXMDEntity(const MD_CHAR *text, MD_SIZE size) {
    if (size >= 4 && text[1] == '#') {
        BOOL hex = text[2] == 'x' || text[2] == 'X';
        unsigned long cp = strtoul([CGXMDString(text + (hex ? 3 : 2), size - (hex ? 4 : 3)) UTF8String], NULL, hex ? 16 : 10);
        return CGXMDCodepoint((unsigned)MIN(cp, 0x110000UL));
    }
    const ENTITY *e = entity_lookup(text, size);
    if (!e) return CGXMDString(text, size);
    NSString *s = CGXMDCodepoint(e->codepoints[0]);
    return e->codepoints[1] ? [s stringByAppendingString:CGXMDCodepoint(e->codepoints[1])] : s;
}

static BOOL CGXMDIsInline(CGXMDNode *n) { return n->type >= CGXMDNodeText; }
static void CGXMDTrimBreaks(NSMutableArray *inline_);
// md4c gives the items of a tight list bare inline content; wrapping each run in a paragraph
// means an item always holds blocks.
static void CGXMDWrapInline(CGXMDNode *item) {
    BOOL any = NO; for (CGXMDNode *c in item->children) if (CGXMDIsInline(c)) { any = YES; break; }
    if (!any) return;
    NSMutableArray *out = [NSMutableArray array]; CGXMDNode *para = nil;
    for (CGXMDNode *c in item->children) {
        if (!CGXMDIsInline(c)) { if (para) { CGXMDTrimBreaks(para->children); if (para->children.count) [out addObject:para]; para = nil; } [out addObject:c]; continue; }
        if (!para) para = CGXMDMake(CGXMDNodeParagraph);
        [para->children addObject:c];
    }
    if (para) { CGXMDTrimBreaks(para->children); if (para->children.count) [out addObject:para]; }
    [item->children setArray:out];
}

static int CGXMDEnterBlock(MD_BLOCKTYPE t, void *detail, void *data) {
    CGXMDContext *x = data; CGXMDNode *n = nil;
    switch (t) {
        case MD_BLOCK_DOC: return 0;
        case MD_BLOCK_THEAD: x->head = YES; return 0;
        case MD_BLOCK_TBODY: x->head = NO; return 0;
        case MD_BLOCK_QUOTE: n = CGXMDMake(CGXMDNodeQuote); break;
        case MD_BLOCK_UL: n = CGXMDMake(CGXMDNodeList); n->tight = ((MD_BLOCK_UL_DETAIL *)detail)->is_tight != 0; break;
        case MD_BLOCK_OL: n = CGXMDMake(CGXMDNodeList); n->ordered = YES; n->start = ((MD_BLOCK_OL_DETAIL *)detail)->start; n->tight = ((MD_BLOCK_OL_DETAIL *)detail)->is_tight != 0; break;
        case MD_BLOCK_LI: { MD_BLOCK_LI_DETAIL *d = detail; n = CGXMDMake(CGXMDNodeItem); if (d->is_task) n->task = d->task_mark == ' ' ? 1 : 2; break; }
        case MD_BLOCK_HR: n = CGXMDMake(CGXMDNodeRule); break;
        case MD_BLOCK_H: n = CGXMDMake(CGXMDNodeHeading); n->level = ((MD_BLOCK_H_DETAIL *)detail)->level; break;
        case MD_BLOCK_CODE: { MD_BLOCK_CODE_DETAIL *d = detail; n = CGXMDMake(CGXMDNodeCode); n->language = [(CGXMDAttribute(&d->lang) ?: @"") copy]; n->text = [@"" copy]; break; }
        case MD_BLOCK_HTML: n = CGXMDMake(CGXMDNodeHTMLBlock); n->text = [@"" copy]; break;
        case MD_BLOCK_P: n = CGXMDMake(CGXMDNodeParagraph); break;
        case MD_BLOCK_TABLE: n = CGXMDMake(CGXMDNodeTable); break;
        case MD_BLOCK_TR: n = CGXMDMake(CGXMDNodeRow); n->header = x->head; break;
        case MD_BLOCK_TH: case MD_BLOCK_TD: {
            MD_BLOCK_TD_DETAIL *d = detail; n = CGXMDMake(CGXMDNodeCell); n->header = t == MD_BLOCK_TH;
            n->align = d->align == MD_ALIGN_LEFT ? CGXMDAlignLeft : d->align == MD_ALIGN_CENTER ? CGXMDAlignCenter : d->align == MD_ALIGN_RIGHT ? CGXMDAlignRight : CGXMDAlignNone;
            break;
        }
    }
    if (n) [x->stack addObject:n];
    return 0;
}
static int CGXMDLeaveBlock(MD_BLOCKTYPE t, void *detail, void *data) {
    CGXMDContext *x = data; (void)detail;
    if (t == MD_BLOCK_DOC || t == MD_BLOCK_THEAD || t == MD_BLOCK_TBODY || x->stack.count < 2) return 0;
    CGXMDNode *n = [[CGXMDTop(x) retain] autorelease];
    [x->stack removeLastObject];
    if (n->type == CGXMDNodeItem) CGXMDWrapInline(n);
    if (n->type == CGXMDNodeCode && [n->text hasSuffix:@"\n"]) { NSString *body = [n->text substringToIndex:n->text.length - 1]; [n->text release]; n->text = [body copy]; }
    [CGXMDTop(x)->children addObject:n];
    return 0;
}
static int CGXMDEnterSpan(MD_SPANTYPE t, void *detail, void *data) {
    CGXMDContext *x = data; CGXMDNode *n = nil;
    switch (t) {
        case MD_SPAN_EM: n = CGXMDMake(CGXMDNodeEmphasis); break;
        case MD_SPAN_STRONG: n = CGXMDMake(CGXMDNodeStrong); break;
        case MD_SPAN_DEL: n = CGXMDMake(CGXMDNodeStrike); break;
        case MD_SPAN_U: n = CGXMDMake(CGXMDNodeUnderline); break;
        case MD_SPAN_CODE: n = CGXMDMake(CGXMDNodeInlineCode); n->text = [@"" copy]; break;
        case MD_SPAN_A: { MD_SPAN_A_DETAIL *d = detail; n = CGXMDMake(CGXMDNodeLink); n->url = [(CGXMDAttribute(&d->href) ?: @"") copy]; NSString *ti = CGXMDAttribute(&d->title); if (ti.length) n->title = [ti copy]; break; }
        case MD_SPAN_IMG: { MD_SPAN_IMG_DETAIL *d = detail; n = CGXMDMake(CGXMDNodeImage); n->url = [(CGXMDAttribute(&d->src) ?: @"") copy]; NSString *ti = CGXMDAttribute(&d->title); if (ti.length) n->title = [ti copy]; break; }
        default: n = CGXMDMake(CGXMDNodeEmphasis); break; // math and wiki links are not enabled
    }
    [x->stack addObject:n];
    return 0;
}
static int CGXMDLeaveSpan(MD_SPANTYPE t, void *detail, void *data) {
    CGXMDContext *x = data; (void)t; (void)detail;
    if (x->stack.count < 2) return 0;
    CGXMDNode *n = [[CGXMDTop(x) retain] autorelease];
    [x->stack removeLastObject];
    [CGXMDTop(x)->children addObject:n];
    return 0;
}
static int CGXMDText(MD_TEXTTYPE t, const MD_CHAR *text, MD_SIZE size, void *data) {
    CGXMDContext *x = data; CGXMDNode *top = CGXMDTop(x);
    switch (t) {
        case MD_TEXT_NULLCHAR: CGXMDAppendText(x, @"�"); break;
        case MD_TEXT_BR: [top->children addObject:CGXMDMake(CGXMDNodeHardBreak)]; break;
        case MD_TEXT_SOFTBR: [top->children addObject:CGXMDMake(CGXMDNodeSoftBreak)]; break;
        case MD_TEXT_ENTITY: if (top->type == CGXMDNodeCode || top->type == CGXMDNodeInlineCode) goto code; CGXMDAppendText(x, CGXMDEntity(text, size)); break;
        case MD_TEXT_CODE: code: {
            NSString *s = CGXMDRestoreMath(x, CGXMDString(text, size));
            if (top->type == CGXMDNodeCode || top->type == CGXMDNodeInlineCode || top->type == CGXMDNodeHTMLBlock) { NSString *joined = [top->text stringByAppendingString:s]; [top->text release]; top->text = [joined copy]; }
            else CGXMDAppendText(x, s);
            break;
        }
        case MD_TEXT_HTML: {
            NSString *tag = [[CGXMDString(text, size) lowercaseString] stringByReplacingOccurrencesOfString:@" " withString:@""];
            if (top->type == CGXMDNodeHTMLBlock) { NSString *joined = [top->text stringByAppendingString:CGXMDString(text, size)]; [top->text release]; top->text = [joined copy]; break; }
            if ([tag isEqual:@"<br>"] || [tag isEqual:@"<br/>"]) { [top->children addObject:CGXMDMake(CGXMDNodeHardBreak)]; break; }
            if ([@[@"<sup>", @"</sup>", @"<sub>", @"</sub>", @"<u>", @"</u>", @"<b>", @"</b>", @"<i>", @"</i>", @"<em>", @"</em>", @"<strong>", @"</strong>"] containsObject:tag]) break;
            CGXMDAppendText(x, CGXMDString(text, size));
            break;
        }
        default: CGXMDAppendProse(x, CGXMDString(text, size)); break;
    }
    return 0;
}

#pragma mark - Tree

static BOOL CGXMDIsBreak(CGXMDNode *n) { return n->type == CGXMDNodeSoftBreak || n->type == CGXMDNodeHardBreak; }
static void CGXMDTrimBreaks(NSMutableArray *inline_) {
    while (inline_.count && CGXMDIsBreak([inline_ objectAtIndex:0])) [inline_ removeObjectAtIndex:0];
    while (inline_.count && CGXMDIsBreak([inline_ lastObject])) [inline_ removeLastObject];
    CGXMDNode *first = inline_.count ? [inline_ objectAtIndex:0] : nil, *last = [inline_ lastObject];
    if (first && first->type == CGXMDNodeText) {
        NSUInteger k = 0; while (k < first->text.length && [NSCharacterSet.whitespaceCharacterSet characterIsMember:[first->text characterAtIndex:k]]) k++;
        if (k == first->text.length) { [inline_ removeObjectAtIndex:0]; if (first == last) return; } else if (k) { NSString *t = [first->text substringFromIndex:k]; [first->text release]; first->text = [t copy]; }
    }
    if (last && last->type == CGXMDNodeText) {
        NSUInteger k = last->text.length; while (k > 0 && [NSCharacterSet.whitespaceCharacterSet characterIsMember:[last->text characterAtIndex:k - 1]]) k--;
        if (!k) [inline_ removeLastObject]; else if (k < last->text.length) { NSString *t = [last->text substringToIndex:k]; [last->text release]; last->text = [t copy]; }
    }
}
// A display formula inside a paragraph splits it: text before, the formula as a block, text after.
static void CGXMDLiftDisplayMath(CGXMDNode *block) {
    NSMutableArray *out = nil;
    for (NSUInteger k = 0; k < block->children.count; k++) {
        CGXMDNode *c = [block->children objectAtIndex:k];
        if (c->type == CGXMDNodeParagraph) {
            BOOL has = NO; for (CGXMDNode *i in c->children) if (i->type == CGXMDNodeMathBlock) { has = YES; break; }
            if (has) {
                if (!out) out = [NSMutableArray arrayWithArray:[block->children subarrayWithRange:NSMakeRange(0, k)]];
                CGXMDNode *para = CGXMDMake(CGXMDNodeParagraph);
                for (CGXMDNode *i in c->children) {
                    if (i->type != CGXMDNodeMathBlock) { [para->children addObject:i]; continue; }
                    CGXMDTrimBreaks(para->children); if (para->children.count) [out addObject:para];
                    [out addObject:i]; para = CGXMDMake(CGXMDNodeParagraph);
                }
                CGXMDTrimBreaks(para->children); if (para->children.count) [out addObject:para];
                continue;
            }
        } else if (c->type != CGXMDNodeCode && c->type != CGXMDNodeTable && c->type != CGXMDNodeHeading) CGXMDLiftDisplayMath(c);
        [out addObject:c];
    }
    if (out) [block->children setArray:out];
}

CGXMDNode *CGXMarkdownParse(NSString *markdown) {
    CGXMDNode *doc = CGXMDMake(CGXMDNodeDocument);
    if (![markdown isKindOfClass:NSString.class] || !markdown.length) return doc;
    NSMutableArray *tex = [NSMutableArray array], *raw = [NSMutableArray array]; NSMutableIndexSet *open = [NSMutableIndexSet indexSet];
    NSString *source = CGXMDCutMath(markdown, tex, raw, open);
    NSData *utf8 = [source dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:YES];
    CGXMDContext x = { [NSMutableArray arrayWithObject:doc], tex, raw, open, NO };
    MD_PARSER parser = {0, MD_FLAG_TABLES | MD_FLAG_STRIKETHROUGH | MD_FLAG_TASKLISTS | MD_FLAG_PERMISSIVEURLAUTOLINKS | MD_FLAG_PERMISSIVEWWWAUTOLINKS | MD_FLAG_NOHTMLBLOCKS,
                        CGXMDEnterBlock, CGXMDLeaveBlock, CGXMDEnterSpan, CGXMDLeaveSpan, CGXMDText, NULL, NULL};
    if (md_parse(utf8.bytes, (MD_SIZE)utf8.length, &parser, &x) != 0) { // never expected: show the text as one paragraph
        [doc->children removeAllObjects];
        CGXMDNode *p = CGXMDMake(CGXMDNodeParagraph), *t = CGXMDMake(CGXMDNodeText); t->text = [markdown copy]; [p->children addObject:t]; [doc->children addObject:p];
    }
    CGXMDLiftDisplayMath(doc);
    return doc;
}

#pragma mark - Readable text

static BOOL CGXMDInternalURL(NSString *u) { return [u hasPrefix:@"cgxcite:"] || [u hasPrefix:@"cgxfollowup:"] || [u hasPrefix:@"cgx-picture:"]; }
static void CGXMDReadInline(CGXMDNode *n, NSMutableString *o, BOOL urls) {
    switch (n->type) {
        case CGXMDNodeLink: {
            NSMutableString *label = [NSMutableString string]; for (CGXMDNode *c in n->children) CGXMDReadInline(c, label, urls);
            NSString *l = [label stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"  "]];
            if (!urls || CGXMDInternalURL(n->url) || !n->url.length || [l isEqual:n->url] || [[@"mailto:" stringByAppendingString:l] isEqual:n->url] || [[@"http://" stringByAppendingString:l] isEqual:n->url]) [o appendString:l];
            else [o appendFormat:@"%@ (%@)", l, n->url];
            return;
        }
        case CGXMDNodeImage: { NSMutableString *alt = [NSMutableString string]; for (CGXMDNode *c in n->children) CGXMDReadInline(c, alt, urls); [o appendString:alt]; return; }
        case CGXMDNodeText: case CGXMDNodeInlineCode: [o appendString:n->text ?: @""]; return;
        case CGXMDNodeSoftBreak: [o appendString:@" "]; return;
        case CGXMDNodeHardBreak: [o appendString:@"\n"]; return;
        case CGXMDNodeMath: [o appendFormat:@"\\(%@\\)", n->text ?: @""]; return;
        case CGXMDNodeMathBlock: [o appendFormat:@"\\[%@\\]", n->text ?: @""]; return;
        default: for (CGXMDNode *c in n->children) CGXMDReadInline(c, o, urls);
    }
}
static void CGXMDReadBlocks(NSArray *blocks, NSString *indent, NSMutableArray *lines, BOOL tight, BOOL urls);
static void CGXMDReadBlock(CGXMDNode *b, NSString *indent, NSMutableArray *lines, BOOL urls) {
    switch (b->type) {
        case CGXMDNodeParagraph: case CGXMDNodeHeading: {
            NSMutableString *o = [NSMutableString string]; for (CGXMDNode *c in b->children) CGXMDReadInline(c, o, urls);
            NSString *t = [o stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            for (NSString *l in [t componentsSeparatedByString:@"\n"]) [lines addObject:[indent stringByAppendingString:l]];
            return;
        }
        case CGXMDNodeCode: case CGXMDNodeHTMLBlock: for (NSString *l in [(b->text ?: @"") componentsSeparatedByString:@"\n"]) [lines addObject:[indent stringByAppendingString:l]]; return;
        case CGXMDNodeMathBlock: [lines addObject:[NSString stringWithFormat:@"%@\\[%@\\]", indent, b->text ?: @""]]; return;
        case CGXMDNodeRule: [lines addObject:@""]; return;
        case CGXMDNodeQuote: CGXMDReadBlocks(b->children, indent, lines, NO, urls); return;
        case CGXMDNodeTable:
            for (CGXMDNode *row in b->children) {
                NSMutableArray *cells = [NSMutableArray array];
                for (CGXMDNode *cell in row->children) { NSMutableString *o = [NSMutableString string]; for (CGXMDNode *c in cell->children) CGXMDReadInline(c, o, urls); [cells addObject:[[o stringByReplacingOccurrencesOfString:@"\n" withString:@" "] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]]; }
                [lines addObject:[indent stringByAppendingString:[cells componentsJoinedByString:@"\t"]]];
            }
            return;
        case CGXMDNodeList: {
            NSUInteger number = b->start;
            for (CGXMDNode *item in b->children) {
                NSString *mark = b->ordered ? [NSString stringWithFormat:@"%lu. ", (unsigned long)number++] : @"• ";
                if (item->task) mark = [mark stringByAppendingString:item->task == 2 ? @"☑ " : @"☐ "];
                NSMutableArray *inner = [NSMutableArray array];
                CGXMDReadBlocks(item->children, @"", inner, b->tight, urls);
                if (!inner.count) [inner addObject:@""];
                [lines addObject:[NSString stringWithFormat:@"%@%@%@", indent, mark, [inner objectAtIndex:0]]];
                for (NSUInteger k = 1; k < inner.count; k++) [lines addObject:[inner[k] length] ? [NSString stringWithFormat:@"%@  %@", indent, inner[k]] : @""];
            }
            return;
        }
        default: return;
    }
}
static void CGXMDReadBlocks(NSArray *blocks, NSString *indent, NSMutableArray *lines, BOOL tight, BOOL urls) {
    for (NSUInteger k = 0; k < blocks.count; k++) {
        if (k && !tight) [lines addObject:@""];
        CGXMDReadBlock([blocks objectAtIndex:k], indent, lines, urls);
    }
}
static NSString *CGXMDDocumentText(CGXMDNode *document, BOOL urls) {
    NSMutableArray *lines = [NSMutableArray array];
    CGXMDReadBlocks(document->children, @"", lines, NO, urls);
    NSString *s = [lines componentsJoinedByString:@"\n"];
    while ([s rangeOfString:@"\n\n\n"].location != NSNotFound) s = [s stringByReplacingOccurrencesOfString:@"\n\n\n" withString:@"\n\n"];
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
NSString *CGXMarkdownDocumentReadableText(CGXMDNode *document) { return CGXMDDocumentText(document, YES); }
NSString *CGXMarkdownDocumentPlainText(CGXMDNode *document) { return CGXMDDocumentText(document, NO); }

static NSString *CGXMDEscapeHTML(NSString *s) {
    NSMutableString *m = [NSMutableString stringWithCapacity:s.length + 8];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '&') [m appendString:@"&amp;"]; else if (c == '<') [m appendString:@"&lt;"]; else if (c == '>') [m appendString:@"&gt;"]; else if (c == '"') [m appendString:@"&quot;"];
        else [m appendFormat:@"%C", c];
    }
    return m;
}
static BOOL CGXMDHTMLSafeURL(NSString *u, BOOL image) {
    NSURL *link = u ? [NSURL URLWithString:u] : nil; NSString *s = [link.scheme lowercaseString];
    return [s isEqualToString:@"https"] || [s isEqualToString:@"http"] || (!image && [s isEqualToString:@"mailto"]);
}
static void CGXMDHTML(CGXMDNode *n, NSMutableString *o, NSUInteger depth) {
    if (depth > 48) { [o appendString:CGXMDEscapeHTML([n plainText] ?: @"")]; return; }
    NSString *tag = nil, *attrs = @"";
    switch (n->type) {
        case CGXMDNodeText: [o appendString:CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeSoftBreak: [o appendString:@"\n"]; return;
        case CGXMDNodeHardBreak: [o appendString:@"<br>"]; return;
        case CGXMDNodeInlineCode: [o appendFormat:@"<code>%@</code>", CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeMath: [o appendFormat:@"\\(%@\\)", CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeMathBlock: [o appendFormat:@"<p>\\[%@\\]</p>\n", CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeHTMLBlock: [o appendFormat:@"<p>%@</p>\n", CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeCode: [o appendFormat:@"<pre><code>%@</code></pre>\n", CGXMDEscapeHTML(n->text ?: @"")]; return;
        case CGXMDNodeRule: [o appendString:@"<hr>\n"]; return;
        case CGXMDNodeImage: {
            if (CGXMDHTMLSafeURL(n->url, YES)) [o appendFormat:@"<img src=\"%@\" alt=\"%@\">", CGXMDEscapeHTML(n->url), CGXMDEscapeHTML([n plainText] ?: @"")];
            else [o appendString:CGXMDEscapeHTML([n plainText] ?: @"")]; // the answer's own pictures (cgx-picture:N) have no address to give
            return;
        }
        case CGXMDNodeLink:
            if (!CGXMDHTMLSafeURL(n->url, NO)) { for (CGXMDNode *c in n->children) CGXMDHTML(c, o, depth + 1); return; } // a source pill: its label
            tag = @"a"; attrs = [NSString stringWithFormat:@" href=\"%@\"", CGXMDEscapeHTML(n->url)]; break;
        case CGXMDNodeParagraph: tag = @"p"; break;
        case CGXMDNodeHeading: tag = [NSString stringWithFormat:@"h%lu", (unsigned long)MAX(1, MIN(6, n->level))]; break;
        case CGXMDNodeQuote: tag = @"blockquote"; break;
        case CGXMDNodeList: tag = n->ordered ? @"ol" : @"ul"; if (n->ordered && n->start != 1) attrs = [NSString stringWithFormat:@" start=\"%lu\"", (unsigned long)n->start]; break;
        case CGXMDNodeItem: tag = @"li"; break;
        case CGXMDNodeTable: tag = @"table"; break;
        case CGXMDNodeRow: tag = @"tr"; break;
        case CGXMDNodeCell:
            tag = n->header ? @"th" : @"td";
            if (n->align != CGXMDAlignNone) attrs = [NSString stringWithFormat:@" style=\"text-align:%@\"", n->align == CGXMDAlignLeft ? @"left" : n->align == CGXMDAlignCenter ? @"center" : @"right"];
            break;
        case CGXMDNodeEmphasis: tag = @"em"; break;
        case CGXMDNodeStrong: tag = @"strong"; break;
        case CGXMDNodeStrike: tag = @"s"; break;
        case CGXMDNodeUnderline: tag = @"u"; break;
        default: for (CGXMDNode *c in n->children) CGXMDHTML(c, o, depth + 1); return;
    }
    [o appendFormat:@"<%@%@>", tag, attrs];
    if (n->type == CGXMDNodeItem && n->task) [o appendString:n->task == 2 ? @"\u2611 " : @"\u2610 "];
    for (CGXMDNode *c in n->children) CGXMDHTML(c, o, depth + 1);
    BOOL block = n->type == CGXMDNodeParagraph || n->type == CGXMDNodeHeading || n->type == CGXMDNodeQuote || n->type == CGXMDNodeList || n->type == CGXMDNodeItem || n->type == CGXMDNodeTable || n->type == CGXMDNodeRow;
    [o appendFormat:@"</%@>%@", tag, block ? @"\n" : @""];
}
NSString *CGXMarkdownDocumentHTML(CGXMDNode *document) {
    NSMutableString *o = [NSMutableString string];
    for (CGXMDNode *c in document->children) CGXMDHTML(c, o, 0);
    return [o stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}
static BOOL CGXMDHasTable(CGXMDNode *n, NSUInteger depth) {
    if (n->type == CGXMDNodeTable) return YES;
    if (depth > 48) return NO;
    for (CGXMDNode *c in n->children) if (CGXMDHasTable(c, depth + 1)) return YES;
    return NO;
}
BOOL CGXMarkdownDocumentHasTable(CGXMDNode *document) { return document && CGXMDHasTable(document, 0); }

// The end of the brace group that opens at `open` (a "{"), or NSNotFound.
static NSUInteger CGXMathGroupEnd(NSString *s, NSUInteger open) {
    NSInteger depth = 0;
    for (NSUInteger i = open; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '\\') { i++; continue; }
        if (c == '{') depth++;
        else if (c == '}' && --depth == 0) return i;
    }
    return NSNotFound;
}
// Replaces each `\name{a}{b}…` (`args` groups) with what `make` builds from the groups.
static NSString *CGXMathRewrite(NSString *s, NSString *name, NSUInteger args, NSString *(^make)(NSArray *groups)) {
    NSString *command = [@"\\" stringByAppendingString:name];
    NSMutableString *out = [NSMutableString string]; NSUInteger at = 0;
    while (at < s.length) {
        NSRange r = [s rangeOfString:command options:0 range:NSMakeRange(at, s.length - at)];
        NSUInteger after = NSMaxRange(r);
        if (r.location == NSNotFound) break;
        if (after < s.length && isalpha([s characterAtIndex:after])) { [out appendString:[s substringWithRange:NSMakeRange(at, after - at)]]; at = after; continue; } // a longer command
        NSMutableArray *groups = [NSMutableArray array]; NSUInteger end = after;
        for (NSUInteger k = 0; k < args; k++) {
            while (end < s.length && [s characterAtIndex:end] == ' ') end++;
            NSUInteger close = end < s.length && [s characterAtIndex:end] == '{' ? CGXMathGroupEnd(s, end) : NSNotFound;
            if (close == NSNotFound) { groups = nil; break; }
            [groups addObject:[s substringWithRange:NSMakeRange(end + 1, close - end - 1)]]; end = close + 1;
        }
        [out appendString:[s substringWithRange:NSMakeRange(at, r.location - at)]];
        if (groups) { [out appendString:make(groups)]; at = end; }
        else { [out appendString:command]; at = after; }
    }
    if (at < s.length) [out appendString:[s substringFromIndex:at]];
    return out;
}
NSString *CGXMathTeXForTypesetting(NSString *tex, BOOL *boxed) {
    if (boxed) *boxed = NO;
    if (![tex isKindOfClass:NSString.class]) return nil;
    NSString *s = [tex stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    // Groups nested deeper than any real formula would only make the typesetter recurse.
    NSInteger depth = 0, deepest = 0;
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c == '{' || c == '(' || c == '[') deepest = MAX(deepest, ++depth); else if (c == '}' || c == ')' || c == ']') depth--; }
    if (deepest > 32) return nil;
    // One \boxed{} around the whole formula is drawn as a frame by the caller.
    if ([s hasPrefix:@"\\boxed{"] && CGXMathGroupEnd(s, 6) == s.length - 1) { s = [s substringWithRange:NSMakeRange(7, s.length - 8)]; if (boxed) *boxed = YES; }
    s = CGXMathRewrite(s, @"boxed", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"{%@}", g[0]]; });
    s = CGXMathRewrite(s, @"cancel", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"{%@}", g[0]]; });
    s = CGXMathRewrite(s, @"color", 2, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"{%@}", g[1]]; });
    s = CGXMathRewrite(s, @"overset", 2, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"{%@}^{%@}", g[1], g[0]]; });
    s = CGXMathRewrite(s, @"stackrel", 2, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"{%@}^{%@}", g[1], g[0]]; });
    s = CGXMathRewrite(s, @"xrightarrow", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\rightarrow^{%@}", g[0]]; });
    s = CGXMathRewrite(s, @"xleftarrow", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\leftarrow^{%@}", g[0]]; });
    s = CGXMathRewrite(s, @"tag", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\qquad (%@)", g[0]]; });
    s = CGXMathRewrite(s, @"pmod", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\quad (\\mathrm{mod}\\,%@)", g[0]]; });
    s = CGXMathRewrite(s, @"displaylines", 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\begin{gather}%@\\end{gather}", g[0]]; });
    for (NSString *name in @[@"textbf", @"textit", @"textrm", @"textsf", @"texttt", @"emph"])
        s = CGXMathRewrite(s, name, 1, ^NSString *(NSArray *g) { return [NSString stringWithFormat:@"\\text{%@}", g[0]]; });
    NSArray *regex = @[
        @[@"\\\\operatorname\\*?\\{", @"\\\\mathrm{"],
        @[@"\\\\(begin|end)\\{(?:align|alignat|flalign|eqnarray)\\*?\\}", @"\\\\$1{aligned}"],
        @[@"\\\\(begin|end)\\{(?:gather|multline)\\*?\\}", @"\\\\$1{gather}"],
        @[@"\\\\(?:begin|end)\\{equation\\*?\\}", @""],
        @[@"\\\\begin\\{array\\}\\{[^{}]*\\}", @"\\\\begin{matrix}"], @[@"\\\\end\\{array\\}", @"\\\\end{matrix}"],
        @[@"\\\\[Bb]ig{1,2}[lrm]?(?![a-zA-Z])", @""], @[@"\\\\middle(?![a-zA-Z])", @""],
        @[@"\\\\(?:label|nonumber|notag|hline)(?:\\{[^{}]*\\})?", @""],
    ];
    for (NSArray *r in regex) s = [[NSRegularExpression regularExpressionWithPattern:r[0] options:0 error:NULL] stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:r[1]];
    NSArray *words = @[@[@"\\dfrac", @"\\frac"], @[@"\\tfrac", @"\\frac"], @[@"\\cfrac", @"\\frac"], @[@"\\dbinom", @"\\binom"], @[@"\\tbinom", @"\\binom"],
                       @[@"\\dots", @"\\ldots"], @[@"\\dotsc", @"\\ldots"], @[@"\\dotsb", @"\\cdots"],
                       @[@"\\lvert", @"|"], @[@"\\rvert", @"|"], @[@"\\lVert", @"\\|"], @[@"\\rVert", @"\\|"],
                       @[@"\\leqslant", @"\\leq"], @[@"\\geqslant", @"\\geq"], @[@"\\implies", @"\\Rightarrow"], @[@"\\impliedby", @"\\Leftarrow"],
                       @[@"\\bmod", @"\\mathrm{mod}"], @[@"\\mod", @"\\mathrm{mod}"], @[@"\\underbrace", @""], @[@"\\overbrace", @""],
                       @[@"\\displaystyle", @""], @[@"\\textstyle", @""]];
    for (NSArray *w in words) s = CGXMathRewrite(s, [w[0] substringFromIndex:1], 0, ^NSString *(NSArray *g) { return w[1]; });
    NSArray *spaces = @[@[@"\\not=", @"\\neq"], @[@"\\not\\in", @"\\notin"], @[@"\\;", @"\\,\\,"], @[@"\\:", @"\\,"], @[@"\\>", @"\\,"], @[@"\\!", @""], @[@"\\&", @"\\text{&}"]];
    for (NSArray *w in spaces) s = [s stringByReplacingOccurrencesOfString:w[0] withString:w[1]];
    return s;
}
