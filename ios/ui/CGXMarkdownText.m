#import "CGXMarkdownText.h"

BOOL CGXMarkdownIsRule(NSString *line) {
    NSString *s = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (s.length < 3) return NO;
    unichar mark = [s characterAtIndex:0];
    if (mark != '-' && mark != '*' && mark != '_') return NO;
    NSUInteger n = 0;
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c == mark) n++; else if (c != ' ' && c != '\t') return NO; }
    return n >= 3;
}

BOOL CGXMarkdownEscapable(unichar c) { return c > 32 && c < 127 && strchr("!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~", (int)c) != NULL; }

NSRange CGXMarkdownFindUnescaped(NSString *s, NSString *token, NSRange r) {
    while (r.length) {
        NSRange f = [s rangeOfString:token options:0 range:r];
        if (f.location == NSNotFound) return f;
        NSUInteger k = f.location, slashes = 0;
        while (k > 0 && [s characterAtIndex:k - 1] == '\\') { slashes++; k--; }
        if (slashes % 2 == 0) return f;
        NSUInteger next = f.location + 1; r = NSMakeRange(next, NSMaxRange(r) - next);
    }
    return NSMakeRange(NSNotFound, 0);
}

NSString *CGXMarkdownUnescape(NSString *s) {
    if ([s rangeOfString:@"\\"].location == NSNotFound) return s;
    NSMutableString *o = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0, n = s.length; i < n; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '\\' && i + 1 < n && CGXMarkdownEscapable([s characterAtIndex:i + 1])) { c = [s characterAtIndex:++i]; }
        [o appendFormat:@"%C", c];
    }
    return o;
}

// The regex-based plain/readable conversions run on protected text: each escaped punctuation
// outside code becomes a private-use stand-in (U+E000 + ASCII) that no rule matches, and is
// restored as the plain character afterwards. Text that already uses those code points is left
// unprotected (old behaviour) rather than being misread.
static const unichar CGXMDStandIn = 0xE000;
static BOOL CGXMDHasStandIns(NSString *s) { for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; if (c >= CGXMDStandIn && c < CGXMDStandIn + 128) return YES; } return NO; }
static NSString *CGXMDProtectLine(NSString *l) {
    NSMutableString *o = [NSMutableString stringWithCapacity:l.length];
    for (NSUInteger i = 0, n = l.length; i < n; i++) {
        unichar c = [l characterAtIndex:i];
        if (c == '`') { // an inline code span is copied verbatim (its backslashes are literal)
            NSRange e = [l rangeOfString:@"`" options:0 range:NSMakeRange(i + 1, n - i - 1)];
            if (e.location != NSNotFound) { [o appendString:[l substringWithRange:NSMakeRange(i, e.location - i + 1)]]; i = e.location; continue; }
        }
        if (c == '\\' && i + 1 < n && CGXMarkdownEscapable([l characterAtIndex:i + 1])) { [o appendFormat:@"%C", (unichar)(CGXMDStandIn + [l characterAtIndex:++i])]; continue; }
        [o appendFormat:@"%C", c];
    }
    return o;
}
static NSString *CGXMDProtect(NSString *s, BOOL multiline) {
    if ([s rangeOfString:@"\\"].location == NSNotFound || CGXMDHasStandIns(s)) return s;
    if (!multiline) return CGXMDProtectLine(s);
    NSMutableArray *out = [NSMutableArray array]; BOOL fence = NO;
    for (NSString *l in [s componentsSeparatedByString:@"\n"]) {
        if ([l hasPrefix:@"```"]) { fence = !fence; [out addObject:l]; continue; }
        [out addObject:fence ? l : CGXMDProtectLine(l)];
    }
    return [out componentsJoinedByString:@"\n"];
}
static NSString *CGXMDRestore(NSString *s) {
    if (!CGXMDHasStandIns(s)) return s;
    NSMutableString *o = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) { unichar c = [s characterAtIndex:i]; [o appendFormat:@"%C", (unichar)(c >= CGXMDStandIn && c < CGXMDStandIn + 128 ? c - CGXMDStandIn : c)]; }
    return o;
}

NSRegularExpression *CGXCachedRegex(NSString *pattern, NSRegularExpressionOptions options) {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t once; dispatch_once(&once, ^{ cache = [[NSMutableDictionary alloc] init]; });
    NSString *key = [NSString stringWithFormat:@"%lu|%@", (unsigned long)options, pattern];
    NSRegularExpression *re;
    @synchronized (cache) { re = [[[cache objectForKey:key] retain] autorelease]; }
    if (re) return re;
    re = [NSRegularExpression regularExpressionWithPattern:pattern options:options error:NULL];
    if (re) @synchronized (cache) { [cache setObject:re forKey:key]; }
    return re;
}

// The service's math placeholders copy as the LaTeX they stand for.
static NSString *CGXMDMathSource(NSString *md) {
    if ([md rangeOfString:@"$begin:math:"].location == NSNotFound) return md;
    NSString *t = [CGXCachedRegex(@"\\$begin:math:text\\$([\\s\\S]*?)\\$end:math:text\\$", 0) stringByReplacingMatchesInString:md options:0 range:NSMakeRange(0, md.length) withTemplate:@"\\\\($1\\\\)"];
    return [CGXCachedRegex(@"\\$begin:math:display\\$([\\s\\S]*?)\\$end:math:display\\$", 0) stringByReplacingMatchesInString:t options:0 range:NSMakeRange(0, t.length) withTemplate:@"\\\\[$1\\\\]"];
}

