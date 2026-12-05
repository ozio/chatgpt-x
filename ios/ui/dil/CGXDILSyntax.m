#import "CGXDILSyntax.h"
#import "CGXDILValues.h"
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <xlocale.h>

enum { CGXDILMaxSourceLength = 2 * 1024 * 1024 };

uintptr_t CGXDILStackFloor(void)
{
    pthread_t thread = pthread_self();
    uintptr_t top = (uintptr_t)pthread_get_stackaddr_np(thread);
    size_t size = pthread_get_stacksize_np(thread);
    if (!top || size < 64 * 1024) return 0;
    // Leave a quarter of the stack (at least 48 KB, at most 256 KB) to the
    // caller and to Foundation calls made from the deepest frame.
    size_t reserve = size / 4;
    if (reserve < 48 * 1024) reserve = 48 * 1024;
    if (reserve > 256 * 1024) reserve = 256 * 1024;
    return top - size + reserve;
}

#pragma mark - Arena

typedef struct CGXDILBlock {
    struct CGXDILBlock *next;
    size_t used, size;
    double data[1];
} CGXDILBlock;

typedef struct {
    CGXDILBlock *blocks;
} CGXDILArena;

static void *CGXDILArenaAlloc(CGXDILArena *arena, size_t size)
{
    size = (size + 7) & ~(size_t)7;
    CGXDILBlock *block = arena->blocks;
    if (!block || block->used + size > block->size) {
        size_t capacity = size > 32768 ? size : 32768;
        block = calloc(1, sizeof(CGXDILBlock) + capacity);
        if (!block) return NULL;
        block->size = capacity;
        block->next = arena->blocks;
        arena->blocks = block;
    }
    void *result = (char *)block->data + block->used;
    block->used += size;
    return result;
}

static void CGXDILArenaFree(CGXDILArena *arena)
{
    CGXDILBlock *block = arena->blocks;
    while (block) {
        CGXDILBlock *next = block->next;
        free(block);
        block = next;
    }
    arena->blocks = NULL;
}

#pragma mark - Lexer

typedef enum {
    CGXDILTokenEnd = 0,
    CGXDILTokenName,
    CGXDILTokenNumber,
    CGXDILTokenString,
    CGXDILTokenTemplate,
    CGXDILTokenPunct
} CGXDILTokenType;

typedef enum {
    CGXDILKeyNone = 0,
    CGXDILKeyVar, CGXDILKeyLet, CGXDILKeyConst, CGXDILKeyFunction, CGXDILKeyReturn, CGXDILKeyIf, CGXDILKeyElse,
    CGXDILKeyFor, CGXDILKeyWhile, CGXDILKeyDo, CGXDILKeyBreak, CGXDILKeyContinue, CGXDILKeyThrow, CGXDILKeyTry,
    CGXDILKeyCatch, CGXDILKeyFinally, CGXDILKeyNew, CGXDILKeyTypeof, CGXDILKeyVoid, CGXDILKeyDelete, CGXDILKeyIn,
    CGXDILKeyInstanceof, CGXDILKeyTrue, CGXDILKeyFalse, CGXDILKeyNull, CGXDILKeyThis, CGXDILKeySwitch,
    CGXDILKeyCase, CGXDILKeyDefault, CGXDILKeyClass, CGXDILKeyAsync, CGXDILKeyAwait, CGXDILKeyYield,
    CGXDILKeyImport, CGXDILKeyExport, CGXDILKeyWith, CGXDILKeyDebugger, CGXDILKeySuper, CGXDILKeyEnum,
    CGXDILKeyExtends
} CGXDILKeyword;

enum { CGXDILTemplateFull = 0, CGXDILTemplateHead, CGXDILTemplateMiddle, CGXDILTemplateTail };

typedef struct {
    unsigned char type;
    unsigned char part;     // template part
    unsigned short op;      // punctuator, or keyword for names
    unsigned char newline;  // a line break precedes the token
    unsigned int pos;
    int match;              // index of the matching bracket
    id value;
} CGXDILToken;

typedef struct {
    const unichar *chars;
    NSUInteger length, at;
    CGXDILToken *tokens;
    NSUInteger count, capacity;
    unsigned char *braces;  // 0: block brace, 1: template substitution
    NSUInteger braceDepth, braceCapacity;
    BOOL newline;
    NSString *error;
    NSMutableArray *objects;
    NSMutableDictionary *names;
} CGXDILLexer;

static NSDictionary *CGXDILKeywords(void)
{
    static NSDictionary *keywords;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keywords = [@{
            @"var": @(CGXDILKeyVar), @"let": @(CGXDILKeyLet), @"const": @(CGXDILKeyConst),
            @"function": @(CGXDILKeyFunction), @"return": @(CGXDILKeyReturn), @"if": @(CGXDILKeyIf),
            @"else": @(CGXDILKeyElse), @"for": @(CGXDILKeyFor), @"while": @(CGXDILKeyWhile), @"do": @(CGXDILKeyDo),
            @"break": @(CGXDILKeyBreak), @"continue": @(CGXDILKeyContinue), @"throw": @(CGXDILKeyThrow),
            @"try": @(CGXDILKeyTry), @"catch": @(CGXDILKeyCatch), @"finally": @(CGXDILKeyFinally),
            @"new": @(CGXDILKeyNew), @"typeof": @(CGXDILKeyTypeof), @"void": @(CGXDILKeyVoid),
            @"delete": @(CGXDILKeyDelete), @"in": @(CGXDILKeyIn), @"instanceof": @(CGXDILKeyInstanceof),
            @"true": @(CGXDILKeyTrue), @"false": @(CGXDILKeyFalse), @"null": @(CGXDILKeyNull),
            @"this": @(CGXDILKeyThis), @"switch": @(CGXDILKeySwitch), @"case": @(CGXDILKeyCase),
            @"default": @(CGXDILKeyDefault), @"class": @(CGXDILKeyClass), @"async": @(CGXDILKeyAsync),
            @"await": @(CGXDILKeyAwait), @"yield": @(CGXDILKeyYield), @"import": @(CGXDILKeyImport),
            @"export": @(CGXDILKeyExport), @"with": @(CGXDILKeyWith), @"debugger": @(CGXDILKeyDebugger),
            @"super": @(CGXDILKeySuper), @"enum": @(CGXDILKeyEnum), @"extends": @(CGXDILKeyExtends)
        } retain];
    });
    return keywords;
}

static BOOL CGXDILLexFail(CGXDILLexer *lexer, NSString *message)
{
    if (!lexer->error) lexer->error = [[NSString alloc] initWithFormat:@"%@ at %lu", message, (unsigned long)lexer->at];
    return NO;
}

static BOOL CGXDILIsLineBreak(unichar c)
{
    return c == '\n' || c == '\r' || c == 0x2028 || c == 0x2029;
}

static BOOL CGXDILIsBlank(unichar c)
{
    return c == ' ' || c == '\t' || c == 0x0B || c == 0x0C || c == 0xA0 || c == 0xFEFF || c == 0x1680
        || (c >= 0x2000 && c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000;
}

static BOOL CGXDILIsNameStart(unichar c)
{
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c == '$'
        || (c >= 0x80 && !CGXDILIsBlank(c) && !CGXDILIsLineBreak(c));
}

static BOOL CGXDILIsNamePart(unichar c)
{
    return CGXDILIsNameStart(c) || (c >= '0' && c <= '9');
}

static int CGXDILHexValue(unichar c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static CGXDILToken *CGXDILPushToken(CGXDILLexer *lexer, CGXDILTokenType type, NSUInteger pos)
{
    if (lexer->count == lexer->capacity) {
        NSUInteger capacity = lexer->capacity ? lexer->capacity * 2 : 256;
        CGXDILToken *tokens = realloc(lexer->tokens, capacity * sizeof(CGXDILToken));
        if (!tokens) return NULL;
        lexer->tokens = tokens;
        lexer->capacity = capacity;
    }
    CGXDILToken *token = &lexer->tokens[lexer->count++];
    memset(token, 0, sizeof(*token));
    token->type = type;
    token->pos = (unsigned int)pos;
    token->newline = lexer->newline;
    token->match = -1;
    lexer->newline = NO;
    return token;
}

static id CGXDILKeep(CGXDILLexer *lexer, id value)
{
    [lexer->objects addObject:value];
    return value;
}

static NSString *CGXDILIntern(CGXDILLexer *lexer, NSString *name)
{
    NSString *known = [lexer->names objectForKey:name];
    if (known) return known;
    [lexer->names setObject:name forKey:name];
    return name;
}

// Reads one escape sequence after a backslash; appends to out.
static BOOL CGXDILLexEscape(CGXDILLexer *lexer, NSMutableString *out)
{
    if (lexer->at >= lexer->length) return CGXDILLexFail(lexer, @"Unterminated escape");
    unichar c = lexer->chars[lexer->at++];
    switch (c) {
    case 'n': [out appendString:@"\n"]; return YES;
    case 't': [out appendString:@"\t"]; return YES;
    case 'r': [out appendString:@"\r"]; return YES;
    case 'b': [out appendString:@"\b"]; return YES;
    case 'f': [out appendString:@"\f"]; return YES;
    case 'v': [out appendString:@"\v"]; return YES;
    case '0':
        if (lexer->at < lexer->length && lexer->chars[lexer->at] >= '0' && lexer->chars[lexer->at] <= '9')
            return CGXDILLexFail(lexer, @"Octal escapes are not supported");
        [out appendFormat:@"%C", (unichar)0];
        return YES;
    case '\r':
        if (lexer->at < lexer->length && lexer->chars[lexer->at] == '\n') lexer->at++;
        return YES;
    case '\n': case 0x2028: case 0x2029:
        return YES;
    case 'x': {
        if (lexer->at + 2 > lexer->length) return CGXDILLexFail(lexer, @"Bad escape");
        int high = CGXDILHexValue(lexer->chars[lexer->at]), low = CGXDILHexValue(lexer->chars[lexer->at + 1]);
        if (high < 0 || low < 0) return CGXDILLexFail(lexer, @"Bad escape");
        lexer->at += 2;
        [out appendFormat:@"%C", (unichar)(high * 16 + low)];
        return YES;
    }
    case 'u': {
        unsigned int code = 0;
        if (lexer->at < lexer->length && lexer->chars[lexer->at] == '{') {
            lexer->at++;
            int digits = 0;
            while (lexer->at < lexer->length && lexer->chars[lexer->at] != '}') {
                int digit = CGXDILHexValue(lexer->chars[lexer->at++]);
                if (digit < 0 || ++digits > 6) return CGXDILLexFail(lexer, @"Bad escape");
                code = code * 16 + digit;
            }
            if (lexer->at >= lexer->length || !digits || code > 0x10FFFF) return CGXDILLexFail(lexer, @"Bad escape");
            lexer->at++;
        } else {
            if (lexer->at + 4 > lexer->length) return CGXDILLexFail(lexer, @"Bad escape");
            for (int i = 0; i < 4; i++) {
                int digit = CGXDILHexValue(lexer->chars[lexer->at++]);
                if (digit < 0) return CGXDILLexFail(lexer, @"Bad escape");
                code = code * 16 + digit;
            }
        }
        if (code > 0xFFFF) {
            code -= 0x10000;
            unichar pair[2] = { (unichar)(0xD800 + (code >> 10)), (unichar)(0xDC00 + (code & 0x3FF)) };
            [out appendString:[NSString stringWithCharacters:pair length:2]];
        } else {
            unichar single = (unichar)code;
            [out appendString:[NSString stringWithCharacters:&single length:1]];
        }
        return YES;
    }
    default:
        [out appendString:[NSString stringWithCharacters:&c length:1]];
        return YES;
    }
}

// Scans template characters up to ` or ${, starting at lexer->at.
static BOOL CGXDILLexTemplate(CGXDILLexer *lexer, NSUInteger pos, BOOL head)
{
    NSMutableString *cooked = [NSMutableString string];
    NSUInteger runStart = lexer->at;
    while (YES) {
        if (lexer->at >= lexer->length) return CGXDILLexFail(lexer, @"Unterminated template");
        unichar c = lexer->chars[lexer->at];
        if (c == '`' || c == '\\' || c == '\r' || (c == '$' && lexer->at + 1 < lexer->length && lexer->chars[lexer->at + 1] == '{')) {
            [cooked appendString:[NSString stringWithCharacters:lexer->chars + runStart length:lexer->at - runStart]];
            if (c == '`') {
                lexer->at++;
                CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenTemplate, pos);
                if (!token) return CGXDILLexFail(lexer, @"Out of memory");
                token->part = head ? CGXDILTemplateFull : CGXDILTemplateTail;
                token->value = CGXDILKeep(lexer, [[cooked copy] autorelease]);
                return YES;
            }
            if (c == '\\') {
                lexer->at++;
                if (!CGXDILLexEscape(lexer, cooked)) return NO;
            } else if (c == '\r') {
                lexer->at++;
                if (lexer->at < lexer->length && lexer->chars[lexer->at] == '\n') lexer->at++;
                [cooked appendString:@"\n"];
            } else {
                lexer->at += 2;
                CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenTemplate, pos);
                if (!token) return CGXDILLexFail(lexer, @"Out of memory");
                token->part = head ? CGXDILTemplateHead : CGXDILTemplateMiddle;
                token->value = CGXDILKeep(lexer, [[cooked copy] autorelease]);
                if (lexer->braceDepth == lexer->braceCapacity) {
                    NSUInteger capacity = lexer->braceCapacity ? lexer->braceCapacity * 2 : 64;
                    unsigned char *braces = realloc(lexer->braces, capacity);
                    if (!braces) return CGXDILLexFail(lexer, @"Out of memory");
                    lexer->braces = braces;
                    lexer->braceCapacity = capacity;
                }
                lexer->braces[lexer->braceDepth++] = 1;
                return YES;
            }
            runStart = lexer->at;
            continue;
        }
        lexer->at++;
    }
}

