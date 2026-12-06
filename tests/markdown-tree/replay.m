// Parses each case of cases.json with CGXMarkdownParse and compares a compact dump of the
// tree, and the readable text, with the expected values; then code tokens and which
// formulas iosMath parses. `--print` shows what it produced.
#import <Foundation/Foundation.h>
#import "CGXMarkdownDocument.h"
#import "CGXCodeHighlight.h"
#import "compat.h"
#import "MTMathListBuilder.h"

static NSString *Quote(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"];
    s = [s stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    return [NSString stringWithFormat:@"\"%@\"", [s stringByReplacingOccurrencesOfString:@"\n" withString:@"\\n"]];
}
static void Dump(CGXMDNode *n, NSMutableString *o) {
    static NSArray *names; if (!names) names = [@[@"doc", @"p", @"h", @"quote", @"list", @"li", @"code", @"hr", @"table", @"tr", @"td", @"math-block", @"html",
                                                  @"text", @"soft", @"br", @"em", @"strong", @"del", @"u", @"code-span", @"a", @"img", @"math"] retain];
    if (n->type == CGXMDNodeText) { [o appendString:Quote(n->text)]; return; }
    [o appendFormat:@"(%@", names[n->type]];
    if (n->type == CGXMDNodeHeading) [o appendFormat:@"%lu", (unsigned long)n->level];
    if (n->type == CGXMDNodeList) [o appendString:n->ordered ? [NSString stringWithFormat:@" %lu.", (unsigned long)n->start] : @" -"];
    if (n->type == CGXMDNodeList && !n->tight) [o appendString:@" loose"];
    if (n->task) [o appendString:n->task == 2 ? @" [x]" : @" [ ]"];
    if (n->type == CGXMDNodeCell) { if (n->header) [o appendString:@" th"]; if (n->align) [o appendString:@[@"", @" <", @" =", @" >"][n->align]]; }
    if (n->open) [o appendString:@" open"];
    if (n->type == CGXMDNodeCode) [o appendFormat:@" %@", Quote(n->language)];
    if (n->url) [o appendFormat:@" %@", Quote(n->url)];
    if (n->title) [o appendFormat:@" title=%@", Quote(n->title)];
    if (n->text) [o appendFormat:@" %@", Quote(n->text)];
    for (CGXMDNode *c in n->children) { [o appendString:@" "]; Dump(c, o); }
    [o appendString:@")"];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) return 2;
        BOOL print = argc > 2 && !strcmp(argv[2], "--print");
        NSArray *cases = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[@(argv[1]) stringByAppendingPathComponent:@"cases.json"]] options:0 error:NULL];
        NSUInteger failed = 0;
        for (NSDictionary *c in cases) {
            NSString *md = [c[@"markdown"] isKindOfClass:NSArray.class] ? [c[@"markdown"] componentsJoinedByString:@"\n"] : c[@"markdown"];
            CGXMDNode *doc = CGXMarkdownParse(md);
            NSMutableString *tree = [NSMutableString string];
            for (CGXMDNode *b in doc.children) { if (tree.length) [tree appendString:@"\n"]; Dump(b, tree); }
            NSString *readable = CGXMarkdownDocumentReadableText(doc);
            // Parsing again gives the same tree (signatures drive view reuse).
            if (![[CGXMarkdownParse(md) signature] isEqual:[doc signature]]) { printf("UNSTABLE %s\n", [c[@"name"] UTF8String]); failed++; }
            if (print) { printf("== %s\n%s\n-- readable\n%s\n", [c[@"name"] UTF8String], tree.UTF8String, readable.UTF8String); continue; }
            NSString *want = [c[@"tree"] componentsJoinedByString:@"\n"];
            if (![tree isEqual:want]) { printf("FAIL %s tree\n got: %s\nwant: %s\n", [c[@"name"] UTF8String], tree.UTF8String, want.UTF8String); failed++; }
            NSString *wantText = [c[@"readable"] isKindOfClass:NSArray.class] ? [c[@"readable"] componentsJoinedByString:@"\n"] : c[@"readable"];
            if (wantText && ![readable isEqual:wantText]) { printf("FAIL %s readable\n got: %s\nwant: %s\n", [c[@"name"] UTF8String], readable.UTF8String, wantText.UTF8String); failed++; }
            // The HTML that copy puts next to the readable text (cases that give one).
            NSString *wantHTML = [c[@"html"] isKindOfClass:NSArray.class] ? [c[@"html"] componentsJoinedByString:@"\n"] : c[@"html"], *html = CGXMarkdownDocumentHTML(doc);
            if (wantHTML && ![html isEqual:wantHTML]) { printf("FAIL %s html\n got: %s\nwant: %s\n", [c[@"name"] UTF8String], html.UTF8String, wantHTML.UTF8String); failed++; }
            if (c[@"hasTable"] && CGXMarkdownDocumentHasTable(doc) != [c[@"hasTable"] boolValue]) { printf("FAIL %s hasTable\n", [c[@"name"] UTF8String]); failed++; }
        }
        // Code tokens: "class:text" per token, in order.
        NSArray *code = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[@(argv[1]) stringByAppendingPathComponent:@"code.json"]] options:0 error:NULL];
        NSArray *names = @[@"", @"kw", @"str", @"com", @"num", @"type", @"tag"];
        for (NSDictionary *c in code) {
            NSString *src = [c[@"code"] isKindOfClass:NSArray.class] ? [c[@"code"] componentsJoinedByString:@"\n"] : c[@"code"];
            NSMutableArray *got = [NSMutableArray array];
            for (NSArray *t in CGXCodeTokens(src, c[@"language"], 100000)) [got addObject:[NSString stringWithFormat:@"%@:%@", names[[t[1] intValue]], [src substringWithRange:[t[0] rangeValue]]]];
            if (print) { printf("== code %s\n%s\n", [c[@"name"] UTF8String], [[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:got options:0 error:NULL] encoding:NSUTF8StringEncoding] UTF8String]); continue; }
            if (![got isEqual:c[@"tokens"]]) { printf("FAIL code %s\n got: %s\n", [c[@"name"] UTF8String], got.description.UTF8String); failed++; }
        }
        if (![CGXCodeLanguage(@"py {.numberLines}") isEqual:@"python"] || ![CGXCodeLanguage(@"Objective-C") isEqual:@"objc"] || ![CGXCodeLanguage(@"") isEqual:@""]) { printf("FAIL code languages\n"); failed++; }
        // Formulas iosMath parses after CGXMathTeXForTypesetting (typeset on the phone) and
        // those it still rejects (readable text).
        NSArray *math = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[@(argv[1]) stringByAppendingPathComponent:@"math.json"]] options:0 error:NULL];
        for (NSDictionary *c in math) {
            BOOL parses = NO;
            @try { NSError *error = nil; NSString *typeset = CGXMathTeXForTypesetting(c[@"tex"], NULL); MTMathList *list = typeset.length ? [MTMathListBuilder buildFromString:typeset error:&error] : nil; parses = list && !error; } @catch (NSException *e) { parses = NO; }
            if (print) { printf("== math %s %s\n", parses ? "parses" : "rejected", [c[@"tex"] UTF8String]); continue; }
            if (parses != [c[@"parses"] boolValue]) { printf("FAIL math %s: %s\n", [c[@"tex"] UTF8String], parses ? "parses" : "rejected"); failed++; }
        }
        if (failed) { printf("MARKDOWN_TREE_FAILED %lu\n", (unsigned long)failed); return 1; }
        printf("MARKDOWN_TREE_OK cases=%lu code=%lu math=%lu\n", (unsigned long)cases.count, (unsigned long)code.count, (unsigned long)math.count);
    }
    return 0;
}
