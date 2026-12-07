#import "CGXMarkdownView.h"
#import "CGXMarkdownDocument.h"
#import "CGXInkFade.h"
#import "CGXMarkdownText.h"
#import "CGXTheme.h"
#import "CGXTextStackView.h"
#import "CGXSVGView.h"
#import "CGXVisualAnswerView.h"
#import "CGXMathFormula.h"
#ifdef CGX_MERMAN
#import "CGXFlowchart.h"
#import "CGXScrollToBottomButton.h"
#endif
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

static NSString *const CGXMDLinkAttribute = @"CGXMDLink";
// A typeset inline formula: {formula: CGXMathFormula, scale, tex}. Its text is one no-break
// space kerned to the formula's width; the label draws the formula over it.
static NSString *const CGXMDFormulaAttribute = @"CGXMDFormula";
// The room kept at the start of a source pill for its site's icon: the pill's index (cgxcite:N).
static NSString *const CGXMDPillIconAttribute = @"CGXMDPillIcon";
static const CGFloat CGXMDPillIconSide = 13, CGXMDPillIconInset = 3;
NSString *const CGXSourceTokenAttribute = @"CGXSourceToken";
// The label leaves a token's text unpainted (this colour, never UIColor's own clearColor,
// which the ink fade uses to hide text still arriving) and CGXDrawSourceTokens paints it,
// raised to the middle of the line: iOS 6 cannot move text off the line's baseline.
UIColor *CGXSourceTokenHiddenInk(void) { static UIColor *c; if (!c) c = [[UIColor alloc] initWithRed:0 green:0 blue:0 alpha:0]; return c; }
NSDictionary *CGXSourceTokenStyle(UIFont *body, UIFont *font) {
    return @{NSFontAttributeName: font, NSForegroundColorAttributeName: CGXSourceTokenHiddenInk(),
             CGXSourceTokenAttribute: @{@"ink": CGXHex([CGXTheme isDark] ? 0xdde9e2 : 0x1f3329), @"body": body ?: font}};
}
// How far a token's text is raised: the middle of its capitals to that of the line's text.
static CGFloat CGXSourceTokenLift(NSAttributedString *s, NSUInteger k) {
    NSDictionary *t = [s attribute:CGXSourceTokenAttribute atIndex:k effectiveRange:NULL];
    UIFont *font = [s attribute:NSFontAttributeName atIndex:k effectiveRange:NULL], *body = [t objectForKey:@"body"];
    if (![t isKindOfClass:[NSDictionary class]] || !font || !body) return 0;
    return MAX(0, round(body.capHeight - font.capHeight) / 2);
}
// A suggested follow-up in the text (cgxfollowup:N): link colour and a dotted underline
// that CGXMDTextLabel draws, so it does not read as a web address.
static NSString *const CGXMDFollowUpAttribute = @"CGXMDFollowUp";
// Struck text: drawn by CGXMDTextLabel, since UILabel on iOS 6 leaves some struck runs plain.
static NSString *const CGXMDStrikeAttribute = @"CGXMDStrike";

static NSURL *CGXMDSafeURL(NSString *raw, BOOL imagesOnly) {
    NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t.length || t.length > 2048) return nil;
    NSURL *u = [NSURL URLWithString:t];
    NSString *scheme = [u.scheme lowercaseString];
    if (imagesOnly) return [scheme isEqualToString:@"https"] && u.host.length ? u : nil;
    if ([scheme isEqualToString:@"cgxcite"] || [scheme isEqualToString:@"cgxfollowup"]) return u; // a source pill, a suggested follow-up (CGXContentResolveAnswer)
    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"] && ![scheme isEqualToString:@"mailto"]) return nil;
    if (![scheme isEqualToString:@"mailto"] && !u.host.length) return nil;
    return u;
}

typedef enum { CGXMDPara, CGXMDHeading2, CGXMDHeading3, CGXMDTable, CGXMDCode, CGXMDRule, CGXMDFigure, CGXMDMathBlock, CGXMDPictures, CGXMDEmbed } CGXMDKind;

#pragma mark - Inline

static NSDictionary *CGXMDBase(UIFont *font, UIColor *color, CGFloat lineHeight) {
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = lineHeight; ps.maximumLineHeight = lineHeight;
    return [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, color, NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil];
}
static NSDictionary *CGXMDAligned(NSDictionary *base, NSTextAlignment alignment) {
    if (alignment == NSTextAlignmentLeft) return base;
    NSMutableParagraphStyle *ps = [[[base objectForKey:NSParagraphStyleAttributeName] mutableCopy] autorelease];
    ps.alignment = alignment;
    NSMutableDictionary *a = [[base mutableCopy] autorelease]; [a setObject:ps forKey:NSParagraphStyleAttributeName];
    return a;
}