static BOOL CGXDILLexNumber(CGXDILLexer *lexer)
{
    NSUInteger start = lexer->at;
    const unichar *s = lexer->chars;
    char buffer[400];
    NSUInteger length = 0;
    double value = 0;
    if (s[start] == '0' && start + 1 < lexer->length && ((s[start + 1] | 0x20) == 'x' || (s[start + 1] | 0x20) == 'o' || (s[start + 1] | 0x20) == 'b')) {
        unichar marker = s[start + 1] | 0x20;
        int radix = marker == 'x' ? 16 : marker == 'o' ? 8 : 2;
        lexer->at += 2;
        NSUInteger digits = 0;
        while (lexer->at < lexer->length) {
            unichar c = s[lexer->at];
            if (c == '_') { lexer->at++; continue; }
            int digit = CGXDILHexValue(c);
            if (digit < 0 || digit >= radix) break;
            value = value * radix + digit;
            digits++;
            lexer->at++;
        }
        if (!digits) return CGXDILLexFail(lexer, @"Bad number");
    } else {
        BOOL seenDot = NO, seenExponent = NO;
        while (lexer->at < lexer->length && length < sizeof(buffer) - 1) {
            unichar c = s[lexer->at];
            if (c >= '0' && c <= '9') buffer[length++] = (char)c;
            else if (c == '_' && length && buffer[length - 1] >= '0' && buffer[length - 1] <= '9') { lexer->at++; continue; }
            else if (c == '.' && !seenDot && !seenExponent) { seenDot = YES; buffer[length++] = '.'; }
            else if ((c | 0x20) == 'e' && !seenExponent && length) {
                seenExponent = YES;
                buffer[length++] = 'e';
                if (lexer->at + 1 < lexer->length && (s[lexer->at + 1] == '+' || s[lexer->at + 1] == '-')) {
                    lexer->at++;
                    buffer[length++] = (char)s[lexer->at];
                }
                if (lexer->at + 1 >= lexer->length || s[lexer->at + 1] < '0' || s[lexer->at + 1] > '9')
                    return CGXDILLexFail(lexer, @"Bad number");
            } else break;
            lexer->at++;
        }
        buffer[length] = 0;
        value = strtod_l(buffer, NULL, NULL);
    }
    if (lexer->at < lexer->length && CGXDILIsNameStart(s[lexer->at]))
        return CGXDILLexFail(lexer, @"Bad number");
    CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenNumber, start);
    if (!token) return CGXDILLexFail(lexer, @"Out of memory");
    token->value = CGXDILKeep(lexer, [NSNumber numberWithDouble:value]);
    return YES;
}

static BOOL CGXDILLexPunct(CGXDILLexer *lexer)
{
    const unichar *s = lexer->chars;
    NSUInteger at = lexer->at, left = lexer->length - at;
    unichar c = s[at], c1 = left > 1 ? s[at + 1] : 0, c2 = left > 2 ? s[at + 2] : 0, c3 = left > 3 ? s[at + 3] : 0;
    int op = 0, width = 1;
#define CGXDIL_P(w, o) do { width = (w); op = (o); } while (0)
    switch (c) {
    case '{': CGXDIL_P(1, CGXDILOpLBrace); break;
    case '}': CGXDIL_P(1, CGXDILOpRBrace); break;
    case '(': CGXDIL_P(1, CGXDILOpLParen); break;
    case ')': CGXDIL_P(1, CGXDILOpRParen); break;
    case '[': CGXDIL_P(1, CGXDILOpLBracket); break;
    case ']': CGXDIL_P(1, CGXDILOpRBracket); break;
    case ';': CGXDIL_P(1, CGXDILOpSemicolon); break;
    case ',': CGXDIL_P(1, CGXDILOpComma); break;
    case ':': CGXDIL_P(1, CGXDILOpColon); break;
    case '~': CGXDIL_P(1, CGXDILOpBitNot); break;
    case '.':
        if (c1 == '.' && c2 == '.') CGXDIL_P(3, CGXDILOpEllipsis); else CGXDIL_P(1, CGXDILOpDot);
        break;
    case '?':
        if (c1 == '?' && c2 == '=') CGXDIL_P(3, CGXDILOpNullishAssign);
        else if (c1 == '?') CGXDIL_P(2, CGXDILOpNullish);
        else if (c1 == '.' && !(c2 >= '0' && c2 <= '9')) CGXDIL_P(2, CGXDILOpOptional);
        else CGXDIL_P(1, CGXDILOpQuestion);
        break;
    case '<':
        if (c1 == '<' && c2 == '=') CGXDIL_P(3, CGXDILOpShiftLeftAssign);
        else if (c1 == '<') CGXDIL_P(2, CGXDILOpShiftLeft);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpLessEqual);
        else CGXDIL_P(1, CGXDILOpLess);
        break;
    case '>':
        if (c1 == '>' && c2 == '>' && c3 == '=') CGXDIL_P(4, CGXDILOpShiftRightUnsignedAssign);
        else if (c1 == '>' && c2 == '>') CGXDIL_P(3, CGXDILOpShiftRightUnsigned);
        else if (c1 == '>' && c2 == '=') CGXDIL_P(3, CGXDILOpShiftRightAssign);
        else if (c1 == '>') CGXDIL_P(2, CGXDILOpShiftRight);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpGreaterEqual);
        else CGXDIL_P(1, CGXDILOpGreater);
        break;
    case '=':
        if (c1 == '=' && c2 == '=') CGXDIL_P(3, CGXDILOpStrictEqual);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpEqual);
        else if (c1 == '>') CGXDIL_P(2, CGXDILOpArrow);
        else CGXDIL_P(1, CGXDILOpAssign);
        break;
    case '!':
        if (c1 == '=' && c2 == '=') CGXDIL_P(3, CGXDILOpStrictNotEqual);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpNotEqual);
        else CGXDIL_P(1, CGXDILOpNot);
        break;
    case '+':
        if (c1 == '+') CGXDIL_P(2, CGXDILOpIncrement);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpPlusAssign);
        else CGXDIL_P(1, CGXDILOpPlus);
        break;
    case '-':
        if (c1 == '-') CGXDIL_P(2, CGXDILOpDecrement);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpMinusAssign);
        else CGXDIL_P(1, CGXDILOpMinus);
        break;
    case '*':
        if (c1 == '*' && c2 == '=') CGXDIL_P(3, CGXDILOpPowerAssign);
        else if (c1 == '*') CGXDIL_P(2, CGXDILOpPower);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpStarAssign);
        else CGXDIL_P(1, CGXDILOpStar);
        break;
    case '/':
        if (c1 == '=') CGXDIL_P(2, CGXDILOpSlashAssign); else CGXDIL_P(1, CGXDILOpSlash);
        break;
    case '%':
        if (c1 == '=') CGXDIL_P(2, CGXDILOpPercentAssign); else CGXDIL_P(1, CGXDILOpPercent);
        break;
    case '&':
        if (c1 == '&' && c2 == '=') CGXDIL_P(3, CGXDILOpAndAssign);
        else if (c1 == '&') CGXDIL_P(2, CGXDILOpAnd);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpBitAndAssign);
        else CGXDIL_P(1, CGXDILOpBitAnd);
        break;
    case '|':
        if (c1 == '|' && c2 == '=') CGXDIL_P(3, CGXDILOpOrAssign);
        else if (c1 == '|') CGXDIL_P(2, CGXDILOpOr);
        else if (c1 == '=') CGXDIL_P(2, CGXDILOpBitOrAssign);
        else CGXDIL_P(1, CGXDILOpBitOr);
        break;
    case '^':
        if (c1 == '=') CGXDIL_P(2, CGXDILOpBitXorAssign); else CGXDIL_P(1, CGXDILOpBitXor);
        break;
    default:
        return CGXDILLexFail(lexer, [NSString stringWithFormat:@"Unexpected character U+%04X", c]);
    }
