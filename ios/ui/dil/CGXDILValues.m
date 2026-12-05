#import "CGXDILValues.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <xlocale.h>

@interface CGXDILUndefined : NSObject
@end

@implementation CGXDILUndefined
- (NSString *)description { return @"undefined"; }
@end

id CGXDILUndefinedValue(void)
{
    static id undefinedValue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ undefinedValue = [[CGXDILUndefined alloc] init]; });
    return undefinedValue;
}

id CGXDILBool(BOOL value)
{
    return value ? (id)kCFBooleanTrue : (id)kCFBooleanFalse;
}

BOOL CGXDILIsBool(id value)
{
    return value == (id)kCFBooleanTrue || value == (id)kCFBooleanFalse;
}

BOOL CGXDILIsNumber(id value)
{
    return [value isKindOfClass:[NSNumber class]] && !CGXDILIsBool(value);
}

enum { CGXDILNumberCacheLow = -16, CGXDILNumberCacheHigh = 1024 };

id CGXDILNumber(double value)
{
    static NSNumber *cache[CGXDILNumberCacheHigh - CGXDILNumberCacheLow + 1];
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (int i = CGXDILNumberCacheLow; i <= CGXDILNumberCacheHigh; i++)
            cache[i - CGXDILNumberCacheLow] = [[NSNumber alloc] initWithDouble:i];
    });
    if (value >= CGXDILNumberCacheLow && value <= CGXDILNumberCacheHigh && value == floor(value)
        && !(value == 0 && signbit(value)))
        return cache[(int)value - CGXDILNumberCacheLow];
    return [NSNumber numberWithDouble:value];
}

BOOL CGXDILIsCallable(id value)
{
    if ([value isKindOfClass:[CGXDILFunction class]]) return YES;
    return [value isKindOfClass:[CGXDILNative class]] && ((CGXDILNative *)value)->_code > 0;
}

@implementation CGXDILObject