// iOS 6's system font is Helvetica; its bold italic face has its own name.
static UIFont *CGXMDFont(CGFloat size, BOOL bold, BOOL italic) {
    if (bold && italic) { UIFont *f = [UIFont fontWithName:@"Helvetica-BoldOblique" size:size]; if (f) return f; }
    return bold ? [UIFont boldSystemFontOfSize:size] : italic ? [UIFont italicSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
}

// LaTeX as readable text: the commands answers use most, without a math layout engine.
NSString *CGXMathReadableText(NSString *tex) {
    if (!tex.length) return @"";
    // Unbalanced braces (a formula cut off or mistyped): the rewrites below would garble it,
    // so it reads as written.
    NSInteger depth = 0; for (NSUInteger i = 0; i < tex.length && depth >= 0; i++) { unichar c = [tex characterAtIndex:i]; if (c == '\\') { i++; continue; } if (c == '{') depth++; else if (c == '}') depth--; }
    if (depth != 0) return tex;
    NSMutableString *s = [[tex mutableCopy] autorelease];
    NSRegularExpression *frac = CGXCachedRegex(@"\\\\[dt]?frac\\{([^{}]*)\\}\\{([^{}]*)\\}", 0);
    NSRegularExpression *sqrt = CGXCachedRegex(@"\\\\sqrt\\{([^{}]*)\\}", 0);
    NSRegularExpression *wrap = CGXCachedRegex(@"\\\\(?:text|mathrm|mathbf|operatorname|textbf|mathit)\\{([^{}]*)\\}", 0);
    NSCharacterSet *plain = [[NSCharacterSet alphanumericCharacterSet] invertedSet];
    // Innermost first, until nothing changes: \sqrt and \text inside a fraction
    // (the quadratic formula) leave plain braces the fraction can then match.
    for (int pass = 0; pass < 8; pass++) {
        NSUInteger changes = [sqrt replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"√($1)"];
        changes += [wrap replaceMatchesInString:s options:0 range:NSMakeRange(0, s.length) withTemplate:@"$1"];
        NSArray *ms = [frac matchesInString:s options:0 range:NSMakeRange(0, s.length)];
        for (NSTextCheckingResult *m in [ms reverseObjectEnumerator]) {
            NSMutableArray *parts = [NSMutableArray array];
            for (NSUInteger k = 1; k <= 2; k++) { NSString *x = [s substringWithRange:[m rangeAtIndex:k]]; [parts addObject:[x rangeOfCharacterFromSet:plain].location == NSNotFound ? x : [NSString stringWithFormat:@"(%@)", x]]; }
            [s replaceCharactersInRange:m.range withString:[parts componentsJoinedByString:@"/"]];
        }
        if (!changes && !ms.count) break;
    }
    NSDictionary *map = @{@"\\times": @"×", @"\\cdot": @"·", @"\\div": @"÷", @"\\pm": @"±", @"\\approx": @"≈", @"\\neq": @"≠", @"\\ne": @"≠",
                          @"\\leq": @"≤", @"\\le": @"≤", @"\\geq": @"≥", @"\\ge": @"≥", @"\\infty": @"∞", @"\\to": @"→", @"\\rightarrow": @"→",
                          @"\\Rightarrow": @"⇒", @"\\leftarrow": @"←", @"\\sum": @"∑", @"\\prod": @"∏", @"\\int": @"∫", @"\\partial": @"∂",
                          @"\\alpha": @"α", @"\\beta": @"β", @"\\gamma": @"γ", @"\\delta": @"δ", @"\\Delta": @"Δ", @"\\epsilon": @"ε", @"\\theta": @"θ",
                          @"\\lambda": @"λ", @"\\mu": @"μ", @"\\pi": @"π", @"\\sigma": @"σ", @"\\Sigma": @"Σ", @"\\phi": @"φ", @"\\omega": @"ω", @"\\Omega": @"Ω",
                          @"\\%": @"%", @"\\,": @" ", @"\\;": @" ", @"\\quad": @"  ", @"\\left": @"", @"\\right": @"", @"\\{": @"{", @"\\}": @"}", @"\\$": @"$"};
    NSArray *keys = [[map allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) { return a.length > b.length ? NSOrderedAscending : a.length < b.length ? NSOrderedDescending : NSOrderedSame; }];
    for (NSString *k in keys) [s replaceOccurrencesOfString:k withString:map[k] options:0 range:NSMakeRange(0, s.length)];
    // Powers and indices: Unicode super- and subscripts when every character has one, else ^(…) / _(…).
    NSDictionary *sup = @{@"0": @"⁰", @"1": @"¹", @"2": @"²", @"3": @"³", @"4": @"⁴", @"5": @"⁵", @"6": @"⁶", @"7": @"⁷", @"8": @"⁸", @"9": @"⁹",
                          @"n": @"ⁿ", @"i": @"ⁱ", @"+": @"⁺", @"-": @"⁻", @"=": @"⁼", @"(": @"⁽", @")": @"⁾", @"x": @"ˣ", @"k": @"ᵏ", @"t": @"ᵗ"};
    NSDictionary *sub = @{@"0": @"₀", @"1": @"₁", @"2": @"₂", @"3": @"₃", @"4": @"₄", @"5": @"₅", @"6": @"₆", @"7": @"₇", @"8": @"₈", @"9": @"₉",
                          @"i": @"ᵢ", @"j": @"ⱼ", @"n": @"ₙ", @"k": @"ₖ", @"m": @"ₘ", @"a": @"ₐ", @"e": @"ₑ", @"o": @"ₒ", @"x": @"ₓ", @"t": @"ₜ",
                          @"+": @"₊", @"-": @"₋", @"=": @"₌", @"(": @"₍", @")": @"₎"};
    for (NSString *mark in @[@"^", @"_"]) {
        NSDictionary *map = [mark isEqual:@"^"] ? sup : sub;
        NSRegularExpression *re = CGXCachedRegex([NSString stringWithFormat:@"\\%@(?:\\{([^{}]*)\\}|([A-Za-z0-9+\\-]))", mark], 0);
        NSArray *ms = [re matchesInString:s options:0 range:NSMakeRange(0, s.length)];
        for (NSTextCheckingResult *m in [ms reverseObjectEnumerator]) {
            NSRange r = [m rangeAtIndex:1].location != NSNotFound ? [m rangeAtIndex:1] : [m rangeAtIndex:2];
            NSString *body = [[s substringWithRange:r] stringByReplacingOccurrencesOfString:@" " withString:@""];
            NSMutableString *mapped = [NSMutableString string];
            for (NSUInteger k = 0; k < body.length && mapped; k++) { NSString *ch = map[[body substringWithRange:NSMakeRange(k, 1)]]; if (ch) [mapped appendString:ch]; else mapped = nil; }
            NSString *repl = mapped.length ? mapped : (body.length == 1 ? [mark stringByAppendingString:body] : [NSString stringWithFormat:@"%@(%@)", mark, body]);
            [s replaceCharactersInRange:m.range withString:repl];
        }
    }
    [s replaceOccurrencesOfString:@"{" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    [s replaceOccurrencesOfString:@"}" withString:@"" options:0 range:NSMakeRange(0, s.length)];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// The look of a run of text inside a paragraph, as it nests (emphasis inside a link…).
typedef struct { BOOL bold, italic, strike, underline; NSURL *link; BOOL pill; } CGXMDStyle;

// Inline content of a paragraph, heading or table cell as attributed text. Pictures in it
// (Markdown images, ![](cgx-picture:N)) are not text: they go to `pictures`, in order, as
// {url | group, alt, link}, and the paragraph shows them as a row after its text.
@interface CGXMDInlineBuilder : NSObject {
@public
    NSDictionary *base; BOOL forceBold, dark, pillIcons, pictureLeft; NSMutableArray *pictures; NSSet *citationURLs;
}
- (NSAttributedString *)build:(NSArray *)nodes;
@end
@implementation CGXMDInlineBuilder
- (void)dealloc { [base release]; [pictures release]; [citationURLs release]; [super dealloc]; }
- (NSDictionary *)attributes:(CGXMDStyle)st code:(BOOL)code {
    UIFont *font = [base objectForKey:NSFontAttributeName];
    CGFloat size = font.pointSize;
    NSMutableDictionary *a = [[base mutableCopy] autorelease];
    BOOL bold = st.bold || forceBold || (st.link && !st.pill);
    if (code) {
        UIFont *mono = [UIFont fontWithName:@"Menlo-Regular" size:size - 3]; if (!mono) mono = [UIFont fontWithName:@"Courier" size:size - 2];
        if (mono) [a setObject:mono forKey:NSFontAttributeName];
        [a setObject:CGXHex(dark ? 0x26352e : 0xedf2ef) forKey:NSBackgroundColorAttributeName];
    } else if (st.pill) { // an address token (CGXDrawSourceTokens)
        [a addEntriesFromDictionary:CGXSourceTokenStyle(font, [UIFont systemFontOfSize:MAX(10, size - 4)])];
    } else if (bold || st.italic) {
        [a setObject:(bold && !st.italic ? [UIFont boldSystemFontOfSize:size] : st.italic && !bold ? [UIFont italicSystemFontOfSize:size] : CGXMDFont(size, YES, YES)) forKey:NSFontAttributeName];
    }
    BOOL followUp = st.link && [st.link.scheme isEqualToString:@"cgxfollowup"];
    if (st.link && !st.pill) [a setObject:[CGXTheme linkColor] forKey:NSForegroundColorAttributeName];
    if ((st.link && !st.pill && !followUp) || st.underline) [a setObject:[NSNumber numberWithInt:NSUnderlineStyleSingle] forKey:NSUnderlineStyleAttributeName];
    if (followUp) [a setObject:[NSNumber numberWithBool:YES] forKey:CGXMDFollowUpAttribute];
    if (st.strike) [a setObject:[NSNumber numberWithBool:YES] forKey:CGXMDStrikeAttribute];
    if (st.link) [a setObject:st.link forKey:CGXMDLinkAttribute];
    return a;
}
// An inline formula typeset to sit in the line: scaled down if it is taller than the line
// leaves room for, readable text instead (nil) when that would make it too small.
- (NSAttributedString *)formula:(NSString *)tex style:(CGXMDStyle)st {
    NSMutableDictionary *a = [[[self attributes:st code:NO] mutableCopy] autorelease];
    UIFont *font = [a objectForKey:NSFontAttributeName];
    CGXMathFormula *f = font ? [CGXMathFormula formulaWithTeX:tex fontSize:round(font.pointSize * 1.12f) display:NO] : nil;
    if (!f) return nil;
    NSParagraphStyle *ps = [a objectForKey:NSParagraphStyleAttributeName];
    CGFloat line = ps.maximumLineHeight > 0 ? ps.maximumLineHeight : font.lineHeight, extra = MAX(0, (line - font.lineHeight) / 2) + 1;
    CGFloat scale = MIN(1, MIN((font.ascender + extra) / MAX(f.ascent, 1), (-font.descender + extra) / MAX(f.descent, .01f)));
    if (scale < .62f) return nil;
    CGFloat space = [@"\u00a0" sizeWithFont:font].width;
    [a setObject:[NSNumber numberWithFloat:ceil(f.width * scale + 1) - space] forKey:NSKernAttributeName];
    [a setObject:@{@"formula": f, @"scale": [NSNumber numberWithFloat:scale], @"tex": tex} forKey:CGXMDFormulaAttribute];
    [a removeObjectForKey:NSUnderlineStyleAttributeName]; [a removeObjectForKey:CGXMDStrikeAttribute];
    return [[[NSAttributedString alloc] initWithString:@"\u00a0" attributes:a] autorelease];
}
- (void)append:(NSString *)s style:(CGXMDStyle)st code:(BOOL)code to:(NSMutableAttributedString *)out {
    // A picture that moved out of a sentence leaves one space, not the two around it.
    if (pictureLeft && !code && [s hasPrefix:@" "] && [out.string hasSuffix:@" "]) s = [s substringFromIndex:1];
    pictureLeft = NO;
    if (!s.length) return;
    [out appendAttributedString:[[[NSAttributedString alloc] initWithString:s attributes:[self attributes:st code:code]] autorelease]];
}
- (void)node:(CGXMDNode *)n style:(CGXMDStyle)st to:(NSMutableAttributedString *)out depth:(NSUInteger)depth {
    if (depth > 24) { [self append:[n plainText] style:st code:NO to:out]; return; }
    switch (n->type) {
        case CGXMDNodeText: [self append:CGXDisplayText(n->text) style:st code:NO to:out]; return;
        case CGXMDNodeSoftBreak: [self append:@" " style:st code:NO to:out]; return;
        case CGXMDNodeHardBreak: [self append:@"\n" style:st code:NO to:out]; return;
        case CGXMDNodeInlineCode: [self append:n->text style:st code:YES to:out]; return;
        case CGXMDNodeMath: {
            NSAttributedString *f = [self formula:n->text style:st];
            if (f) { [out appendAttributedString:f]; return; }
            CGXMDStyle m = st; m.italic = YES; [self append:CGXMathReadableText(n->text) style:m code:NO to:out]; return;
        }
        case CGXMDNodeImage: {
            NSString *alt = [[n plainText] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObject:alt forKey:@"alt"];
            if ([n->url hasPrefix:@"cgx-picture:"]) [p setObject:[NSNumber numberWithInteger:[[n->url substringFromIndex:12] integerValue]] forKey:@"group"];
            else if ([n->url hasPrefix:@"cgx-part:"]) [p setObject:[NSNumber numberWithInteger:[[n->url substringFromIndex:9] integerValue]] forKey:@"part"];
            else { NSURL *u = CGXMDSafeURL(n->url, YES); if (u) [p setObject:u forKey:@"url"]; }
            if (st.link) [p setObject:st.link forKey:@"link"];
            [pictures addObject:p]; pictureLeft = YES;
            return;
        }
        case CGXMDNodeLink: {
            CGXMDStyle l = st;
            l.link = CGXMDSafeURL(n->url, NO);
            l.pill = [l.link.scheme isEqualToString:@"cgxcite"];
            if (l.pill && [out.string hasSuffix:@" "]) // the shape keeps clear of the word before it
                [out addAttribute:NSKernAttributeName value:@3 range:NSMakeRange(out.length - 1, 1)];
            if (l.pill && pillIcons) { // room for the site's icon, drawn by CGXMDTextLabel
                NSMutableDictionary *a = [[[self attributes:l code:NO] mutableCopy] autorelease];
                CGFloat space = [@"\u00a0" sizeWithFont:[a objectForKey:NSFontAttributeName]].width;
                [a setObject:[NSNumber numberWithFloat:CGXMDPillIconInset + CGXMDPillIconSide - space] forKey:NSKernAttributeName];
                [a setObject:[NSNumber numberWithInteger:[l.link.resourceSpecifier integerValue]] forKey:CGXMDPillIconAttribute];
                [out appendAttributedString:[[[NSAttributedString alloc] initWithString:@"\u00a0" attributes:a] autorelease]];
            }
            // A link to one of the answer's sources, written as its address: its site's name.
            NSString *label = [n plainText];
            if (l.link && !l.pill && [citationURLs containsObject:n->url] && ([label isEqual:n->url] || [label hasPrefix:@"http"])) {
                NSString *host = [l.link.host hasPrefix:@"www."] ? [l.link.host substringFromIndex:4] : l.link.host;
                l.pill = YES; [self append:[NSString stringWithFormat:@" %@ ", host] style:l code:NO to:out]; return;
            }
            NSUInteger from = out.length;
            for (CGXMDNode *c in n->children) [self node:c style:l to:out depth:depth + 1];
            if (l.pill && out.length > from) { // room inside the shape's round ends
                if (!pillIcons) [out addAttribute:NSKernAttributeName value:@3 range:NSMakeRange(from, 1)];
                [out addAttribute:NSKernAttributeName value:@3 range:NSMakeRange(out.length - 1, 1)];
            }
            return;
        }
        case CGXMDNodeEmphasis: st.italic = YES; break;
        case CGXMDNodeStrong: st.bold = YES; break;
        case CGXMDNodeStrike: st.strike = YES; break;
        case CGXMDNodeUnderline: st.underline = YES; break;
        default: break;
    }
    for (CGXMDNode *c in n->children) [self node:c style:st to:out depth:depth + 1];
}
- (NSAttributedString *)build:(NSArray *)nodes {
    NSMutableAttributedString *out = [[[NSMutableAttributedString alloc] init] autorelease];
    CGXMDStyle st = {NO, NO, NO, NO, nil, NO};
    for (CGXMDNode *n in nodes) [self node:n style:st to:out depth:0];
    // Text left beside a picture that has moved out: no blank lines at the edges.
    NSCharacterSet *ws = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    while (out.length && [ws characterIsMember:[out.string characterAtIndex:out.length - 1]] && ![out attribute:CGXMDFormulaAttribute atIndex:out.length - 1 effectiveRange:NULL]) [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)];
    while (out.length && [ws characterIsMember:[out.string characterAtIndex:0]] && ![out attribute:CGXMDFormulaAttribute atIndex:0 effectiveRange:NULL]) [out deleteCharactersInRange:NSMakeRange(0, 1)];
    return out;
}
@end

static CGFloat CGXMDTextHeight(NSAttributedString *s, CGFloat width) {
    if (!s.length) return 0;
    return ceil([s boundingRectWithSize:CGSizeMake(width, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height);
}

static NSArray *CGXMDLinksIn(NSAttributedString *s) {
    NSMutableArray *links = [NSMutableArray array];
    if (!s.length) return links;
    [s enumerateAttribute:CGXMDLinkAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id value, NSRange range, BOOL *stop) {
        if (!value) return;
        NSString *title = [[s.string substringWithRange:range] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"  \n\t"]];
        [links addObject:[NSDictionary dictionaryWithObjectsAndKeys:value, @"url", (title.length ? title : [value absoluteString]), @"title", [NSValue valueWithRange:range], @"range", nil]];
    }];
    return links;
}

// The link at a point of a label: CoreText lays the label's text out again (UIKit fonts
// and paragraph styles are not CoreText's on iOS 6, so they are converted) and the
// character under the finger, within its line, decides. nil between links.
static CTFrameRef CGXMDCreateFrame(NSAttributedString *s, CGFloat width, CGFloat tall) {
    NSMutableAttributedString *ct = [[[NSMutableAttributedString alloc] initWithString:s.string] autorelease];
    [s enumerateAttributesInRange:NSMakeRange(0, s.length) options:0 usingBlock:^(NSDictionary *a, NSRange r, BOOL *stop) {
        UIFont *f = [a objectForKey:NSFontAttributeName];
        if (f) { CTFontRef cf = CTFontCreateWithName((CFStringRef)f.fontName, f.pointSize, NULL); [ct addAttribute:(id)kCTFontAttributeName value:(id)cf range:r]; CFRelease(cf); }
        NSParagraphStyle *ps = [a objectForKey:NSParagraphStyleAttributeName];
        if (ps) {
            CGFloat lo = ps.minimumLineHeight, hi = ps.maximumLineHeight;
            CTTextAlignment al = ps.alignment == NSTextAlignmentCenter ? kCTCenterTextAlignment : ps.alignment == NSTextAlignmentRight ? kCTRightTextAlignment : kCTLeftTextAlignment;
            CTParagraphStyleSetting set[] = {{kCTParagraphStyleSpecifierMinimumLineHeight, sizeof(CGFloat), &lo}, {kCTParagraphStyleSpecifierMaximumLineHeight, sizeof(CGFloat), &hi}, {kCTParagraphStyleSpecifierAlignment, sizeof(al), &al}};
            CTParagraphStyleRef cps = CTParagraphStyleCreate(set, 3);
            [ct addAttribute:(id)kCTParagraphStyleAttributeName value:(id)cps range:r]; CFRelease(cps);
        }
        NSNumber *kern = [a objectForKey:NSKernAttributeName];
        if (kern) [ct addAttribute:(id)kCTKernAttributeName value:kern range:r];
        UIColor *ink = [a objectForKey:NSForegroundColorAttributeName]; // for CGXDrawCoreText; no effect on places
        if (ink) [ct addAttribute:(id)kCTForegroundColorAttributeName value:(id)ink.CGColor range:r];
        NSNumber *under = [a objectForKey:NSUnderlineStyleAttributeName];
        if (under.intValue) [ct addAttribute:(id)kCTUnderlineStyleAttributeName value:@(kCTUnderlineStyleSingle) range:r];
    }];
    CTFramesetterRef fs = CTFramesetterCreateWithAttributedString((CFAttributedStringRef)ct);
    CGPathRef path = CGPathCreateWithRect(CGRectMake(0, 0, width, tall), NULL);
    CTFrameRef frame = CTFramesetterCreateFrame(fs, CFRangeMake(0, 0), path, NULL);
    CGPathRelease(path); CFRelease(fs);
    return frame;
}
static NSDictionary *CGXMDLinkAtPoint(UILabel *label, CGPoint p) {
    NSAttributedString *s = label.attributedText;
    NSArray *links = CGXMDLinksIn(s);
    if (!links.count || label.bounds.size.width < 1) return nil;
    CGFloat tall = 100000;
    CTFrameRef frame = CGXMDCreateFrame(s, label.bounds.size.width, tall);
    CFArrayRef lines = CTFrameGetLines(frame);
    CFIndex n = CFArrayGetCount(lines), index = kCFNotFound;
    CGPoint *origins = n ? malloc(sizeof(CGPoint) * n) : NULL;
    if (n) CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
    for (CFIndex i = 0; i < n; i++) {
        CTLineRef line = CFArrayGetValueAtIndex(lines, i);
        CGFloat ascent = 0, descent = 0, leading = 0, width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
        // A line owns the band from halfway to the line above to halfway to the line below.
        CGFloat baseline = tall - origins[i].y;
        CGFloat top = i ? (baseline + (tall - origins[i - 1].y)) / 2 - (ascent - descent) / 2 : -6;
        CGFloat bottom = i + 1 < n ? (baseline + (tall - origins[i + 1].y)) / 2 - (ascent - descent) / 2 : baseline + descent + 6;
        if (p.y < top || p.y >= bottom) continue;
        CGFloat x = p.x - origins[i].x;
        if (x < -4 || x > width + 4) break;
        CFRange r = CTLineGetStringRange(line);
        for (CFIndex k = r.location; k < r.location + r.length; k++) {
            CGFloat a = CTLineGetOffsetForStringIndex(line, k, NULL), b = CTLineGetOffsetForStringIndex(line, k + 1, NULL);
            if (x >= MIN(a, b) - 2 && x <= MAX(a, b) + 2) { index = k; break; }
        }
        break;
    }
    free(origins); CFRelease(frame);
    if (index == kCFNotFound) return nil;
    for (NSDictionary *l in links) if (NSLocationInRange((NSUInteger)index, [[l objectForKey:@"range"] rangeValue])) return l;
    return nil;
}

// Set while CGXDrawCoreText paints: the text starts at the top of `rect` (a UILabel centres it).
static BOOL CGXMDTopAligned = NO;
void CGXDrawInlineIcons(NSAttributedString *s, CGRect rect, CGFloat w, NSString *attribute, CGFloat side, CGFloat inset, UIImage *(^icon)(id value)) {
    if (!s.length || !attribute || !icon) return;
    NSMutableArray *at = [NSMutableArray array];
    [s enumerateAttribute:attribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) [at addObject:[NSValue valueWithRange:r]]; }];
    if (!at.count) return;
    CGFloat tall = 100000, top = CGXMDTopAligned ? rect.origin.y : rect.origin.y + MAX(0, floor((rect.size.height - CGXMDTextHeight(s, w)) / 2)); // UILabel centres its text
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall);
    CFArrayRef lines = CTFrameGetLines(frame); CFIndex n = CFArrayGetCount(lines);
    CGPoint *origins = n ? malloc(sizeof(CGPoint) * n) : NULL;
    if (n) CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
    for (NSValue *v in at) {
        NSUInteger k = v.rangeValue.location;
        for (CFIndex i = 0; i < n; i++) {
            CTLineRef line = CFArrayGetValueAtIndex(lines, i); CFRange r = CTLineGetStringRange(line);
            if ((CFIndex)k < r.location || (CFIndex)k >= r.location + r.length) continue;
            UIImage *image = icon([s attribute:attribute atIndex:k effectiveRange:NULL]);
            if (![image isKindOfClass:[UIImage class]]) break;
            UIFont *font = [s attribute:NSFontAttributeName atIndex:k effectiveRange:NULL];
            CGFloat x = origins[i].x + CTLineGetOffsetForStringIndex(line, k, NULL), baseline = top + tall - origins[i].y;
            CGFloat middle = baseline - CGXSourceTokenLift(s, k) - (font ? (font.ascender + font.descender) / 2 : 5);
            CGRect box = CGRectMake(round(rect.origin.x + x + inset), round(middle - side / 2), side, side);
            CGContextRef ctx = UIGraphicsGetCurrentContext(); CGContextSaveGState(ctx);
            [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:3] addClip]; [image drawInRect:box];
            CGContextRestoreGState(ctx);
            break;
        }
    }
    free(origins); CFRelease(frame);
}