#undef CGXDIL_P
    if (op == CGXDILOpRBrace && lexer->braceDepth && lexer->braces[lexer->braceDepth - 1] == 1) {
        lexer->braceDepth--;
        NSUInteger pos = lexer->at;
        lexer->at++;
        return CGXDILLexTemplate(lexer, pos, NO);
    }
    if (op == CGXDILOpLBrace || op == CGXDILOpRBrace) {
        if (op == CGXDILOpLBrace) {
            if (lexer->braceDepth == lexer->braceCapacity) {
                NSUInteger capacity = lexer->braceCapacity ? lexer->braceCapacity * 2 : 64;
                unsigned char *braces = realloc(lexer->braces, capacity);
                if (!braces) return CGXDILLexFail(lexer, @"Out of memory");
                lexer->braces = braces;
                lexer->braceCapacity = capacity;
            }
            lexer->braces[lexer->braceDepth++] = 0;
        } else if (lexer->braceDepth) {
            lexer->braceDepth--;
        }
    }
    CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenPunct, lexer->at);
    if (!token) return CGXDILLexFail(lexer, @"Out of memory");
    token->op = (unsigned short)op;
    lexer->at += width;
    return YES;
}

static BOOL CGXDILLex(CGXDILLexer *lexer)
{
    const unichar *s = lexer->chars;
    NSDictionary *keywords = CGXDILKeywords();
    while (lexer->at < lexer->length) {
        unichar c = s[lexer->at];
        if (CGXDILIsLineBreak(c)) { lexer->newline = YES; lexer->at++; continue; }
        if (CGXDILIsBlank(c)) { lexer->at++; continue; }
        if (c == '/' && lexer->at + 1 < lexer->length && s[lexer->at + 1] == '/') {
            while (lexer->at < lexer->length && !CGXDILIsLineBreak(s[lexer->at])) lexer->at++;
            continue;
        }
        if (c == '/' && lexer->at + 1 < lexer->length && s[lexer->at + 1] == '*') {
            NSUInteger end = lexer->at + 2;
            while (end + 1 < lexer->length && !(s[end] == '*' && s[end + 1] == '/')) {
                if (CGXDILIsLineBreak(s[end])) lexer->newline = YES;
                end++;
            }
            if (end + 1 >= lexer->length) return CGXDILLexFail(lexer, @"Unterminated comment");
            lexer->at = end + 2;
            continue;
        }
        if (CGXDILIsNameStart(c) || c == '\\') {
            if (c == '\\') return CGXDILLexFail(lexer, @"Escapes in names are not supported");
            NSUInteger start = lexer->at;
            while (lexer->at < lexer->length && CGXDILIsNamePart(s[lexer->at])) lexer->at++;
            NSString *name = [[NSString alloc] initWithCharacters:s + start length:lexer->at - start];
            CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenName, start);
            if (!token) { [name release]; return CGXDILLexFail(lexer, @"Out of memory"); }
            token->value = CGXDILIntern(lexer, name);
            [name release];
            token->op = (unsigned short)[[keywords objectForKey:token->value] intValue];
            continue;
        }
        if ((c >= '0' && c <= '9') || (c == '.' && lexer->at + 1 < lexer->length && s[lexer->at + 1] >= '0' && s[lexer->at + 1] <= '9')) {
            if (!CGXDILLexNumber(lexer)) return NO;
            continue;
        }
        if (c == '"' || c == '\'') {
            NSUInteger start = lexer->at++;
            NSMutableString *string = [NSMutableString string];
            NSUInteger runStart = lexer->at;
            while (YES) {
                if (lexer->at >= lexer->length || CGXDILIsLineBreak(s[lexer->at])) {
                    if (lexer->at < lexer->length && (s[lexer->at] == 0x2028 || s[lexer->at] == 0x2029)) { lexer->at++; continue; }
                    return CGXDILLexFail(lexer, @"Unterminated string");
                }
                unichar d = s[lexer->at];
                if (d == c) {
                    [string appendString:[NSString stringWithCharacters:s + runStart length:lexer->at - runStart]];
                    lexer->at++;
                    break;
                }
                if (d == '\\') {
                    [string appendString:[NSString stringWithCharacters:s + runStart length:lexer->at - runStart]];
                    lexer->at++;
                    if (!CGXDILLexEscape(lexer, string)) return NO;
                    runStart = lexer->at;
                    continue;
                }
                lexer->at++;
            }
            CGXDILToken *token = CGXDILPushToken(lexer, CGXDILTokenString, start);
            if (!token) return CGXDILLexFail(lexer, @"Out of memory");
            token->value = CGXDILKeep(lexer, [[string copy] autorelease]);
            continue;
        }
        if (c == '`') {
            NSUInteger start = lexer->at++;
            if (!CGXDILLexTemplate(lexer, start, YES)) return NO;
            continue;
        }
        if (!CGXDILLexPunct(lexer)) return NO;
    }
    if (lexer->braceDepth && lexer->braces[lexer->braceDepth - 1] == 1) return CGXDILLexFail(lexer, @"Unterminated template");
    CGXDILToken *end = CGXDILPushToken(lexer, CGXDILTokenEnd, lexer->length);
    if (!end) return CGXDILLexFail(lexer, @"Out of memory");
    // Match brackets so the parser can look past a parenthesised list.
    NSUInteger *stack = malloc(sizeof(NSUInteger) * (lexer->count + 1));
    if (!stack) return CGXDILLexFail(lexer, @"Out of memory");
    NSUInteger depth = 0;
    for (NSUInteger i = 0; i < lexer->count; i++) {
        CGXDILToken *token = &lexer->tokens[i];
        if (token->type != CGXDILTokenPunct) continue;
        int op = token->op;
        if (op == CGXDILOpLParen || op == CGXDILOpLBracket || op == CGXDILOpLBrace) {
            stack[depth++] = i;
        } else if (op == CGXDILOpRParen || op == CGXDILOpRBracket || op == CGXDILOpRBrace) {
            int open = op == CGXDILOpRParen ? CGXDILOpLParen : op == CGXDILOpRBracket ? CGXDILOpLBracket : CGXDILOpLBrace;
            if (!depth || lexer->tokens[stack[depth - 1]].op != open) {
                free(stack);
                lexer->at = token->pos;
                return CGXDILLexFail(lexer, @"Unbalanced brackets");
            }
            NSUInteger opening = stack[--depth];
            lexer->tokens[opening].match = (int)i;
            token->match = (int)opening;
        }
    }
    free(stack);
    if (depth) return CGXDILLexFail(lexer, @"Unbalanced brackets");
    return YES;
}

#pragma mark - Parser

typedef struct {
    CGXDILToken *tokens;
    NSUInteger count, at;
    CGXDILArena *arena;
    NSMutableArray *objects;
    NSString *error;
    uintptr_t stackFloor;
    BOOL noIn;
} CGXDILParser;

typedef struct {
    CGXDILNode **items;
    unsigned int count, capacity;
} CGXDILList;

#define CGXDIL_TRY(x) do { if (!(x)) return NULL; } while (0)

static CGXDILNode *CGXDILFail(CGXDILParser *p, NSString *message)
{
    if (!p->error) {
        CGXDILToken *token = &p->tokens[p->at < p->count ? p->at : p->count - 1];
        p->error = [[NSString alloc] initWithFormat:@"%@ (offset %u)", message, token->pos];
    }
    return NULL;
}

static CGXDILNode *CGXDILNewNode(CGXDILParser *p, CGXDILNodeKind kind, unsigned int pos)
{
    CGXDILNode *node = CGXDILArenaAlloc(p->arena, sizeof(CGXDILNode));
    if (!node) return CGXDILFail(p, @"Out of memory");
    memset(node, 0, sizeof(*node));
    node->kind = (unsigned short)kind;
    node->pos = pos;
    return node;
}

static BOOL CGXDILListAdd(CGXDILParser *p, CGXDILList *list, CGXDILNode *node)
{
    if (list->count == list->capacity) {
        unsigned int capacity = list->capacity ? list->capacity * 2 : 4;
        CGXDILNode **items = CGXDILArenaAlloc(p->arena, capacity * sizeof(CGXDILNode *));
        if (!items) { CGXDILFail(p, @"Out of memory"); return NO; }
        if (list->count) memcpy(items, list->items, list->count * sizeof(CGXDILNode *));
        list->items = items;
        list->capacity = capacity;
    }
    list->items[list->count++] = node;
    return YES;
}

static void CGXDILSetItems(CGXDILNode *node, CGXDILList *list)
{
    node->items = list->items;
    node->count = list->count;
}

static CGXDILToken *CGXDILPeek(CGXDILParser *p)
{
    return &p->tokens[p->at];
}

static CGXDILToken *CGXDILPeekAt(CGXDILParser *p, NSUInteger offset)
{
    NSUInteger index = p->at + offset;
    return &p->tokens[index < p->count ? index : p->count - 1];
}

static BOOL CGXDILIsOp(CGXDILParser *p, int op)
{
    CGXDILToken *token = CGXDILPeek(p);
    return token->type == CGXDILTokenPunct && token->op == op;
}

static BOOL CGXDILIsKey(CGXDILParser *p, int keyword)
{
    CGXDILToken *token = CGXDILPeek(p);
    return token->type == CGXDILTokenName && token->op == keyword;
}

static BOOL CGXDILIsContextual(CGXDILParser *p, NSString *word)
{
    CGXDILToken *token = CGXDILPeek(p);
    return token->type == CGXDILTokenName && !token->op && [token->value isEqualToString:word];
}

static void CGXDILAdvance(CGXDILParser *p)
{
    if (p->at < p->count - 1) p->at++;
}

static BOOL CGXDILAccept(CGXDILParser *p, int op)
{
    if (!CGXDILIsOp(p, op)) return NO;
    CGXDILAdvance(p);
    return YES;
}

static BOOL CGXDILExpect(CGXDILParser *p, int op, NSString *what)
{
    if (CGXDILAccept(p, op)) return YES;
    CGXDILFail(p, [NSString stringWithFormat:@"Expected %@", what]);
    return NO;
}

