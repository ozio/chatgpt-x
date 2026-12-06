#import "CGXCodeHighlight.h"

typedef struct {
    NSArray *line;          // line comment marks
    NSString *open, *close; // block comment
    NSString *quotes;       // string quote characters
    BOOL triple;            // ''' and """ strings (Python)
    BOOL multiline;         // ` strings span lines (JavaScript, Go)
    BOOL markup;            // tags (HTML, XML, SVG)
    BOOL caseless;          // keywords in any case (SQL)
    BOOL types;             // Capitalised words are types
    BOOL directives;        // #include and the like at the start of a line (C family)
    NSSet *words;
} CGXCodeSpec;

static NSSet *CGXCodeWords(NSString *list) { return [NSSet setWithArray:[list componentsSeparatedByString:@" "]]; }

NSString *CGXCodeLanguage(NSString *info) {
    NSArray *words = [[info stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    NSString *l = words.count ? [words objectAtIndex:0] : nil;
    l = [[l lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"{}."]];
    if (!l.length) return @"";
    NSDictionary *alias = @{@"py": @"python", @"python3": @"python", @"py3": @"python", @"ipython": @"python",
                            @"js": @"javascript", @"jsx": @"javascript", @"ts": @"javascript", @"tsx": @"javascript", @"typescript": @"javascript", @"node": @"javascript", @"mjs": @"javascript",
                            @"sh": @"bash", @"zsh": @"bash", @"shell": @"bash", @"console": @"bash", @"shellsession": @"bash", @"powershell": @"bash", @"ps1": @"bash",
                            @"objective-c": @"objc", @"objectivec": @"objc", @"obj-c": @"objc", @"m": @"objc", @"mm": @"objc",
                            @"c++": @"cpp", @"cc": @"cpp", @"cxx": @"cpp", @"hpp": @"cpp", @"h": @"c",
                            @"cs": @"csharp", @"c#": @"csharp", @"kt": @"kotlin", @"kts": @"kotlin", @"rs": @"rust", @"golang": @"go", @"rb": @"ruby",
                            @"htm": @"html", @"xhtml": @"html", @"svg": @"xml", @"plist": @"xml", @"vue": @"html",
                            @"yml": @"yaml", @"jsonc": @"json", @"json5": @"json", @"postgres": @"sql", @"postgresql": @"sql", @"mysql": @"sql", @"sqlite": @"sql",
                            @"scss": @"css", @"less": @"css", @"sass": @"css"};
    return alias[l] ?: l;
}

static CGXCodeSpec CGXCodeSpecFor(NSString *language) {
    NSString *l = CGXCodeLanguage(language ?: @"");
    CGXCodeSpec s = {@[@"//"], @"/*", @"*/", @"\"'", NO, NO, NO, NO, YES, YES, nil}; // C-like
    static NSDictionary *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *c = @"auto break case char const continue default do double else enum extern float for goto if inline int long register restrict return short signed sizeof static struct switch typedef union unsigned void volatile while bool true false NULL size_t";
        words = [@{
            @"python": CGXCodeWords(@"and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield match case self print"),
            @"javascript": CGXCodeWords(@"async await break case catch class const continue debugger default delete do else enum export extends false finally for from function get if implements import in instanceof interface let new null of private protected public return set static super switch this throw true try type typeof undefined var void while with yield readonly as"),
            @"c": CGXCodeWords(c),
            @"cpp": CGXCodeWords([c stringByAppendingString:@" class namespace template typename using public private protected virtual override new delete this nullptr operator friend try catch throw constexpr noexcept explicit mutable std"]),
            @"objc": CGXCodeWords([c stringByAppendingString:@" @interface @implementation @end @property @synthesize @protocol @optional @required @class @selector @autoreleasepool @try @catch @finally @import self super nil Nil YES NO id instancetype nonatomic atomic strong weak retain assign copy readonly readwrite BOOL"]),
            @"java": CGXCodeWords(@"abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for goto if implements import instanceof int interface long native new null package private protected public return short static super switch synchronized this throw throws transient true false try var void volatile while record"),
            @"kotlin": CGXCodeWords(@"as break class continue do else false for fun if in interface is null object package return super this throw true try typealias val var when while by catch constructor data enum finally get import init internal lateinit open override private protected public sealed set suspend companion"),
            @"swift": CGXCodeWords(@"associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private protocol public static struct subscript typealias var break case continue default defer do else fallthrough for guard if in repeat return switch where while as catch false is nil rethrows super self Self throw throws true try async await some any"),
            @"go": CGXCodeWords(@"break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var true false nil iota"),
            @"rust": CGXCodeWords(@"as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while"),
            @"csharp": CGXCodeWords(@"abstract as base bool break byte case catch char class const continue decimal default delegate do double else enum event explicit false finally float for foreach if implicit in int interface internal is lock long namespace new null object out override params private protected public readonly ref return sealed short static string struct switch this throw true try typeof uint ulong using var virtual void while async await get set"),
            @"ruby": CGXCodeWords(@"alias and begin break case class def defined? do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require puts attr_accessor"),
            @"php": CGXCodeWords(@"abstract and array as break case catch class clone const continue declare default do echo else elseif empty extends final finally fn for foreach function global if implements include instanceof interface isset list namespace new null or print private protected public require return static switch throw trait true false try use var while yield"),
            @"bash": CGXCodeWords(@"if then else elif fi for while until do done case esac in function return export local readonly declare echo cd sudo set unset source exit shift trap"),
            @"sql": CGXCodeWords(@"select from where insert into values update set delete create table drop alter add index view join left right inner outer full cross on group by order having limit offset as and or not null is in like between distinct union all primary key foreign references default unique check case when then else end exists count sum avg min max with returning asc desc"),
            @"json": CGXCodeWords(@"true false null"),
            @"yaml": CGXCodeWords(@"true false null yes no on off"),
            @"css": CGXCodeWords(@"important inherit initial none auto"),
        } retain];
    });
    s.words = words[l];
    if ([l isEqual:@"python"]) { s.line = @[@"#"]; s.open = s.close = nil; s.triple = YES; s.directives = NO; }
    else if ([l isEqual:@"ruby"] || [l isEqual:@"bash"] || [l isEqual:@"yaml"] || [l isEqual:@"toml"] || [l isEqual:@"r"] || [l isEqual:@"perl"] || [l isEqual:@"dockerfile"] || [l isEqual:@"makefile"]) { s.line = @[@"#"]; s.open = s.close = nil; s.directives = NO; s.types = NO; }
    else if ([l isEqual:@"sql"]) { s.line = @[@"--"]; s.caseless = YES; s.quotes = @"'\""; s.directives = NO; s.types = NO; }
    else if ([l isEqual:@"javascript"] || [l isEqual:@"go"]) { s.quotes = @"\"'`"; s.multiline = YES; s.directives = NO; }
    else if ([l isEqual:@"html"] || [l isEqual:@"xml"]) { s.line = @[]; s.open = @"<!--"; s.close = @"-->"; s.markup = YES; s.directives = NO; s.types = NO; }
    else if ([l isEqual:@"css"]) { s.line = @[]; s.directives = NO; s.types = NO; }
    else if ([l isEqual:@"json"] || [l isEqual:@"yaml"]) { s.line = @[]; s.open = s.close = nil; s.quotes = @"\""; s.directives = NO; s.types = NO; }
    else if ([l isEqual:@"php"]) { s.line = @[@"//", @"#"]; s.directives = NO; }
    else if (!s.words) { s.words = words[@"cpp"]; } // unlabelled or unknown: C-like
    s.directives = [@[@"c", @"cpp", @"objc", @"csharp"] containsObject:l] || !words[l]; // #include, #define, #pragma
    if (s.markup || [l isEqual:@"sql"] || [l isEqual:@"bash"] || [l isEqual:@"json"] || [l isEqual:@"yaml"] || [l isEqual:@"css"] || [l isEqual:@"ruby"]) s.types = NO;
    return s;
}