static void CGXMDFillGradient(CGContextRef ctx, CGRect r, UIColor *top, UIColor *bottom) {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColors(space, (CFArrayRef)@[(id)top.CGColor, (id)bottom.CGColor], NULL);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, CGRectGetMinY(r)), CGPointMake(0, CGRectGetMaxY(r)), 0);
    CGGradientRelease(g); CGColorSpaceRelease(space);
}
void CGXDrawSourceTokens(NSAttributedString *s, CGRect rect, CGFloat w, CGFloat height) {
    NSMutableArray *at = [NSMutableArray array];
    if (s.length) [s enumerateAttribute:CGXSourceTokenAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) [at addObject:[NSValue valueWithRange:r]]; }];
    if (!at.count) return;
    BOOL dark = [CGXTheme isDark];
    CGFloat tall = 100000, top = CGXMDTopAligned ? rect.origin.y : rect.origin.y + MAX(0, floor((rect.size.height - CGXMDTextHeight(s, w)) / 2));
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall); CFArrayRef lines = CTFrameGetLines(frame); CFIndex n = CFArrayGetCount(lines);
    CGPoint *origins = n ? malloc(sizeof(CGPoint) * n) : NULL; if (n) CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    for (NSValue *v in at) {
        NSRange fr = v.rangeValue;
        if ([s attribute:NSForegroundColorAttributeName atIndex:fr.location effectiveRange:NULL] != CGXSourceTokenHiddenInk()) continue; // hidden while it arrives
        UIFont *font = [s attribute:NSFontAttributeName atIndex:fr.location effectiveRange:NULL] ?: [UIFont systemFontOfSize:13];
        id style = [s attribute:CGXSourceTokenAttribute atIndex:fr.location effectiveRange:NULL];
        UIColor *ink = [style isKindOfClass:[NSDictionary class]] ? [style objectForKey:@"ink"] : nil;
        CGFloat lift = CGXSourceTokenLift(s, fr.location);
        for (CFIndex i = 0; i < n; i++) {
            CTLineRef line = CFArrayGetValueAtIndex(lines, i); CFRange lr = CTLineGetStringRange(line);
            NSUInteger a = MAX(fr.location, (NSUInteger)lr.location), b = MIN(NSMaxRange(fr), (NSUInteger)(lr.location + lr.length));
            while (b > a && [s.string characterAtIndex:b - 1] == '\n') b--;
            if (b <= a) continue;
            CGFloat x1 = origins[i].x + CTLineGetOffsetForStringIndex(line, a, NULL), x2 = origins[i].x + CTLineGetOffsetForStringIndex(line, b, NULL);
            if (b == (NSUInteger)(lr.location + lr.length) && [s.string characterAtIndex:b - 1] == 0xa0) { // Core Text drops the space that ends a line: keep the room
                UIFont *f = [s attribute:NSFontAttributeName atIndex:b - 1 effectiveRange:NULL] ?: font;
                x2 = MIN(w, origins[i].x + CTLineGetOffsetForStringIndex(line, b - 1, NULL) + [@"\u00a0" sizeWithFont:f].width + [[s attribute:NSKernAttributeName atIndex:b - 1 effectiveRange:NULL] floatValue]);
            }
            CGFloat tx = x1;
            if (a == fr.location) x1 -= 2; // a little into the space before: the icon keeps clear of the round end
            CGFloat baseline = top + tall - origins[i].y - lift, middle = baseline - font.capHeight / 2;
            CGFloat h = round(font.lineHeight + 3);
            CGFloat y = round(middle - h / 2), fit = MAX(0, MIN(y, floor(height - h))); // the label draws only inside itself: keep the whole rim on it
            baseline += fit - y; y = fit;
            CGRect r = CGRectMake(round(rect.origin.x + x1), y, round(x2 - x1), h);
            UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:h / 2];
            CGContextSaveGState(ctx); [path addClip];
            CGXMDFillGradient(ctx, r, CGXHex(dark ? 0x3d5047 : 0xf5faf7), CGXHex(dark ? 0x2b3a33 : 0xd8e6de));
            [[UIColor colorWithWhite:1 alpha:dark ? .08f : .9f] setStroke]; // the shine inside the rim
            UIBezierPath *shine = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(r, 1.5f, 1.5f) cornerRadius:h / 2 - 1.5f]; shine.lineWidth = 1; [shine stroke];
            CGContextRestoreGState(ctx);
            [CGXHex(dark ? 0x5d766a : 0x9dbbab) setStroke];
            UIBezierPath *rim = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(r, .5f, .5f) cornerRadius:h / 2 - .5f]; rim.lineWidth = 1; [rim stroke];
            if (ink) { // the text, on its own raised baseline
                NSMutableAttributedString *t = [[[s attributedSubstringFromRange:NSMakeRange(a, b - a)] mutableCopy] autorelease];
                NSRange all = NSMakeRange(0, t.length);
                [t removeAttribute:NSParagraphStyleAttributeName range:all]; [t removeAttribute:NSUnderlineStyleAttributeName range:all];
                [t addAttribute:NSForegroundColorAttributeName value:ink range:all];
                [t drawAtPoint:CGPointMake(rect.origin.x + tx, baseline - font.ascender)];
            }
        }
    }
    free(origins); CFRelease(frame);
}
CGFloat CGXCoreTextHeight(NSAttributedString *s, CGFloat w) {
    if (!s.length || w < 1) return 0;
    CGFloat tall = 100000;
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall); CFArrayRef lines = CTFrameGetLines(frame); CFIndex n = CFArrayGetCount(lines);
    CGFloat h = 0;
    if (n) {
        CGPoint last; CTFrameGetLineOrigins(frame, CFRangeMake(n - 1, 1), &last);
        CGFloat ascent, descent, leading; CTLineGetTypographicBounds(CFArrayGetValueAtIndex(lines, n - 1), &ascent, &descent, &leading);
        h = ceil(tall - last.y + descent);
    }
    CFRelease(frame);
    return h;
}
void CGXDrawCoreText(NSAttributedString *s, CGRect rect, NSString *attribute, CGFloat side, CGFloat inset, UIImage *(^icon)(id value)) {
    if (!s.length || rect.size.width < 1) return;
    CGFloat tall = 100000, w = rect.size.width;
    CGXMDTopAligned = YES;
    CGXDrawSourceTokens(s, rect, w, rect.size.height);
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall);
    CGContextRef ctx = UIGraphicsGetCurrentContext(); CGContextSaveGState(ctx);
    CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
    CGContextTranslateCTM(ctx, rect.origin.x, rect.origin.y + tall); CGContextScaleCTM(ctx, 1, -1);
    CTFrameDraw(frame, ctx);
    CGContextRestoreGState(ctx); CFRelease(frame);
    if (attribute && icon) CGXDrawInlineIcons(s, rect, w, attribute, side, inset, icon);
    CGXMDTopAligned = NO;
}
CGRect CGXDrawPhotoPrint(CGRect b) {
    BOOL dark = [CGXTheme isDark];
    CGFloat side = MIN(b.size.width, b.size.height), border = side >= 60 ? 3 : side >= 30 ? 2 : 1;
    CGRect paper = CGRectMake(b.origin.x + 1, b.origin.y, b.size.width - 2, b.size.height - 2); // room for the shadow below
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSaveGState(c);
    CGContextSetShadowWithColor(c, CGSizeMake(0, 1), 1.5f, [UIColor colorWithWhite:0 alpha:dark ? .7f : .4f].CGColor);
    [CGXHex(dark ? 0xe4e6e1 : 0xffffff) setFill]; UIRectFill(paper);
    CGContextRestoreGState(c);
    CGRect pic = CGRectInset(paper, border, border);
    [CGXHex(dark ? 0xc9cdc8 : 0xe3e6e3) setFill]; UIRectFill(pic);
    return pic;
}

// A text label that also draws the typeset formulas in its text over the spaces kept for
// them (CGXMDFormulaAttribute), found by laying the text out again with Core Text.
@interface CGXMDTextLabel : UILabel
@end
@implementation CGXMDTextLabel
- (void)setAttributedText:(NSAttributedString *)s {
    [super setAttributedText:s];
    // VoiceOver reads each formula as readable text, not as the space kept for it.
    __block NSMutableString *spoken = nil; __block NSInteger shift = 0;
    if (s.length) [s enumerateAttribute:CGXMDFormulaAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) {
        if (!v) return;
        if (!spoken) spoken = [[s.string mutableCopy] autorelease];
        NSString *t = [NSString stringWithFormat:@" %@ ", CGXMathReadableText([v objectForKey:@"tex"])];
        [spoken replaceCharactersInRange:NSMakeRange(r.location + shift, r.length) withString:t]; shift += (NSInteger)t.length - (NSInteger)r.length;
    }];
    self.accessibilityLabel = spoken;
}
// Dotted underlines under the suggested follow-ups (CGXMDFollowUpAttribute) and lines through
// struck text (CGXMDStrikeAttribute), line by line.
- (void)drawRuns:(NSString *)attribute inRect:(CGRect)rect {
    BOOL strike = attribute == CGXMDStrikeAttribute;
    NSAttributedString *s = self.attributedText; NSMutableArray *at = [NSMutableArray array];
    if (s.length) [s enumerateAttribute:attribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) [at addObject:[NSValue valueWithRange:r]]; }];
    if (!at.count) return;
    CGFloat tall = 100000, w = self.bounds.size.width;
    CGFloat top = rect.origin.y + MAX(0, floor((rect.size.height - CGXMDTextHeight(s, w)) / 2));
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall); CFArrayRef lines = CTFrameGetLines(frame); CFIndex n = CFArrayGetCount(lines);
    CGPoint *origins = n ? malloc(sizeof(CGPoint) * n) : NULL; if (n) CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
    CGContextRef ctx = UIGraphicsGetCurrentContext(); CGContextSaveGState(ctx);
    CGFloat dash[2] = {1.5f, 2.5f}; if (!strike) CGContextSetLineDash(ctx, 0, dash, 2); CGContextSetLineWidth(ctx, 1);
    for (NSValue *v in at) {
        NSRange fr = v.rangeValue; UIColor *color = [s attribute:NSForegroundColorAttributeName atIndex:fr.location effectiveRange:NULL] ?: self.textColor;
        UIFont *font = [s attribute:NSFontAttributeName atIndex:fr.location effectiveRange:NULL] ?: self.font;
        CGContextSetStrokeColorWithColor(ctx, (strike ? color : [color colorWithAlphaComponent:.6f]).CGColor);
        for (CFIndex i = 0; i < n; i++) {
            CTLineRef line = CFArrayGetValueAtIndex(lines, i); CFRange lr = CTLineGetStringRange(line);
            NSUInteger a = MAX(fr.location, (NSUInteger)lr.location), b = MIN(NSMaxRange(fr), (NSUInteger)(lr.location + lr.length));
            while (b > a && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[s.string characterAtIndex:b - 1]]) b--;
            if (b <= a) continue;
            CGFloat x1 = origins[i].x + CTLineGetOffsetForStringIndex(line, a, NULL), x2 = origins[i].x + CTLineGetOffsetForStringIndex(line, b, NULL);
            CGFloat y = floor(top + tall - origins[i].y) + 2.5f;
            if (strike) y = floor(top + tall - origins[i].y - font.xHeight / 2) + .5f;
            CGContextMoveToPoint(ctx, rect.origin.x + x1, y); CGContextAddLineToPoint(ctx, rect.origin.x + x2, y); CGContextStrokePath(ctx);
        }
    }
    CGContextRestoreGState(ctx); free(origins); CFRelease(frame);
}
- (void)drawTextInRect:(CGRect)rect {
    CGXDrawSourceTokens(self.attributedText, rect, self.bounds.size.width, self.bounds.size.height);
    [super drawTextInRect:rect];
    [self drawRuns:CGXMDFollowUpAttribute inRect:rect];
    [self drawRuns:CGXMDStrikeAttribute inRect:rect];
    NSAttributedString *s = self.attributedText;
    if (!s.length || [s.string rangeOfString:@"\u00a0"].location == NSNotFound) return;
    NSMutableArray *at = [NSMutableArray array];
    [s enumerateAttribute:CGXMDFormulaAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) [at addObject:[NSValue valueWithRange:r]]; }];
    NSArray *icons = nil; // the pill icons of the Markdown view this label is in
    for (UIView *up = self.superview; up && !icons; up = up.superview) if ([up isKindOfClass:[CGXMarkdownView class]]) icons = ((CGXMarkdownView *)up).pillIcons;
    if (icons.count) [s enumerateAttribute:CGXMDPillIconAttribute inRange:NSMakeRange(0, s.length) options:0 usingBlock:^(id v, NSRange r, BOOL *stop) { if (v) [at addObject:[NSValue valueWithRange:r]]; }];
    if (!at.count) return;
    CGFloat tall = 100000, w = self.bounds.size.width;
    CGFloat top = rect.origin.y + MAX(0, floor((rect.size.height - CGXMDTextHeight(s, w)) / 2)); // UILabel centres its text
    CTFrameRef frame = CGXMDCreateFrame(s, w, tall);
    CFArrayRef lines = CTFrameGetLines(frame);
    CFIndex n = CFArrayGetCount(lines);
    CGPoint *origins = n ? malloc(sizeof(CGPoint) * n) : NULL;
    if (n) CTFrameGetLineOrigins(frame, CFRangeMake(0, 0), origins);
    for (NSValue *v in at) {
        NSUInteger k = v.rangeValue.location;
        for (CFIndex i = 0; i < n; i++) {
            CTLineRef line = CFArrayGetValueAtIndex(lines, i);
            CFRange r = CTLineGetStringRange(line);
            if ((CFIndex)k < r.location || (CFIndex)k >= r.location + r.length) continue;
            CGFloat x = origins[i].x + CTLineGetOffsetForStringIndex(line, k, NULL), baseline = top + tall - origins[i].y;
            NSNumber *pill = [s attribute:CGXMDPillIconAttribute atIndex:k effectiveRange:NULL];
            if (pill) { // centred on the pill's text, a little rounded
                NSUInteger n = pill.unsignedIntegerValue; UIImage *icon = n < icons.count ? [icons objectAtIndex:n] : nil;
                if (![icon isKindOfClass:[UIImage class]]) break;
                UIFont *font = [s attribute:NSFontAttributeName atIndex:k effectiveRange:NULL];
                CGFloat middle = baseline - CGXSourceTokenLift(s, k) - (font ? (font.ascender + font.descender) / 2 : 5);
                CGRect box = CGRectMake(round(rect.origin.x + x + CGXMDPillIconInset), round(middle - CGXMDPillIconSide / 2), CGXMDPillIconSide, CGXMDPillIconSide);
                CGContextRef ctx = UIGraphicsGetCurrentContext(); CGContextSaveGState(ctx);
                [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:3] addClip]; [icon drawInRect:box];
                CGContextRestoreGState(ctx);
                break;
            }
            NSDictionary *f = [s attribute:CGXMDFormulaAttribute atIndex:k effectiveRange:NULL];
            UIColor *color = [s attribute:NSForegroundColorAttributeName atIndex:k effectiveRange:NULL] ?: self.textColor;
            [[f objectForKey:@"formula"] drawAtBaseline:CGPointMake(rect.origin.x + x, baseline) scale:[[f objectForKey:@"scale"] floatValue] color:color];
            break;
        }
    }
    free(origins); CFRelease(frame);
}
@end