static BOOL CGXDILStackOK(CGXDILParser *p)
{
    uintptr_t here = (uintptr_t)__builtin_frame_address(0);
    if (p->stackFloor && here < p->stackFloor) {
        CGXDILFail(p, @"Nesting is too deep");
        return NO;
    }
    return YES;
}

// A plain identifier usable as a binding name.
static BOOL CGXDILIsBindingName(CGXDILToken *token)
{
    if (token->type != CGXDILTokenName) return NO;
    return token->op == CGXDILKeyNone || token->op == CGXDILKeyAsync || token->op == CGXDILKeyLet;
}

static BOOL CGXDILConsumeSemicolon(CGXDILParser *p)
{
    if (CGXDILAccept(p, CGXDILOpSemicolon)) return YES;
    CGXDILToken *token = CGXDILPeek(p);
    if (token->type == CGXDILTokenEnd || (token->type == CGXDILTokenPunct && token->op == CGXDILOpRBrace) || token->newline)
        return YES;
    CGXDILFail(p, @"Expected ;");
    return NO;
}

static CGXDILNode *CGXDILParseExpression(CGXDILParser *p);
static CGXDILNode *CGXDILParseAssign(CGXDILParser *p);
static CGXDILNode *CGXDILParseStatement(CGXDILParser *p);
static CGXDILNode *CGXDILParseBindingTarget(CGXDILParser *p);
static CGXDILNode *CGXDILParseUnary(CGXDILParser *p);
static CGXDILNode *CGXDILParseFunctionRest(CGXDILParser *p, unsigned int pos, NSString *name, BOOL method);

static CGXDILNode *CGXDILLiteral(CGXDILParser *p, id value, unsigned int pos)
{
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeLiteral, pos);
    CGXDIL_TRY(node);
    node->value = value;
    return node;
}

// Binding element: target with an optional default.
static CGXDILNode *CGXDILParseBindingElement(CGXDILParser *p)
{
    unsigned int pos = CGXDILPeek(p)->pos;
    CGXDILNode *target = CGXDILParseBindingTarget(p);
    CGXDIL_TRY(target);
    if (!CGXDILAccept(p, CGXDILOpAssign)) return target;
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeDefault, pos);
    CGXDIL_TRY(node);
    node->a = target;
    BOOL noIn = p->noIn;
    p->noIn = NO;
    node->b = CGXDILParseAssign(p);
    p->noIn = noIn;
    CGXDIL_TRY(node->b);
    return node;
}

// Property key in an object literal or pattern; sets *computed.
static CGXDILNode *CGXDILParsePropertyKey(CGXDILParser *p, BOOL *computed, BOOL *plainName)
{
    CGXDILToken *token = CGXDILPeek(p);
    *computed = NO;
    *plainName = NO;
    if (token->type == CGXDILTokenName) {
        *plainName = CGXDILIsBindingName(token);
        CGXDILAdvance(p);
        return CGXDILLiteral(p, token->value, token->pos);
    }
    if (token->type == CGXDILTokenString) {
        CGXDILAdvance(p);
        return CGXDILLiteral(p, token->value, token->pos);
    }
    if (token->type == CGXDILTokenNumber) {
        CGXDILAdvance(p);
        NSString *key = CGXDILNumberString([token->value doubleValue]);
        [p->objects addObject:key];
        return CGXDILLiteral(p, key, token->pos);
    }
    if (token->type == CGXDILTokenPunct && token->op == CGXDILOpLBracket) {
        CGXDILAdvance(p);
        *computed = YES;
        CGXDILNode *key = CGXDILParseAssign(p);
        CGXDIL_TRY(key);
        if (!CGXDILExpect(p, CGXDILOpRBracket, @"]")) return NULL;
        return key;
    }
    return CGXDILFail(p, @"Expected a property name");
}

static CGXDILNode *CGXDILParseBindingTarget(CGXDILParser *p)
{
    if (!CGXDILStackOK(p)) return NULL;
    CGXDILToken *token = CGXDILPeek(p);
    if (CGXDILIsBindingName(token)) {
        CGXDILAdvance(p);
        CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeIdentifier, token->pos);
        CGXDIL_TRY(node);
        node->value = token->value;
        return node;
    }
    if (CGXDILAccept(p, CGXDILOpLBracket)) {
        CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeArrayPattern, token->pos);
        CGXDIL_TRY(node);
        CGXDILList list = { 0 };
        while (!CGXDILIsOp(p, CGXDILOpRBracket)) {
            if (CGXDILAccept(p, CGXDILOpComma)) {
                if (!CGXDILListAdd(p, &list, NULL)) return NULL;
                continue;
            }
            if (CGXDILAccept(p, CGXDILOpEllipsis)) {
                node->d = CGXDILParseBindingTarget(p);
                CGXDIL_TRY(node->d);
                break;
            }
            CGXDILNode *element = CGXDILParseBindingElement(p);
            CGXDIL_TRY(element);
            if (!CGXDILListAdd(p, &list, element)) return NULL;
            if (!CGXDILIsOp(p, CGXDILOpRBracket) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
        }
        if (!CGXDILExpect(p, CGXDILOpRBracket, @"]")) return NULL;
        CGXDILSetItems(node, &list);
        return node;
    }
    if (CGXDILAccept(p, CGXDILOpLBrace)) {
        CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeObjectPattern, token->pos);
        CGXDIL_TRY(node);
        CGXDILList list = { 0 };
        while (!CGXDILIsOp(p, CGXDILOpRBrace)) {
            if (CGXDILAccept(p, CGXDILOpEllipsis)) {
                node->d = CGXDILParseBindingTarget(p);
                CGXDIL_TRY(node->d);
                break;
            }
            unsigned int pos = CGXDILPeek(p)->pos;
            CGXDILToken *keyToken = CGXDILPeek(p);
            BOOL computed = NO, plainName = NO;
            CGXDILNode *key = CGXDILParsePropertyKey(p, &computed, &plainName);
            CGXDIL_TRY(key);
            CGXDILNode *property = CGXDILNewNode(p, CGXDILNodeProperty, pos);
            CGXDIL_TRY(property);
            property->a = key;
            if (computed) property->flags |= CGXDILFlagComputed;
            if (CGXDILAccept(p, CGXDILOpColon)) {
                property->b = CGXDILParseBindingElement(p);
                CGXDIL_TRY(property->b);
            } else {
                if (!plainName) return CGXDILFail(p, @"Expected :");
                CGXDILNode *name = CGXDILNewNode(p, CGXDILNodeIdentifier, pos);
                CGXDIL_TRY(name);
                name->value = keyToken->value;
                property->b = name;
                if (CGXDILAccept(p, CGXDILOpAssign)) {
                    CGXDILNode *withDefault = CGXDILNewNode(p, CGXDILNodeDefault, pos);
                    CGXDIL_TRY(withDefault);
                    withDefault->a = name;
                    withDefault->b = CGXDILParseAssign(p);
                    CGXDIL_TRY(withDefault->b);
                    property->b = withDefault;
                }
            }
            if (!CGXDILListAdd(p, &list, property)) return NULL;
            if (!CGXDILIsOp(p, CGXDILOpRBrace) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
        }
        if (!CGXDILExpect(p, CGXDILOpRBrace, @"}")) return NULL;
        CGXDILSetItems(node, &list);
        return node;
    }
    return CGXDILFail(p, @"Expected a binding name or pattern");
}

// Turns an expression parsed before `=` (or in for-of) into an assignment target.
static CGXDILNode *CGXDILToPattern(CGXDILParser *p, CGXDILNode *node)
{
    if (!node) return NULL;
    switch (node->kind) {
    case CGXDILNodeIdentifier:
    case CGXDILNodeMember:
    case CGXDILNodeIndex:
        return node;
    case CGXDILNodeAssign:
        if (node->op != CGXDILOpAssign) break;
        node->kind = CGXDILNodeDefault;
        node->op = 0;
        node->a = CGXDILToPattern(p, node->a);
        CGXDIL_TRY(node->a);
        return node;
    case CGXDILNodeArray: {
        node->kind = CGXDILNodeArrayPattern;
        for (unsigned int i = 0; i < node->count; i++) {
            CGXDILNode *item = node->items[i];
            if (item->kind == CGXDILNodeHole) { node->items[i] = NULL; continue; }
            if (item->kind == CGXDILNodeSpread) {
                if (i != node->count - 1) return CGXDILFail(p, @"Rest element must be last");
                node->d = CGXDILToPattern(p, item->a);
                CGXDIL_TRY(node->d);
                node->count--;
                break;
            }
            node->items[i] = CGXDILToPattern(p, item);
            CGXDIL_TRY(node->items[i]);
        }
        return node;
    }
    case CGXDILNodeObject: {
        node->kind = CGXDILNodeObjectPattern;
        for (unsigned int i = 0; i < node->count; i++) {
            CGXDILNode *item = node->items[i];
            if (item->kind == CGXDILNodeSpread) {
                node->d = CGXDILToPattern(p, item->a);
                CGXDIL_TRY(node->d);
                node->count = i;
                break;
            }
            if (item->flags & CGXDILFlagMethod) return CGXDILFail(p, @"Invalid destructuring target");
            item->flags &= ~CGXDILFlagShorthandDefault;
            item->b = CGXDILToPattern(p, item->b);
            CGXDIL_TRY(item->b);
        }
        return node;
    }
    case CGXDILNodeDefault:
        return node;
    default:
        break;
    }
    return CGXDILFail(p, @"Invalid assignment target");
}

static CGXDILNode *CGXDILParseBlockBody(CGXDILParser *p, unsigned int pos, BOOL functionBody)
{
    (void)functionBody;
    if (!CGXDILExpect(p, CGXDILOpLBrace, @"{")) return NULL;
    CGXDILNode *block = CGXDILNewNode(p, CGXDILNodeBlock, pos);
    CGXDIL_TRY(block);
    CGXDILList list = { 0 };
    while (!CGXDILIsOp(p, CGXDILOpRBrace)) {
        if (CGXDILPeek(p)->type == CGXDILTokenEnd) return CGXDILFail(p, @"Expected }");
        CGXDILNode *statement = CGXDILParseStatement(p);
        CGXDIL_TRY(statement);
        if (statement->kind == CGXDILNodeFunctionDecl || (statement->kind == CGXDILNodeVar && statement->op != CGXDILOpVar))
            block->flags |= CGXDILFlagLexical;
        if (!CGXDILListAdd(p, &list, statement)) return NULL;
    }
    CGXDILAdvance(p);
    CGXDILSetItems(block, &list);
    return block;
}