NSString *CGXMarkdownPlainText(NSString *md) {
    md = CGXMDMathSource(md ?: @"");
    NSMutableArray *lines = [NSMutableArray array]; BOOL fenced = NO;
    for (NSString *line in [(md ?: @"") componentsSeparatedByString:@"\n"]) { if ([line hasPrefix:@"```"]) fenced = !fenced; [lines addObject:(!fenced && CGXMarkdownIsRule(line)) ? @"" : line]; }
    NSString *source = [lines componentsJoinedByString:@"\n"], *s = CGXMDProtect(source, YES); BOOL protectedText = s != source; // restore only what was protected
    NSArray *rules = [NSArray arrayWithObjects:
        @"```[a-z]*\\n?", @"", @"\\*\\*", @"", @"\\*([^*\\n]+)\\*", @"$1", @"\\[([^\\]]+)\\]\\([^)]*\\)", @"$1", @"`", @"", @"(?m)^#{2,3} ", @"", @"(?m)^- ", @"• ", @"(?m)^> ", @"", @"(?m)^\\|[-| ]+\\|$", @"", @"\\|", @"  ", nil];
    for (NSUInteger i = 0; i + 1 < rules.count; i += 2) {
        NSRegularExpression *re = CGXCachedRegex([rules objectAtIndex:i], 0);
        s = [re stringByReplacingMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:[rules objectAtIndex:i + 1]];
    }
    return protectedText ? CGXMDRestore(s) : s;
}

NSString *CGXMarkdownReadableText(NSString *md) {
    md = CGXMDMathSource(md ?: @"");
    NSArray *lines = [(md ? md : @"") componentsSeparatedByString:@"\n"];
    NSMutableArray *out = [NSMutableArray array];
    NSRegularExpression *link = CGXCachedRegex(@"\\[([^\\]]+)\\]\\(([^)]*)\\)", 0);
    NSRegularExpression *sep = CGXCachedRegex(@"^\\s*\\|[-| :]+\\|\\s*$", 0);
    NSArray *inlineRules = [NSArray arrayWithObjects:@"\\*\\*([^*]+)\\*\\*", @"$1", @"(^|[^*])\\*([^*\\s][^*\\n]*)\\*", @"$1$2", @"`([^`]+)`", @"$1", nil];
    NSMutableArray *inlinePatterns = [NSMutableArray arrayWithCapacity:inlineRules.count / 2];
    for (NSUInteger i = 0; i + 1 < inlineRules.count; i += 2)
        [inlinePatterns addObject:CGXCachedRegex(inlineRules[i], 0)];
    BOOL code = NO;
    for (NSString *raw in lines) {
        if ([raw hasPrefix:@"```"]) { code = !code; continue; }
        if (code) { [out addObject:raw]; continue; }
        if (CGXMarkdownIsRule(raw)) { [out addObject:@""]; continue; }
        NSString *l = CGXMDProtect(raw, NO); BOOL protectedLine = l != raw;
        if ([sep firstMatchInString:l options:0 range:NSMakeRange(0, l.length)]) continue;
        // links first: "title (url)", or just the url when both are the same
        NSMutableString *m = [NSMutableString string];
        NSUInteger at = 0;
        for (NSTextCheckingResult *r in [link matchesInString:l options:0 range:NSMakeRange(0, l.length)]) {
            [m appendString:[l substringWithRange:NSMakeRange(at, r.range.location - at)]];
            NSString *title = [l substringWithRange:[r rangeAtIndex:1]], *url = [l substringWithRange:[r rangeAtIndex:2]];
            [m appendString:([title isEqualToString:url] || !url.length) ? title : [NSString stringWithFormat:@"%@ (%@)", title, url]];
            at = NSMaxRange(r.range);
        }
        [m appendString:[l substringFromIndex:at]];
        l = m;
        for (NSUInteger i = 0; i < inlinePatterns.count; i++) {
            NSRegularExpression *re = inlinePatterns[i];
            l = [re stringByReplacingMatchesInString:l options:0 range:NSMakeRange(0, l.length) withTemplate:inlineRules[2 * i + 1]];
        }
        if ([l hasPrefix:@"### "]) l = [l substringFromIndex:4];
        else if ([l hasPrefix:@"## "]) l = [l substringFromIndex:3];
        else if ([l hasPrefix:@"# "]) l = [l substringFromIndex:2];
        else if ([l hasPrefix:@"> "]) l = [l substringFromIndex:2];
        else if ([l hasPrefix:@"- "] || [l hasPrefix:@"* "]) l = [@"• " stringByAppendingString:[l substringFromIndex:2]];
        NSString *trim = [l stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([trim hasPrefix:@"|"] && [trim hasSuffix:@"|"] && trim.length > 1) {
            NSMutableArray *cells = [NSMutableArray array];
            for (NSString *c in [[trim substringWithRange:NSMakeRange(1, trim.length - 2)] componentsSeparatedByString:@"|"]) [cells addObject:[c stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
            l = [cells componentsJoinedByString:@"\t"];
        }
        [out addObject:protectedLine ? CGXMDRestore(l) : l];
    }
    NSString *s = [out componentsJoinedByString:@"\n"];
    while ([s rangeOfString:@"\n\n\n"].location != NSNotFound) s = [s stringByReplacingOccurrencesOfString:@"\n\n\n" withString:@"\n\n"];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}