static UILabel *CGXMDLabel(NSAttributedString *s) {
    UILabel *l = [[[CGXMDTextLabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor];
    l.numberOfLines = 0;
    l.lineBreakMode = NSLineBreakByWordWrapping;
    l.attributedText = s;
    if (CGXMDLinksIn(s).count) {
        l.accessibilityTraits = UIAccessibilityTraitStaticText | UIAccessibilityTraitLink;
        l.accessibilityHint = CGXKitL(@"Opens the link");
    }
    return l;
}

#pragma mark - Pictures

// A picture as a photo print (CGXDrawPhotoPrint): placeholder while it loads, the picture fitted to cover
// the frame, or its description (alt text) when it cannot be shown. Loads through the
// app's loader (+[CGXVisualAnswerView imageLoader]) once it is on screen with a size.
// The button under a drawn SVG that switches the block between the picture and its source.
@interface CGXMDSourceToggle : UIButton { @public NSString *code; }
@end
@implementation CGXMDSourceToggle
- (void)dealloc { [code release]; [super dealloc]; }
@end

@interface CGXMDPictureFrame : UIControl {
@public
    NSURL *url, *fullURL, *link, *page; NSString *title, *attribution; UIImage *image; BOOL failed, requested, settled;
}
@end
@implementation CGXMDPictureFrame
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; self.isAccessibilityElement = YES; }
    return self;
}
- (void)dealloc { [url release]; [fullURL release]; [link release]; [page release]; [title release]; [attribution release]; [image release]; [super dealloc]; }
- (NSString *)accessibilityLabel {
    if (url && !image && !failed) return CGXKitL(@"Loading image");
    if (!image) return title.length ? title : CGXKitL(@"Image unavailable");
    return title.length ? [NSString stringWithFormat:CGXKitL(@"Open %@"), title] : CGXKitL(@"Open image");
}
- (UIAccessibilityTraits)accessibilityTraits { return UIAccessibilityTraitImage | (image || link ? UIAccessibilityTraitButton : 0) | (link ? UIAccessibilityTraitLink : 0); }
- (void)setHighlighted:(BOOL)h { BOOL was = self.highlighted; [super setHighlighted:h]; if (was != h && (image || link)) [self setNeedsDisplay]; }
- (void)didMoveToWindow { [super didMoveToWindow]; [self startLoading]; }
- (void)layoutSubviews { [super layoutSubviews]; [self startLoading]; }
- (void)startLoading {
    CGSize size = self.bounds.size;
    if (requested || !self.window || size.width < 1 || size.height < 1) return;
    requested = YES;
    CGXVisualImageLoader loader = [CGXVisualAnswerView imageLoader];
    if (!url || !loader) { failed = YES; settled = YES; [self setNeedsDisplay]; return; }
    CGFloat px = MIN(2048, ceil(MAX(size.width, size.height) * [UIScreen mainScreen].scale * 1.6f));
    NSURL *asked = [[url retain] autorelease];
    [self retain];
    loader(asked, px, ^(UIImage *img) {
        if (asked == url && !image && !failed) {
            if (img) image = [img retain]; else failed = YES;
            if (!settled || !self.window) [self setNeedsDisplay];
            else [UIView transitionWithView:self duration:.2 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowAnimatedContent animations:^{ [self setNeedsDisplay]; [self.layer displayIfNeeded]; } completion:nil];
        }
        [self release];
    });
    settled = YES;
}
- (void)drawRect:(CGRect)rect {
    CGRect pic = CGXDrawPhotoPrint(self.bounds);
    CGContextRef c = UIGraphicsGetCurrentContext();
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:pic];
    if (image) {
        CGSize s = image.size; if (s.width <= 0 || s.height <= 0) return;
        CGFloat k = MAX(pic.size.width / s.width, pic.size.height / s.height);
        CGSize d = CGSizeMake(s.width * k, s.height * k);
        CGContextSaveGState(c); [path addClip];
        CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
        [image drawInRect:CGRectMake(floor(CGRectGetMidX(pic) - d.width / 2), floor(CGRectGetMidY(pic) - d.height / 2), ceil(d.width), ceil(d.height))];
        if (self.highlighted) { [[UIColor colorWithWhite:0 alpha:.2f] setFill]; [path fill]; }
        CGContextRestoreGState(c);
    } else if (failed) {
        NSString *t = title.length ? title : CGXKitL(@"Image unavailable");
        UIFont *f = [UIFont systemFontOfSize:13];
        [CGXHex(0x5d6662) set]; // on the print's grey, in either theme
        CGRect box = CGRectInset(pic, 10, 8);
        CGSize ts = [t sizeWithFont:f constrainedToSize:box.size lineBreakMode:NSLineBreakByTruncatingTail];
        [t drawInRect:CGRectMake(box.origin.x, floor(CGRectGetMidY(pic) - ts.height / 2), box.size.width, ts.height) withFont:f lineBreakMode:NSLineBreakByTruncatingTail alignment:NSTextAlignmentCenter];
    }
}
@end

#pragma mark - Block views

// The answer is a flat column of blocks, one per paragraph, heading, code block, table,
// formula, picture row or rule, however deep it sits in quotes and lists: a block knows
// its left indent, the list marker it starts with (the first block of an item) and the
// quotes around it, whose bars the view draws across all their blocks.
// Text blocks are plain containers with no drawing of their own: a view that implements
// -drawRect: gets a full-size bitmap even when it draws nothing. Only rules draw
// (CGXMDDrawnBlock). Heights are cached per width.
// _root: the top-level Markdown block it came from, so a streaming answer keeps the
// blocks of finished top-level blocks (see -parseReusing:). _tail: the label the cursor
// would follow (nil after code, tables, rules and pictures). _frames: the label frames
// measured for _framesWidth.
// A display formula, centred; one wider than the answer scrolls sideways.
@interface CGXMDFormulaView : UIScrollView { @public CGXMathFormula *_formula; UIColor *_color; UIView *_canvas; }
- (CGFloat)heightForWidth:(CGFloat)w;
@end
@interface CGXMDFormulaCanvas : UIView { @public CGXMDFormulaView *_owner; }
@end
@implementation CGXMDFormulaCanvas
- (void)drawRect:(CGRect)rect { CGXMDFormulaView *o = _owner; [o->_formula drawAtBaseline:CGPointMake(4, 4 + ceil(o->_formula.ascent)) scale:1 color:o->_color]; }
@end
@implementation CGXMDFormulaView
- (id)initWithFormula:(CGXMathFormula *)f color:(UIColor *)color {
    if ((self = [super initWithFrame:CGRectZero])) {
        _formula = [f retain]; _color = [color retain];
        self.showsVerticalScrollIndicator = NO; self.alwaysBounceHorizontal = NO; self.scrollsToTop = NO; self.backgroundColor = [UIColor clearColor];
        CGXMDFormulaCanvas *c = [[[CGXMDFormulaCanvas alloc] initWithFrame:CGRectZero] autorelease];
        c->_owner = self; c.opaque = NO; c.backgroundColor = [UIColor clearColor]; c.contentMode = UIViewContentModeRedraw; c.userInteractionEnabled = NO;
        _canvas = c; [self addSubview:c];
        self.isAccessibilityElement = YES;
    }
    return self;
}
- (void)dealloc { [_formula release]; [_color release]; [super dealloc]; }
- (CGFloat)heightForWidth:(CGFloat)w { return ceil(_formula.ascent) + ceil(_formula.descent) + 8; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize b = self.bounds.size; CGFloat fw = ceil(_formula.width) + 8;
    CGRect f = CGRectMake(fw < b.width ? floor((b.width - fw) / 2) : 0, 0, fw, b.height);
    if (!CGRectEqualToRect(_canvas.frame, f)) { _canvas.frame = f; [_canvas setNeedsDisplay]; }
    self.contentSize = CGSizeMake(MAX(fw, b.width), b.height);
}
@end

@interface CGXMDBlock : UIView { @public CGXMDKind _kind; CGFloat _top, _bottom, _indent, _markerWidth; NSMutableArray *_labels; NSArray *_rows, *_quotes; UILabel *_marker;
    CGFloat _cachedWidth, _cachedHeight; NSUInteger _root; UILabel *_tail; NSArray *_frames; CGFloat _framesWidth, _framesHeight; int _links;
#ifdef CGX_MERMAN
    CGXCodeBlockView *_mermaidCode; UIButton *_mermaidPicture; BOOL _mermaidSettled;
#endif
}
- (CGFloat)heightForWidth:(CGFloat)w;
@end
@interface CGXMDDrawnBlock : CGXMDBlock
@end

@implementation CGXMDBlock
- (id)initWithKind:(CGXMDKind)k { if ((self = [super initWithFrame:CGRectZero])) { _kind = k; _labels = [[NSMutableArray alloc] init]; _cachedWidth = -1; _framesWidth = -1; self.backgroundColor = [UIColor clearColor]; } return self; }
- (void)dealloc {
#ifdef CGX_MERMAN
    [_mermaidCode release]; [_mermaidPicture release];
#endif
    [_labels release]; [_rows release]; [_quotes release]; [_frames release]; [super dealloc];
}
- (void)invalidateHeight { _cachedWidth = -1; _framesWidth = -1; }

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    if (apply && _marker) { // the item's marker hangs in the margin to the left of the block
        CGFloat mh = CGXMDTextHeight(_marker.attributedText, _markerWidth);
        _marker.frame = CGRectMake(-_markerWidth - 6, _kind == CGXMDHeading3 ? 0 : 0, _markerWidth, mh);
    }
    if (_kind == CGXMDRule) return 9;
    if (_kind == CGXMDFigure) { // a drawn picture or its source, with the switch below
        UIView *v = [_labels objectAtIndex:0]; UIButton *t = _labels.count > 1 ? [_labels objectAtIndex:1] : nil;
#ifdef CGX_MERMAN
        if (_mermaidPicture) {
            // The diagram alone, its 28-pt "code" disc never over it: beside its lower right
            // corner when the margin holds the disc, else on a strip below it. The code has
            // "Diagram" in its own header.
            if (v != _mermaidPicture) {
                CGFloat height = [_mermaidCode heightForWidth:w];
                if (apply) v.frame = CGRectMake(0, 0, w, height);
                return height;
            }
            CGSize size = _mermaidPicture.currentImage.size;
            CGFloat fit = MIN(1, MIN(w / size.width, 300 / size.height));
            CGFloat width = floor(size.width * fit), drawn = ceil(size.height * fit), left = floor((w - width) / 2);
            BOOL beside = w - (left + width) >= 34;
            CGFloat height = beside ? MAX(32, drawn) : drawn + 34;
            if (apply) {
                v.frame = CGRectMake(left, 0, width, drawn);
                CGFloat cx = beside ? left + width + 18 : w - 14, cy = height - 16; // the disc's centre
                t.frame = CGRectMake(cx - 22, cy - 22, 44, 44);
            }
            return height;
        }
#endif
        BOOL drawn = [v isKindOfClass:[CGXSVGView class]];
        CGFloat h = drawn ? [(CGXSVGView *)v heightForWidth:w] : [(CGXCodeBlockView *)v heightForWidth:w];
        if (apply) {
            v.frame = CGRectMake(0, 0, drawn ? [(CGXSVGView *)v preferredWidthForWidth:w] : w, h);
            t.frame = CGRectMake(0, h + 2, MIN(w, ceil([t sizeThatFits:CGSizeMake(w, 30)].width) + 4), 28);
        }
        return h + (t ? 30 : 0);
    }
    if (_kind == CGXMDMathBlock && [[_labels lastObject] isKindOfClass:[CGXMDFormulaView class]]) {
        CGXMDFormulaView *v = [_labels lastObject];
        CGFloat h = [v heightForWidth:w];
        if (apply) v.frame = CGRectMake(0, 0, w, h);
        return h;
    }
    if (_kind == CGXMDEmbed) { // one of the answer's part views, at its place in the text
        UIView *v = [_labels lastObject];
        CGFloat h = [v respondsToSelector:@selector(heightForWidth:)] ? [(id)v heightForWidth:w] : [v sizeThatFits:CGSizeMake(w, CGFLOAT_MAX)].height;
        if (apply) v.frame = CGRectMake(0, 0, w, ceil(h));
        return ceil(h);
    }
    if (_kind == CGXMDCode) {
        CGXCodeBlockView *cb = [_labels lastObject];
        if (apply) cb.frame = CGRectMake(0, 0, w, self.bounds.size.height);
        return [cb heightForWidth:w];
    }
    if (_framesWidth == w && _frames) {
        if (apply) for (NSUInteger i = 0; i < _frames.count && i < _labels.count; i++) [[_labels objectAtIndex:i] setFrame:[[_frames objectAtIndex:i] CGRectValue]];
        return _framesHeight;
    }
    NSMutableArray *fr = [NSMutableArray arrayWithCapacity:_labels.count];
    UILabel *l = [_labels lastObject];
    CGFloat h = CGXMDTextHeight(l.attributedText, w);
    if (l) [fr addObject:[NSValue valueWithCGRect:CGRectMake(0, 0, w, h)]];
    [_frames release]; _frames = [fr copy]; _framesWidth = w; _framesHeight = h;
    if (apply && l) l.frame = CGRectMake(0, 0, w, h);
    return h;
}
- (CGFloat)heightForWidth:(CGFloat)w {
    if (w != _cachedWidth) { _cachedHeight = [self layout:w apply:NO]; _cachedWidth = w; }
    return _cachedHeight;
}
- (void)layoutSubviews { [super layoutSubviews]; [self layout:self.bounds.size.width apply:YES]; }
@end

@implementation CGXMDDrawnBlock
- (id)initWithKind:(CGXMDKind)k { if ((self = [super initWithKind:k])) { self.opaque = NO; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [CGXTheme cardStrokeColor].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 4, self.bounds.size.width, 1 / UIScreen.mainScreen.scale));
}
@end

// A row of pictures: one picture as wide as the answer (its own aspect, capped), a
// carousel that scrolls sideways, or a grid of up to three per row. Its height depends
// only on the width and the pictures' declared sizes, never on loading.
@interface CGXMDPicturesBlock : CGXMDBlock { @public NSArray *_items; NSString *_layout; UIScrollView *_scroll; UILabel *_caption; }
@end
@implementation CGXMDPicturesBlock
- (void)dealloc { [_items release]; [_layout release]; [_scroll release]; [super dealloc]; }
- (BOOL)carousel { return [_layout isEqual:@"carousel"] && _items.count > 1; }
- (CGFloat)aspectOf:(NSDictionary *)it { CGFloat w = [[it objectForKey:@"width"] floatValue], h = [[it objectForKey:@"height"] floatValue]; return w > 0 && h > 0 ? MAX(.4f, MIN(2.5f, w / h)) : 0; }
- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    NSUInteger n = _labels.count;
    if (!n) return 0;
    CGFloat gap = 6, y = 0;
    if ([self carousel]) {
        CGFloat h = CGXIsPad() ? 190 : 140, x = 0;
        for (NSUInteger i = 0; i < n; i++) {
            CGFloat a = [self aspectOf:[_items objectAtIndex:i]]; CGFloat cw = floor(MAX(100, MIN(w * .8f, h * (a > 0 ? a : 1.25f))));
            if (apply) [[_labels objectAtIndex:i] setFrame:CGRectMake(x, 0, cw, h)];
            x += cw + gap;
        }
        if (apply) { _scroll.frame = CGRectMake(0, 0, w, h); _scroll.contentSize = CGSizeMake(MAX(w, x - gap), h); }
        y = h;
    } else if (n == 1) {
        CGFloat a = [self aspectOf:[_items objectAtIndex:0]], cap = CGXIsPad() ? 440 : 300;
        CGFloat h = floor(MIN(cap, MAX(90, w / (a > 0 ? a : 1.5f)))), cw = a > 0 ? MIN(w, floor(h * a)) : w;
        if (apply) [[_labels objectAtIndex:0] setFrame:CGRectMake(0, 0, MAX(cw, MIN(w, 120)), h)];
        y = h;
    } else {
        NSUInteger perRow = n == 2 || n == 4 ? 2 : 3;
        CGFloat cw = floor((w - gap * (perRow - 1)) / perRow), ch = floor(cw * (perRow == 2 ? .75f : 1));
        for (NSUInteger i = 0; i < n; i++) {
            NSUInteger row = i / perRow, col = i % perRow;
            if (apply) [[_labels objectAtIndex:i] setFrame:CGRectMake(col * (cw + gap), row * (ch + gap), col + 1 == perRow ? w - col * (cw + gap) : cw, ch)];
        }
        y = ((n + perRow - 1) / perRow) * (ch + gap) - gap;
    }
    if (_caption) {
        CGFloat ch = CGXMDTextHeight(_caption.attributedText, w);
        if (apply) _caption.frame = CGRectMake(0, y + 4, w, ch);
        y += 4 + ch;
    }
    return y;
}
@end