// Parameters and body after the function name (at the opening parenthesis).
static CGXDILNode *CGXDILParseFunctionRest(CGXDILParser *p, unsigned int pos, NSString *name, BOOL method)
{
    CGXDILNode *function = CGXDILNewNode(p, CGXDILNodeFunction, pos);
    CGXDIL_TRY(function);
    function->value = name;
    if (method) function->flags |= CGXDILFlagMethod;
    if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
    CGXDILList params = { 0 };
    BOOL noIn = p->noIn;
    p->noIn = NO;
    while (!CGXDILIsOp(p, CGXDILOpRParen)) {
        if (CGXDILAccept(p, CGXDILOpEllipsis)) {
            function->d = CGXDILParseBindingTarget(p);
            CGXDIL_TRY(function->d);
            break;
        }
        CGXDILNode *param = CGXDILParseBindingElement(p);
        CGXDIL_TRY(param);
        if (!CGXDILListAdd(p, &params, param)) return NULL;
        if (!CGXDILIsOp(p, CGXDILOpRParen) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
    }
    if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
    CGXDILSetItems(function, &params);
    function->a = CGXDILParseBlockBody(p, CGXDILPeek(p)->pos, YES);
    p->noIn = noIn;
    CGXDIL_TRY(function->a);
    return function;
}

static CGXDILNode *CGXDILParseArrow(CGXDILParser *p)
{
    CGXDILToken *first = CGXDILPeek(p);
    CGXDILNode *function = CGXDILNewNode(p, CGXDILNodeFunction, first->pos);
    CGXDIL_TRY(function);
    function->flags |= CGXDILFlagArrow;
    CGXDILList params = { 0 };
    BOOL noIn = p->noIn;
    p->noIn = NO;
    if (first->type == CGXDILTokenName) {
        CGXDILNode *param = CGXDILParseBindingTarget(p);
        CGXDIL_TRY(param);
        if (!CGXDILListAdd(p, &params, param)) return NULL;
    } else {
        if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
        while (!CGXDILIsOp(p, CGXDILOpRParen)) {
            if (CGXDILAccept(p, CGXDILOpEllipsis)) {
                function->d = CGXDILParseBindingTarget(p);
                CGXDIL_TRY(function->d);
                break;
            }
            CGXDILNode *param = CGXDILParseBindingElement(p);
            CGXDIL_TRY(param);
            if (!CGXDILListAdd(p, &params, param)) return NULL;
            if (!CGXDILIsOp(p, CGXDILOpRParen) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
        }
        if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
    }
    CGXDILSetItems(function, &params);
    if (!CGXDILExpect(p, CGXDILOpArrow, @"=>")) return NULL;
    if (CGXDILIsOp(p, CGXDILOpLBrace)) {
        function->a = CGXDILParseBlockBody(p, CGXDILPeek(p)->pos, YES);
    } else {
        function->flags |= CGXDILFlagExpressionBody;
        p->noIn = noIn;
        function->a = CGXDILParseAssign(p);
    }
    p->noIn = noIn;
    CGXDIL_TRY(function->a);
    return function;
}

static BOOL CGXDILAtArrow(CGXDILParser *p)
{
    CGXDILToken *token = CGXDILPeek(p);
    if (CGXDILIsBindingName(token)) {
        CGXDILToken *next = CGXDILPeekAt(p, 1);
        return next->type == CGXDILTokenPunct && next->op == CGXDILOpArrow && !next->newline;
    }
    if (token->type == CGXDILTokenPunct && token->op == CGXDILOpLParen && token->match > 0) {
        NSUInteger after = (NSUInteger)token->match + 1;
        if (after >= p->count) return NO;
        CGXDILToken *next = &p->tokens[after];
        return next->type == CGXDILTokenPunct && next->op == CGXDILOpArrow && !next->newline;
    }
    return NO;
}

static CGXDILNode *CGXDILParseArguments(CGXDILParser *p, CGXDILNode *call)
{
    // At "(".
    CGXDILAdvance(p);
    CGXDILList args = { 0 };
    BOOL noIn = p->noIn;
    p->noIn = NO;
    while (!CGXDILIsOp(p, CGXDILOpRParen)) {
        CGXDILNode *arg;
        unsigned int pos = CGXDILPeek(p)->pos;
        if (CGXDILAccept(p, CGXDILOpEllipsis)) {
            arg = CGXDILNewNode(p, CGXDILNodeSpread, pos);
            CGXDIL_TRY(arg);
            arg->a = CGXDILParseAssign(p);
            CGXDIL_TRY(arg->a);
        } else {
            arg = CGXDILParseAssign(p);
            CGXDIL_TRY(arg);
        }
        if (!CGXDILListAdd(p, &args, arg)) return NULL;
        if (!CGXDILIsOp(p, CGXDILOpRParen) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
    }
    p->noIn = noIn;
    if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
    CGXDILSetItems(call, &args);
    return call;
}

static CGXDILNode *CGXDILParseTemplate(CGXDILParser *p)
{
    CGXDILToken *token = CGXDILPeek(p);
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeTemplate, token->pos);
    CGXDIL_TRY(node);
    CGXDILList parts = { 0 };
    CGXDILAdvance(p);
    CGXDILNode *quasi = CGXDILLiteral(p, token->value, token->pos);
    CGXDIL_TRY(quasi);
    if (!CGXDILListAdd(p, &parts, quasi)) return NULL;
    if (token->part == CGXDILTemplateHead) {
        BOOL noIn = p->noIn;
        p->noIn = NO;
        while (YES) {
            CGXDILNode *expression = CGXDILParseExpression(p);
            CGXDIL_TRY(expression);
            if (!CGXDILListAdd(p, &parts, expression)) return NULL;
            CGXDILToken *next = CGXDILPeek(p);
            if (next->type != CGXDILTokenTemplate || (next->part != CGXDILTemplateMiddle && next->part != CGXDILTemplateTail))
                return CGXDILFail(p, @"Expected } in template");
            CGXDILAdvance(p);
            quasi = CGXDILLiteral(p, next->value, next->pos);
            CGXDIL_TRY(quasi);
            if (!CGXDILListAdd(p, &parts, quasi)) return NULL;
            if (next->part == CGXDILTemplateTail) break;
        }
        p->noIn = noIn;
    }
    CGXDILSetItems(node, &parts);
    return node;
}

static CGXDILNode *CGXDILParsePrimary(CGXDILParser *p)
{
    CGXDILToken *token = CGXDILPeek(p);
    switch (token->type) {
    case CGXDILTokenNumber:
    case CGXDILTokenString:
        CGXDILAdvance(p);
        return CGXDILLiteral(p, token->value, token->pos);
    case CGXDILTokenTemplate:
        if (token->part != CGXDILTemplateFull && token->part != CGXDILTemplateHead) break;
        return CGXDILParseTemplate(p);
    case CGXDILTokenName:
        switch (token->op) {
        case CGXDILKeyTrue: CGXDILAdvance(p); return CGXDILLiteral(p, (id)kCFBooleanTrue, token->pos);
        case CGXDILKeyFalse: CGXDILAdvance(p); return CGXDILLiteral(p, (id)kCFBooleanFalse, token->pos);
        case CGXDILKeyNull: CGXDILAdvance(p); return CGXDILLiteral(p, [NSNull null], token->pos);
        case CGXDILKeyThis: CGXDILAdvance(p); return CGXDILNewNode(p, CGXDILNodeThis, token->pos);
        case CGXDILKeyFunction: {
            CGXDILAdvance(p);
            NSString *name = nil;
            if (CGXDILIsBindingName(CGXDILPeek(p))) {
                name = CGXDILPeek(p)->value;
                CGXDILAdvance(p);
            }
            return CGXDILParseFunctionRest(p, token->pos, name, NO);
        }
        case CGXDILKeyNone:
        case CGXDILKeyAsync:
        case CGXDILKeyLet: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeIdentifier, token->pos);
            CGXDIL_TRY(node);
            node->value = token->value;
            return node;
        }
        default:
            break;
        }
        break;
    case CGXDILTokenPunct:
        if (token->op == CGXDILOpLParen) {
            CGXDILAdvance(p);
            BOOL noIn = p->noIn;
            p->noIn = NO;
            CGXDILNode *inner = CGXDILParseExpression(p);
            p->noIn = noIn;
            CGXDIL_TRY(inner);
            if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
            return inner;
        }
        if (token->op == CGXDILOpLBracket) {
            CGXDILAdvance(p);
            CGXDILNode *array = CGXDILNewNode(p, CGXDILNodeArray, token->pos);
            CGXDIL_TRY(array);
            CGXDILList list = { 0 };
            BOOL noIn = p->noIn;
            p->noIn = NO;
            while (!CGXDILIsOp(p, CGXDILOpRBracket)) {
                unsigned int pos = CGXDILPeek(p)->pos;
                if (CGXDILAccept(p, CGXDILOpComma)) {
                    CGXDILNode *hole = CGXDILNewNode(p, CGXDILNodeHole, pos);
                    CGXDIL_TRY(hole);
                    if (!CGXDILListAdd(p, &list, hole)) return NULL;
                    continue;
                }
                CGXDILNode *element;
                if (CGXDILAccept(p, CGXDILOpEllipsis)) {
                    element = CGXDILNewNode(p, CGXDILNodeSpread, pos);
                    CGXDIL_TRY(element);
                    element->a = CGXDILParseAssign(p);
                    CGXDIL_TRY(element->a);
                } else {
                    element = CGXDILParseAssign(p);
                    CGXDIL_TRY(element);
                }
                if (!CGXDILListAdd(p, &list, element)) return NULL;
                if (!CGXDILIsOp(p, CGXDILOpRBracket) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
            }
            p->noIn = noIn;
            CGXDILAdvance(p);
            CGXDILSetItems(array, &list);
            return array;
        }
        if (token->op == CGXDILOpLBrace) {
            CGXDILAdvance(p);
            CGXDILNode *object = CGXDILNewNode(p, CGXDILNodeObject, token->pos);
            CGXDIL_TRY(object);
            CGXDILList list = { 0 };
            BOOL noIn = p->noIn;
            p->noIn = NO;
            while (!CGXDILIsOp(p, CGXDILOpRBrace)) {
                unsigned int pos = CGXDILPeek(p)->pos;
                if (CGXDILAccept(p, CGXDILOpEllipsis)) {
                    CGXDILNode *spread = CGXDILNewNode(p, CGXDILNodeSpread, pos);
                    CGXDIL_TRY(spread);
                    spread->a = CGXDILParseAssign(p);
                    CGXDIL_TRY(spread->a);
                    if (!CGXDILListAdd(p, &list, spread)) return NULL;
                } else {
                    CGXDILToken *keyToken = CGXDILPeek(p);
                    BOOL computed = NO, plainName = NO;
                    CGXDILNode *key = CGXDILParsePropertyKey(p, &computed, &plainName);
                    CGXDIL_TRY(key);
                    CGXDILNode *property = CGXDILNewNode(p, CGXDILNodeProperty, pos);
                    CGXDIL_TRY(property);
                    property->a = key;
                    if (computed) property->flags |= CGXDILFlagComputed;
                    if (CGXDILAccept(p, CGXDILOpColon)) {
                        property->b = CGXDILParseAssign(p);
                        CGXDIL_TRY(property->b);
                    } else if (CGXDILIsOp(p, CGXDILOpLParen)) {
                        property->b = CGXDILParseFunctionRest(p, pos, computed ? nil : key->value, YES);
                        CGXDIL_TRY(property->b);
                        property->flags |= CGXDILFlagMethod;
                    } else {
                        if (!plainName) return CGXDILFail(p, @"Expected :");
                        CGXDILNode *name = CGXDILNewNode(p, CGXDILNodeIdentifier, pos);
                        CGXDIL_TRY(name);
                        name->value = keyToken->value;
                        property->b = name;
                        if (CGXDILAccept(p, CGXDILOpAssign)) {
                            CGXDILNode *withDefault = CGXDILNewNode(p, CGXDILNodeDefault, pos);
                            CGXDIL_TRY(withDefault);
                            withDefault->a = name;
                            withDefault->b = CGXDILParseAssign(p);
                            CGXDIL_TRY(withDefault->b);
                            property->b = withDefault;
                            property->flags |= CGXDILFlagShorthandDefault;
                        }
                    }
                    if (!CGXDILListAdd(p, &list, property)) return NULL;
                }
                if (!CGXDILIsOp(p, CGXDILOpRBrace) && !CGXDILExpect(p, CGXDILOpComma, @",")) return NULL;
            }
            p->noIn = noIn;
            CGXDILAdvance(p);
            CGXDILSetItems(object, &list);
            return object;
        }
        break;
    default:
        break;
    }
    if (token->type == CGXDILTokenEnd) return CGXDILFail(p, @"Unexpected end of script");
    return CGXDILFail(p, @"Unexpected token");
}

static CGXDILNode *CGXDILParsePostfixChain(CGXDILParser *p, BOOL allowCalls)
{
    if (!CGXDILStackOK(p)) return NULL;
    CGXDILNode *node;
    CGXDILToken *start = CGXDILPeek(p);
    if (start->type == CGXDILTokenName && start->op == CGXDILKeyNew) {
        CGXDILAdvance(p);
        node = CGXDILNewNode(p, CGXDILNodeNew, start->pos);
        CGXDIL_TRY(node);
        node->a = CGXDILParsePostfixChain(p, NO);
        CGXDIL_TRY(node->a);
        if (CGXDILIsOp(p, CGXDILOpLParen)) CGXDIL_TRY(CGXDILParseArguments(p, node));
    } else {
        node = CGXDILParsePrimary(p);
        CGXDIL_TRY(node);
    }
    BOOL optionalChain = NO;
    while (YES) {
        CGXDILToken *token = CGXDILPeek(p);
        if (token->type == CGXDILTokenTemplate && (token->part == CGXDILTemplateFull || token->part == CGXDILTemplateHead))
            return CGXDILFail(p, @"Tagged templates are not supported");
        if (token->type != CGXDILTokenPunct) break;
        if (token->op == CGXDILOpDot || token->op == CGXDILOpOptional) {
            BOOL optional = token->op == CGXDILOpOptional;
            if (optional && !allowCalls) return CGXDILFail(p, @"Optional chain in new");
            CGXDILAdvance(p);
            if (optional && CGXDILIsOp(p, CGXDILOpLParen)) {
                optionalChain = YES;
                CGXDILNode *call = CGXDILNewNode(p, CGXDILNodeCall, token->pos);
                CGXDIL_TRY(call);
                call->a = node;
                call->flags |= CGXDILFlagOptional;
                node = CGXDILParseArguments(p, call);
                CGXDIL_TRY(node);
                continue;
            }
            if (optional && CGXDILIsOp(p, CGXDILOpLBracket)) {
                optionalChain = YES;
                CGXDILAdvance(p);
                CGXDILNode *index = CGXDILNewNode(p, CGXDILNodeIndex, token->pos);
                CGXDIL_TRY(index);
                index->a = node;
                index->flags |= CGXDILFlagOptional;
                index->b = CGXDILParseExpression(p);
                CGXDIL_TRY(index->b);
                if (!CGXDILExpect(p, CGXDILOpRBracket, @"]")) return NULL;
                node = index;
                continue;
            }
            CGXDILToken *name = CGXDILPeek(p);
            if (name->type != CGXDILTokenName) return CGXDILFail(p, @"Expected a property name");
            CGXDILAdvance(p);
            CGXDILNode *member = CGXDILNewNode(p, CGXDILNodeMember, token->pos);
            CGXDIL_TRY(member);
            member->a = node;
            member->value = name->value;
            if (optional) {
                member->flags |= CGXDILFlagOptional;
                optionalChain = YES;
            }
            node = member;
            continue;
        }
        if (token->op == CGXDILOpLBracket) {
            CGXDILAdvance(p);
            CGXDILNode *index = CGXDILNewNode(p, CGXDILNodeIndex, token->pos);
            CGXDIL_TRY(index);
            index->a = node;
            BOOL noIn = p->noIn;
            p->noIn = NO;
            index->b = CGXDILParseExpression(p);
            p->noIn = noIn;
            CGXDIL_TRY(index->b);
            if (!CGXDILExpect(p, CGXDILOpRBracket, @"]")) return NULL;
            node = index;
            continue;
        }
        if (token->op == CGXDILOpLParen && allowCalls) {
            CGXDILNode *call = CGXDILNewNode(p, CGXDILNodeCall, token->pos);
            CGXDIL_TRY(call);
            call->a = node;
            node = CGXDILParseArguments(p, call);
            CGXDIL_TRY(node);
            continue;
        }
        break;
    }
    if (optionalChain) {
        CGXDILNode *chain = CGXDILNewNode(p, CGXDILNodeChain, node->pos);
        CGXDIL_TRY(chain);
        chain->a = node;
        node = chain;
    }
    return node;
}

static BOOL CGXDILIsSimpleTarget(CGXDILNode *node)
{
    return node->kind == CGXDILNodeIdentifier || node->kind == CGXDILNodeMember || node->kind == CGXDILNodeIndex;
}

static CGXDILNode *CGXDILParseUnary(CGXDILParser *p)
{
    if (!CGXDILStackOK(p)) return NULL;
    CGXDILToken *token = CGXDILPeek(p);
    int op = 0;
    if (token->type == CGXDILTokenPunct) {
        switch (token->op) {
        case CGXDILOpNot: case CGXDILOpMinus: case CGXDILOpPlus: case CGXDILOpBitNot:
            op = token->op;
            break;
        case CGXDILOpIncrement: case CGXDILOpDecrement: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeUpdate, token->pos);
            CGXDIL_TRY(node);
            node->op = token->op;
            node->flags |= CGXDILFlagPrefix;
            node->a = CGXDILParseUnary(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILIsSimpleTarget(node->a)) return CGXDILFail(p, @"Invalid update target");
            return node;
        }
        default:
            break;
        }
    } else if (token->type == CGXDILTokenName) {
        if (token->op == CGXDILKeyTypeof) op = CGXDILOpTypeof;
        else if (token->op == CGXDILKeyVoid) op = CGXDILOpVoid;
        else if (token->op == CGXDILKeyDelete) op = CGXDILOpDelete;
        else if (token->op == CGXDILKeyAwait) return CGXDILFail(p, @"await is not supported");
    }
    if (op) {
        CGXDILAdvance(p);
        CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeUnary, token->pos);
        CGXDIL_TRY(node);
        node->op = (unsigned short)op;
        node->a = CGXDILParseUnary(p);
        CGXDIL_TRY(node->a);
        return node;
    }
    CGXDILNode *node = CGXDILParsePostfixChain(p, YES);
    CGXDIL_TRY(node);
    CGXDILToken *next = CGXDILPeek(p);
    if (next->type == CGXDILTokenPunct && (next->op == CGXDILOpIncrement || next->op == CGXDILOpDecrement) && !next->newline) {
        if (!CGXDILIsSimpleTarget(node)) return CGXDILFail(p, @"Invalid update target");
        CGXDILAdvance(p);
        CGXDILNode *update = CGXDILNewNode(p, CGXDILNodeUpdate, next->pos);
        CGXDIL_TRY(update);
        update->op = next->op;
        update->a = node;
        return update;
    }
    return node;
}