static BOOL CGXCodeWordChar(unichar c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '$'; }
static BOOL CGXCodeHasAt(NSString *s, NSUInteger i, NSString *mark) { return mark.length && i + mark.length <= s.length && [s rangeOfString:mark options:NSLiteralSearch | NSAnchoredSearch range:NSMakeRange(i, mark.length)].location == i; }

NSArray *CGXCodeTokens(NSString *code, NSString *language, NSUInteger limit) {
    NSMutableArray *out = [NSMutableArray array];
    if (![code isKindOfClass:NSString.class] || !code.length) return out;
    CGXCodeSpec s = CGXCodeSpecFor(language);
    NSUInteger n = MIN(code.length, limit), i = 0;
    BOOL inTag = NO;
    void (^add)(NSUInteger, NSUInteger, CGXCodeToken) = ^(NSUInteger from, NSUInteger to, CGXCodeToken kind) {
        if (to > from) [out addObject:@[[NSValue valueWithRange:NSMakeRange(from, to - from)], [NSNumber numberWithInt:kind]]];
    };
    while (i < n) {
        unichar c = [code characterAtIndex:i];
        BOOL lineStart = i == 0 || [code characterAtIndex:i - 1] == '\n';
        if (!lineStart) { NSUInteger k = i; while (k > 0 && ([code characterAtIndex:k - 1] == ' ' || [code characterAtIndex:k - 1] == '\t')) k--; lineStart = k == 0 || [code characterAtIndex:k - 1] == '\n'; }
        // Markup: comments, then <tag and </tag; quotes are strings only inside a tag.
        if (s.open && CGXCodeHasAt(code, i, s.open)) {
            NSRange e = [code rangeOfString:s.close options:NSLiteralSearch range:NSMakeRange(i + s.open.length, n - i - s.open.length)];
            NSUInteger end = e.location == NSNotFound ? n : NSMaxRange(e);
            add(i, end, CGXCodeTokenComment); i = end; continue;
        }
        if (s.markup) {
            if (c == '<' && i + 1 < n && ([[NSCharacterSet letterCharacterSet] characterIsMember:[code characterAtIndex:i + 1]] || [code characterAtIndex:i + 1] == '/' || [code characterAtIndex:i + 1] == '?' || [code characterAtIndex:i + 1] == '!')) {
                NSUInteger k = i + 1; while (k < n && (CGXCodeWordChar([code characterAtIndex:k]) || [code characterAtIndex:k] == '/' || [code characterAtIndex:k] == '?' || [code characterAtIndex:k] == '!' || [code characterAtIndex:k] == ':' || [code characterAtIndex:k] == '-')) k++;
                add(i, k, CGXCodeTokenTag); i = k; inTag = YES; continue;
            }
            if (inTag && (c == '>' || (c == '/' && i + 1 < n && [code characterAtIndex:i + 1] == '>'))) { NSUInteger k = c == '>' ? i + 1 : i + 2; add(i, k, CGXCodeTokenTag); i = k; inTag = NO; continue; }
            if (!inTag) { i++; continue; }
        }
        BOOL comment = NO;
        for (NSString *mark in s.line) if (CGXCodeHasAt(code, i, mark)) {
            // "#" opens a comment only at a word boundary ($#, a#b and URLs stay code).
            if ([mark isEqual:@"#"] && i > 0 && !(lineStart || [code characterAtIndex:i - 1] == ' ' || [code characterAtIndex:i - 1] == '\t')) continue;
            if ([mark isEqual:@"//"] && i > 0 && [code characterAtIndex:i - 1] == ':') continue; // http://
            comment = YES; break;
        }
        if (comment) {
            NSRange e = [code rangeOfString:@"\n" options:NSLiteralSearch range:NSMakeRange(i, n - i)];
            NSUInteger end = e.location == NSNotFound ? n : e.location;
            add(i, end, CGXCodeTokenComment); i = end; continue;
        }
        if (s.directives && c == '#' && lineStart) {
            NSUInteger k = i + 1; while (k < n && CGXCodeWordChar([code characterAtIndex:k])) k++;
            if (k > i + 1) { add(i, k, CGXCodeTokenKeyword); i = k; continue; }
        }
        if ([s.quotes rangeOfString:[NSString stringWithCharacters:&c length:1]].location != NSNotFound) {
            NSString *q = [NSString stringWithCharacters:&c length:1];
            BOOL triple = s.triple && i + 2 < n && [code characterAtIndex:i + 1] == c && [code characterAtIndex:i + 2] == c;
            NSUInteger k = i + (triple ? 3 : 1), end = n;
            BOOL spans = triple || (s.multiline && c == '`');
            while (k < n) {
                unichar d = [code characterAtIndex:k];
                if (d == '\\' && c != '`') { k += 2; continue; }
                if (d == '\n' && !spans) { end = k; break; }
                if (triple ? CGXCodeHasAt(code, k, [NSString stringWithFormat:@"%@%@%@", q, q, q]) : d == c) { end = k + (triple ? 3 : 1); break; }
                k++;
            }
            end = MIN(end, n);
            add(i, end, CGXCodeTokenString); i = end; continue;
        }
        BOOL prevWord = i > 0 && CGXCodeWordChar([code characterAtIndex:i - 1]);
        if (c >= '0' && c <= '9' && !prevWord) {
            NSUInteger k = i + 1;
            if (c == '0' && k < n && ([code characterAtIndex:k] == 'x' || [code characterAtIndex:k] == 'X' || [code characterAtIndex:k] == 'b')) k++;
            while (k < n) { unichar d = [code characterAtIndex:k]; if (CGXCodeWordChar(d) || (d == '.' && k + 1 < n && [code characterAtIndex:k + 1] >= '0' && [code characterAtIndex:k + 1] <= '9')) k++; else break; }
            add(i, k, CGXCodeTokenNumber); i = k; continue;
        }
        if ((CGXCodeWordChar(c) || c == '@') && !prevWord) {
            NSUInteger k = i + 1; while (k < n && (CGXCodeWordChar([code characterAtIndex:k]) || ([code characterAtIndex:k] == '?' && s.caseless == NO && [s.words containsObject:@"defined?"]))) k++;
            NSString *w = [code substringWithRange:NSMakeRange(i, k - i)];
            if ([s.words containsObject:s.caseless ? [w lowercaseString] : w]) add(i, k, CGXCodeTokenKeyword);
            else if (s.types && w.length > 1 && c >= 'A' && c <= 'Z') add(i, k, CGXCodeTokenType);
            i = k; continue;
        }
        i++;
    }
    return out;
}