- (id)init
{
    if ((self = [super init])) {
        _keys = [[NSMutableArray alloc] init];
        _values = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc
{
    [_keys release];
    [_values release];
    [super dealloc];
}

- (id)valueForName:(NSString *)name
{
    return [_values objectForKey:name];
}

// Value of an array-index key ("0", "17"), or -1.
static long long CGXDILIndexKeyValue(NSString *name)
{
    NSUInteger length = [name length];
    if (!length || length > 10) return -1;
    long long value = 0;
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [name characterAtIndex:i];
        if (c < '0' || c > '9' || (i == 0 && c == '0' && length > 1)) return -1;
        value = value * 10 + (c - '0');
    }
    return value < 4294967295LL ? value : -1;
}

- (void)setValue:(id)value forName:(NSString *)name
{
    if (![_values objectForKey:name]) {
        long long index = CGXDILIndexKeyValue(name);
        if (index < 0) {
            [_keys addObject:name];
        } else {
            // JS lists integer-like keys first, in ascending order.
            NSUInteger low = 0, high = _indexKeys;
            if (high && CGXDILIndexKeyValue([_keys objectAtIndex:high - 1]) < index) low = high;
            while (low < high) {
                NSUInteger middle = (low + high) / 2;
                if (CGXDILIndexKeyValue([_keys objectAtIndex:middle]) < index) low = middle + 1;
                else high = middle;
            }
            [_keys insertObject:name atIndex:low];
            _indexKeys++;
        }
    }
    [_values setObject:value forKey:name];
}

- (void)removeName:(NSString *)name
{
    if (![_values objectForKey:name]) return;
    [_values removeObjectForKey:name];
    NSUInteger position = [_keys indexOfObject:name];
    if (position == NSNotFound) return;
    if (position < _indexKeys) _indexKeys--;
    [_keys removeObjectAtIndex:position];
}

- (NSUInteger)count
{
    return [_keys count];
}

- (NSString *)description { return @"[object Object]"; }

@end

@implementation CGXDILEnv

- (id)initWithParent:(CGXDILEnv *)parent functionScope:(BOOL)functionScope
{
    if ((self = [super init])) {
        _parent = [parent retain];
        _vars = [[NSMutableDictionary alloc] init];
        _functionScope = functionScope;
    }
    return self;
}

- (void)clear
{
    NSMutableDictionary *vars = _vars;
    _vars = [[NSMutableDictionary alloc] init];
    [vars release];
    [_constants release];
    _constants = nil;
}

- (void)dealloc
{
    [_parent release];
    [_vars release];
    [_constants release];
    [super dealloc];
}

@end

@implementation CGXDILFunction

- (void)dealloc
{
    [_closure release];
    [_thisValue release];
    [super dealloc];
}

- (NSString *)description { return @"function"; }

@end

@implementation CGXDILNative

- (void)dealloc
{
    [_name release];
    [_receiver release];
    [_data release];
    [super dealloc];
}

- (NSString *)description { return [NSString stringWithFormat:@"native %@", _name]; }

@end

@implementation CGXDILElement

- (void)dealloc
{
    [_type release];
    [_props release];
    [_children release];
    [super dealloc];
}

@end

#pragma mark - Number formatting

// Shortest digits that read back as v (v > 0, finite). Returns the digit
// count; *point is the position of the decimal point relative to the first
// digit (value = 0.d1d2d3... * 10^point).
static int CGXDILShortestDigits(double v, char digits[24], int *point)
{
    char buffer[40];
    for (int precision = 1; precision <= 17; precision++) {
        snprintf_l(buffer, sizeof(buffer), NULL, "%.*e", precision - 1, v);
        if (strtod_l(buffer, NULL, NULL) == v) break;
    }
    int count = 0;
    const char *p = buffer;
    while (*p && *p != 'e') {
        if (*p >= '0' && *p <= '9' && count < 23) digits[count++] = *p;
        p++;
    }
    int exponent = *p == 'e' ? atoi(p + 1) : 0;
    while (count > 1 && digits[count - 1] == '0') count--;
    digits[count] = 0;
    *point = exponent + 1;
    return count;
}

NSString *CGXDILNumberString(double v)
{
    if (isnan(v)) return @"NaN";
    if (v == 0) return @"0";
    if (isinf(v)) return v > 0 ? @"Infinity" : @"-Infinity";
    if (fabs(v) < 1e15 && v == floor(v)) return [NSString stringWithFormat:@"%lld", (long long)v];
    char digits[24];
    int n = 0;
    int k = CGXDILShortestDigits(fabs(v), digits, &n);
    char out[64];
    int o = 0;
    if (v < 0) out[o++] = '-';
    if (k <= n && n <= 21) {
        memcpy(out + o, digits, k); o += k;
        for (int i = 0; i < n - k; i++) out[o++] = '0';
    } else if (0 < n && n <= 21) {
        memcpy(out + o, digits, n); o += n;
        out[o++] = '.';
        memcpy(out + o, digits + n, k - n); o += k - n;
    } else if (-6 < n && n <= 0) {
        out[o++] = '0'; out[o++] = '.';
        for (int i = 0; i < -n; i++) out[o++] = '0';
        memcpy(out + o, digits, k); o += k;
    } else {
        out[o++] = digits[0];
        if (k > 1) {
            out[o++] = '.';
            memcpy(out + o, digits + 1, k - 1); o += k - 1;
        }
        o += snprintf(out + o, sizeof(out) - o, "e%c%d", n - 1 >= 0 ? '+' : '-', abs(n - 1));
    }
    out[o] = 0;
    return [NSString stringWithUTF8String:out];
}

NSString *CGXDILNumberRadixString(double v, int radix)
{
    if (radix == 10 || radix < 2 || radix > 36) return CGXDILNumberString(v);
    if (isnan(v)) return @"NaN";
    if (isinf(v)) return v > 0 ? @"Infinity" : @"-Infinity";
    static const char symbols[] = "0123456789abcdefghijklmnopqrstuvwxyz";
    BOOL negative = v < 0;
    double magnitude = fabs(v);
    double integer = floor(magnitude);
    double fraction = magnitude - integer;
    char buffer[1200];
    int length = 0;
    if (integer == 0) buffer[length++] = '0';
    while (integer >= 1 && length < 1100) {
        double digit = fmod(integer, radix);
        buffer[length++] = symbols[(int)digit];
        integer = floor(integer / radix);
    }
    if (negative) buffer[length++] = '-';
    for (int i = 0; i < length / 2; i++) {
        char t = buffer[i]; buffer[i] = buffer[length - 1 - i]; buffer[length - 1 - i] = t;
    }
    if (fraction > 0) {
        buffer[length++] = '.';
        for (int i = 0; i < 52 && fraction > 0; i++) {
            fraction *= radix;
            int digit = (int)floor(fraction);
            buffer[length++] = symbols[digit];
            fraction -= digit;
        }
    }
    buffer[length] = 0;
    return [NSString stringWithUTF8String:buffer];
}

// Adds one unit in the last place of a decimal digit string; returns YES when
// the carry ran past the first digit (the caller prepends "1").
static BOOL CGXDILIncrementDigits(char *digits, int count)
{
    for (int i = count - 1; i >= 0; i--) {
        if (digits[i] == '.') continue;
        if (digits[i] == '9') { digits[i] = '0'; continue; }
        digits[i]++;
        return NO;
    }
    return YES;
}

NSString *CGXDILNumberFixed(double v, int f)
{
    if (isnan(v)) return @"NaN";
    if (fabs(v) >= 1e21 || isinf(v)) return CGXDILNumberString(v);
    if (f < 0) f = 0;
    if (f > 100) f = 100;
    BOOL negative = v < 0;
    double x = fabs(v);
    char wide[512];
    snprintf_l(wide, sizeof(wide), NULL, "%.*f", f + 30, x);
    char *dot = strchr(wide, '.');
    int integerLength = dot ? (int)(dot - wide) : (int)strlen(wide);
    int keep = f ? integerLength + 1 + f : integerLength;
    char next = dot ? dot[1 + f] : '0';
    char out[520];
    int o = 0;
    if (negative) out[o++] = '-';
    char *digits = out + o;
    memcpy(digits, wide, keep);
    digits[keep] = 0;
    if (next >= '5' && CGXDILIncrementDigits(digits, keep)) {
        memmove(digits + 1, digits, keep + 1);
        digits[0] = '1';
    }
    return [NSString stringWithUTF8String:out];
}

NSString *CGXDILNumberPrecision(double v, int p)
{
    if (isnan(v) || isinf(v)) return CGXDILNumberString(v);
    if (p < 1) p = 1;
    if (p > 100) p = 100;
    BOOL negative = v < 0;
    double x = fabs(v);
    char digits[160];
    int e = 0;
    if (x == 0) {
        memset(digits, '0', p);
        digits[p] = 0;
    } else {
        char wide[200];
        snprintf_l(wide, sizeof(wide), NULL, "%.*e", p - 1 + 30, x);
        int count = 0;
        const char *s = wide;
        for (; *s && *s != 'e'; s++) if (*s >= '0' && *s <= '9') digits[count++] = *s;
        e = atoi(s + 1);
        char next = digits[p];
        digits[p] = 0;
        if (next >= '5' && CGXDILIncrementDigits(digits, p)) {
            memmove(digits + 1, digits, p);
            digits[0] = '1';
            digits[p] = 0;
            e++;
        }
    }
    NSMutableString *out = [NSMutableString string];
    if (negative) [out appendString:@"-"];
    if (e < -6 || e >= p) {
        [out appendFormat:@"%c", digits[0]];
        if (p > 1) [out appendFormat:@".%s", digits + 1];
        [out appendFormat:@"e%c%d", e >= 0 ? '+' : '-', abs(e)];
    } else if (e == p - 1) {
        [out appendFormat:@"%s", digits];
    } else if (e >= 0) {
        [out appendFormat:@"%.*s.%s", e + 1, digits, digits + e + 1];
    } else {
        [out appendString:@"0."];
        for (int i = 0; i < -(e + 1); i++) [out appendString:@"0"];
        [out appendFormat:@"%s", digits];
    }
    return out;
}

typedef struct {
    NSString *group;
    NSString *decimal;
    int minimumGrouping;  // a number is grouped only from this many integer digits
} CGXDILLocaleSymbols;

static CGXDILLocaleSymbols CGXDILSymbolsForLocale(NSString *locale)
{
    NSString *language = [[[locale lowercaseString] componentsSeparatedByCharactersInSet:
                            [NSCharacterSet characterSetWithCharactersInString:@"-_"]] objectAtIndex:0];
    NSString *nbsp = @" ";
    CGXDILLocaleSymbols symbols = { @",", @".", 4 };
    if ([@[@"ru", @"uk", @"kk", @"cs", @"sk", @"bg", @"sv", @"fi", @"nb", @"no", @"hu", @"lt", @"lv", @"et"] containsObject:language]) {
        symbols.group = nbsp; symbols.decimal = @",";
    } else if ([@[@"be", @"pl"] containsObject:language]) {
        symbols.group = nbsp; symbols.decimal = @","; symbols.minimumGrouping = 5;
    } else if ([language isEqualToString:@"pt"]) {
        BOOL portugal = [[locale lowercaseString] hasSuffix:@"pt"];
        symbols.group = portugal ? nbsp : @"."; symbols.decimal = @",";
        if (portugal) symbols.minimumGrouping = 5;
    } else if ([@[@"de", @"nl", @"tr", @"id", @"da", @"el", @"ro", @"hr", @"sl", @"sr"] containsObject:language]) {
        symbols.group = @"."; symbols.decimal = @",";
    } else if ([@[@"es", @"it"] containsObject:language]) {
        symbols.group = @"."; symbols.decimal = @","; symbols.minimumGrouping = 5;
    } else if ([language isEqualToString:@"fr"]) {
        symbols.group = @" "; symbols.decimal = @",";
    }
    return symbols;
}

NSString *CGXDILNumberLocale(double v, NSString *locale, int minimumFraction, int maximumFraction)
{
    CGXDILLocaleSymbols symbols = CGXDILSymbolsForLocale(locale ? locale : @"en-US");
    if (isnan(v)) return [[locale lowercaseString] hasPrefix:@"ru"] ? @"не число" : @"NaN";
    if (isinf(v)) return v > 0 ? @"∞" : @"-∞";
    if (minimumFraction < 0) minimumFraction = 0;
    if (maximumFraction < minimumFraction) maximumFraction = minimumFraction;
    if (maximumFraction > 100) maximumFraction = 100;
    BOOL negative = v < 0 || (v == 0 && signbit(v));
    // Integer and fraction digits of the shortest decimal form.
    NSMutableString *integerDigits = [NSMutableString string];
    NSMutableString *fractionDigits = [NSMutableString string];
    if (v != 0) {
        char digits[24];
        int point = 0;
        int k = CGXDILShortestDigits(fabs(v), digits, &point);
        if (point <= 0) {
            [integerDigits appendString:@"0"];
            for (int i = 0; i < -point; i++) [fractionDigits appendString:@"0"];
            [fractionDigits appendFormat:@"%s", digits];
        } else if (point >= k) {
            [integerDigits appendFormat:@"%s", digits];
            for (int i = 0; i < point - k; i++) [integerDigits appendString:@"0"];
        } else {
            [integerDigits appendFormat:@"%.*s", point, digits];
            [fractionDigits appendFormat:@"%s", digits + point];
        }
    } else {
        [integerDigits appendString:@"0"];
    }
    // Round half away from zero to maximumFraction digits.
    if ((int)[fractionDigits length] > maximumFraction) {
        unichar next = [fractionDigits characterAtIndex:maximumFraction];
        NSString *kept = [NSString stringWithFormat:@"%@.%@", integerDigits, [fractionDigits substringToIndex:maximumFraction]];
        NSUInteger length = [kept length];
        char *buffer = malloc(length + 2);
        memcpy(buffer, [kept UTF8String], length + 1);
        if (next >= '5' && CGXDILIncrementDigits(buffer, (int)length)) {
            memmove(buffer + 1, buffer, length + 1);
            buffer[0] = '1';
        }
        NSString *rounded = [NSString stringWithUTF8String:buffer];
        free(buffer);
        NSRange dot = [rounded rangeOfString:@"."];
        [integerDigits setString:[rounded substringToIndex:dot.location]];
        [fractionDigits setString:[rounded substringFromIndex:dot.location + 1]];
    }
    while ((int)[fractionDigits length] > minimumFraction && [fractionDigits hasSuffix:@"0"])
        [fractionDigits deleteCharactersInRange:NSMakeRange([fractionDigits length] - 1, 1)];
    while ((int)[fractionDigits length] < minimumFraction) [fractionDigits appendString:@"0"];
    NSMutableString *out = [NSMutableString string];
    if (negative) [out appendString:@"-"];
    NSUInteger count = [integerDigits length];
    BOOL group = (int)count >= symbols.minimumGrouping;
    for (NSUInteger i = 0; i < count; i++) {
        if (group && i > 0 && (count - i) % 3 == 0) [out appendString:symbols.group];
        [out appendFormat:@"%C", [integerDigits characterAtIndex:i]];
    }
    if ([fractionDigits length]) {
        [out appendString:symbols.decimal];
        [out appendString:fractionDigits];
    }
    return out;
}

#pragma mark - Number parsing

static BOOL CGXDILIsSpace(unichar c)
{
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 0x0B || c == 0x0C || c == 0xA0 || c == 0xFEFF
        || c == 0x1680 || (c >= 0x2000 && c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F
        || c == 0x205F || c == 0x3000;
}

static NSString *CGXDILTrim(NSString *string, BOOL trailing)
{
    NSUInteger length = [string length], start = 0, end = length;
    while (start < end && CGXDILIsSpace([string characterAtIndex:start])) start++;
    while (trailing && end > start && CGXDILIsSpace([string characterAtIndex:end - 1])) end--;
    return [string substringWithRange:NSMakeRange(start, end - start)];
}

// Length of the longest prefix of s that is a StrDecimalLiteral (without
// Infinity); 0 when none.
static NSUInteger CGXDILDecimalPrefix(NSString *s)
{
    NSUInteger length = [s length], i = 0;
    if (i < length && ([s characterAtIndex:i] == '+' || [s characterAtIndex:i] == '-')) i++;
    NSUInteger integerStart = i;
    while (i < length && [s characterAtIndex:i] >= '0' && [s characterAtIndex:i] <= '9') i++;
    BOOL digits = i > integerStart;
    if (i < length && [s characterAtIndex:i] == '.') {
        NSUInteger fractionStart = ++i;
        while (i < length && [s characterAtIndex:i] >= '0' && [s characterAtIndex:i] <= '9') i++;
        if (i > fractionStart) digits = YES;
        else if (!digits) return 0;
    }
    if (!digits) return 0;
    if (i < length && ([s characterAtIndex:i] == 'e' || [s characterAtIndex:i] == 'E')) {
        NSUInteger j = i + 1;
        if (j < length && ([s characterAtIndex:j] == '+' || [s characterAtIndex:j] == '-')) j++;
        NSUInteger exponentStart = j;
        while (j < length && [s characterAtIndex:j] >= '0' && [s characterAtIndex:j] <= '9') j++;
        if (j > exponentStart) i = j;
    }
    return i;
}

static double CGXDILDecimalValue(NSString *s)
{
    const char *utf8 = [s UTF8String];
    return strtod_l(utf8, NULL, NULL);
}

double CGXDILStringToNumber(NSString *string)
{
    NSString *s = CGXDILTrim(string, YES);
    NSUInteger length = [s length];
    if (!length) return 0;
    if ([s isEqualToString:@"Infinity"] || [s isEqualToString:@"+Infinity"]) return INFINITY;
    if ([s isEqualToString:@"-Infinity"]) return -INFINITY;
    if (length > 2 && [s characterAtIndex:0] == '0') {
        unichar marker = [s characterAtIndex:1] | 0x20;
        int radix = marker == 'x' ? 16 : marker == 'o' ? 8 : marker == 'b' ? 2 : 0;
        if (radix) {
            double value = 0;
            for (NSUInteger i = 2; i < length; i++) {
                unichar c = [s characterAtIndex:i];
                int digit = c >= '0' && c <= '9' ? c - '0' : (c | 0x20) >= 'a' && (c | 0x20) <= 'z' ? (c | 0x20) - 'a' + 10 : 99;
                if (digit >= radix) return NAN;
                value = value * radix + digit;
            }
            return value;
        }
    }
    if (CGXDILDecimalPrefix(s) != length) return NAN;
    return CGXDILDecimalValue(s);
}

double CGXDILParseFloat(NSString *string)
{
    NSString *s = CGXDILTrim(string, NO);
    if ([s hasPrefix:@"Infinity"] || [s hasPrefix:@"+Infinity"]) return INFINITY;
    if ([s hasPrefix:@"-Infinity"]) return -INFINITY;
    NSUInteger prefix = CGXDILDecimalPrefix(s);
    if (!prefix) return NAN;
    return CGXDILDecimalValue([s substringToIndex:prefix]);
}

double CGXDILParseInt(NSString *string, int radix)
{
    NSString *s = CGXDILTrim(string, NO);
    NSUInteger length = [s length], i = 0;
    double sign = 1;
    if (i < length && ([s characterAtIndex:i] == '+' || [s characterAtIndex:i] == '-')) {
        if ([s characterAtIndex:i] == '-') sign = -1;
        i++;
    }
    BOOL stripPrefix = YES;
    if (radix != 0) {
        if (radix < 2 || radix > 36) return NAN;
        if (radix != 16) stripPrefix = NO;
    } else {
        radix = 10;
    }
    if (stripPrefix && i + 1 < length && [s characterAtIndex:i] == '0' && ([s characterAtIndex:i + 1] | 0x20) == 'x') {
        i += 2;
        radix = 16;
    }
    NSUInteger start = i;
    double value = 0;
    for (; i < length; i++) {
        unichar c = [s characterAtIndex:i];
        int digit = c >= '0' && c <= '9' ? c - '0' : (c | 0x20) >= 'a' && (c | 0x20) <= 'z' ? (c | 0x20) - 'a' + 10 : 99;
        if (digit >= radix) break;
        value = value * radix + digit;
    }
    if (i == start) return NAN;
    if (radix == 10 && i - start > 15) value = CGXDILDecimalValue([s substringWithRange:NSMakeRange(start, i - start)]);
    return sign * value;
}

#pragma mark - Foundation input

static NSComparisonResult CGXDILCompareKeys(NSString *a, NSString *b)
{
    NSInteger ia = -1, ib = -1;
    NSUInteger la = [a length], lb = [b length];
    if (la && la < 10 && [a rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound
        && !(la > 1 && [a characterAtIndex:0] == '0'))
        ia = [a integerValue];
    if (lb && lb < 10 && [b rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound
        && !(lb > 1 && [b characterAtIndex:0] == '0'))
        ib = [b integerValue];
    if (ia >= 0 && ib >= 0) return ia < ib ? NSOrderedAscending : ia > ib ? NSOrderedDescending : NSOrderedSame;
    if (ia >= 0) return NSOrderedAscending;
    if (ib >= 0) return NSOrderedDescending;
    return [a compare:b options:NSLiteralSearch];
}

static id CGXDILFromFoundationDepth(id value, int depth)
{
    if (!value || depth > 200) return CGXDILUndefinedValue();
    if ([value isKindOfClass:[NSString class]]) return [[value copy] autorelease];
    if ([value isKindOfClass:[NSNumber class]]) {
        if (CGXDILIsBool(value)) return value;
        return value;
    }
    if (value == [NSNull null] || value == CGXDILUndefinedValue()) return value;
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:[value count]];
        for (id item in value) [array addObject:CGXDILFromFoundationDepth(item, depth + 1)];
        return array;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        CGXDILObject *object = [[[CGXDILObject alloc] init] autorelease];
        NSMutableArray *keys = [NSMutableArray array];
        for (id key in value) if ([key isKindOfClass:[NSString class]]) [keys addObject:key];
        [keys sortUsingComparator:^NSComparisonResult(id a, id b) { return CGXDILCompareKeys(a, b); }];
        for (NSString *key in keys)
            [object setValue:CGXDILFromFoundationDepth([value objectForKey:key], depth + 1) forName:key];
        return object;
    }
    if ([value isKindOfClass:[CGXDILObject class]] || [value isKindOfClass:[CGXDILFunction class]]
        || [value isKindOfClass:[CGXDILNative class]] || [value isKindOfClass:[CGXDILElement class]])
        return value;
    return CGXDILUndefinedValue();
}

id CGXDILFromFoundation(id value)
{
    return CGXDILFromFoundationDepth(value, 0);
}