static int CGXDILBinaryPrecedence(CGXDILParser *p, CGXDILToken *token, int *op)
{
    if (token->type == CGXDILTokenName) {
        if (token->op == CGXDILKeyIn && !p->noIn) { *op = CGXDILOpIn; return 8; }
        if (token->op == CGXDILKeyInstanceof) { *op = CGXDILOpInstanceof; return 8; }
        return 0;
    }
    if (token->type != CGXDILTokenPunct) return 0;
    *op = token->op;
    switch (token->op) {
    case CGXDILOpNullish: return 1;
    case CGXDILOpOr: return 2;
    case CGXDILOpAnd: return 3;
    case CGXDILOpBitOr: return 4;
    case CGXDILOpBitXor: return 5;
    case CGXDILOpBitAnd: return 6;
    case CGXDILOpEqual: case CGXDILOpNotEqual: case CGXDILOpStrictEqual: case CGXDILOpStrictNotEqual: return 7;
    case CGXDILOpLess: case CGXDILOpGreater: case CGXDILOpLessEqual: case CGXDILOpGreaterEqual: return 8;
    case CGXDILOpShiftLeft: case CGXDILOpShiftRight: case CGXDILOpShiftRightUnsigned: return 9;
    case CGXDILOpPlus: case CGXDILOpMinus: return 10;
    case CGXDILOpStar: case CGXDILOpSlash: case CGXDILOpPercent: return 11;
    case CGXDILOpPower: return 12;
    default: return 0;
    }
}