#pragma mark - Tables

// Tables keep the body font. Each column takes the width its text needs, up to a
// cap where it starts to wrap. When the columns fit, the table fills the answer;
// when they fit after wrapping the long ones, those wrap; otherwise the table keeps
// its widths and scrolls sideways inside the answer, with a fade on the cut edge.
@interface CGXMDTableGrid : UIView { @public NSArray *_rows, *_labels; NSArray *_cols; CGFloat _headerHeight; }
@end
@implementation CGXMDTableGrid
- (id)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)dealloc { [_rows release]; [_labels release]; [_cols release]; [super dealloc]; }
- (void)drawRect:(CGRect)rect {
    if (!_cols.count) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    BOOL dark = [CGXTheme isDark];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, w, _headerHeight), [NSArray arrayWithObjects:CGXHex(dark ? 0x2a3a33 : 0xf6f9f7), CGXHex(dark ? 0x22302a : 0xe4ebe7), nil], nil);
    CGContextSetStrokeColorWithColor(ctx, CGXHex(dark ? 0x2c3d35 : 0xcfd9d4).CGColor);
    CGContextSetLineWidth(ctx, 1);
    CGContextStrokeRect(ctx, CGRectMake(.5, .5, w - 1, h - 1));
    CGFloat x = 0;
    for (NSUInteger c = 0; c + 1 < _cols.count; c++) { x += [[_cols objectAtIndex:c] floatValue]; CGContextMoveToPoint(ctx, x + .5, 0); CGContextAddLineToPoint(ctx, x + .5, h); }
    NSUInteger li = 0;
    for (NSUInteger r = 0; r + 1 < _rows.count; r++) {
        li += [[_rows objectAtIndex:r] count];
        if (li >= _labels.count) break;
        CGFloat y = [[_labels objectAtIndex:li] frame].origin.y - 4 + .5;
        CGContextMoveToPoint(ctx, 0, y); CGContextAddLineToPoint(ctx, w, y);
    }
    CGContextStrokePath(ctx);
}
@end

static UIImage *CGXMDFadeImage(BOOL towardRight) {
    // Drawn once per theme and side (every table used to draw two on every rebuild).
    UIColor *card = [CGXTheme cardColor];
    NSString *key = [NSString stringWithFormat:@"md-table-fade-%d-%@", towardRight, card];
    return [CGXTheme imageForKey:key size:CGSizeMake(28, 1) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect rect) {
    (void)ctx; (void)rect; CGFloat w = 28;
    CGFloat r = 1, g = 1, b = 1, a = 1;
    if (![card getRed:&r green:&g blue:&b alpha:&a]) { CGFloat white = 1; [card getWhite:&white alpha:&a]; r = g = b = white; }
    for (int i = 0; i < (int)w; i++) {
        CGFloat t = (i + .5) / w; t = towardRight ? t : 1 - t;
        [[UIColor colorWithRed:r green:g blue:b alpha:t * t * .95] setFill];
        UIRectFill(CGRectMake(i, 0, 1, 1));
    }
    }];
}

@interface CGXMDTableBlock : CGXMDBlock <UIScrollViewDelegate> { UIScrollView *_scroll; CGXMDTableGrid *_grid; UIImageView *_fadeLeft, *_fadeRight; NSArray *_natural; CGFloat _appliedWidth; }
- (void)addCell:(UILabel *)l;
@end
@implementation CGXMDTableBlock
- (id)initWithKind:(CGXMDKind)k {
    if ((self = [super initWithKind:k])) {
        _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
        _scroll.showsVerticalScrollIndicator = NO; _scroll.scrollsToTop = NO; _scroll.directionalLockEnabled = YES;
        _scroll.backgroundColor = [UIColor clearColor]; _scroll.delegate = self;
        _scroll.indicatorStyle = [CGXTheme isDark] ? UIScrollViewIndicatorStyleWhite : UIScrollViewIndicatorStyleDefault;
        [self addSubview:_scroll];
        _grid = [[CGXMDTableGrid alloc] initWithFrame:CGRectZero];
        [_scroll addSubview:_grid];
        _fadeLeft = [[UIImageView alloc] initWithImage:CGXMDFadeImage(NO)]; _fadeRight = [[UIImageView alloc] initWithImage:CGXMDFadeImage(YES)];
        for (UIImageView *f in [NSArray arrayWithObjects:_fadeLeft, _fadeRight, nil]) { f.userInteractionEnabled = NO; f.hidden = YES; [self addSubview:f]; }
    }
    return self;
}
- (void)dealloc { _scroll.delegate = nil; [_scroll release]; [_grid release]; [_fadeLeft release]; [_fadeRight release]; [_natural release]; [super dealloc]; }
- (void)addCell:(UILabel *)l { [_grid addSubview:l]; [_labels addObject:l]; }
- (void)setRows:(NSArray *)rows { [_rows release]; _rows = [rows retain]; [_grid->_rows release]; _grid->_rows = [rows retain]; }

static CGFloat CGXMDTablePad = 12; // 6 pt either side of a cell's text

// Single-line width of each column, capped where long text should wrap instead.
- (NSArray *)natural {
    if (_natural) return _natural;
    NSUInteger cols = 0;
    for (NSArray *r in _rows) cols = MAX(cols, r.count);
    CGFloat cap = CGXIsPad() ? 300 : 210, *w = calloc(cols ? cols : 1, sizeof(CGFloat));
    NSUInteger li = 0;
    for (NSArray *r in _rows) {
        for (NSUInteger c = 0; c < r.count && li < _labels.count; c++, li++) {
            NSAttributedString *t = [[_labels objectAtIndex:li] attributedText];
            CGFloat tw = t.length ? ceil([t boundingRectWithSize:CGSizeMake(100000, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.width) : 0;
            w[c] = MAX(w[c], MIN(cap, tw + CGXMDTablePad + 1));
        }
    }
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger c = 0; c < cols; c++) [out addObject:[NSNumber numberWithFloat:MAX(w[c], 36)]];
    free(w);
    _natural = [out copy];
    return _natural;
}

- (NSArray *)columnsForWidth:(CGFloat)avail {
    NSArray *nat = [self natural];
    NSUInteger n = nat.count;
    CGFloat total = 0, floorSum = 0, slack = 0, floorCap = CGXIsPad() ? 120 : 96;
    for (NSNumber *v in nat) { CGFloat f = v.floatValue; total += f; floorSum += MIN(f, floorCap); slack += f - MIN(f, floorCap); }
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:n];
    if (total <= avail) {           // fits: stretch every column in proportion
        for (NSNumber *v in nat) [out addObject:[NSNumber numberWithFloat:floor(v.floatValue * avail / total)]];
    } else if (floorSum <= avail && slack > 0) { // fits once the long columns wrap
        CGFloat extra = avail - floorSum;
        for (NSNumber *v in nat) { CGFloat f = MIN(v.floatValue, floorCap); [out addObject:[NSNumber numberWithFloat:floor(f + (v.floatValue - f) * extra / slack)]]; }
    } else return nat;               // too wide: keep the widths and scroll
    CGFloat used = 0; for (NSNumber *v in out) used += v.floatValue;
    if (n) [out replaceObjectAtIndex:n - 1 withObject:[NSNumber numberWithFloat:[[out lastObject] floatValue] + (avail - used)]];
    return out;
}

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    // Cells never change once the block is built: lay out (and redraw the grid) once per width.
    if (apply && w == _appliedWidth && _appliedWidth > 0) return [self heightForWidth:w];
    NSArray *cols = [self columnsForWidth:w];
    if (!cols.count) return 0;
    CGFloat y = 0, total = 0, header = 0;
    for (NSNumber *v in cols) total += v.floatValue;
    NSUInteger li = 0, ri = 0;
    for (NSArray *r in _rows) {
        CGFloat rh = 0;
        for (NSUInteger c = 0; c < r.count && li + c < _labels.count; c++) rh = MAX(rh, CGXMDTextHeight([[_labels objectAtIndex:li + c] attributedText], [[cols objectAtIndex:c] floatValue] - CGXMDTablePad));
        rh += 8;
        CGFloat x = 0;
        for (NSUInteger c = 0; c < r.count && li + c < _labels.count; c++) {
            CGFloat cw = [[cols objectAtIndex:c] floatValue];
            if (apply) [[_labels objectAtIndex:li + c] setFrame:CGRectMake(x + 6, y + 4, cw - CGXMDTablePad, rh - 8)];
            x += cw;
        }
        li += r.count; y += rh;
        if (ri++ == 0) header = y;
    }
    CGFloat h = y + 1;
    if (apply) {
        [_grid->_labels release]; _grid->_labels = [_labels copy];
        [_grid->_cols release]; _grid->_cols = [cols retain];
        _grid->_headerHeight = header;
        _scroll.frame = CGRectMake(0, 0, w, h);
        _grid.frame = CGRectMake(0, 0, total, h);
        _scroll.contentSize = CGSizeMake(total, h);
        if (_scroll.contentOffset.x > MAX(0, total - w)) _scroll.contentOffset = CGPointMake(MAX(0, total - w), 0);
        _fadeLeft.frame = CGRectMake(0, 1, 28, h - 2); _fadeRight.frame = CGRectMake(w - 28, 1, 28, h - 2);
        [_grid setNeedsDisplay];
        [self updateFades];
        _appliedWidth = w;
    }
    return h;
}
- (void)updateFades {
    CGFloat x = _scroll.contentOffset.x, max = _scroll.contentSize.width - _scroll.bounds.size.width;
    _fadeLeft.hidden = x <= 1;
    _fadeRight.hidden = max <= 1 || x >= max - 1;
}
- (void)scrollViewDidScroll:(UIScrollView *)s { [self updateFades]; }
- (void)didMoveToWindow { [super didMoveToWindow]; if (self.window && _scroll.contentSize.width > _scroll.bounds.size.width + 1) [_scroll flashScrollIndicators]; }
@end

#pragma mark - View

@interface CGXMarkdownView () <UIActionSheetDelegate> {
    NSString *_markdown; NSArray *_pictures, *_partViews, *_pillIcons; NSMutableSet *_shownSources; NSMutableIndexSet *_placedParts; NSMutableArray *_blocks, *_bars; NSMutableDictionary *_quoteX; NSUInteger _quoteSeq;
    UILabel *_cursorLabel; NSAttributedString *_cursorBase; CGXInkFade *_ink; NSUInteger _inkPainted; NSTimer *_inkTimer;
    NSArray *_choice; UITapGestureRecognizer *_tap; BOOL _dying; CGFloat _cachedWidth, _cachedHeight; NSArray *_sigs; NSString *_env;
    // While building: the base text attributes and the code block count.
    NSDictionary *_base; NSInteger _codeBlocks; NSUInteger _root;
#ifdef CGX_MERMAN
    BOOL _mermaidPending, _mermaidRetryScheduled;
#endif
}
@end

@implementation CGXMarkdownView
@synthesize citationURLs = _citationURLs;
@synthesize copyCodeEnabled = _copyCodeEnabled, showsCursor = _showsCursor, cursorOn = _cursorOn, codeDelegate = _codeDelegate, linkDelegate = _linkDelegate;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _blocks = [[NSMutableArray alloc] init];
        _bars = [[NSMutableArray alloc] init];
        _quoteX = [[NSMutableDictionary alloc] init];
        _cursorOn = YES;
        _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        _tap.enabled = NO;
        [self addGestureRecognizer:_tap];
    }
    return self;
}
- (void)dealloc {
    _dying = YES; [_tap removeTarget:self action:NULL]; [self removeGestureRecognizer:_tap]; [_tap release];
    [_citationURLs release]; [_pictures release]; [_partViews release]; [_pillIcons release]; [_shownSources release]; [_placedParts release]; [_markdown release]; [_blocks release]; [_bars release]; [_quoteX release];
    [_cursorBase release]; [_ink release]; [_choice release]; [_sigs release]; [_env release]; [_base release];
    [super dealloc];
}

#pragma mark - Links

- (NSArray *)links {
    NSMutableArray *all = [NSMutableArray array];
    for (CGXMDBlock *b in _blocks) {
        if (b->_kind == CGXMDTable) { for (id l in b->_labels) [all addObjectsFromArray:CGXMDLinksIn([(UILabel *)l attributedText])]; continue; }
        if (b->_kind == CGXMDPictures) { for (CGXMDPictureFrame *f in b->_labels) if (f->link) [all addObject:@{@"url": f->link, @"title": f->title.length ? f->title : f->link.absoluteString}]; continue; }
        for (id l in b->_labels) if ([l isKindOfClass:[UILabel class]]) [all addObjectsFromArray:CGXMDLinksIn([(UILabel *)l attributedText])];
    }
    for (NSUInteger i = 0; i < all.count; i++) { // callers want {title, url}
        NSDictionary *d = [all objectAtIndex:i];
        [all replaceObjectAtIndex:i withObject:@{@"url": d[@"url"], @"title": d[@"title"]}];
    }
    return all;
}

- (void)setLinkDelegate:(id<CGXMarkdownViewDelegate>)d { _linkDelegate = d; [self updateTap]; }
- (BOOL)hasLinks {
    for (CGXMDBlock *b in _blocks) {
        if (!b->_links) {
            b->_links = 1;
            for (id l in b->_labels) if ([l isKindOfClass:[UILabel class]] && CGXMDLinksIn([(UILabel *)l attributedText]).count) { b->_links = 2; break; }
        }
        if (b->_links == 2) return YES;
    }
    return NO;
}
- (void)updateTap { _tap.enabled = _linkDelegate != nil && [self hasLinks]; }

- (void)selectLink:(NSDictionary *)link {
    if ([_linkDelegate respondsToSelector:@selector(markdownView:didSelectLinkURL:title:)]) [_linkDelegate markdownView:self didSelectLinkURL:[link objectForKey:@"url"] title:[link objectForKey:@"title"]];
}

- (void)tapped:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    // The label under the finger (paragraph, heading or table cell), then the link in it.
    UILabel *hit = nil;
    for (CGXMDBlock *b in _blocks) {
        if (!CGRectContainsPoint(CGRectInset(b.frame, 0, -4), [g locationInView:self])) continue;
        CGPoint p = [g locationInView:b];
        CGFloat best = 10000;
        for (id l in b->_labels) {
            if (![l isKindOfClass:[UILabel class]]) continue;
            CGRect f = CGRectInset([b convertRect:[(UILabel *)l bounds] fromView:l], -4, -6); // table cells sit in a scroll view
            if (CGRectContainsPoint(f, p)) { hit = l; break; }
            CGFloat d = fabs(CGRectGetMidY(f) - p.y);
            if (d < best && p.y >= f.origin.y - 6 && p.y <= CGRectGetMaxY(f) + 6) { best = d; hit = l; }
        }
        if (hit) break;
    }
    NSArray *links = hit ? CGXMDLinksIn(hit.attributedText) : nil;
    if (!links.count) return;
    NSDictionary *exact = CGXMDLinkAtPoint(hit, [g locationInView:hit]);
    if (exact) { [self selectLink:exact]; return; }
    if (links.count == 1) { [self selectLink:[links objectAtIndex:0]]; return; }
    [_choice release]; _choice = [links copy];
    UIActionSheet *sheet = [[[UIActionSheet alloc] initWithTitle:CGXKitL(@"Links") delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil] autorelease];
    for (NSDictionary *l in links) [sheet addButtonWithTitle:[l objectForKey:@"title"]];
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:CGXKitL(@"Cancel")];
    [sheet showInView:self.window ? self.window : self];
}