static CGXDILNode *CGXDILParseBinary(CGXDILParser *p, int minimum)
{
    if (!CGXDILStackOK(p)) return NULL;
    CGXDILNode *left = CGXDILParseUnary(p);
    CGXDIL_TRY(left);
    while (YES) {
        CGXDILToken *token = CGXDILPeek(p);
        int op = 0;
        int precedence = CGXDILBinaryPrecedence(p, token, &op);
        if (!precedence || precedence < minimum) break;
        CGXDILAdvance(p);
        // ** is right-associative
        CGXDILNode *right = CGXDILParseBinary(p, op == CGXDILOpPower ? precedence : precedence + 1);
        CGXDIL_TRY(right);
        BOOL logical = op == CGXDILOpAnd || op == CGXDILOpOr || op == CGXDILOpNullish;
        CGXDILNode *node = CGXDILNewNode(p, logical ? CGXDILNodeLogical : CGXDILNodeBinary, token->pos);
        CGXDIL_TRY(node);
        node->op = (unsigned short)op;
        node->a = left;
        node->b = right;
        left = node;
    }
    return left;
}

static CGXDILNode *CGXDILParseConditional(CGXDILParser *p)
{
    CGXDILNode *test = CGXDILParseBinary(p, 1);
    CGXDIL_TRY(test);
    CGXDILToken *token = CGXDILPeek(p);
    if (!(token->type == CGXDILTokenPunct && token->op == CGXDILOpQuestion)) return test;
    CGXDILAdvance(p);
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeConditional, token->pos);
    CGXDIL_TRY(node);
    node->a = test;
    BOOL noIn = p->noIn;
    p->noIn = NO;
    node->b = CGXDILParseAssign(p);
    p->noIn = noIn;
    CGXDIL_TRY(node->b);
    if (!CGXDILExpect(p, CGXDILOpColon, @":")) return NULL;
    node->c = CGXDILParseAssign(p);
    CGXDIL_TRY(node->c);
    return node;
}

static BOOL CGXDILIsAssignOp(int op)
{
    switch (op) {
    case CGXDILOpAssign: case CGXDILOpPlusAssign: case CGXDILOpMinusAssign: case CGXDILOpStarAssign:
    case CGXDILOpSlashAssign: case CGXDILOpPercentAssign: case CGXDILOpPowerAssign: case CGXDILOpShiftLeftAssign:
    case CGXDILOpShiftRightAssign: case CGXDILOpShiftRightUnsignedAssign: case CGXDILOpBitAndAssign:
    case CGXDILOpBitOrAssign: case CGXDILOpBitXorAssign: case CGXDILOpAndAssign: case CGXDILOpOrAssign:
    case CGXDILOpNullishAssign:
        return YES;
    default:
        return NO;
    }
}

static CGXDILNode *CGXDILParseAssign(CGXDILParser *p)
{
    if (!CGXDILStackOK(p)) return NULL;
    if (CGXDILIsKey(p, CGXDILKeyAsync) && CGXDILPeekAt(p, 1)->type != CGXDILTokenPunct)
        return CGXDILFail(p, @"async functions are not supported");
    if (CGXDILIsKey(p, CGXDILKeyYield)) return CGXDILFail(p, @"yield is not supported");
    if (CGXDILAtArrow(p)) return CGXDILParseArrow(p);
    CGXDILNode *left = CGXDILParseConditional(p);
    CGXDIL_TRY(left);
    CGXDILToken *token = CGXDILPeek(p);
    if (token->type != CGXDILTokenPunct || !CGXDILIsAssignOp(token->op)) return left;
    CGXDILAdvance(p);
    if (token->op == CGXDILOpAssign) {
        if (left->kind == CGXDILNodeArray || left->kind == CGXDILNodeObject) left = CGXDILToPattern(p, left);
        CGXDIL_TRY(left);
        if (!CGXDILIsSimpleTarget(left) && left->kind != CGXDILNodeArrayPattern && left->kind != CGXDILNodeObjectPattern)
            return CGXDILFail(p, @"Invalid assignment target");
    } else if (!CGXDILIsSimpleTarget(left)) {
        return CGXDILFail(p, @"Invalid assignment target");
    }
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeAssign, token->pos);
    CGXDIL_TRY(node);
    node->op = token->op;
    node->a = left;
    node->b = CGXDILParseAssign(p);
    CGXDIL_TRY(node->b);
    return node;
}

static CGXDILNode *CGXDILParseExpression(CGXDILParser *p)
{
    CGXDILNode *first = CGXDILParseAssign(p);
    CGXDIL_TRY(first);
    if (!CGXDILIsOp(p, CGXDILOpComma)) return first;
    CGXDILNode *sequence = CGXDILNewNode(p, CGXDILNodeSequence, first->pos);
    CGXDIL_TRY(sequence);
    CGXDILList list = { 0 };
    if (!CGXDILListAdd(p, &list, first)) return NULL;
    while (CGXDILAccept(p, CGXDILOpComma)) {
        CGXDILNode *next = CGXDILParseAssign(p);
        CGXDIL_TRY(next);
        if (!CGXDILListAdd(p, &list, next)) return NULL;
    }
    CGXDILSetItems(sequence, &list);
    return sequence;
}

// var/let/const declarators; the keyword is already consumed.
static CGXDILNode *CGXDILParseDeclarations(CGXDILParser *p, int kind, unsigned int pos, BOOL inFor)
{
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeVar, pos);
    CGXDIL_TRY(node);
    node->op = (unsigned short)kind;
    CGXDILList list = { 0 };
    do {
        CGXDILNode *declarator = CGXDILNewNode(p, CGXDILNodeDeclarator, CGXDILPeek(p)->pos);
        CGXDIL_TRY(declarator);
        declarator->a = CGXDILParseBindingTarget(p);
        CGXDIL_TRY(declarator->a);
        if (inFor && list.count == 0 && (CGXDILIsContextual(p, @"of") || CGXDILIsKey(p, CGXDILKeyIn))) {
            if (!CGXDILListAdd(p, &list, declarator)) return NULL;
            break;
        }
        if (CGXDILAccept(p, CGXDILOpAssign)) {
            declarator->b = CGXDILParseAssign(p);
            CGXDIL_TRY(declarator->b);
        } else if (kind == CGXDILOpConst || declarator->a->kind != CGXDILNodeIdentifier) {
            return CGXDILFail(p, @"Missing initializer");
        }
        if (!CGXDILListAdd(p, &list, declarator)) return NULL;
    } while (CGXDILAccept(p, CGXDILOpComma));
    CGXDILSetItems(node, &list);
    return node;
}

static CGXDILNode *CGXDILParseFor(CGXDILParser *p, unsigned int pos)
{
    if (CGXDILIsKey(p, CGXDILKeyAwait)) return CGXDILFail(p, @"for await is not supported");
    if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
    CGXDILNode *init = NULL;
    BOOL noIn = p->noIn;
    p->noIn = YES;
    if (CGXDILIsKey(p, CGXDILKeyVar) || CGXDILIsKey(p, CGXDILKeyLet) || CGXDILIsKey(p, CGXDILKeyConst)) {
        CGXDILToken *keyword = CGXDILPeek(p);
        int kind = keyword->op == CGXDILKeyVar ? CGXDILOpVar : keyword->op == CGXDILKeyLet ? CGXDILOpLet : CGXDILOpConst;
        CGXDILAdvance(p);
        init = CGXDILParseDeclarations(p, kind, keyword->pos, YES);
    } else if (!CGXDILIsOp(p, CGXDILOpSemicolon)) {
        init = CGXDILParseExpression(p);
    }
    p->noIn = noIn;
    if (p->error) return NULL;
    BOOL isOf = CGXDILIsContextual(p, @"of"), isIn = CGXDILIsKey(p, CGXDILKeyIn);
    if (init && (isOf || isIn)) {
        CGXDILAdvance(p);
        CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeForOf, pos);
        CGXDIL_TRY(node);
        node->op = isOf ? CGXDILOpOf : CGXDILOpIn;
        if (init->kind == CGXDILNodeVar) {
            if (init->count != 1 || init->items[0]->b) return CGXDILFail(p, @"Invalid for-of declaration");
            node->a = init;
        } else {
            node->a = CGXDILToPattern(p, init);
            CGXDIL_TRY(node->a);
        }
        node->b = isOf ? CGXDILParseAssign(p) : CGXDILParseExpression(p);
        CGXDIL_TRY(node->b);
        if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
        node->d = CGXDILParseStatement(p);
        CGXDIL_TRY(node->d);
        return node;
    }
    if (init && init->kind == CGXDILNodeVar) {
        for (unsigned int i = 0; i < init->count; i++)
            if (!init->items[i]->b && (init->op == CGXDILOpConst || init->items[i]->a->kind != CGXDILNodeIdentifier))
                return CGXDILFail(p, @"Missing initializer");
    }
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeFor, pos);
    CGXDIL_TRY(node);
    if (init && init->kind != CGXDILNodeVar) {
        CGXDILNode *statement = CGXDILNewNode(p, CGXDILNodeExpression, init->pos);
        CGXDIL_TRY(statement);
        statement->a = init;
        init = statement;
    }
    node->a = init;
    if (!CGXDILExpect(p, CGXDILOpSemicolon, @";")) return NULL;
    if (!CGXDILIsOp(p, CGXDILOpSemicolon)) {
        node->b = CGXDILParseExpression(p);
        CGXDIL_TRY(node->b);
    }
    if (!CGXDILExpect(p, CGXDILOpSemicolon, @";")) return NULL;
    if (!CGXDILIsOp(p, CGXDILOpRParen)) {
        node->c = CGXDILParseExpression(p);
        CGXDIL_TRY(node->c);
    }
    if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
    node->d = CGXDILParseStatement(p);
    CGXDIL_TRY(node->d);
    return node;
}