- (void)actionSheet:(UIActionSheet *)sheet clickedButtonAtIndex:(NSInteger)index {
    if (index != sheet.cancelButtonIndex && index >= 0 && (NSUInteger)index < _choice.count) [self selectLink:[_choice objectAtIndex:(NSUInteger)index]];
    [_choice release]; _choice = nil;
}

- (void)pictureTapped:(CGXMDPictureFrame *)f {
    if (f->link) { [self selectLink:@{@"url": f->link, @"title": f->title.length ? f->title : f->link.absoluteString}]; return; }
    // A picture of a group opens the group (the pictures that are not links), at this one.
    CGXMDBlock *owner = nil;
    for (CGXMDBlock *b in _blocks) if (b->_kind == CGXMDPictures && [b->_labels containsObject:f]) { owner = b; break; }
    NSMutableArray *items = [NSMutableArray array]; NSUInteger at = 0;
    for (CGXMDPictureFrame *g in owner->_labels) {
        if (g->link || (!g->image && !g->fullURL)) continue;
        if (g == f) at = items.count;
        NSMutableDictionary *it = [NSMutableDictionary dictionary];
        if (g->image) [it setObject:g->image forKey:@"image"];
        if (g->fullURL) [it setObject:g->fullURL forKey:@"full"];
        if (g->title.length) [it setObject:g->title forKey:@"title"];
        if (g->attribution.length) [it setObject:g->attribution forKey:@"attribution"];
        if (g->page) [it setObject:g->page forKey:@"page"];
        [it setObject:g forKey:@"view"]; // VoiceOver goes back to it when the viewer closes
        [items addObject:it];
    }
    if (items.count && [_linkDelegate respondsToSelector:@selector(markdownView:didSelectPictures:index:)]) { [_linkDelegate markdownView:self didSelectPictures:items index:at]; return; }
    if (!f->image) return;
    if ([_linkDelegate respondsToSelector:@selector(markdownView:didSelectImage:fullURL:title:)]) [_linkDelegate markdownView:self didSelectImage:f->image fullURL:f->fullURL title:f->title];
}

// The picture a long press landed on (a view from -hitTest:), for its actions: one that is
// shown and is not itself a link.
- (NSDictionary *)pictureForView:(UIView *)v {
    while (v && v != self && ![v isKindOfClass:[CGXMDPictureFrame class]]) v = v.superview;
    if (![v isKindOfClass:[CGXMDPictureFrame class]]) return nil;
    CGXMDPictureFrame *f = (CGXMDPictureFrame *)v;
    if (f->link || !f->image) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObjectsAndKeys:f->image, @"image", f, @"view", nil];
    if (f->fullURL) [d setObject:f->fullURL forKey:@"full"];
    if (f->title.length) [d setObject:f->title forKey:@"title"];
    if (f->attribution.length) [d setObject:f->attribution forKey:@"attribution"];
    if (f->page) [d setObject:f->page forKey:@"page"];
    return d;
}

#pragma mark - Properties

- (NSString *)markdown { return _markdown; }
- (void)setMarkdown:(NSString *)md { if ([md isEqualToString:_markdown]) return; [_markdown release]; _markdown = [md copy]; [self rebuildReusing:YES]; }
// "Show code" / "Show picture" under a drawn SVG: the answer is built again with the other one.
- (void)sourceToggled:(CGXMDSourceToggle *)t {
    [[t retain] autorelease];
    if (!_shownSources) _shownSources = [[NSMutableSet alloc] init];
    if ([_shownSources containsObject:t->code]) [_shownSources removeObject:t->code]; else [_shownSources addObject:t->code];
    [self rebuild]; [self setNeedsLayout];
    if ([_linkDelegate respondsToSelector:@selector(markdownViewDidChangeHeight:)]) [_linkDelegate markdownViewDidChangeHeight:self];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
}

#ifdef CGX_MERMAN
- (void)mermaidHeightChanged {
    _cachedWidth = -1;
    [self setNeedsLayout];
    if ([_linkDelegate respondsToSelector:@selector(markdownViewDidChangeHeight:)]) [_linkDelegate markdownViewDidChangeHeight:self];
}

- (void)showMermaidSource:(BOOL)source inBlock:(CGXMDBlock *)block {
    UIView *body = [block->_labels objectAtIndex:0];
    UIView *next = source ? (UIView *)block->_mermaidCode : block->_mermaidPicture;
    if (body != next) {
        [body removeFromSuperview];
        [block->_labels replaceObjectAtIndex:0 withObject:next];
        [block addSubview:next];
    }
    UIButton *codeSwitch = [block->_labels objectAtIndex:1];
    codeSwitch.hidden = source;
    [block bringSubviewToFront:codeSwitch];
    [block invalidateHeight];
}

// The disc over the diagram shows its code; "Diagram" in the code's header goes back.
// The choice is kept per source while the view lives (re-renders keep it).
- (void)setMermaidSource:(BOOL)source inBlock:(CGXMDBlock *)block {
    if (!block->_mermaidPicture) return;
    if (!_shownSources) _shownSources = [[NSMutableSet alloc] init];
    if (source) [_shownSources addObject:block->_mermaidCode.code];
    else [_shownSources removeObject:block->_mermaidCode.code];
    [self showMermaidSource:source inBlock:block];
    [self mermaidHeightChanged];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, source ? (id)block->_mermaidCode : (id)block->_mermaidPicture);
}
- (void)mermaidShowCode:(UIButton *)sender {
    if ([sender.superview isKindOfClass:[CGXMDBlock class]]) [self setMermaidSource:YES inBlock:(CGXMDBlock *)sender.superview];
}
- (void)mermaidShowDiagram:(UIButton *)sender {
    for (CGXMDBlock *b in _blocks) if (b->_mermaidCode && sender.superview == b->_mermaidCode) { [self setMermaidSource:NO inBlock:b]; return; }
}

- (void)openMermaidPicture:(UIButton *)sender {
    if ([_linkDelegate respondsToSelector:@selector(markdownView:didSelectImage:fullURL:title:)])
        [_linkDelegate markdownView:self didSelectImage:sender.currentImage fullURL:nil title:CGXKitL(@"Mermaid diagram")];
}

- (void)attachMermaidPicture:(UIImage *)image toBlock:(CGXMDBlock *)block {
    UIButton *picture = [UIButton buttonWithType:UIButtonTypeCustom];
    picture.accessibilityLabel = CGXKitL(@"Mermaid diagram");
    picture.accessibilityTraits |= UIAccessibilityTraitImage;
    picture.imageView.contentMode = UIViewContentModeScaleAspectFit;
    [picture setImage:image forState:UIControlStateNormal];
    [picture addTarget:self action:@selector(openMermaidPicture:) forControlEvents:UIControlEventTouchUpInside];
    block->_mermaidPicture = [picture retain];
    UIButton *codeSwitch = [UIButton buttonWithType:UIButtonTypeCustom];
    [codeSwitch setImage:[CGXScrollToBottomButton glassDiscWithGlyph:@"terminal" diameter:28 pressed:NO] forState:UIControlStateNormal];
    [codeSwitch setImage:[CGXScrollToBottomButton glassDiscWithGlyph:@"terminal" diameter:28 pressed:YES] forState:UIControlStateHighlighted];
    codeSwitch.adjustsImageWhenHighlighted = NO;
    codeSwitch.accessibilityLabel = CGXKitL(@"Show code");
    codeSwitch.accessibilityIdentifier = @"chat.mermaid.code";
    [codeSwitch addTarget:self action:@selector(mermaidShowCode:) forControlEvents:UIControlEventTouchUpInside];
    [block->_mermaidCode setSwitchTitle:CGXKitL(@"Diagram") accessibilityLabel:CGXKitL(@"Show diagram") target:self action:@selector(mermaidShowDiagram:)];
    block->_kind = CGXMDFigure;
    [block->_labels addObject:codeSwitch];
    [block addSubview:codeSwitch];
    [self showMermaidSource:[_shownSources containsObject:block->_mermaidCode.code] inBlock:block];
}

- (void)requestMermaidPreview {
    if (_mermaidPending || _mermaidRetryScheduled || _showsCursor || !self.window || self.hidden) return;
    for (CGXMDBlock *block in _blocks) {
        if (!block->_mermaidCode || block->_mermaidSettled) continue;
        NSString *source = block->_mermaidCode.code;
        id cached = CGXCachedFlowchart(source);
        if (cached) {
            block->_mermaidSettled = YES;
            if (cached != [NSNull null]) {
                [self attachMermaidPicture:cached toBlock:block];
                [self mermaidHeightChanged];
                _mermaidRetryScheduled = YES;
                [self performSelector:@selector(retryMermaidPreview) withObject:nil afterDelay:0];
                return; // the height delegate can rebuild the block array
            }
            continue;
        }
        if (CGXRequestFlowchart(source, ^(UIImage *image) {
            _mermaidPending = NO;
            if (block.superview == self) {
                block->_mermaidSettled = YES;
                if (image) {
                    [self attachMermaidPicture:image toBlock:block];
                    [self mermaidHeightChanged];
                }
            }
            [self requestMermaidPreview];
        })) {
            _mermaidPending = YES;
        } else {
            _mermaidRetryScheduled = YES;
            [self performSelector:@selector(retryMermaidPreview) withObject:nil afterDelay:.25];
        }
        return;
    }
}

- (void)retryMermaidPreview {
    _mermaidRetryScheduled = NO;
    [self requestMermaidPreview];
}

- (void)scheduleMermaidPreview {
    if (_mermaidPending || _mermaidRetryScheduled || _showsCursor || !self.window || self.hidden) return;
    for (CGXMDBlock *block in _blocks) {
        if (!block->_mermaidCode || block->_mermaidSettled) continue;
        _mermaidRetryScheduled = YES;
        [self performSelector:@selector(retryMermaidPreview) withObject:nil afterDelay:0];
        break;
    }
}

- (void)setHidden:(BOOL)hidden {
    BOOL wasHidden = self.hidden;
    [super setHidden:hidden];
    if (wasHidden && !hidden) [self scheduleMermaidPreview];
}
#endif
- (NSArray *)pillIcons { return _pillIcons; }
static void CGXMDRedrawLabels(UIView *v) { if ([v isKindOfClass:[CGXMDTextLabel class]]) { [v setNeedsDisplay]; return; } for (UIView *s in v.subviews) CGXMDRedrawLabels(s); }
- (void)setPillIcons:(NSArray *)icons {
    if (icons == _pillIcons || [icons isEqualToArray:_pillIcons]) return;
    BOOL room = !_pillIcons != !icons; // the pills keep room for icons only when there are any
    [_pillIcons release]; _pillIcons = [icons copy];
    if (room) [self rebuild]; else CGXMDRedrawLabels(self); // another icon: the same room, drawn again
}
- (NSArray *)partViews { return _partViews; }
- (void)setPartViews:(NSArray *)v {
    if (v == _partViews || [v isEqualToArray:_partViews]) return;
    for (UIView *old in _partViews) if ([old isKindOfClass:[UIView class]] && ![v containsObject:old] && old.superview.superview == self) [old removeFromSuperview];
    [_partViews release]; _partViews = [v copy]; [self rebuild];
}
- (NSArray *)pictures { return _pictures; }
- (void)setPictures:(NSArray *)p { if (p == _pictures || [p isEqual:_pictures]) return; [_pictures release]; _pictures = [p copy]; [self rebuild]; }
- (void)setCopyCodeEnabled:(BOOL)v { if (v == _copyCodeEnabled) return; _copyCodeEnabled = v; [self rebuild]; }
- (void)setShowsCursor:(BOOL)v { if (v == _showsCursor) return; _showsCursor = v; if (!v) [self stopInk]; [self rebuildReusing:YES]; }
- (void)setCursorOn:(BOOL)v { if (v == _cursorOn) return; _cursorOn = v; [self paintCursorLabel]; } // same glyph, another colour: no new size
- (void)setCitationURLs:(NSSet *)urls { if ([_citationURLs isEqual:urls]) return; [_citationURLs release]; _citationURLs = [urls copy]; [self rebuild]; }
- (void)reload { [self rebuild]; }

+ (NSString *)plainTextFromMarkdown:(NSString *)md { return CGXMarkdownDocumentPlainText(CGXMarkdownParse(CGXDisplayText(md ? md : @""))); }
+ (NSString *)readableTextFromMarkdown:(NSString *)md { return CGXMarkdownDocumentReadableText(CGXMarkdownParse(CGXDisplayText(md ? md : @""))); }
+ (UIView *)viewShowingLink:(NSURL *)url inView:(UIView *)root {
    if (!url || !root) return nil;
    if ([root isKindOfClass:[UILabel class]] && [(UILabel *)root attributedText].length)
        for (NSDictionary *l in CGXMDLinksIn([(UILabel *)root attributedText])) if ([[[l objectForKey:@"url"] absoluteString] isEqual:url.absoluteString]) return root;
    for (UIView *v in root.subviews) { UIView *found = [self viewShowingLink:url inView:v]; if (found) return found; }
    return nil;
}
+ (NSString *)tableHTMLFromMarkdown:(NSString *)md {
    CGXMDNode *doc = CGXMarkdownParse(CGXDisplayText(md ? md : @""));
    return CGXMarkdownDocumentHasTable(doc) ? CGXMarkdownDocumentHTML(doc) : nil;
}

#pragma mark - Building

- (id)addBlock:(CGXMDKind)kind top:(CGFloat)top bottom:(CGFloat)bottom indent:(CGFloat)indent quotes:(NSArray *)quotes marker:(UILabel **)marker width:(CGFloat)markerWidth {
    Class cls = kind == CGXMDTable ? [CGXMDTableBlock class] : kind == CGXMDRule ? [CGXMDDrawnBlock class] : kind == CGXMDPictures ? [CGXMDPicturesBlock class] : [CGXMDBlock class];
    CGXMDBlock *b = [[[cls alloc] initWithKind:kind] autorelease];
    b->_top = top; b->_bottom = bottom; b->_indent = indent; b->_quotes = [quotes copy]; b->_root = _root;
    if (marker && *marker) { b->_marker = *marker; b->_markerWidth = markerWidth; [b addSubview:*marker]; *marker = nil; }
    [self addSubview:b];
    [_blocks addObject:b];
    return b;
}

- (NSDictionary *)quoteBase:(NSDictionary *)base {
    UIFont *f = [base objectForKey:NSFontAttributeName];
    NSMutableDictionary *q = [[base mutableCopy] autorelease];
    [q setObject:[UIFont italicSystemFontOfSize:f.pointSize] forKey:NSFontAttributeName];
    [q setObject:([CGXTheme isDark] ? CGXHex(0xb8c9c0) : CGXHex(0x3f5249)) forKey:NSForegroundColorAttributeName];
    return q;
}

- (NSAttributedString *)inline:(NSArray *)nodes base:(NSDictionary *)base bold:(BOOL)bold pictures:(NSMutableArray *)pictures {
    CGXMDInlineBuilder *ib = [[[CGXMDInlineBuilder alloc] init] autorelease];
    ib->base = [base retain]; ib->forceBold = bold; ib->dark = [CGXTheme isDark];
    ib->pictures = [(pictures ?: [NSMutableArray array]) retain]; ib->citationURLs = [_citationURLs retain]; ib->pillIcons = _pillIcons != nil;
    return [ib build:nodes];
}

// Picture records of a paragraph as frames: Markdown images one by one, each picture
// group of the answer's references (cgx-picture:N) as its own row, in source order.
- (void)addPictures:(NSArray *)found indent:(CGFloat)indent quotes:(NSArray *)quotes marker:(UILabel **)marker width:(CGFloat)mw {
    NSMutableArray *run = [NSMutableArray array];
    void (^flush)(NSString *, NSString *) = ^(NSString *layout, NSString *caption) {
        if (!run.count) return;
        CGXMDPicturesBlock *b = [self addBlock:CGXMDPictures top:2 bottom:10 indent:indent quotes:quotes marker:marker width:mw];
        b->_items = [run copy]; b->_layout = [layout copy];
        UIView *host = b;
        if ([b carousel]) { b->_scroll = [[UIScrollView alloc] initWithFrame:CGRectZero]; b->_scroll.showsVerticalScrollIndicator = NO; b->_scroll.scrollsToTop = NO; b->_scroll.alwaysBounceHorizontal = YES; [b addSubview:b->_scroll]; host = b->_scroll; }
        for (NSDictionary *it in run) {
            CGXMDPictureFrame *f = [[[CGXMDPictureFrame alloc] initWithFrame:CGRectZero] autorelease];
            f->url = [[it objectForKey:@"thumb"] retain]; f->fullURL = [[it objectForKey:@"full"] retain]; f->link = [[it objectForKey:@"link"] retain]; f->page = [[it objectForKey:@"page"] retain];
            f->title = [([it objectForKey:@"title"] ?: @"") copy]; f->attribution = [[it objectForKey:@"attribution"] copy];
            [f addTarget:self action:@selector(pictureTapped:) forControlEvents:UIControlEventTouchUpInside];
            [host addSubview:f]; [b->_labels addObject:f];
        }
        if (caption.length) {
            b->_caption = CGXMDLabel([[[NSAttributedString alloc] initWithString:caption attributes:CGXMDBase([UIFont systemFontOfSize:12], [CGXTheme answerSecondaryColor], 15)] autorelease]);
            [b addSubview:b->_caption];
        }
        [run removeAllObjects];
    };
    for (NSDictionary *p in found) {
        NSNumber *part = [p objectForKey:@"part"];
        if (part) { // ![](cgx-part:N): partViews[N] once, where it stands
            flush(nil, nil);
            NSUInteger k = [part unsignedIntegerValue];
            UIView *v = k < _partViews.count ? [_partViews objectAtIndex:k] : nil;
            if (![v isKindOfClass:[UIView class]] || [_placedParts containsIndex:k]) continue;
            [_placedParts addIndex:k];
            CGXMDBlock *b = [self addBlock:CGXMDEmbed top:2 bottom:10 indent:indent quotes:quotes marker:marker width:mw];
            v.hidden = NO; // a view the card hid at the bottom earlier (the chat reuses part views)
            [b addSubview:v]; [b->_labels addObject:v];
            continue;
        }
        NSNumber *group = [p objectForKey:@"group"];
        if (group) {
            flush(nil, nil);
            NSUInteger g = [group unsignedIntegerValue];
            NSDictionary *set = g < _pictures.count && [[_pictures objectAtIndex:g] isKindOfClass:[NSDictionary class]] ? [_pictures objectAtIndex:g] : nil;
            NSString *caption = nil;
            for (NSDictionary *im in [set objectForKey:@"images"]) {
                if (![im isKindOfClass:[NSDictionary class]] || run.count >= 9) continue;
                NSURL *thumb = CGXMDSafeURL([im objectForKey:@"thumb"] ?: [im objectForKey:@"full"], YES), *full = CGXMDSafeURL([im objectForKey:@"full"] ?: [im objectForKey:@"thumb"], YES);
                if (!thumb && !full) continue;
                NSMutableDictionary *it = [NSMutableDictionary dictionary];
                if (thumb ?: full) [it setObject:(thumb ?: full) forKey:@"thumb"];
                if (full ?: thumb) [it setObject:(full ?: thumb) forKey:@"full"];
                for (NSString *k in @[@"title", @"attribution", @"width", @"height"]) if ([im objectForKey:k]) [it setObject:[im objectForKey:k] forKey:k];
                NSURL *page = [[im objectForKey:@"page"] isKindOfClass:[NSString class]] ? CGXMDSafeURL([im objectForKey:@"page"], NO) : nil;
                if (page) [it setObject:page forKey:@"page"];
                [run addObject:it];
                if ([[set objectForKey:@"images"] count] == 1) {
                    NSString *t = [im objectForKey:@"title"], *a = [im objectForKey:@"attribution"];
                    caption = t.length && a.length ? [NSString stringWithFormat:@"%@ · %@", t, a] : t.length ? t : a;
                }
            }
            NSString *layout = [set objectForKey:@"layout"];
            flush([layout isKindOfClass:[NSString class]] ? layout : nil, caption);
            continue;
        }
        NSURL *u = [p objectForKey:@"url"];
        NSMutableDictionary *it = [NSMutableDictionary dictionaryWithObject:[p objectForKey:@"alt"] ?: @"" forKey:@"title"];
        if (u) { [it setObject:u forKey:@"thumb"]; [it setObject:u forKey:@"full"]; }
        if ([p objectForKey:@"link"]) [it setObject:[p objectForKey:@"link"] forKey:@"link"];
        [run addObject:it];
    }
    flush(nil, nil);
}

// One paragraph (or the inline part of a list item): text blocks, huge text cut into
// several labels (GPU texture limit on iPhone 5), then its pictures.
- (UILabel *)addParagraph:(CGXMDNode *)p base:(NSDictionary *)base indent:(CGFloat)indent quotes:(NSArray *)quotes marker:(UILabel **)marker width:(CGFloat)mw bottom:(CGFloat)bottom {
    NSMutableArray *found = [NSMutableArray array];
    NSAttributedString *text = [self inline:p->children base:base bold:NO pictures:found];
    UILabel *last = nil;
    if (text.length) {
        NSArray *chunks = [CGXTextStackView chunksOfAttributedString:text];
        for (NSUInteger c = 0; c < chunks.count; c++) {
            CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:(c + 1 == chunks.count ? bottom : 0) indent:indent quotes:quotes marker:marker width:mw];
            UILabel *lab = CGXMDLabel([chunks objectAtIndex:c]);
            [b addSubview:lab]; [b->_labels addObject:lab]; b->_tail = lab; last = lab;
        }
    }
    if (found.count) { [self addPictures:found indent:indent quotes:quotes marker:marker width:mw]; last = nil; ((CGXMDBlock *)[_blocks lastObject])->_bottom = MAX(bottom, 4); }
    return last;
}

- (UILabel *)markerLabel:(NSString *)text task:(int)task base:(NSDictionary *)base {
    NSMutableDictionary *a = [[base mutableCopy] autorelease];
    if (task == 2) { [a setObject:[UIFont boldSystemFontOfSize:[[base objectForKey:NSFontAttributeName] pointSize]] forKey:NSFontAttributeName]; [a setObject:[CGXTheme linkColor] forKey:NSForegroundColorAttributeName]; }
    UILabel *l = CGXMDLabel([[[NSAttributedString alloc] initWithString:text attributes:CGXMDAligned(a, NSTextAlignmentRight)] autorelease]);
    l.textAlignment = NSTextAlignmentRight;
    if (task) l.accessibilityLabel = CGXKitL(task == 2 ? @"Checked" : @"Unchecked");
    else if ([text isEqual:@"•"] || [text isEqual:@"◦"] || [text isEqual:@"–"]) l.isAccessibilityElement = NO;
    return l;
}

// The blocks of `nodes` (siblings in the tree) at an indent inside the given quotes; the
// first block takes `marker`. Returns the label the streaming cursor would follow.
- (UILabel *)addBlocks:(NSArray *)nodes base:(NSDictionary *)base indent:(CGFloat)indent quotes:(NSArray *)quotes marker:(UILabel **)marker width:(CGFloat)mw tight:(BOOL)tight depth:(NSUInteger)depth {
    UIFont *body = [base objectForKey:NSFontAttributeName];
    CGFloat size = body.pointSize, lh = [[base objectForKey:NSParagraphStyleAttributeName] minimumLineHeight];
    UIColor *ink = [base objectForKey:NSForegroundColorAttributeName];
    BOOL dark = [CGXTheme isDark];
    UILabel *last = nil;
    CGFloat gap = tight ? 4 : 9;
    for (CGXMDNode *n in nodes) {
        if (depth == 0) _root = [nodes indexOfObjectIdenticalTo:n];
        switch (n->type) {
            case CGXMDNodeParagraph: last = [self addParagraph:n base:base indent:indent quotes:quotes marker:marker width:mw bottom:gap]; break;
            case CGXMDNodeHTMLBlock: {
                CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:gap indent:indent quotes:quotes marker:marker width:mw];
                UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:n->text ?: @"" attributes:base] autorelease]);
                [b addSubview:lab]; [b->_labels addObject:lab]; b->_tail = lab; last = lab;
                break;
            }
            case CGXMDNodeHeading: {
                // # and ## are section titles (# a step larger); ### and deeper are run-in headings.
                NSUInteger level = n->level; BOOL h2 = level <= 2;
                NSDictionary *hb = level == 1 ? CGXMDBase([UIFont boldSystemFontOfSize:size + 5], ink, lh + 5) : h2 ? CGXMDBase([UIFont boldSystemFontOfSize:size + 3], ink, lh + 2) : CGXMDBase([UIFont boldSystemFontOfSize:(level == 3 ? size : size - 1)], (dark ? ink : CGXHex(0x2c3d35)), lh - 1);
                CGXMDBlock *b = [self addBlock:(h2 ? CGXMDHeading2 : CGXMDHeading3) top:(h2 ? 4 : 12) bottom:(h2 ? 8 : 6) indent:indent quotes:quotes marker:marker width:mw];
                UILabel *lab = CGXMDLabel([self inline:n->children base:hb bold:YES pictures:nil]);
                lab.accessibilityTraits |= UIAccessibilityTraitHeader;
                [b addSubview:lab]; [b->_labels addObject:lab]; b->_tail = lab; last = lab;
                break;
            }
            case CGXMDNodeQuote: {
                NSNumber *qid = [NSNumber numberWithUnsignedInteger:++_quoteSeq];
                [_quoteX setObject:[NSNumber numberWithFloat:indent] forKey:qid];
                NSArray *inner = [(quotes ?: @[]) arrayByAddingObject:qid];
                last = [self addBlocks:n->children base:[self quoteBase:base] indent:indent + 13 quotes:inner marker:marker width:mw tight:NO depth:depth + 1];
                if (_blocks.count) ((CGXMDBlock *)[_blocks lastObject])->_bottom = 9;
                break;
            }
            case CGXMDNodeList: {
                // Markers: numbers from the list's start, bullets by depth ("▪" draws as an emoji on iOS 6), task boxes.
                NSMutableArray *marks = [NSMutableArray array];
                NSUInteger number = n->start;
                for (CGXMDNode *item in n->children) {
                    NSString *m = n->ordered ? [NSString stringWithFormat:@"%lu.", (unsigned long)number++] : (indent < 1 ? @"•" : indent < 40 ? @"◦" : @"–");
                    if (item->task) m = item->task == 2 ? @"✓" : @"☐";
                    [marks addObject:m];
                }
                CGFloat column = 18;
                for (NSString *m in marks) column = MAX(column, ceil([m sizeWithFont:body].width) + 1);
                CGFloat itemIndent = indent + column + 6;
                NSUInteger k = 0;
                for (CGXMDNode *item in n->children) {
                    UILabel *mark = [self markerLabel:[marks objectAtIndex:k] task:item->task base:base];
                    UILabel *pending = mark;
                    UILabel *t = [self addBlocks:item->children base:base indent:itemIndent quotes:quotes marker:&pending width:column tight:n->tight depth:depth + 1];
                    if (pending) { // an empty item: its marker alone
                        CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:(n->tight ? 4 : 9) indent:itemIndent quotes:quotes marker:&pending width:column];
                        UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:@" " attributes:base] autorelease]);
                        [b addSubview:lab]; [b->_labels addObject:lab]; b->_tail = lab; t = lab;
                    }
                    last = t; k++;
                }
                if (_blocks.count) ((CGXMDBlock *)[_blocks lastObject])->_bottom = tight ? 4 : 9;
                break;
            }
            case CGXMDNodeCode: {
                NSString *lang = n->language ?: @"", *code = n->text ?: @"";
                // An SVG picture is drawn, not listed; one it cannot read (or still arriving) stays code.
                BOOL svgish = [lang caseInsensitiveCompare:@"svg"] == NSOrderedSame || (([lang caseInsensitiveCompare:@"xml"] == NSOrderedSame || [lang caseInsensitiveCompare:@"html"] == NSOrderedSame || !lang.length) && [[code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] hasPrefix:@"<svg"]);
                CGXSVGView *picture = svgish && !n->open ? [CGXSVGView viewWithSVG:code] : nil;
                if (picture) { // the picture, or its source after "Show code" (kept while the answer is rebuilt)
                    BOOL source = [_shownSources containsObject:code];
                    CGXMDBlock *b = [self addBlock:CGXMDFigure top:4 bottom:8 indent:indent quotes:quotes marker:marker width:mw];
                    UIView *body = picture;
                    if (source) {
                        CGXCodeBlockView *cb = [[[CGXCodeBlockView alloc] initWithCode:code language:lang.length ? lang : @"svg"] autorelease];
                        cb.copyEnabled = _copyCodeEnabled; cb.delegate = _codeDelegate; body = cb;
                    }
                    [b addSubview:body]; [b->_labels addObject:body];
                    CGXMDSourceToggle *t = [CGXMDSourceToggle buttonWithType:UIButtonTypeCustom];
                    t->code = [code copy];
                    [t setTitle:CGXKitL(source ? @"Show picture" : @"Show code") forState:UIControlStateNormal];
                    [t setTitleColor:[CGXTheme linkColor] forState:UIControlStateNormal];
                    [t setTitleColor:[[CGXTheme linkColor] colorWithAlphaComponent:.5f] forState:UIControlStateHighlighted];
                    t.titleLabel.font = [UIFont boldSystemFontOfSize:MAX(12, size - 3)];
                    t.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
                    [t addTarget:self action:@selector(sourceToggled:) forControlEvents:UIControlEventTouchUpInside];
                    [b addSubview:t]; [b->_labels addObject:t];
                } else {
                    CGXCodeBlockView *cb = [[[CGXCodeBlockView alloc] initWithCode:code language:lang] autorelease];
                    cb.copyEnabled = _copyCodeEnabled;
                    cb.delegate = _codeDelegate;
                    cb.blockIndex = cb.code.length ? _codeBlocks++ : -1;
                    CGXMDBlock *b = [self addBlock:CGXMDCode top:2 bottom:10 indent:indent quotes:quotes marker:marker width:mw];
                    [b addSubview:cb]; [b->_labels addObject:cb];
#ifdef CGX_MERMAN
                    if (!n->open && !_showsCursor && code.length && code.length <= 65536 && [lang caseInsensitiveCompare:@"mermaid"] == NSOrderedSame) {
                        b->_mermaidCode = [cb retain];
                        id cached = CGXCachedFlowchart(code);
                        b->_mermaidSettled = cached != nil;
                        if ([cached isKindOfClass:[UIImage class]]) [self attachMermaidPicture:cached toBlock:b];
                    }
#endif
                }
                last = nil;
                break;
            }
            case CGXMDNodeRule: [self addBlock:CGXMDRule top:2 bottom:9 indent:indent quotes:quotes marker:marker width:mw]; last = nil; break;
            case CGXMDNodeMathBlock: {
                // Display math: typeset and centred once it is closed; while it arrives, or when
                // iosMath does not take it, centred readable text.
                CGXMathFormula *f = n->open ? nil : [CGXMathFormula formulaWithTeX:n->text fontSize:round(size * 1.18f) display:YES];
                if (f) {
                    CGXMDBlock *b = [self addBlock:CGXMDMathBlock top:4 bottom:12 indent:indent quotes:quotes marker:marker width:mw];
                    CGXMDFormulaView *v = [[[CGXMDFormulaView alloc] initWithFormula:f color:ink] autorelease];
                    v.accessibilityLabel = CGXMathReadableText(n->text);
                    [b addSubview:v]; [b->_labels addObject:v]; last = nil;
                    break;
                }
                NSString *shown = CGXMathReadableText(n->text);
                if (!shown.length) break;
                NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
                ps.alignment = NSTextAlignmentCenter; ps.minimumLineHeight = lh + 2; ps.maximumLineHeight = lh + 2;
                NSDictionary *ma = @{NSFontAttributeName: [UIFont italicSystemFontOfSize:size + 1], NSForegroundColorAttributeName: ink, NSParagraphStyleAttributeName: ps};
                CGXMDBlock *b = [self addBlock:CGXMDMathBlock top:2 bottom:10 indent:indent quotes:quotes marker:marker width:mw];
                UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:shown attributes:ma] autorelease]);
                lab.accessibilityLabel = CGXMathReadableText(n->text);
                [b addSubview:lab]; [b->_labels addObject:lab]; b->_tail = lab; last = lab;
                break;
            }
            case CGXMDNodeTable: {
                NSMutableArray *rows = [NSMutableArray array], *cells = [NSMutableArray array];
                NSUInteger columns = 0;
                for (CGXMDNode *row in n->children) columns = MAX(columns, row->children.count);
                for (CGXMDNode *row in n->children) {
                    NSMutableArray *r = [NSMutableArray array];
                    for (NSUInteger c = 0; c < columns; c++) {
                        CGXMDNode *cell = c < row->children.count ? [row->children objectAtIndex:c] : nil;
                        NSTextAlignment al = !cell ? NSTextAlignmentLeft : cell->align == CGXMDAlignCenter ? NSTextAlignmentCenter : cell->align == CGXMDAlignRight ? NSTextAlignmentRight : NSTextAlignmentLeft;
                        UILabel *lab = CGXMDLabel(cell ? [self inline:cell->children base:CGXMDAligned(base, al) bold:row->header pictures:nil] : [[[NSAttributedString alloc] init] autorelease]);
                        lab.textAlignment = al;
                        [r addObject:lab]; [cells addObject:lab];
                    }
                    [rows addObject:r];
                }
                if (!rows.count) break;
                // VoiceOver: a body cell reads with its column's heading and its row number.
                NSArray *head = ((CGXMDNode *)n->children[0])->header ? rows[0] : nil;
                for (NSUInteger ri = head ? 1 : 0; ri < rows.count; ri++)
                    for (NSUInteger c = 0; c < columns; c++) {
                        UILabel *cell = rows[ri][c];
                        NSString *text = [cell.attributedText.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet], *title = head ? [[head[c] attributedText].string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
                        if (!text.length) text = CGXKitL(@"Empty cell");
                        cell.isAccessibilityElement = YES;
                        cell.accessibilityLabel = title.length ? [NSString stringWithFormat:@"%@: %@", title, text] : text;
                        cell.accessibilityValue = [NSString stringWithFormat:CGXKitL(@"Row %lu"), (unsigned long)(head ? ri : ri + 1)];
                    }
                for (UILabel *h in head) h.accessibilityTraits |= UIAccessibilityTraitHeader;
                CGXMDBlock *b = [self addBlock:CGXMDTable top:2 bottom:10 indent:indent quotes:quotes marker:marker width:mw];
                [(CGXMDTableBlock *)b setRows:rows];
                for (UILabel *lab in cells) [(CGXMDTableBlock *)b addCell:lab];
                last = nil;
                break;
            }
            default: break;
        }
    }
    return last;
}