static CGXDILNode *CGXDILParseStatement(CGXDILParser *p)
{
    if (!CGXDILStackOK(p)) return NULL;
    CGXDILToken *token = CGXDILPeek(p);
    unsigned int pos = token->pos;
    if (token->type == CGXDILTokenPunct) {
        if (token->op == CGXDILOpLBrace) return CGXDILParseBlockBody(p, pos, NO);
        if (token->op == CGXDILOpSemicolon) {
            CGXDILAdvance(p);
            return CGXDILNewNode(p, CGXDILNodeEmpty, pos);
        }
    }
    if (token->type == CGXDILTokenName) {
        switch (token->op) {
        case CGXDILKeyVar: case CGXDILKeyLet: case CGXDILKeyConst: {
            // `let` followed by something that cannot start a binding is a name.
            if (token->op == CGXDILKeyLet) {
                CGXDILToken *next = CGXDILPeekAt(p, 1);
                BOOL binding = CGXDILIsBindingName(next) || (next->type == CGXDILTokenPunct && (next->op == CGXDILOpLBracket || next->op == CGXDILOpLBrace));
                if (!binding) break;
            }
            int kind = token->op == CGXDILKeyVar ? CGXDILOpVar : token->op == CGXDILKeyLet ? CGXDILOpLet : CGXDILOpConst;
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILParseDeclarations(p, kind, pos, NO);
            CGXDIL_TRY(node);
            if (!CGXDILConsumeSemicolon(p)) return NULL;
            return node;
        }
        case CGXDILKeyFunction: {
            CGXDILAdvance(p);
            if (!CGXDILIsBindingName(CGXDILPeek(p))) return CGXDILFail(p, @"Expected a function name");
            NSString *name = CGXDILPeek(p)->value;
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeFunctionDecl, pos);
            CGXDIL_TRY(node);
            node->a = CGXDILParseFunctionRest(p, pos, name, NO);
            CGXDIL_TRY(node->a);
            return node;
        }
        case CGXDILKeyReturn: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeReturn, pos);
            CGXDIL_TRY(node);
            CGXDILToken *next = CGXDILPeek(p);
            BOOL ends = next->type == CGXDILTokenEnd || next->newline
                || (next->type == CGXDILTokenPunct && (next->op == CGXDILOpSemicolon || next->op == CGXDILOpRBrace));
            if (!ends) {
                node->a = CGXDILParseExpression(p);
                CGXDIL_TRY(node->a);
            }
            if (!CGXDILConsumeSemicolon(p)) return NULL;
            return node;
        }
        case CGXDILKeyIf: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeIf, pos);
            CGXDIL_TRY(node);
            if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
            node->a = CGXDILParseExpression(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
            node->b = CGXDILParseStatement(p);
            CGXDIL_TRY(node->b);
            if (CGXDILIsKey(p, CGXDILKeyElse)) {
                CGXDILAdvance(p);
                node->c = CGXDILParseStatement(p);
                CGXDIL_TRY(node->c);
            }
            return node;
        }
        case CGXDILKeyFor:
            CGXDILAdvance(p);
            return CGXDILParseFor(p, pos);
        case CGXDILKeyWhile: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeWhile, pos);
            CGXDIL_TRY(node);
            if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
            node->a = CGXDILParseExpression(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
            node->d = CGXDILParseStatement(p);
            CGXDIL_TRY(node->d);
            return node;
        }
        case CGXDILKeyDo: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeDoWhile, pos);
            CGXDIL_TRY(node);
            node->d = CGXDILParseStatement(p);
            CGXDIL_TRY(node->d);
            if (!CGXDILIsKey(p, CGXDILKeyWhile)) return CGXDILFail(p, @"Expected while");
            CGXDILAdvance(p);
            if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
            node->a = CGXDILParseExpression(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
            CGXDILAccept(p, CGXDILOpSemicolon);
            return node;
        }
        case CGXDILKeyBreak:
        case CGXDILKeyContinue: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, token->op == CGXDILKeyBreak ? CGXDILNodeBreak : CGXDILNodeContinue, pos);
            CGXDIL_TRY(node);
            if (CGXDILPeek(p)->type == CGXDILTokenName && !CGXDILPeek(p)->newline) return CGXDILFail(p, @"Labels are not supported");
            if (!CGXDILConsumeSemicolon(p)) return NULL;
            return node;
        }
        case CGXDILKeyThrow: {
            CGXDILAdvance(p);
            if (CGXDILPeek(p)->newline) return CGXDILFail(p, @"Line break after throw");
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeThrow, pos);
            CGXDIL_TRY(node);
            node->a = CGXDILParseExpression(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILConsumeSemicolon(p)) return NULL;
            return node;
        }
        case CGXDILKeyTry: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeTry, pos);
            CGXDIL_TRY(node);
            node->a = CGXDILParseBlockBody(p, CGXDILPeek(p)->pos, NO);
            CGXDIL_TRY(node->a);
            if (CGXDILIsKey(p, CGXDILKeyCatch)) {
                CGXDILAdvance(p);
                if (CGXDILAccept(p, CGXDILOpLParen)) {
                    node->b = CGXDILParseBindingTarget(p);
                    CGXDIL_TRY(node->b);
                    if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
                }
                node->c = CGXDILParseBlockBody(p, CGXDILPeek(p)->pos, NO);
                CGXDIL_TRY(node->c);
            }
            if (CGXDILIsKey(p, CGXDILKeyFinally)) {
                CGXDILAdvance(p);
                node->d = CGXDILParseBlockBody(p, CGXDILPeek(p)->pos, NO);
                CGXDIL_TRY(node->d);
            }
            if (!node->c && !node->d) return CGXDILFail(p, @"Expected catch or finally");
            return node;
        }
        case CGXDILKeySwitch: {
            CGXDILAdvance(p);
            CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeSwitch, pos);
            CGXDIL_TRY(node);
            if (!CGXDILExpect(p, CGXDILOpLParen, @"(")) return NULL;
            node->a = CGXDILParseExpression(p);
            CGXDIL_TRY(node->a);
            if (!CGXDILExpect(p, CGXDILOpRParen, @")")) return NULL;
            if (!CGXDILExpect(p, CGXDILOpLBrace, @"{")) return NULL;
            CGXDILList cases = { 0 };
            BOOL seenDefault = NO;
            while (!CGXDILAccept(p, CGXDILOpRBrace)) {
                CGXDILNode *clause = CGXDILNewNode(p, CGXDILNodeCase, CGXDILPeek(p)->pos);
                CGXDIL_TRY(clause);
                if (CGXDILIsKey(p, CGXDILKeyCase)) {
                    CGXDILAdvance(p);
                    clause->a = CGXDILParseExpression(p);
                    CGXDIL_TRY(clause->a);
                } else if (CGXDILIsKey(p, CGXDILKeyDefault) && !seenDefault) {
                    CGXDILAdvance(p);
                    seenDefault = YES;
                } else {
                    return CGXDILFail(p, @"Expected case");
                }
                if (!CGXDILExpect(p, CGXDILOpColon, @":")) return NULL;
                CGXDILList statements = { 0 };
                while (!CGXDILIsKey(p, CGXDILKeyCase) && !CGXDILIsKey(p, CGXDILKeyDefault) && !CGXDILIsOp(p, CGXDILOpRBrace)) {
                    if (CGXDILPeek(p)->type == CGXDILTokenEnd) return CGXDILFail(p, @"Expected }");
                    CGXDILNode *statement = CGXDILParseStatement(p);
                    CGXDIL_TRY(statement);
                    if (!CGXDILListAdd(p, &statements, statement)) return NULL;
                }
                CGXDILSetItems(clause, &statements);
                if (!CGXDILListAdd(p, &cases, clause)) return NULL;
            }
            CGXDILSetItems(node, &cases);
            return node;
        }
        case CGXDILKeyClass: case CGXDILKeyImport: case CGXDILKeyExport: case CGXDILKeyWith:
        case CGXDILKeyEnum: case CGXDILKeyYield: case CGXDILKeyAwait:
            return CGXDILFail(p, [NSString stringWithFormat:@"%@ is not supported", token->value]);
        case CGXDILKeyDebugger:
            CGXDILAdvance(p);
            CGXDILConsumeSemicolon(p);
            return CGXDILNewNode(p, CGXDILNodeEmpty, pos);
        default:
            break;
        }
        CGXDILToken *next = CGXDILPeekAt(p, 1);
        if (CGXDILIsBindingName(token) && next->type == CGXDILTokenPunct && next->op == CGXDILOpColon)
            return CGXDILFail(p, @"Labels are not supported");
    }
    CGXDILNode *node = CGXDILNewNode(p, CGXDILNodeExpression, pos);
    CGXDIL_TRY(node);
    node->a = CGXDILParseExpression(p);
    CGXDIL_TRY(node->a);
    if (!CGXDILConsumeSemicolon(p)) return NULL;
    return node;
}

@implementation CGXDILProgram {
    CGXDILArena _arena;
    NSMutableArray *_objects;
    NSString *_source;
    CGXDILNode *_root;
}

@synthesize root = _root;

+ (CGXDILProgram *)programWithSource:(NSString *)source error:(NSString **)error
{
    if (error) *error = nil;
    if (![source isKindOfClass:[NSString class]]) {
        if (error) *error = @"No script";
        return nil;
    }
    if ([source length] > CGXDILMaxSourceLength) {
        if (error) *error = @"Script is too long";
        return nil;
    }
    CGXDILProgram *program = [[[CGXDILProgram alloc] init] autorelease];
    program->_source = [source copy];
    program->_objects = [[NSMutableArray alloc] init];
    NSUInteger length = [source length];
    unichar *chars = malloc((length + 1) * sizeof(unichar));
    if (!chars) {
        if (error) *error = @"Out of memory";
        return nil;
    }
    [source getCharacters:chars range:NSMakeRange(0, length)];
    CGXDILLexer lexer;
    memset(&lexer, 0, sizeof(lexer));
    lexer.chars = chars;
    lexer.length = length;
    lexer.objects = program->_objects;
    lexer.names = [NSMutableDictionary dictionary];
    BOOL lexed = CGXDILLex(&lexer);
    free(chars);
    free(lexer.braces);
    if (!lexed) {
        if (error) *error = [[lexer.error retain] autorelease];
        [lexer.error release];
        free(lexer.tokens);
        return nil;
    }
    // Interned names are referenced from tokens and nodes.
    [program->_objects addObjectsFromArray:[lexer.names allValues]];
    CGXDILParser parser;
    memset(&parser, 0, sizeof(parser));
    parser.tokens = lexer.tokens;
    parser.count = lexer.count;
    parser.arena = &program->_arena;
    parser.objects = program->_objects;
    parser.stackFloor = CGXDILStackFloor();
    CGXDILNode *root = CGXDILNewNode(&parser, CGXDILNodeProgram, 0);
    CGXDILList list = { 0 };
    while (root && CGXDILPeek(&parser)->type != CGXDILTokenEnd) {
        CGXDILNode *statement = CGXDILParseStatement(&parser);
        if (!statement || !CGXDILListAdd(&parser, &list, statement)) {
            root = NULL;
            break;
        }
    }
    free(lexer.tokens);
    if (!root) {
        if (error) *error = [[parser.error ?: @"Syntax error" retain] autorelease];
        [parser.error release];
        return nil;
    }
    CGXDILSetItems(root, &list);
    program->_root = root;
    return program;
}

- (void)dealloc
{
    CGXDILArenaFree(&_arena);
    [_objects release];
    [_source release];
    [super dealloc];
}

- (NSString *)locationOf:(unsigned int)position
{
    NSUInteger line = 1, column = 1, length = [_source length];
    for (NSUInteger i = 0; i < position && i < length; i++) {
        if ([_source characterAtIndex:i] == '\n') { line++; column = 1; }
        else column++;
    }
    return [NSString stringWithFormat:@"%lu:%lu", (unsigned long)line, (unsigned long)column];
}

@end