#ifdef CGX_PERF_PROBE
extern void CGXPerfProbeSample(NSString *key, double seconds);
#endif
- (void)rebuild { [self rebuildReusing:NO]; }
- (void)rebuildReusing:(BOOL)reuse {
#ifdef CGX_PERF_PROBE
    CFAbsoluteTime perf0 = CFAbsoluteTimeGetCurrent(); [self parseReusing:reuse]; CGXPerfProbeSample(reuse ? @"mdRebuild" : @"mdRebuildFull", CFAbsoluteTimeGetCurrent() - perf0);
#else
    [self parseReusing:reuse];
#endif
}

// A streaming answer grows at its end, so its top-level blocks before the last one do not
// change. With reuse, the views of every top-level block whose tree is unchanged (equal
// signatures) and that is not the last one are kept as they are (labels, code views,
// measured heights); the rest is built again. Anything else (theme, fonts, citations,
// pictures, code copying) rebuilds everything.
- (void)parseReusing:(BOOL)reuse {
    _cachedWidth = -1;
    UIFont *body = [CGXTheme bodyFont];
    CGFloat size = body.pointSize, lh = [CGXTheme bodyLineHeight:YES];
    BOOL dark = [CGXTheme isDark];
    UIColor *ink = [CGXTheme answerTextColor];
    [_base release]; _base = [CGXMDBase(body, ink, lh) retain];
    CGXMDNode *doc = CGXMarkdownParse(CGXDisplayText(_markdown ? _markdown : @""));
    NSArray *roots = doc.children;
    NSMutableArray *sigs = [NSMutableArray arrayWithCapacity:roots.count];
    for (CGXMDNode *r in roots) [sigs addObject:[r signature]];
    NSString *env = [NSString stringWithFormat:@"%@|%g|%g|%d|%@|%d|%p|%p|%p|%p|%d|%d", body.fontName, size, lh, dark, ink, _copyCodeEnabled, _citationURLs, _codeDelegate, _pictures, _partViews, _pillIcons != nil, _showsCursor];
    NSUInteger keepRoots = 0;
    if (reuse && _sigs && [env isEqualToString:_env])
        while (keepRoots + 1 < sigs.count && keepRoots + 1 < _sigs.count && [[sigs objectAtIndex:keepRoots] isEqualToString:[_sigs objectAtIndex:keepRoots]]) keepRoots++;
    NSUInteger keep = 0;
    while (keep < _blocks.count && ((CGXMDBlock *)[_blocks objectAtIndex:keep])->_root < keepRoots) keep++;
    // The cursor's label may sit in a kept block: give it back its plain text first.
    if (_cursorLabel && _cursorBase) for (NSUInteger k = 0; k < keep; k++) { CGXMDBlock *b = [_blocks objectAtIndex:k]; if ([b->_labels containsObject:_cursorLabel]) { _cursorLabel.attributedText = _cursorBase; [b invalidateHeight]; break; } }
    for (NSUInteger k = keep; k < _blocks.count; k++) [[_blocks objectAtIndex:k] removeFromSuperview];
    [_blocks removeObjectsInRange:NSMakeRange(keep, _blocks.count - keep)];
    _cursorLabel = nil;
    [_cursorBase release]; _cursorBase = nil;
    [_sigs release]; _sigs = [sigs copy];
    [_env release]; _env = [env copy];
    if (!_placedParts) _placedParts = [[NSMutableIndexSet alloc] init];
    [_placedParts removeAllIndexes]; // each part view is placed once: those in kept blocks stay there
    for (CGXMDBlock *b in _blocks) if (b->_kind == CGXMDEmbed) { NSUInteger k = [_partViews indexOfObjectIdenticalTo:[b->_labels lastObject]]; if (k != NSNotFound) [_placedParts addIndex:k]; }
    _codeBlocks = 0; // blockIndex: position among non-empty fences (content.copyCode)
    for (CGXMDBlock *b in _blocks) {
#ifdef CGX_MERMAN
        if (b->_mermaidCode) { if (b->_mermaidCode.blockIndex >= 0) _codeBlocks++; continue; }
#endif
        if (b->_kind == CGXMDCode && [(CGXCodeBlockView *)[b->_labels lastObject] blockIndex] >= 0) _codeBlocks++;
    }
    CGXMDBlock *lastKept = keep ? [_blocks objectAtIndex:keep - 1] : nil;
    UILabel *lastText = lastKept ? lastKept->_tail : nil;
    if (keepRoots < roots.count) {
        NSArray *rest = [roots subarrayWithRange:NSMakeRange(keepRoots, roots.count - keepRoots)];
        // addBlocks numbers roots from 0 within the array it gets: shift to the document's.
        NSUInteger first = _blocks.count;
        UILabel *t = [self addBlocks:rest base:_base indent:0 quotes:nil marker:NULL width:0 tight:NO depth:0];
        for (NSUInteger k = first; k < _blocks.count; k++) ((CGXMDBlock *)[_blocks objectAtIndex:k])->_root += keepRoots;
        lastText = t;
    }
    if (_showsCursor) {
        CGXMDBlock *tail = [_blocks lastObject];
        if (!lastText || !tail || tail->_tail != lastText) {
            CGXMDBlock *b = [self addBlock:CGXMDPara top:0 bottom:0 indent:0 quotes:nil marker:NULL width:0];
            b->_root = roots.count;
            UILabel *lab = CGXMDLabel([[[NSAttributedString alloc] initWithString:@"" attributes:_base] autorelease]);
            [b addSubview:lab]; [b->_labels addObject:lab]; lastText = lab;
        }
        _cursorLabel = lastText;
        _cursorBase = [lastText.attributedText retain];
        if (!_ink) _ink = [[CGXInkFade alloc] init];
        [_ink noteText:_cursorBase.string];
        [self applyCursor];
        [self updateInkTimer];
    }
    [self updateTap];
    [self setNeedsLayout];
#ifdef CGX_MERMAN
    [self scheduleMermaidPreview];
#endif
}

// Streaming text arrives like ink: the piece that came last fades in (CGXInkFade).
// Only the cursor's label grows, so only it is recoloured, at most 20 times a second and
// only when a fading piece reached its next alpha step; the timer stops as soon as nothing fades.
- (void)updateInkTimer {
    BOOL want = _showsCursor && _cursorLabel && self.window && [_ink isFading];
    if (want && !_inkTimer) _inkTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 20 target:self selector:@selector(inkTick) userInfo:nil repeats:YES];
    else if (!want && _inkTimer) { [_inkTimer invalidate]; _inkTimer = nil; }
}
- (void)stopInk { [_ink reset]; [_inkTimer invalidate]; _inkTimer = nil; if (_cursorLabel && _cursorBase && !_dying) [self paintCursorLabel]; }
// The moving pieces are placed once the cursor's label has its frame (the label is new on
// every stream tick; the pieces live on this view and outlast it).
- (void)showInk {
    if (!_ink || !_cursorLabel || !_showsCursor) return;
    [_cursorLabel.superview layoutIfNeeded];
    [_ink showInLabel:_cursorLabel host:self];
}
- (void)inkTick {
    if (_ink && [_ink signature] == _inkPainted) { [self updateInkTimer]; return; }
#ifdef CGX_PERF_PROBE
    CFAbsoluteTime perf0 = CFAbsoluteTimeGetCurrent(); [self paintCursorLabel]; [_cursorLabel.superview layoutIfNeeded]; CGXPerfProbeSample(@"inkPaint", CFAbsoluteTimeGetCurrent() - perf0);
#else
    [self paintCursorLabel];
#endif
    [self showInk];
    [self updateInkTimer];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [self stopInk];
#ifdef CGX_MERMAN
    else [self scheduleMermaidPreview];
#endif
}

- (void)paintCursorLabel {
    if (!_cursorLabel || !_cursorBase) return;
    _inkPainted = _ink ? [_ink signature] : 0;
    NSMutableAttributedString *s = [[_cursorBase mutableCopy] autorelease];
    NSDictionary *a = CGXMDBase([CGXTheme bodyFont], (_cursorOn ? CGXHex(0x2fae6c) : [UIColor clearColor]), [CGXTheme bodyLineHeight:YES]);
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"▌" attributes:a] autorelease]];
    _cursorLabel.attributedText = _ink ? [_ink hide:s] : s;
}

- (void)applyCursor {
    if (!_cursorLabel || !_cursorBase) return;
    [self paintCursorLabel];
    for (CGXMDBlock *b in _blocks) if ([b->_labels containsObject:_cursorLabel]) [b invalidateHeight];
    _cachedWidth = -1;
}

// Blocks one under another, each at its indent; a code block reaches 4 pt past the text on
// both sides. A quote's bar runs from the top of its first block to the bottom of its last.
- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 0;
    NSMutableDictionary *spans = apply ? [NSMutableDictionary dictionary] : nil;
    for (NSUInteger i = 0; i < _blocks.count; i++) {
        CGXMDBlock *b = [_blocks objectAtIndex:i];
        BOOL last = i + 1 == _blocks.count;
        CGFloat x = MIN(b->_indent, floor(w / 2)), bw = MAX(40, w - x);
        if (i > 0 || b->_kind == CGXMDHeading3) y += (i == 0 ? 0 : b->_top);
        CGFloat top = y, h;
        if (b->_kind == CGXMDCode) {
            CGXCodeBlockView *cb = [b->_labels lastObject];
            h = [cb heightForWidth:bw + 8];
            if (apply) { b.frame = CGRectMake(x - 4, y, bw + 8, h); cb.frame = b.bounds; [b setNeedsLayout]; }
        } else {
            h = [b heightForWidth:bw];
            if (apply) { CGRect f = CGRectMake(x, y, bw, h); if (!CGRectEqualToRect(b.frame, f)) b.frame = f; [b setNeedsLayout]; }
        }
        y += h;
        if (apply) for (NSNumber *q in b->_quotes) {
            NSValue *span = [spans objectForKey:q];
            CGFloat from = span ? [span CGPointValue].x : top;
            [spans setObject:[NSValue valueWithCGPoint:CGPointMake(from, y)] forKey:q];
        }
        y += last ? 0 : b->_bottom;
    }
    if (apply) {
        NSUInteger used = 0;
        for (NSNumber *q in [[spans allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
            CGPoint span = [[spans objectForKey:q] CGPointValue];
            UIView *bar = used < _bars.count ? [_bars objectAtIndex:used] : nil;
            if (!bar) { bar = [[[UIView alloc] initWithFrame:CGRectZero] autorelease]; bar.userInteractionEnabled = NO; [_bars addObject:bar]; }
            bar.backgroundColor = CGXHex(0x8fcdb0);
            [self insertSubview:bar atIndex:0];
            bar.frame = CGRectMake([[_quoteX objectForKey:q] floatValue], span.x, 3, span.y - span.x);
            bar.hidden = NO;
            used++;
        }
        for (NSUInteger k = used; k < _bars.count; k++) [[_bars objectAtIndex:k] setHidden:YES];
    }
    return y;
}
- (CGFloat)heightForWidth:(CGFloat)width {
    if (width != _cachedWidth) { _cachedHeight = [self layout:width apply:NO]; _cachedWidth = width; }
    return _cachedHeight;
}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }
- (void)layoutSubviews { [super layoutSubviews]; if (_dying) return; [self layout:self.bounds.size.width apply:YES]; [self showInk]; }
@end
