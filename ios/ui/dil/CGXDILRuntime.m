#import "CGXDILRuntime.h"
#import "CGXDILValues.h"
#include <math.h>
#include <stdlib.h>

enum {
    CGXDILAbruptNone = 0,
    CGXDILAbruptReturn,
    CGXDILAbruptBreak,
    CGXDILAbruptContinue,
    CGXDILAbruptThrow,
    CGXDILAbruptFatal  // resource limit: never caught by try/catch
};

enum { CGXDILBindAssign = 0, CGXDILBindVar, CGXDILBindLet, CGXDILBindConst };

enum {
    CGXDILMaxString = 1 << 20,          // characters in one string
    CGXDILMaxArray = 100000,            // elements in one array
    CGXDILMaxCallDepth = 256,
    CGXDILMaxCapturedEnvs = 200000,
    CGXDILMaxOutputDepth = 256
};

static const NSUInteger CGXDILAllocationBudget = 16 * 1024 * 1024;  // characters + elements per render

// Built-in functions and namespaces. Negative codes are not callable.
typedef enum {
    CGXDILFnFragment = -7,
    CGXDILFnConsoleSpace = -6,
    CGXDILFnGenUISpace = -5,
    CGXDILFnJSXSpace = -4,
    CGXDILFnDILSpace = -3,
    CGXDILFnJSONSpace = -2,
    CGXDILFnMathSpace = -1,
    CGXDILFnNone = 0,
    CGXDILFnString, CGXDILFnNumber, CGXDILFnBoolean, CGXDILFnArray, CGXDILFnObject, CGXDILFnParseInt,
    CGXDILFnParseFloat, CGXDILFnIsNaN, CGXDILFnIsFinite, CGXDILFnError, CGXDILFnTypeError, CGXDILFnRangeError,
    CGXDILFnSyntaxError, CGXDILFnComponent,
    // Math
    CGXDILFnMathRound, CGXDILFnMathFloor, CGXDILFnMathCeil, CGXDILFnMathMin, CGXDILFnMathMax, CGXDILFnMathAbs,
    CGXDILFnMathPow, CGXDILFnMathSqrt, CGXDILFnMathCbrt, CGXDILFnMathSin, CGXDILFnMathCos, CGXDILFnMathTan,
    CGXDILFnMathAsin, CGXDILFnMathAcos, CGXDILFnMathAtan, CGXDILFnMathAtan2, CGXDILFnMathLog, CGXDILFnMathLog10,
    CGXDILFnMathLog2, CGXDILFnMathExp, CGXDILFnMathTrunc, CGXDILFnMathSign, CGXDILFnMathHypot, CGXDILFnMathRandom,
    // statics
    CGXDILFnJSONStringify, CGXDILFnJSONParse, CGXDILFnObjectKeys, CGXDILFnObjectValues, CGXDILFnObjectEntries,
    CGXDILFnObjectAssign, CGXDILFnObjectFromEntries, CGXDILFnObjectFreeze, CGXDILFnArrayIsArray, CGXDILFnArrayFrom,
    CGXDILFnArrayOf, CGXDILFnNumberIsInteger, CGXDILFnNumberIsFinite, CGXDILFnNumberIsNaN,
    CGXDILFnNumberIsSafeInteger, CGXDILFnStringFromCharCode,
    // DIL, __dil, GenUI, console
    CGXDILFnUseState, CGXDILFnUseConstants, CGXDILFnUseAppData, CGXDILFnRender, CGXDILFnUseMemo,
    CGXDILFnUseCallback, CGXDILFnUseRef, CGXDILFnUseEffect, CGXDILFnJSX, CGXDILFnCopy, CGXDILFnLog, CGXDILFnSetState,
    // Array.prototype
    CGXDILFnArrayMap, CGXDILFnArrayFilter, CGXDILFnArrayJoin, CGXDILFnArraySlice, CGXDILFnArrayConcat,
    CGXDILFnArrayIndexOf, CGXDILFnArrayLastIndexOf, CGXDILFnArrayIncludes, CGXDILFnArrayFind, CGXDILFnArrayFindIndex,
    CGXDILFnArrayFindLast, CGXDILFnArrayFindLastIndex, CGXDILFnArraySome, CGXDILFnArrayEvery, CGXDILFnArrayReduce,
    CGXDILFnArrayReduceRight, CGXDILFnArrayForEach, CGXDILFnArrayFlat, CGXDILFnArrayFlatMap, CGXDILFnArrayReverse,
    CGXDILFnArrayToReversed, CGXDILFnArraySort, CGXDILFnArrayToSorted, CGXDILFnArrayPush, CGXDILFnArrayPop,
    CGXDILFnArrayShift, CGXDILFnArrayUnshift, CGXDILFnArraySplice, CGXDILFnArrayFill, CGXDILFnArrayAt,
    CGXDILFnArrayToString, CGXDILFnArrayKeys, CGXDILFnArrayValues, CGXDILFnArrayEntries,
    // String.prototype
    CGXDILFnStringToUpperCase, CGXDILFnStringToLowerCase, CGXDILFnStringTrim, CGXDILFnStringTrimStart,
    CGXDILFnStringTrimEnd, CGXDILFnStringSlice, CGXDILFnStringSubstring, CGXDILFnStringSubstr,
    CGXDILFnStringPadStart, CGXDILFnStringPadEnd, CGXDILFnStringSplit, CGXDILFnStringIncludes,
    CGXDILFnStringStartsWith, CGXDILFnStringEndsWith, CGXDILFnStringIndexOf, CGXDILFnStringLastIndexOf,
    CGXDILFnStringReplace, CGXDILFnStringReplaceAll, CGXDILFnStringRepeat, CGXDILFnStringCharAt,
    CGXDILFnStringCharCodeAt, CGXDILFnStringCodePointAt, CGXDILFnStringAt, CGXDILFnStringConcat,
    CGXDILFnStringLocaleCompare, CGXDILFnStringToString, CGXDILFnStringNormalize,
    // Number.prototype, Boolean.prototype, Object.prototype
    CGXDILFnNumberToFixed, CGXDILFnNumberToLocaleString, CGXDILFnNumberToString, CGXDILFnNumberToPrecision,
    CGXDILFnValueOf, CGXDILFnBooleanToString, CGXDILFnHasOwnProperty
} CGXDILFn;

@interface CGXDILError : CGXDILObject
@end

@implementation CGXDILError
@end

static id CGXDILU;
static id CGXDILNull;
static id CGXDILChainBreak;  // an optional chain hit null or undefined

@interface CGXDILRuntime () {
@public
    CGXDILProgram *_program;
    int _abrupt;
    id _abruptValue;
    unsigned int _abruptPos;
    unsigned int _pos;
    NSUInteger _steps;
    NSUInteger _budget;
    NSUInteger _allocated;
    int _callDepth;
    uintptr_t _stackFloor;
    NSMutableArray *_captured;
    NSMutableDictionary *_natives;
    NSMutableDictionary *_state;
    NSUInteger _hookIndex;
    BOOL _stateChanged;
    id _constants;
    id _appData;
    id _rendered;
    BOOL _didRender;
    void (^_copyHandler)(NSString *);
}
@end

#pragma mark - Tables

static NSDictionary *CGXDILGlobalTable;   // name -> code
static NSDictionary *CGXDILStaticTable;   // "Math.round" -> code
static NSDictionary *CGXDILConstantTable; // "Math.PI" -> value
static NSDictionary *CGXDILArrayMethods;
static NSDictionary *CGXDILStringMethods;
static NSDictionary *CGXDILNumberMethods;
static NSDictionary *CGXDILBooleanMethods;
static NSDictionary *CGXDILObjectMethods;

static void CGXDILBuildTables(void)
{
    CGXDILGlobalTable = [@{
        @"Math": @(CGXDILFnMathSpace), @"JSON": @(CGXDILFnJSONSpace), @"DIL": @(CGXDILFnDILSpace),
        @"__dil": @(CGXDILFnJSXSpace), @"GenUI": @(CGXDILFnGenUISpace), @"console": @(CGXDILFnConsoleSpace),
        @"String": @(CGXDILFnString), @"Number": @(CGXDILFnNumber), @"Boolean": @(CGXDILFnBoolean),
        @"Array": @(CGXDILFnArray), @"Object": @(CGXDILFnObject), @"parseInt": @(CGXDILFnParseInt),
        @"parseFloat": @(CGXDILFnParseFloat), @"isNaN": @(CGXDILFnIsNaN), @"isFinite": @(CGXDILFnIsFinite),
        @"Error": @(CGXDILFnError), @"TypeError": @(CGXDILFnTypeError), @"RangeError": @(CGXDILFnRangeError),
        @"SyntaxError": @(CGXDILFnSyntaxError)
    } retain];
    CGXDILStaticTable = [@{
        @"Math.round": @(CGXDILFnMathRound), @"Math.floor": @(CGXDILFnMathFloor), @"Math.ceil": @(CGXDILFnMathCeil),
        @"Math.min": @(CGXDILFnMathMin), @"Math.max": @(CGXDILFnMathMax), @"Math.abs": @(CGXDILFnMathAbs),
        @"Math.pow": @(CGXDILFnMathPow), @"Math.sqrt": @(CGXDILFnMathSqrt), @"Math.cbrt": @(CGXDILFnMathCbrt),
        @"Math.sin": @(CGXDILFnMathSin), @"Math.cos": @(CGXDILFnMathCos), @"Math.tan": @(CGXDILFnMathTan),
        @"Math.asin": @(CGXDILFnMathAsin), @"Math.acos": @(CGXDILFnMathAcos), @"Math.atan": @(CGXDILFnMathAtan),
        @"Math.atan2": @(CGXDILFnMathAtan2), @"Math.log": @(CGXDILFnMathLog), @"Math.log10": @(CGXDILFnMathLog10),
        @"Math.log2": @(CGXDILFnMathLog2), @"Math.exp": @(CGXDILFnMathExp), @"Math.trunc": @(CGXDILFnMathTrunc),
        @"Math.sign": @(CGXDILFnMathSign), @"Math.hypot": @(CGXDILFnMathHypot), @"Math.random": @(CGXDILFnMathRandom),
        @"JSON.stringify": @(CGXDILFnJSONStringify), @"JSON.parse": @(CGXDILFnJSONParse),
        @"Object.keys": @(CGXDILFnObjectKeys), @"Object.values": @(CGXDILFnObjectValues),
        @"Object.entries": @(CGXDILFnObjectEntries), @"Object.assign": @(CGXDILFnObjectAssign),
        @"Object.fromEntries": @(CGXDILFnObjectFromEntries), @"Object.freeze": @(CGXDILFnObjectFreeze),
        @"Array.isArray": @(CGXDILFnArrayIsArray), @"Array.from": @(CGXDILFnArrayFrom), @"Array.of": @(CGXDILFnArrayOf),
        @"Number.isInteger": @(CGXDILFnNumberIsInteger), @"Number.isFinite": @(CGXDILFnNumberIsFinite),
        @"Number.isNaN": @(CGXDILFnNumberIsNaN), @"Number.isSafeInteger": @(CGXDILFnNumberIsSafeInteger),
        @"Number.parseFloat": @(CGXDILFnParseFloat), @"Number.parseInt": @(CGXDILFnParseInt),
        @"String.fromCharCode": @(CGXDILFnStringFromCharCode),
        @"DIL.useState": @(CGXDILFnUseState), @"DIL.useConstants": @(CGXDILFnUseConstants),
        @"DIL.useAppData": @(CGXDILFnUseAppData), @"DIL.render": @(CGXDILFnRender), @"DIL.useMemo": @(CGXDILFnUseMemo),
        @"DIL.useCallback": @(CGXDILFnUseCallback), @"DIL.useRef": @(CGXDILFnUseRef),
        @"DIL.useEffect": @(CGXDILFnUseEffect), @"DIL.useLayoutEffect": @(CGXDILFnUseEffect),
        @"__dil.jsx": @(CGXDILFnJSX), @"__dil.jsxs": @(CGXDILFnJSX), @"__dil.jsxDEV": @(CGXDILFnJSX),
        @"__dil.createElement": @(CGXDILFnJSX), @"__dil.Fragment": @(CGXDILFnFragment),
        @"GenUI.copy": @(CGXDILFnCopy),
        @"console.log": @(CGXDILFnLog), @"console.warn": @(CGXDILFnLog), @"console.error": @(CGXDILFnLog),
        @"console.info": @(CGXDILFnLog), @"console.debug": @(CGXDILFnLog)
    } retain];
    CGXDILConstantTable = [@{
        @"Math.PI": @(M_PI), @"Math.E": @(M_E), @"Math.LN2": @(M_LN2), @"Math.LN10": @(M_LN10),
        @"Math.LOG2E": @(M_LOG2E), @"Math.LOG10E": @(M_LOG10E), @"Math.SQRT2": @(M_SQRT2), @"Math.SQRT1_2": @(M_SQRT1_2),
        @"Number.MAX_SAFE_INTEGER": @(9007199254740991.0), @"Number.MIN_SAFE_INTEGER": @(-9007199254740991.0),
        @"Number.EPSILON": @(2.220446049250313e-16), @"Number.MAX_VALUE": @(1.7976931348623157e308),
        @"Number.MIN_VALUE": @(5e-324), @"Number.POSITIVE_INFINITY": @(INFINITY),
        @"Number.NEGATIVE_INFINITY": @(-INFINITY), @"Number.NaN": @(NAN)
    } retain];
    CGXDILArrayMethods = [@{
        @"map": @(CGXDILFnArrayMap), @"filter": @(CGXDILFnArrayFilter), @"join": @(CGXDILFnArrayJoin),
        @"slice": @(CGXDILFnArraySlice), @"concat": @(CGXDILFnArrayConcat), @"indexOf": @(CGXDILFnArrayIndexOf),
        @"lastIndexOf": @(CGXDILFnArrayLastIndexOf), @"includes": @(CGXDILFnArrayIncludes), @"find": @(CGXDILFnArrayFind),
        @"findIndex": @(CGXDILFnArrayFindIndex), @"findLast": @(CGXDILFnArrayFindLast),
        @"findLastIndex": @(CGXDILFnArrayFindLastIndex), @"some": @(CGXDILFnArraySome), @"every": @(CGXDILFnArrayEvery),
        @"reduce": @(CGXDILFnArrayReduce), @"reduceRight": @(CGXDILFnArrayReduceRight), @"forEach": @(CGXDILFnArrayForEach),
        @"flat": @(CGXDILFnArrayFlat), @"flatMap": @(CGXDILFnArrayFlatMap), @"reverse": @(CGXDILFnArrayReverse),
        @"toReversed": @(CGXDILFnArrayToReversed), @"sort": @(CGXDILFnArraySort), @"toSorted": @(CGXDILFnArrayToSorted),
        @"push": @(CGXDILFnArrayPush), @"pop": @(CGXDILFnArrayPop), @"shift": @(CGXDILFnArrayShift),
        @"unshift": @(CGXDILFnArrayUnshift), @"splice": @(CGXDILFnArraySplice), @"fill": @(CGXDILFnArrayFill),
        @"at": @(CGXDILFnArrayAt), @"toString": @(CGXDILFnArrayToString), @"keys": @(CGXDILFnArrayKeys),
        @"values": @(CGXDILFnArrayValues), @"entries": @(CGXDILFnArrayEntries)
    } retain];
    CGXDILStringMethods = [@{
        @"toUpperCase": @(CGXDILFnStringToUpperCase), @"toLowerCase": @(CGXDILFnStringToLowerCase),
        @"toLocaleUpperCase": @(CGXDILFnStringToUpperCase), @"toLocaleLowerCase": @(CGXDILFnStringToLowerCase),
        @"trim": @(CGXDILFnStringTrim), @"trimStart": @(CGXDILFnStringTrimStart), @"trimEnd": @(CGXDILFnStringTrimEnd),
        @"slice": @(CGXDILFnStringSlice), @"substring": @(CGXDILFnStringSubstring), @"substr": @(CGXDILFnStringSubstr),
        @"padStart": @(CGXDILFnStringPadStart), @"padEnd": @(CGXDILFnStringPadEnd), @"split": @(CGXDILFnStringSplit),
        @"includes": @(CGXDILFnStringIncludes), @"startsWith": @(CGXDILFnStringStartsWith),
        @"endsWith": @(CGXDILFnStringEndsWith), @"indexOf": @(CGXDILFnStringIndexOf),
        @"lastIndexOf": @(CGXDILFnStringLastIndexOf), @"replace": @(CGXDILFnStringReplace),
        @"replaceAll": @(CGXDILFnStringReplaceAll), @"repeat": @(CGXDILFnStringRepeat), @"charAt": @(CGXDILFnStringCharAt),
        @"charCodeAt": @(CGXDILFnStringCharCodeAt), @"codePointAt": @(CGXDILFnStringCodePointAt),
        @"at": @(CGXDILFnStringAt), @"concat": @(CGXDILFnStringConcat), @"localeCompare": @(CGXDILFnStringLocaleCompare),
        @"toString": @(CGXDILFnStringToString), @"valueOf": @(CGXDILFnStringToString),
        @"normalize": @(CGXDILFnStringNormalize)
    } retain];
    CGXDILNumberMethods = [@{
        @"toFixed": @(CGXDILFnNumberToFixed), @"toLocaleString": @(CGXDILFnNumberToLocaleString),
        @"toString": @(CGXDILFnNumberToString), @"toPrecision": @(CGXDILFnNumberToPrecision),
        @"valueOf": @(CGXDILFnValueOf)
    } retain];
    CGXDILBooleanMethods = [@{ @"toString": @(CGXDILFnBooleanToString), @"valueOf": @(CGXDILFnValueOf) } retain];
    CGXDILObjectMethods = [@{ @"hasOwnProperty": @(CGXDILFnHasOwnProperty) } retain];
}

#pragma mark - Abrupt completion

static void CGXDILSetAbrupt(CGXDILRuntime *vm, int kind, id value)
{
    [value retain];
    [vm->_abruptValue release];
    vm->_abruptValue = value;
    vm->_abrupt = kind;
}

static void CGXDILClearAbrupt(CGXDILRuntime *vm)
{
    CGXDILSetAbrupt(vm, CGXDILAbruptNone, nil);
}

static CGXDILError *CGXDILMakeError(NSString *type, NSString *message)
{
    CGXDILError *error = [[[CGXDILError alloc] init] autorelease];
    [error setValue:type forName:@"name"];
    [error setValue:message ?: @"" forName:@"message"];
    return error;
}

static id CGXDILThrow(CGXDILRuntime *vm, NSString *type, NSString *format, ...) NS_FORMAT_FUNCTION(3, 4);
static id CGXDILThrow(CGXDILRuntime *vm, NSString *type, NSString *format, ...)
{
    if (vm->_abrupt == CGXDILAbruptFatal) return nil;
    va_list args;
    va_start(args, format);
    NSString *message = [[[NSString alloc] initWithFormat:format arguments:args] autorelease];
    va_end(args);
    CGXDILSetAbrupt(vm, CGXDILAbruptThrow, CGXDILMakeError(type, message));
    vm->_abruptPos = vm->_pos;
    return nil;
}

static id CGXDILFatal(CGXDILRuntime *vm, NSString *message)
{
    if (vm->_abrupt != CGXDILAbruptFatal) {
        CGXDILSetAbrupt(vm, CGXDILAbruptFatal, message);
        vm->_abruptPos = vm->_pos;
    }
    return nil;
}

static BOOL CGXDILCharge(CGXDILRuntime *vm, NSUInteger units)
{
    vm->_allocated += units;
    if (vm->_allocated > CGXDILAllocationBudget) {
        CGXDILFatal(vm, @"Memory budget exhausted");
        return NO;
    }
    return YES;
}

static BOOL CGXDILCheckString(CGXDILRuntime *vm, NSUInteger length)
{
    if (length > CGXDILMaxString) {
        CGXDILFatal(vm, @"String is too long");
        return NO;
    }
    return CGXDILCharge(vm, length);
}

static BOOL CGXDILCheckArray(CGXDILRuntime *vm, NSUInteger count)
{
    if (count > CGXDILMaxArray) {
        CGXDILFatal(vm, @"Array is too long");
        return NO;
    }
    return CGXDILCharge(vm, count);
}

#define CGXDIL_STACK_OK(vm) ((uintptr_t)__builtin_frame_address(0) >= (vm)->_stackFloor)

#pragma mark - Conversions

static BOOL CGXDILIsNullish(id v)
{
    return v == CGXDILU || v == CGXDILNull;
}

static BOOL CGXDILIsString(id v)
{
    return [v isKindOfClass:[NSString class]];
}

static BOOL CGXDILIsArray(id v)
{
    return [v isKindOfClass:[NSArray class]];
}

static BOOL CGXDILTruthy(id v)
{
    if (v == CGXDILU || v == CGXDILNull || v == (id)kCFBooleanFalse) return NO;
    if (v == (id)kCFBooleanTrue) return YES;
    if ([v isKindOfClass:[NSNumber class]]) {
        double d = [v doubleValue];
        return d != 0 && !isnan(d);
    }
    if ([v isKindOfClass:[NSString class]]) return [v length] > 0;
    return YES;
}

static NSString *CGXDILToStringDepth(CGXDILRuntime *vm, id v, int depth);

static NSString *CGXDILToString(CGXDILRuntime *vm, id v)
{
    return CGXDILToStringDepth(vm, v, 0);
}

static NSString *CGXDILJoin(CGXDILRuntime *vm, NSArray *array, NSString *separator, int depth)
{
    if (depth > 32) return @"";
    NSMutableString *out = [NSMutableString string];
    NSUInteger count = [array count];
    for (NSUInteger i = 0; i < count; i++) {
        if (i) [out appendString:separator];
        id item = [array objectAtIndex:i];
        if (CGXDILIsNullish(item)) continue;
        NSString *part = CGXDILToStringDepth(vm, item, depth + 1);
        if (!part) return nil;
        if ([out length] + [part length] > CGXDILMaxString) {
            CGXDILFatal(vm, @"String is too long");
            return nil;
        }
        [out appendString:part];
    }
    if (!CGXDILCharge(vm, [out length])) return nil;
    return out;
}

static NSString *CGXDILToStringDepth(CGXDILRuntime *vm, id v, int depth)
{
    if ([v isKindOfClass:[NSString class]]) return v;
    if (v == CGXDILU) return @"undefined";
    if (v == CGXDILNull) return @"null";
    if (v == (id)kCFBooleanTrue) return @"true";
    if (v == (id)kCFBooleanFalse) return @"false";
    if ([v isKindOfClass:[NSNumber class]]) return CGXDILNumberString([v doubleValue]);
    if ([v isKindOfClass:[NSArray class]]) return CGXDILJoin(vm, v, @",", depth);
    if ([v isKindOfClass:[CGXDILError class]]) {
        NSString *name = CGXDILToStringDepth(vm, [v valueForName:@"name"] ?: @"Error", depth + 1);
        NSString *message = CGXDILToStringDepth(vm, [v valueForName:@"message"] ?: @"", depth + 1);
        if (!name || !message) return nil;
        return [message length] ? [NSString stringWithFormat:@"%@: %@", name, message] : name;
    }
    if ([v isKindOfClass:[CGXDILFunction class]] || [v isKindOfClass:[CGXDILNative class]]) return @"function () { [native code] }";
    return @"[object Object]";
}

static double CGXDILToNumber(CGXDILRuntime *vm, id v)
{
    if (v == CGXDILU) return NAN;
    if (v == CGXDILNull || v == (id)kCFBooleanFalse) return 0;
    if (v == (id)kCFBooleanTrue) return 1;
    if ([v isKindOfClass:[NSNumber class]]) return [v doubleValue];
    if ([v isKindOfClass:[NSString class]]) return CGXDILStringToNumber(v);
    if ([v isKindOfClass:[NSArray class]]) {
        NSString *s = CGXDILToString(vm, v);
        return s ? CGXDILStringToNumber(s) : NAN;
    }
    return NAN;
}

static double CGXDILToInteger(CGXDILRuntime *vm, id v)
{
    double d = CGXDILToNumber(vm, v);
    if (isnan(d)) return 0;
    if (isinf(d)) return d;
    return trunc(d);
}

static int32_t CGXDILToInt32(double d)
{
    if (!isfinite(d)) return 0;
    d = trunc(d);
    d = fmod(d, 4294967296.0);
    if (d < 0) d += 4294967296.0;
    return (int32_t)(uint32_t)d;
}

static id CGXDILToPrimitive(CGXDILRuntime *vm, id v)
{
    if ([v isKindOfClass:[NSString class]] || [v isKindOfClass:[NSNumber class]] || CGXDILIsNullish(v)) return v;
    return CGXDILToString(vm, v);
}

static NSString *CGXDILTypeOf(id v)
{
    if (v == CGXDILU) return @"undefined";
    if (CGXDILIsBool(v)) return @"boolean";
    if ([v isKindOfClass:[NSNumber class]]) return @"number";
    if ([v isKindOfClass:[NSString class]]) return @"string";
    if (CGXDILIsCallable(v)) return @"function";
    return @"object";
}

// Property key from a key value (string or number).
static NSString *CGXDILKeyString(CGXDILRuntime *vm, id key)
{
    if ([key isKindOfClass:[NSString class]]) return key;
    if (CGXDILIsNumber(key)) return CGXDILNumberString([key doubleValue]);
    return CGXDILToString(vm, key);
}

// Array index of a key, or -1.
static NSInteger CGXDILIndexOfKey(id key)
{
    if ([key isKindOfClass:[NSString class]]) {
        NSUInteger length = [key length];
        if (!length || length > 9) return -1;
        NSInteger value = 0;
        for (NSUInteger i = 0; i < length; i++) {
            unichar c = [key characterAtIndex:i];
            if (c < '0' || c > '9' || (i == 0 && c == '0' && length > 1)) return -1;
            value = value * 10 + (c - '0');
        }
        return value;
    }
    if (CGXDILIsNumber(key)) {
        double d = [key doubleValue];
        if (d >= 0 && d < 2147483647.0 && d == floor(d)) return (NSInteger)d;
    }
    return -1;
}

static BOOL CGXDILStrictEquals(id a, id b)
{
    BOOL an = CGXDILIsNumber(a), bn = CGXDILIsNumber(b);
    if (an && bn) return [a doubleValue] == [b doubleValue];
    if (a == b) return YES;
    if ([a isKindOfClass:[NSString class]] && [b isKindOfClass:[NSString class]]) return [a isEqualToString:b];
    return NO;
}

static BOOL CGXDILSameValueZero(id a, id b)
{
    if (CGXDILIsNumber(a) && CGXDILIsNumber(b) && isnan([a doubleValue]) && isnan([b doubleValue])) return YES;
    return CGXDILStrictEquals(a, b);
}

static BOOL CGXDILSameValue(id a, id b)
{
    if (CGXDILIsNumber(a) && CGXDILIsNumber(b)) {
        double x = [a doubleValue], y = [b doubleValue];
        if (isnan(x) && isnan(y)) return YES;
        return x == y && signbit(x) == signbit(y);
    }
    return CGXDILStrictEquals(a, b);
}

static BOOL CGXDILLooseEquals(CGXDILRuntime *vm, id a, id b, int depth)
{
    if (CGXDILIsNullish(a) || CGXDILIsNullish(b)) return CGXDILIsNullish(a) && CGXDILIsNullish(b);
    BOOL as = CGXDILIsString(a), bs = CGXDILIsString(b);
    BOOL an = CGXDILIsNumber(a), bn = CGXDILIsNumber(b);
    if ((as && bs) || (an && bn) || (CGXDILIsBool(a) && CGXDILIsBool(b))) return CGXDILStrictEquals(a, b);
    if (depth > 3) return NO;
    if (CGXDILIsBool(a)) return CGXDILLooseEquals(vm, CGXDILNumber(CGXDILToNumber(vm, a)), b, depth + 1);
    if (CGXDILIsBool(b)) return CGXDILLooseEquals(vm, a, CGXDILNumber(CGXDILToNumber(vm, b)), depth + 1);
    if ((an && bs) || (as && bn)) return CGXDILToNumber(vm, a) == CGXDILToNumber(vm, b);
    BOOL aObject = !as && !an, bObject = !bs && !bn;
    if (aObject && bObject) return a == b;
    if (aObject) {
        id p = CGXDILToPrimitive(vm, a);
        return p && CGXDILLooseEquals(vm, p, b, depth + 1);
    }
    id p = CGXDILToPrimitive(vm, b);
    return p && CGXDILLooseEquals(vm, a, p, depth + 1);
}

static id CGXDILRetained(id v)
{
    return [[v retain] autorelease];
}

static id CGXDILStringValue(CGXDILRuntime *vm, NSString *s)
{
    if (!CGXDILCheckString(vm, [s length])) return nil;
    return s;
}

#pragma mark - Natives and properties

static CGXDILNative *CGXDILNewNative(int code, NSString *name, id receiver, id data)
{
    CGXDILNative *native = [[[CGXDILNative alloc] init] autorelease];
    native->_code = code;
    native->_name = [name copy];
    native->_receiver = [receiver retain];
    native->_data = [data retain];
    return native;
}

static id CGXDILGlobalNamed(CGXDILRuntime *vm, NSString *name)
{
    id cached = [vm->_natives objectForKey:name];
    if (cached) return cached;
    id value = nil;
    NSNumber *code = [CGXDILGlobalTable objectForKey:name];
    if (code) {
        value = CGXDILNewNative([code intValue], name, nil, nil);
    } else if ([name isEqualToString:@"undefined"]) {
        return CGXDILU;
    } else if ([name isEqualToString:@"NaN"]) {
        value = CGXDILNumber(NAN);
    } else if ([name isEqualToString:@"Infinity"]) {
        value = CGXDILNumber(INFINITY);
    } else if ([name length] && [name characterAtIndex:0] >= 'A' && [name characterAtIndex:0] <= 'Z') {
        // Entity, Cite, Link and other host components.
        value = CGXDILNewNative(CGXDILFnComponent, name, nil, nil);
    }
    if (value) [vm->_natives setObject:value forKey:name];
    return value;
}

static id CGXDILStaticMember(CGXDILRuntime *vm, CGXDILNative *space, NSString *member)
{
    if (!space->_name || space->_receiver) return CGXDILU;
    NSString *full = [NSString stringWithFormat:@"%@.%@", space->_name, member];
    id cached = [vm->_natives objectForKey:full];
    if (cached) return cached;
    NSNumber *code = [CGXDILStaticTable objectForKey:full];
    id value = code ? CGXDILNewNative([code intValue], full, nil, nil) : [CGXDILConstantTable objectForKey:full];
    if (!value) return CGXDILU;
    [vm->_natives setObject:value forKey:full];
    return value;
}

static id CGXDILGet(CGXDILRuntime *vm, id object, id key)
{
    if (CGXDILIsNullish(object)) {
        NSString *name = CGXDILKeyString(vm, key);
        return CGXDILThrow(vm, @"TypeError", @"Cannot read properties of %@ (reading '%@')",
                           object == CGXDILU ? @"undefined" : @"null", name ?: @"?");
    }
    if ([object isKindOfClass:[CGXDILObject class]]) {
        NSString *name = CGXDILKeyString(vm, key);
        if (!name) return nil;
        id v = [object valueForName:name];
        if (v) return CGXDILRetained(v);
        NSNumber *code = [CGXDILObjectMethods objectForKey:name];
        return code ? CGXDILNewNative([code intValue], name, object, nil) : CGXDILU;
    }
    if ([object isKindOfClass:[NSArray class]]) {
        NSInteger index = CGXDILIndexOfKey(key);
        if (index >= 0) return index < (NSInteger)[object count] ? CGXDILRetained([object objectAtIndex:index]) : CGXDILU;
        NSString *name = CGXDILKeyString(vm, key);
        if (!name) return nil;
        if ([name isEqualToString:@"length"]) return CGXDILNumber([object count]);
        NSNumber *code = [CGXDILArrayMethods objectForKey:name];
        return code ? CGXDILNewNative([code intValue], name, object, nil) : CGXDILU;
    }
    if ([object isKindOfClass:[NSString class]]) {
        NSInteger index = CGXDILIndexOfKey(key);
        if (index >= 0) return index < (NSInteger)[object length] ? [object substringWithRange:NSMakeRange(index, 1)] : CGXDILU;
        NSString *name = CGXDILKeyString(vm, key);
        if (!name) return nil;
        if ([name isEqualToString:@"length"]) return CGXDILNumber([object length]);
        NSNumber *code = [CGXDILStringMethods objectForKey:name];
        return code ? CGXDILNewNative([code intValue], name, object, nil) : CGXDILU;
    }
    if (CGXDILIsBool(object)) {
        NSNumber *code = [CGXDILBooleanMethods objectForKey:CGXDILKeyString(vm, key)];
        return code ? CGXDILNewNative([code intValue], @"boolean", object, nil) : CGXDILU;
    }
    if ([object isKindOfClass:[NSNumber class]]) {
        NSString *name = CGXDILKeyString(vm, key);
        NSNumber *code = [CGXDILNumberMethods objectForKey:name];
        return code ? CGXDILNewNative([code intValue], name, object, nil) : CGXDILU;
    }
    if ([object isKindOfClass:[CGXDILNative class]]) return CGXDILStaticMember(vm, object, CGXDILKeyString(vm, key));
    if ([object isKindOfClass:[CGXDILElement class]]) {
        CGXDILElement *element = object;
        NSString *name = CGXDILKeyString(vm, key);
        if ([name isEqualToString:@"type"]) return element->_type ?: CGXDILU;
        if ([name isEqualToString:@"props"]) return element->_props;
        if ([name isEqualToString:@"key"]) return [element->_props valueForName:@"key"] ?: CGXDILNull;
        return CGXDILU;
    }
    if ([object isKindOfClass:[CGXDILFunction class]]) {
        CGXDILFunction *function = object;
        NSString *name = CGXDILKeyString(vm, key);
        if ([name isEqualToString:@"name"]) return function->_node->value ?: @"";
        if ([name isEqualToString:@"length"]) return CGXDILNumber(function->_node->count);
        return CGXDILU;
    }
    return CGXDILU;
}

static BOOL CGXDILSet(CGXDILRuntime *vm, id object, id key, id value)
{
    if (CGXDILIsNullish(object)) {
        CGXDILThrow(vm, @"TypeError", @"Cannot set properties of %@ (setting '%@')",
                    object == CGXDILU ? @"undefined" : @"null", CGXDILKeyString(vm, key) ?: @"?");
        return NO;
    }
    if ([object isKindOfClass:[CGXDILObject class]]) {
        NSString *name = CGXDILKeyString(vm, key);
        if (!name) return NO;
        if (![object valueForName:name] && !CGXDILCharge(vm, 1)) return NO;
        [object setValue:value forName:name];
        return YES;
    }
    if ([object isKindOfClass:[NSMutableArray class]]) {
        NSMutableArray *array = object;
        NSInteger index = CGXDILIndexOfKey(key);
        NSUInteger count = [array count];
        if (index >= 0) {
            if ((NSUInteger)index < count) {
                [array replaceObjectAtIndex:index withObject:value];
                return YES;
            }
            if (!CGXDILCheckArray(vm, index + 1)) return NO;
            while ([array count] < (NSUInteger)index) [array addObject:CGXDILU];
            [array addObject:value];
            return YES;
        }
        NSString *name = CGXDILKeyString(vm, key);
        if ([name isEqualToString:@"length"]) {
            double length = CGXDILToNumber(vm, value);
            if (length < 0 || length != floor(length) || length > 4294967295.0) {
                CGXDILThrow(vm, @"RangeError", @"Invalid array length");
                return NO;
            }
            NSUInteger target = (NSUInteger)length;
            if (target < count) [array removeObjectsInRange:NSMakeRange(target, count - target)];
            else {
                if (!CGXDILCheckArray(vm, target)) return NO;
                while ([array count] < target) [array addObject:CGXDILU];
            }
        }
        return YES;
    }
    if ([object isKindOfClass:[CGXDILElement class]] || [object isKindOfClass:[NSArray class]]) {
        CGXDILThrow(vm, @"TypeError", @"Cannot assign to read only property '%@'", CGXDILKeyString(vm, key));
        return NO;
    }
    return YES;  // primitives ignore writes
}

#pragma mark - Environments

static id CGXDILLookup(CGXDILRuntime *vm, CGXDILEnv *env, NSString *name)
{
    for (CGXDILEnv *e = env; e; e = e->_parent) {
        id v = [e->_vars objectForKey:name];
        if (v) return CGXDILRetained(v);
    }
    return CGXDILGlobalNamed(vm, name);
}

static void CGXDILDeclare(CGXDILEnv *env, NSString *name, id value, int mode)
{
    if (mode == CGXDILBindVar) while (env->_parent && !env->_functionScope) env = env->_parent;
    [env->_vars setObject:value forKey:name];
    if (mode == CGXDILBindConst) {
        if (!env->_constants) env->_constants = [[NSMutableSet alloc] init];
        [env->_constants addObject:name];
    } else if (env->_constants) {
        [env->_constants removeObject:name];
    }
}

static BOOL CGXDILAssignName(CGXDILRuntime *vm, CGXDILEnv *env, NSString *name, id value)
{
    for (CGXDILEnv *e = env; e; e = e->_parent) {
        if ([e->_vars objectForKey:name]) {
            if ([e->_constants containsObject:name]) {
                CGXDILThrow(vm, @"TypeError", @"Assignment to constant variable '%@'.", name);
                return NO;
            }
            [e->_vars setObject:value forKey:name];
            return YES;
        }
    }
    CGXDILThrow(vm, @"ReferenceError", @"%@ is not defined", name);
    return NO;
}

// Marks env and its parents as captured by a closure; they are cleared when
// the run is discarded so closure cycles do not leak.
static BOOL CGXDILCapture(CGXDILRuntime *vm, CGXDILEnv *env)
{
    for (CGXDILEnv *e = env; e && !e->_registered; e = e->_parent) {
        if ([vm->_captured count] >= CGXDILMaxCapturedEnvs) {
            CGXDILFatal(vm, @"Too many closures");
            return NO;
        }
        e->_registered = YES;
        [vm->_captured addObject:e];
    }
    return YES;
}

static id CGXDILMakeFunction(CGXDILRuntime *vm, CGXDILNode *node, CGXDILEnv *env)
{
    if (!CGXDILCapture(vm, env)) return nil;
    CGXDILFunction *function = [[[CGXDILFunction alloc] init] autorelease];
    function->_node = node;
    function->_closure = [env retain];
    function->_owner = vm;
    return function;
}

#pragma mark - Evaluation

static id CGXDILEval(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env);
static BOOL CGXDILExec(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env);
static id CGXDILCall(CGXDILRuntime *vm, id callee, id thisValue, id *argv, NSUInteger argc);
static BOOL CGXDILBind(CGXDILRuntime *vm, CGXDILNode *pattern, id value, CGXDILEnv *env, int mode);

static BOOL CGXDILTick(CGXDILRuntime *vm, CGXDILNode *n)
{
    vm->_pos = n->pos;
    if (++vm->_steps > vm->_budget) {
        CGXDILFatal(vm, @"Step budget exhausted");
        return NO;
    }
    return YES;
}

static void CGXDILHoist(CGXDILRuntime *vm, CGXDILNode **items, unsigned int count, CGXDILEnv *env)
{
    for (unsigned int i = 0; i < count; i++) {
        CGXDILNode *item = items[i];
        if (item->kind != CGXDILNodeFunctionDecl) continue;
        id function = CGXDILMakeFunction(vm, item->a, env);
        if (function) CGXDILDeclare(env, item->a->value, function, CGXDILBindLet);
    }
}

static BOOL CGXDILExecList(CGXDILRuntime *vm, CGXDILNode **items, unsigned int count, CGXDILEnv *env)
{
    CGXDILHoist(vm, items, count, env);
    if (vm->_abrupt) return NO;
    for (unsigned int i = 0; i < count; i++)
        if (!CGXDILExec(vm, items[i], env)) return NO;
    return YES;
}

// Elements of an iterable for spread, for-of and array patterns.
static NSArray *CGXDILIterate(CGXDILRuntime *vm, id value)
{
    if ([value isKindOfClass:[NSArray class]]) return value;
    if ([value isKindOfClass:[NSString class]]) {
        NSString *s = value;
        NSUInteger length = [s length];
        if (!CGXDILCheckArray(vm, length)) return nil;
        NSMutableArray *parts = [NSMutableArray arrayWithCapacity:length];
        NSUInteger i = 0;
        while (i < length) {
            // by code point, as JS string iteration does
            unichar c = [s characterAtIndex:i];
            NSUInteger width = 1;
            if (c >= 0xD800 && c <= 0xDBFF && i + 1 < length) {
                unichar d = [s characterAtIndex:i + 1];
                if (d >= 0xDC00 && d <= 0xDFFF) width = 2;
            }
            [parts addObject:[s substringWithRange:NSMakeRange(i, width)]];
            i += width;
        }
        return parts;
    }
    CGXDILThrow(vm, @"TypeError", @"%@ is not iterable", CGXDILIsNullish(value) ? CGXDILTypeOf(value) : @"object");
    return nil;
}

static BOOL CGXDILBind(CGXDILRuntime *vm, CGXDILNode *pattern, id value, CGXDILEnv *env, int mode)
{
    if (!CGXDIL_STACK_OK(vm)) {
        CGXDILFatal(vm, @"Stack limit reached");
        return NO;
    }
    switch (pattern->kind) {
    case CGXDILNodeIdentifier:
        if (mode == CGXDILBindAssign) return CGXDILAssignName(vm, env, pattern->value, value);
        CGXDILDeclare(env, pattern->value, value, mode);
        return YES;
    case CGXDILNodeMember:
    case CGXDILNodeIndex: {
        if (mode != CGXDILBindAssign) {
            CGXDILThrow(vm, @"SyntaxError", @"Invalid binding");
            return NO;
        }
        id object = CGXDILEval(vm, pattern->a, env);
        if (!object) return NO;
        id key = pattern->kind == CGXDILNodeMember ? pattern->value : CGXDILEval(vm, pattern->b, env);
        if (!key) return NO;
        return CGXDILSet(vm, object, key, value);
    }
    case CGXDILNodeDefault:
        if (value == CGXDILU) {
            value = CGXDILEval(vm, pattern->b, env);
            if (!value) return NO;
        }
        return CGXDILBind(vm, pattern->a, value, env, mode);
    case CGXDILNodeArrayPattern: {
        NSArray *items = CGXDILIterate(vm, value);
        if (!items) return NO;
        items = [[items copy] autorelease];
        NSUInteger count = [items count];
        for (unsigned int i = 0; i < pattern->count; i++) {
            if (!pattern->items[i]) continue;
            id item = i < count ? [items objectAtIndex:i] : CGXDILU;
            if (!CGXDILBind(vm, pattern->items[i], item, env, mode)) return NO;
        }
        if (pattern->d) {
            NSMutableArray *rest = [NSMutableArray array];
            for (NSUInteger i = pattern->count; i < count; i++) [rest addObject:[items objectAtIndex:i]];
            if (!CGXDILBind(vm, pattern->d, rest, env, mode)) return NO;
        }
        return YES;
    }
    case CGXDILNodeObjectPattern: {
        if (CGXDILIsNullish(value)) {
            CGXDILThrow(vm, @"TypeError", @"Cannot destructure '%@' as it is %@.", CGXDILToString(vm, value), CGXDILToString(vm, value));
            return NO;
        }
        NSMutableSet *used = pattern->d ? [NSMutableSet set] : nil;
        for (unsigned int i = 0; i < pattern->count; i++) {
            CGXDILNode *property = pattern->items[i];
            id key;
            if (property->flags & CGXDILFlagComputed) {
                id computed = CGXDILEval(vm, property->a, env);
                if (!computed) return NO;
                key = CGXDILKeyString(vm, computed);
            } else {
                key = property->a->value;
            }
            if (!key) return NO;
            [used addObject:key];
            id item = CGXDILGet(vm, value, key);
            if (!item) return NO;
            if (!CGXDILBind(vm, property->b, item, env, mode)) return NO;
        }
        if (pattern->d) {
            CGXDILObject *rest = [[[CGXDILObject alloc] init] autorelease];
            if ([value isKindOfClass:[CGXDILObject class]]) {
                CGXDILObject *source = value;
                for (NSString *key in [[source->_keys copy] autorelease])
                    if (![used containsObject:key]) [rest setValue:[source valueForName:key] forName:key];
            }
            if (!CGXDILBind(vm, pattern->d, rest, env, mode)) return NO;
        }
        return YES;
    }
    default:
        CGXDILThrow(vm, @"SyntaxError", @"Invalid destructuring target");
        return NO;
    }
}

static id CGXDILCallFunction(CGXDILRuntime *vm, CGXDILFunction *function, id thisValue, id *argv, NSUInteger argc)
{
    if (function->_owner != (const void *)vm) return CGXDILThrow(vm, @"TypeError", @"Function belongs to another script");
    if (vm->_callDepth >= CGXDILMaxCallDepth) return CGXDILFatal(vm, @"Maximum call stack size exceeded");
    if (!CGXDIL_STACK_OK(vm)) return CGXDILFatal(vm, @"Stack limit reached");
    CGXDILNode *node = function->_node;
    CGXDILEnv *env = [[CGXDILEnv alloc] initWithParent:function->_closure functionScope:YES];
    BOOL arrow = (node->flags & CGXDILFlagArrow) != 0;
    if (!arrow) {
        [env->_vars setObject:thisValue ?: CGXDILU forKey:@"this"];
        if (node->value && !(node->flags & CGXDILFlagMethod)) [env->_vars setObject:function forKey:node->value];
    }
    vm->_callDepth++;
    id result = nil;
    @autoreleasepool {
        BOOL ok = YES;
        for (unsigned int i = 0; ok && i < node->count; i++)
            ok = CGXDILBind(vm, node->items[i], i < argc ? argv[i] : CGXDILU, env, CGXDILBindLet);
        if (ok && node->d) {
            NSMutableArray *rest = [NSMutableArray array];
            for (NSUInteger i = node->count; i < argc; i++) [rest addObject:argv[i]];
            ok = CGXDILBind(vm, node->d, rest, env, CGXDILBindLet);
        }
        if (ok) {
            if (node->flags & CGXDILFlagExpressionBody) {
                result = CGXDILEval(vm, node->a, env);
            } else if (CGXDILExecList(vm, node->a->items, node->a->count, env)) {
                result = CGXDILU;
            } else if (vm->_abrupt == CGXDILAbruptReturn) {
                result = vm->_abruptValue ?: CGXDILU;
                [[result retain] autorelease];
                CGXDILClearAbrupt(vm);
            } else if (vm->_abrupt == CGXDILAbruptBreak || vm->_abrupt == CGXDILAbruptContinue) {
                CGXDILThrow(vm, @"SyntaxError", @"Illegal break or continue");
            }
        }
        [result retain];
    }
    vm->_callDepth--;
    [env release];
    return [result autorelease];
}

static id CGXDILCallNative(CGXDILRuntime *vm, CGXDILNative *native, id thisValue, id *argv, NSUInteger argc);

static id CGXDILCall(CGXDILRuntime *vm, id callee, id thisValue, id *argv, NSUInteger argc)
{
    if (vm->_abrupt) return nil;
    if ([callee isKindOfClass:[CGXDILFunction class]]) return CGXDILCallFunction(vm, callee, thisValue, argv, argc);
    if ([callee isKindOfClass:[CGXDILNative class]] && ((CGXDILNative *)callee)->_code > 0)
        return CGXDILCallNative(vm, callee, thisValue, argv, argc);
    return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", CGXDILTypeOf(callee));
}

static id CGXDILCall1(CGXDILRuntime *vm, id callee, id a)
{
    id argv[1] = { a };
    return CGXDILCall(vm, callee, CGXDILU, argv, 1);
}

static id CGXDILCall3(CGXDILRuntime *vm, id callee, id a, id b, id c)
{
    id argv[3] = { a, b, c };
    return CGXDILCall(vm, callee, CGXDILU, argv, 3);
}

static NSString *CGXDILDescribe(CGXDILNode *node)
{
    if (node->kind == CGXDILNodeIdentifier) return node->value;
    if (node->kind == CGXDILNodeMember) {
        NSString *object = CGXDILDescribe(node->a);
        return [NSString stringWithFormat:@"%@.%@", object, node->value];
    }
    if (node->kind == CGXDILNodeIndex) return [NSString stringWithFormat:@"%@[…]", CGXDILDescribe(node->a)];
    if (node->kind == CGXDILNodeCall) return [NSString stringWithFormat:@"%@(…)", CGXDILDescribe(node->a)];
    return @"expression";
}

static NSString *CGXDILConcat(CGXDILRuntime *vm, NSString *a, NSString *b)
{
    NSUInteger length = [a length] + [b length];
    if (!CGXDILCheckString(vm, length)) return nil;
    if (![b length]) return a;
    if (![a length]) return b;
    return [a stringByAppendingString:b];
}

static id CGXDILBinary(CGXDILRuntime *vm, int op, id l, id r)
{
    switch (op) {
    case CGXDILOpPlus: {
        if (CGXDILIsNumber(l) && CGXDILIsNumber(r)) return CGXDILNumber([l doubleValue] + [r doubleValue]);
        id lp = CGXDILToPrimitive(vm, l), rp = CGXDILToPrimitive(vm, r);
        if (!lp || !rp) return nil;
        if (CGXDILIsString(lp) || CGXDILIsString(rp)) {
            NSString *ls = CGXDILToString(vm, lp), *rs = CGXDILToString(vm, rp);
            if (!ls || !rs) return nil;
            return CGXDILConcat(vm, ls, rs);
        }
        return CGXDILNumber(CGXDILToNumber(vm, lp) + CGXDILToNumber(vm, rp));
    }
    case CGXDILOpMinus: return CGXDILNumber(CGXDILToNumber(vm, l) - CGXDILToNumber(vm, r));
    case CGXDILOpStar: return CGXDILNumber(CGXDILToNumber(vm, l) * CGXDILToNumber(vm, r));
    case CGXDILOpSlash: return CGXDILNumber(CGXDILToNumber(vm, l) / CGXDILToNumber(vm, r));
    case CGXDILOpPercent: {
        double a = CGXDILToNumber(vm, l), b = CGXDILToNumber(vm, r);
        if (isinf(b) && isfinite(a)) return CGXDILNumber(a);
        return CGXDILNumber(fmod(a, b));
    }
    case CGXDILOpPower: {
        double a = CGXDILToNumber(vm, l), b = CGXDILToNumber(vm, r);
        if (isnan(b) || (fabs(a) == 1 && isinf(b))) return CGXDILNumber(NAN);
        return CGXDILNumber(pow(a, b));
    }
    case CGXDILOpEqual: return CGXDILBool(CGXDILLooseEquals(vm, l, r, 0));
    case CGXDILOpNotEqual: return CGXDILBool(!CGXDILLooseEquals(vm, l, r, 0));
    case CGXDILOpStrictEqual: return CGXDILBool(CGXDILStrictEquals(l, r));
    case CGXDILOpStrictNotEqual: return CGXDILBool(!CGXDILStrictEquals(l, r));
    case CGXDILOpLess: case CGXDILOpGreater: case CGXDILOpLessEqual: case CGXDILOpGreaterEqual: {
        id lp = CGXDILToPrimitive(vm, l), rp = CGXDILToPrimitive(vm, r);
        if (!lp || !rp) return nil;
        if (CGXDILIsString(lp) && CGXDILIsString(rp)) {
            NSComparisonResult order = [lp compare:rp options:NSLiteralSearch];
            switch (op) {
            case CGXDILOpLess: return CGXDILBool(order == NSOrderedAscending);
            case CGXDILOpGreater: return CGXDILBool(order == NSOrderedDescending);
            case CGXDILOpLessEqual: return CGXDILBool(order != NSOrderedDescending);
            default: return CGXDILBool(order != NSOrderedAscending);
            }
        }
        double a = CGXDILToNumber(vm, lp), b = CGXDILToNumber(vm, rp);
        switch (op) {
        case CGXDILOpLess: return CGXDILBool(a < b);
        case CGXDILOpGreater: return CGXDILBool(a > b);
        case CGXDILOpLessEqual: return CGXDILBool(a <= b);
        default: return CGXDILBool(a >= b);
        }
    }
    case CGXDILOpBitAnd: return CGXDILNumber(CGXDILToInt32(CGXDILToNumber(vm, l)) & CGXDILToInt32(CGXDILToNumber(vm, r)));
    case CGXDILOpBitOr: return CGXDILNumber(CGXDILToInt32(CGXDILToNumber(vm, l)) | CGXDILToInt32(CGXDILToNumber(vm, r)));
    case CGXDILOpBitXor: return CGXDILNumber(CGXDILToInt32(CGXDILToNumber(vm, l)) ^ CGXDILToInt32(CGXDILToNumber(vm, r)));
    case CGXDILOpShiftLeft:
        return CGXDILNumber((int32_t)((uint32_t)CGXDILToInt32(CGXDILToNumber(vm, l)) << (CGXDILToInt32(CGXDILToNumber(vm, r)) & 31)));
    case CGXDILOpShiftRight:
        return CGXDILNumber(CGXDILToInt32(CGXDILToNumber(vm, l)) >> (CGXDILToInt32(CGXDILToNumber(vm, r)) & 31));
    case CGXDILOpShiftRightUnsigned:
        return CGXDILNumber((uint32_t)CGXDILToInt32(CGXDILToNumber(vm, l)) >> (CGXDILToInt32(CGXDILToNumber(vm, r)) & 31));
    case CGXDILOpIn: {
        NSString *key = CGXDILKeyString(vm, l);
        if (!key) return nil;
        if ([r isKindOfClass:[CGXDILObject class]]) return CGXDILBool([r valueForName:key] != nil);
        if ([r isKindOfClass:[NSArray class]]) {
            NSInteger index = CGXDILIndexOfKey(key);
            return CGXDILBool([key isEqualToString:@"length"] || (index >= 0 && index < (NSInteger)[r count])
                              || [CGXDILArrayMethods objectForKey:key] != nil);
        }
        if ([r isKindOfClass:[CGXDILElement class]] || [r isKindOfClass:[CGXDILFunction class]] || [r isKindOfClass:[CGXDILNative class]])
            return CGXDILBool(CGXDILGet(vm, r, key) != CGXDILU);
        return CGXDILThrow(vm, @"TypeError", @"Cannot use 'in' operator to search for '%@' in %@", key, CGXDILToString(vm, r));
    }
    case CGXDILOpInstanceof: {
        if (!CGXDILIsCallable(r)) return CGXDILThrow(vm, @"TypeError", @"Right-hand side of 'instanceof' is not callable");
        if (![r isKindOfClass:[CGXDILNative class]]) return CGXDILBool(NO);
        int code = ((CGXDILNative *)r)->_code;
        if (code == CGXDILFnArray) return CGXDILBool(CGXDILIsArray(l));
        if (code == CGXDILFnObject)
            return CGXDILBool([l isKindOfClass:[CGXDILObject class]] || CGXDILIsArray(l) || CGXDILIsCallable(l) || [l isKindOfClass:[CGXDILElement class]]);
        if (code == CGXDILFnError) return CGXDILBool([l isKindOfClass:[CGXDILError class]]);
        if (code == CGXDILFnTypeError || code == CGXDILFnRangeError || code == CGXDILFnSyntaxError)
            return CGXDILBool([l isKindOfClass:[CGXDILError class]] && [[l valueForName:@"name"] isEqual:((CGXDILNative *)r)->_name]);
        return CGXDILBool(NO);
    }
    default:
        return CGXDILThrow(vm, @"SyntaxError", @"Unsupported operator");
    }
}

static int CGXDILCompoundOp(int op)
{
    switch (op) {
    case CGXDILOpPlusAssign: return CGXDILOpPlus;
    case CGXDILOpMinusAssign: return CGXDILOpMinus;
    case CGXDILOpStarAssign: return CGXDILOpStar;
    case CGXDILOpSlashAssign: return CGXDILOpSlash;
    case CGXDILOpPercentAssign: return CGXDILOpPercent;
    case CGXDILOpPowerAssign: return CGXDILOpPower;
    case CGXDILOpShiftLeftAssign: return CGXDILOpShiftLeft;
    case CGXDILOpShiftRightAssign: return CGXDILOpShiftRight;
    case CGXDILOpShiftRightUnsignedAssign: return CGXDILOpShiftRightUnsigned;
    case CGXDILOpBitAndAssign: return CGXDILOpBitAnd;
    case CGXDILOpBitOrAssign: return CGXDILOpBitOr;
    case CGXDILOpBitXorAssign: return CGXDILOpBitXor;
    default: return 0;
    }
}

// Reference to an assignable place: a name, or an object with a key.
typedef struct {
    NSString *name;
    id object;
    id key;
} CGXDILRef;

static BOOL CGXDILResolveRef(CGXDILRuntime *vm, CGXDILNode *target, CGXDILEnv *env, CGXDILRef *ref)
{
    ref->name = nil;
    ref->object = nil;
    ref->key = nil;
    if (target->kind == CGXDILNodeIdentifier) {
        ref->name = target->value;
        return YES;
    }
    ref->object = CGXDILEval(vm, target->a, env);
    if (!ref->object) return NO;
    if (target->kind == CGXDILNodeMember) {
        ref->key = target->value;
    } else {
        id key = CGXDILEval(vm, target->b, env);
        if (!key) return NO;
        ref->key = (CGXDILIsString(key) || CGXDILIsNumber(key)) ? key : CGXDILKeyString(vm, key);
        if (!ref->key) return NO;
    }
    return YES;
}

static id CGXDILReadRef(CGXDILRuntime *vm, CGXDILRef *ref, CGXDILEnv *env)
{
    if (ref->name) {
        id v = CGXDILLookup(vm, env, ref->name);
        return v ?: CGXDILThrow(vm, @"ReferenceError", @"%@ is not defined", ref->name);
    }
    return CGXDILGet(vm, ref->object, ref->key);
}

static BOOL CGXDILWriteRef(CGXDILRuntime *vm, CGXDILRef *ref, CGXDILEnv *env, id value)
{
    if (ref->name) return CGXDILAssignName(vm, env, ref->name, value);
    return CGXDILSet(vm, ref->object, ref->key, value);
}

static id CGXDILJSXElement(CGXDILRuntime *vm, id *argv, NSUInteger argc);

static BOOL CGXDILEvalArguments(CGXDILRuntime *vm, CGXDILNode *call, CGXDILEnv *env, NSMutableArray *out)
{
    for (unsigned int i = 0; i < call->count; i++) {
        CGXDILNode *arg = call->items[i];
        if (arg->kind == CGXDILNodeSpread) {
            id value = CGXDILEval(vm, arg->a, env);
            if (!value) return NO;
            NSArray *items = CGXDILIterate(vm, value);
            if (!items) return NO;
            if (!CGXDILCheckArray(vm, [out count] + [items count])) return NO;
            [out addObjectsFromArray:items];
        } else {
            id value = CGXDILEval(vm, arg, env);
            if (!value) return NO;
            [out addObject:value];
        }
    }
    return YES;
}

static id CGXDILConstruct(CGXDILRuntime *vm, id callee, id *argv, NSUInteger argc)
{
    if ([callee isKindOfClass:[CGXDILNative class]]) {
        CGXDILNative *native = callee;
        switch (native->_code) {
        case CGXDILFnError: case CGXDILFnTypeError: case CGXDILFnRangeError: case CGXDILFnSyntaxError:
        case CGXDILFnArray: case CGXDILFnObject:
            return CGXDILCallNative(vm, native, CGXDILU, argv, argc);
        default:
            break;
        }
    }
    return CGXDILThrow(vm, @"TypeError", @"%@ is not a constructor",
                       [callee isKindOfClass:[CGXDILNative class]] ? ((CGXDILNative *)callee)->_name : CGXDILTypeOf(callee));
}

static id CGXDILEval(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    if (!CGXDILTick(vm, n)) return nil;
    if (!CGXDIL_STACK_OK(vm)) return CGXDILFatal(vm, @"Stack limit reached");
    switch (n->kind) {
    case CGXDILNodeLiteral:
        return n->value;
    case CGXDILNodeTemplate: {
        NSMutableString *out = [NSMutableString string];
        for (unsigned int i = 0; i < n->count; i++) {
            CGXDILNode *part = n->items[i];
            NSString *piece;
            if (i % 2 == 0) {
                piece = part->value;
            } else {
                id value = CGXDILEval(vm, part, env);
                if (!value) return nil;
                piece = CGXDILToString(vm, value);
                if (!piece) return nil;
            }
            if (!CGXDILCheckString(vm, [out length] + [piece length])) return nil;
            [out appendString:piece];
        }
        return out;
    }
    case CGXDILNodeIdentifier: {
        id v = CGXDILLookup(vm, env, n->value);
        return v ?: CGXDILThrow(vm, @"ReferenceError", @"%@ is not defined", n->value);
    }
    case CGXDILNodeThis: {
        id v = CGXDILLookup(vm, env, @"this");
        return v ?: CGXDILU;
    }
    case CGXDILNodeArray: {
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:n->count];
        for (unsigned int i = 0; i < n->count; i++) {
            CGXDILNode *item = n->items[i];
            if (item->kind == CGXDILNodeHole) {
                [array addObject:CGXDILU];
            } else if (item->kind == CGXDILNodeSpread) {
                id value = CGXDILEval(vm, item->a, env);
                if (!value) return nil;
                NSArray *items = CGXDILIterate(vm, value);
                if (!items) return nil;
                if (!CGXDILCheckArray(vm, [array count] + [items count])) return nil;
                [array addObjectsFromArray:items];
            } else {
                id value = CGXDILEval(vm, item, env);
                if (!value) return nil;
                [array addObject:value];
            }
        }
        if (!CGXDILCharge(vm, [array count])) return nil;
        return array;
    }
    case CGXDILNodeObject: {
        CGXDILObject *object = [[[CGXDILObject alloc] init] autorelease];
        for (unsigned int i = 0; i < n->count; i++) {
            CGXDILNode *item = n->items[i];
            if (item->kind == CGXDILNodeSpread) {
                id source = CGXDILEval(vm, item->a, env);
                if (!source) return nil;
                if ([source isKindOfClass:[CGXDILObject class]]) {
                    CGXDILObject *from = source;
                    for (NSString *key in [[from->_keys copy] autorelease]) [object setValue:[from valueForName:key] forName:key];
                } else if ([source isKindOfClass:[NSArray class]] || [source isKindOfClass:[NSString class]]) {
                    NSArray *items = CGXDILIterate(vm, source);
                    if (!items) return nil;
                    for (NSUInteger j = 0; j < [items count]; j++)
                        [object setValue:[items objectAtIndex:j] forName:CGXDILNumberString(j)];
                }
                if (!CGXDILCharge(vm, [object count])) return nil;
                continue;
            }
            if (item->flags & CGXDILFlagShorthandDefault)
                return CGXDILThrow(vm, @"SyntaxError", @"Invalid shorthand property initializer");
            NSString *key;
            if (item->flags & CGXDILFlagComputed) {
                id computed = CGXDILEval(vm, item->a, env);
                if (!computed) return nil;
                key = CGXDILKeyString(vm, computed);
                if (!key) return nil;
            } else {
                key = item->a->value;
            }
            id value = CGXDILEval(vm, item->b, env);
            if (!value) return nil;
            [object setValue:value forName:key];
        }
        if (!CGXDILCharge(vm, [object count])) return nil;
        return object;
    }
    case CGXDILNodeFunction:
        return CGXDILMakeFunction(vm, n, env);
    case CGXDILNodeUnary: {
        if (n->op == CGXDILOpTypeof && n->a->kind == CGXDILNodeIdentifier) {
            id v = CGXDILLookup(vm, env, n->a->value);
            return v ? CGXDILTypeOf(v) : @"undefined";
        }
        if (n->op == CGXDILOpDelete) {
            if (n->a->kind != CGXDILNodeMember && n->a->kind != CGXDILNodeIndex) return CGXDILBool(YES);
            CGXDILRef ref;
            if (!CGXDILResolveRef(vm, n->a, env, &ref)) return nil;
            if ([ref.object isKindOfClass:[CGXDILObject class]]) {
                NSString *key = CGXDILKeyString(vm, ref.key);
                if (!key) return nil;
                [ref.object removeName:key];
            } else if (CGXDILIsNullish(ref.object)) {
                return CGXDILThrow(vm, @"TypeError", @"Cannot convert undefined or null to object");
            }
            return CGXDILBool(YES);
        }
        id v = CGXDILEval(vm, n->a, env);
        if (!v) return nil;
        switch (n->op) {
        case CGXDILOpNot: return CGXDILBool(!CGXDILTruthy(v));
        case CGXDILOpMinus: return CGXDILNumber(-CGXDILToNumber(vm, v));
        case CGXDILOpPlus: return CGXDILNumber(CGXDILToNumber(vm, v));
        case CGXDILOpBitNot: return CGXDILNumber(~CGXDILToInt32(CGXDILToNumber(vm, v)));
        case CGXDILOpTypeof: return CGXDILTypeOf(v);
        case CGXDILOpVoid: return CGXDILU;
        default: return CGXDILThrow(vm, @"SyntaxError", @"Unsupported operator");
        }
    }
    case CGXDILNodeUpdate: {
        CGXDILRef ref;
        if (!CGXDILResolveRef(vm, n->a, env, &ref)) return nil;
        id current = CGXDILReadRef(vm, &ref, env);
        if (!current) return nil;
        double old = CGXDILToNumber(vm, current);
        double updated = n->op == CGXDILOpIncrement ? old + 1 : old - 1;
        id result = CGXDILNumber(updated);
        if (!CGXDILWriteRef(vm, &ref, env, result)) return nil;
        return (n->flags & CGXDILFlagPrefix) ? result : CGXDILNumber(old);
    }
    case CGXDILNodeBinary: {
        id l = CGXDILEval(vm, n->a, env);
        if (!l) return nil;
        id r = CGXDILEval(vm, n->b, env);
        if (!r) return nil;
        return CGXDILBinary(vm, n->op, l, r);
    }
    case CGXDILNodeLogical: {
        id l = CGXDILEval(vm, n->a, env);
        if (!l) return nil;
        if (n->op == CGXDILOpAnd) return CGXDILTruthy(l) ? CGXDILEval(vm, n->b, env) : l;
        if (n->op == CGXDILOpOr) return CGXDILTruthy(l) ? l : CGXDILEval(vm, n->b, env);
        return CGXDILIsNullish(l) ? CGXDILEval(vm, n->b, env) : l;
    }
    case CGXDILNodeConditional: {
        id test = CGXDILEval(vm, n->a, env);
        if (!test) return nil;
        return CGXDILEval(vm, CGXDILTruthy(test) ? n->b : n->c, env);
    }
    case CGXDILNodeAssign: {
        if (n->a->kind == CGXDILNodeArrayPattern || n->a->kind == CGXDILNodeObjectPattern) {
            id value = CGXDILEval(vm, n->b, env);
            if (!value) return nil;
            return CGXDILBind(vm, n->a, value, env, CGXDILBindAssign) ? value : nil;
        }
        CGXDILRef ref;
        if (!CGXDILResolveRef(vm, n->a, env, &ref)) return nil;
        id value;
        if (n->op == CGXDILOpAssign) {
            value = CGXDILEval(vm, n->b, env);
        } else if (n->op == CGXDILOpAndAssign || n->op == CGXDILOpOrAssign || n->op == CGXDILOpNullishAssign) {
            id current = CGXDILReadRef(vm, &ref, env);
            if (!current) return nil;
            BOOL assign = n->op == CGXDILOpAndAssign ? CGXDILTruthy(current)
                : n->op == CGXDILOpOrAssign ? !CGXDILTruthy(current) : CGXDILIsNullish(current);
            if (!assign) return current;
            value = CGXDILEval(vm, n->b, env);
        } else {
            id current = CGXDILReadRef(vm, &ref, env);
            if (!current) return nil;
            id right = CGXDILEval(vm, n->b, env);
            if (!right) return nil;
            value = CGXDILBinary(vm, CGXDILCompoundOp(n->op), current, right);
        }
        if (!value) return nil;
        return CGXDILWriteRef(vm, &ref, env, value) ? value : nil;
    }
    case CGXDILNodeSequence: {
        id value = CGXDILU;
        for (unsigned int i = 0; i < n->count; i++) {
            value = CGXDILEval(vm, n->items[i], env);
            if (!value) return nil;
        }
        return value;
    }
    case CGXDILNodeMember:
    case CGXDILNodeIndex: {
        id object = CGXDILEval(vm, n->a, env);
        if (!object || object == CGXDILChainBreak) return object;
        if ((n->flags & CGXDILFlagOptional) && CGXDILIsNullish(object)) return CGXDILChainBreak;
        id key;
        if (n->kind == CGXDILNodeMember) {
            key = n->value;
        } else {
            key = CGXDILEval(vm, n->b, env);
            if (!key) return nil;
            if (!CGXDILIsString(key) && !CGXDILIsNumber(key)) key = CGXDILKeyString(vm, key);
            if (!key) return nil;
        }
        vm->_pos = n->pos;
        return CGXDILGet(vm, object, key);
    }
    case CGXDILNodeCall: {
        CGXDILNode *calleeNode = n->a;
        id callee, thisValue = CGXDILU;
        if (calleeNode->kind == CGXDILNodeMember || calleeNode->kind == CGXDILNodeIndex) {
            id object = CGXDILEval(vm, calleeNode->a, env);
            if (!object || object == CGXDILChainBreak) return object;
            if ((calleeNode->flags & CGXDILFlagOptional) && CGXDILIsNullish(object)) return CGXDILChainBreak;
            id key;
            if (calleeNode->kind == CGXDILNodeMember) {
                key = calleeNode->value;
            } else {
                key = CGXDILEval(vm, calleeNode->b, env);
                if (!key) return nil;
                if (!CGXDILIsString(key) && !CGXDILIsNumber(key)) key = CGXDILKeyString(vm, key);
                if (!key) return nil;
            }
            vm->_pos = calleeNode->pos;
            callee = CGXDILGet(vm, object, key);
            thisValue = object;
        } else {
            callee = CGXDILEval(vm, calleeNode, env);
        }
        if (!callee || callee == CGXDILChainBreak) return callee;
        if ((n->flags & CGXDILFlagOptional) && CGXDILIsNullish(callee)) return CGXDILChainBreak;
        NSMutableArray *args = [NSMutableArray arrayWithCapacity:n->count];
        if (!CGXDILEvalArguments(vm, n, env, args)) return nil;
        vm->_pos = n->pos;
        if (!CGXDILIsCallable(callee)) return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", CGXDILDescribe(calleeNode));
        NSUInteger argc = [args count];
        id stackArgs[8];
        id *argv = argc <= 8 ? stackArgs : malloc(sizeof(id) * argc);
        if (!argv) return CGXDILFatal(vm, @"Out of memory");
        [args getObjects:argv range:NSMakeRange(0, argc)];
        id result = CGXDILCall(vm, callee, thisValue, argv, argc);
        if (argv != stackArgs) free(argv);
        return result;
    }
    case CGXDILNodeNew: {
        id callee = CGXDILEval(vm, n->a, env);
        if (!callee) return nil;
        NSMutableArray *args = [NSMutableArray arrayWithCapacity:n->count];
        if (!CGXDILEvalArguments(vm, n, env, args)) return nil;
        NSUInteger argc = [args count];
        id *argv = malloc(sizeof(id) * (argc + 1));
        if (!argv) return CGXDILFatal(vm, @"Out of memory");
        [args getObjects:argv range:NSMakeRange(0, argc)];
        vm->_pos = n->pos;
        id result = CGXDILConstruct(vm, callee, argv, argc);
        free(argv);
        return result;
    }
    case CGXDILNodeChain: {
        id value = CGXDILEval(vm, n->a, env);
        return value == CGXDILChainBreak ? CGXDILU : value;
    }
    case CGXDILNodeSpread:
        return CGXDILThrow(vm, @"SyntaxError", @"Unexpected spread");
    default:
        return CGXDILThrow(vm, @"SyntaxError", @"Unexpected expression");
    }
}

static BOOL CGXDILExecBlock(CGXDILRuntime *vm, CGXDILNode *block, CGXDILEnv *env)
{
    if (!(block->flags & CGXDILFlagLexical)) return CGXDILExecList(vm, block->items, block->count, env);
    CGXDILEnv *inner = [[CGXDILEnv alloc] initWithParent:env functionScope:NO];
    BOOL ok = CGXDILExecList(vm, block->items, block->count, inner);
    [inner release];
    return ok;
}

// After a loop body: YES to continue looping, NO to stop; *failed when the
// stop is an abrupt completion that must propagate.
static BOOL CGXDILLoopContinues(CGXDILRuntime *vm, BOOL bodyOK, BOOL *failed)
{
    if (bodyOK) return YES;
    if (vm->_abrupt == CGXDILAbruptBreak) {
        CGXDILClearAbrupt(vm);
        return NO;
    }
    if (vm->_abrupt == CGXDILAbruptContinue) {
        CGXDILClearAbrupt(vm);
        return YES;
    }
    *failed = YES;
    return NO;
}

static BOOL CGXDILExecFor(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    BOOL lexical = n->a && n->a->kind == CGXDILNodeVar && n->a->op != CGXDILOpVar;
    CGXDILEnv *iteration = lexical ? [[CGXDILEnv alloc] initWithParent:env functionScope:NO] : [env retain];
    BOOL failed = NO;
    if (n->a && !CGXDILExec(vm, n->a, iteration)) failed = YES;
    while (!failed) {
        BOOL stop = NO;
        @autoreleasepool {
            if (!CGXDILTick(vm, n)) {
                failed = YES;
            } else {
                id test = n->b ? CGXDILEval(vm, n->b, iteration) : (id)kCFBooleanTrue;
                if (!test) failed = YES;
                else if (!CGXDILTruthy(test)) stop = YES;
                else {
                    BOOL ok = CGXDILExec(vm, n->d, iteration);
                    if (!CGXDILLoopContinues(vm, ok, &failed)) stop = YES;
                    else {
                        if (lexical && iteration->_registered) {
                            // A closure kept this iteration's bindings; give the next one its own copy.
                            CGXDILEnv *next = [[CGXDILEnv alloc] initWithParent:env functionScope:NO];
                            [next->_vars addEntriesFromDictionary:iteration->_vars];
                            if (iteration->_constants) next->_constants = [iteration->_constants mutableCopy];
                            [iteration release];
                            iteration = next;
                        }
                        if (n->c && !CGXDILEval(vm, n->c, iteration)) failed = YES;
                    }
                }
            }
        }
        if (stop) break;
    }
    [iteration release];
    return !failed;
}

static BOOL CGXDILExecForOf(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    id iterable = CGXDILEval(vm, n->b, env);
    if (!iterable) return NO;
    NSArray *items;
    BOOL live = NO;
    if (n->op == CGXDILOpIn) {
        NSMutableArray *keys = [NSMutableArray array];
        if ([iterable isKindOfClass:[CGXDILObject class]]) [keys addObjectsFromArray:((CGXDILObject *)iterable)->_keys];
        else if ([iterable isKindOfClass:[NSArray class]] || [iterable isKindOfClass:[NSString class]]) {
            NSUInteger count = [iterable isKindOfClass:[NSArray class]] ? [iterable count] : [iterable length];
            for (NSUInteger i = 0; i < count; i++) [keys addObject:CGXDILNumberString(i)];
        }
        items = keys;
    } else {
        items = CGXDILIterate(vm, iterable);
        if (!items) return NO;
        live = [iterable isKindOfClass:[NSArray class]];
    }
    CGXDILNode *target = n->a;
    int mode = CGXDILBindAssign;
    if (target->kind == CGXDILNodeVar) {
        mode = target->op == CGXDILOpVar ? CGXDILBindVar : target->op == CGXDILOpLet ? CGXDILBindLet : CGXDILBindConst;
        target = target->items[0]->a;
    }
    BOOL failed = NO;
    for (NSUInteger i = 0; !failed && i < [items count]; i++) {
        BOOL stop = NO;
        @autoreleasepool {
            id item = live ? CGXDILRetained([items objectAtIndex:i]) : [items objectAtIndex:i];
            if (!CGXDILTick(vm, n)) {
                failed = YES;
            } else {
                BOOL scoped = mode == CGXDILBindLet || mode == CGXDILBindConst;
                CGXDILEnv *iteration = scoped ? [[CGXDILEnv alloc] initWithParent:env functionScope:NO] : [env retain];
                if (!CGXDILBind(vm, target, item, iteration, mode)) failed = YES;
                else {
                    BOOL ok = CGXDILExec(vm, n->d, iteration);
                    if (!CGXDILLoopContinues(vm, ok, &failed)) stop = YES;
                }
                [iteration release];
            }
        }
        if (stop) break;
    }
    return !failed;
}

static BOOL CGXDILExecWhile(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env, BOOL testFirst)
{
    BOOL failed = NO;
    BOOL first = YES;
    while (!failed) {
        BOOL stop = NO;
        @autoreleasepool {
            if (!CGXDILTick(vm, n)) {
                failed = YES;
            } else {
                if (testFirst || !first) {
                    id test = CGXDILEval(vm, n->a, env);
                    if (!test) failed = YES;
                    else if (!CGXDILTruthy(test)) stop = YES;
                }
                first = NO;
                if (!failed && !stop) {
                    BOOL ok = CGXDILExec(vm, n->d, env);
                    if (!CGXDILLoopContinues(vm, ok, &failed)) stop = YES;
                }
            }
        }
        if (stop) break;
    }
    return !failed;
}

static BOOL CGXDILExecTry(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    BOOL ok = CGXDILExecBlock(vm, n->a, env);
    if (!ok && vm->_abrupt == CGXDILAbruptThrow && n->c) {
        id exception = CGXDILRetained(vm->_abruptValue ?: CGXDILU);
        CGXDILClearAbrupt(vm);
        CGXDILEnv *scope = [[CGXDILEnv alloc] initWithParent:env functionScope:NO];
        ok = !n->b || CGXDILBind(vm, n->b, exception, scope, CGXDILBindLet);
        if (ok) ok = CGXDILExecBlock(vm, n->c, scope);
        [scope release];
    }
    if (n->d && vm->_abrupt != CGXDILAbruptFatal) {
        int savedKind = vm->_abrupt;
        id savedValue = CGXDILRetained(vm->_abruptValue);
        unsigned int savedPos = vm->_abruptPos;
        CGXDILClearAbrupt(vm);
        if (!CGXDILExecBlock(vm, n->d, env)) return NO;
        if (savedKind) {
            CGXDILSetAbrupt(vm, savedKind, savedValue);
            vm->_abruptPos = savedPos;
            return NO;
        }
        return ok;
    }
    return ok;
}

static BOOL CGXDILExecSwitch(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    id value = CGXDILEval(vm, n->a, env);
    if (!value) return NO;
    NSInteger start = -1, fallback = -1;
    for (unsigned int i = 0; i < n->count && start < 0; i++) {
        CGXDILNode *clause = n->items[i];
        if (!clause->a) {
            fallback = i;
            continue;
        }
        id test = CGXDILEval(vm, clause->a, env);
        if (!test) return NO;
        if (CGXDILStrictEquals(value, test)) start = i;
    }
    if (start < 0) start = fallback;
    if (start < 0) return YES;
    CGXDILEnv *scope = [[CGXDILEnv alloc] initWithParent:env functionScope:NO];
    for (unsigned int i = 0; i < n->count; i++) CGXDILHoist(vm, n->items[i]->items, n->items[i]->count, scope);
    BOOL ok = vm->_abrupt == CGXDILAbruptNone;
    for (NSInteger i = start; ok && i < (NSInteger)n->count; i++) {
        CGXDILNode *clause = n->items[i];
        for (unsigned int j = 0; ok && j < clause->count; j++) ok = CGXDILExec(vm, clause->items[j], scope);
    }
    [scope release];
    if (!ok && vm->_abrupt == CGXDILAbruptBreak) {
        CGXDILClearAbrupt(vm);
        ok = YES;
    }
    return ok;
}

static BOOL CGXDILExec(CGXDILRuntime *vm, CGXDILNode *n, CGXDILEnv *env)
{
    if (!CGXDILTick(vm, n)) return NO;
    if (!CGXDIL_STACK_OK(vm)) {
        CGXDILFatal(vm, @"Stack limit reached");
        return NO;
    }
    switch (n->kind) {
    case CGXDILNodeExpression:
        return CGXDILEval(vm, n->a, env) != nil;
    case CGXDILNodeVar: {
        int mode = n->op == CGXDILOpVar ? CGXDILBindVar : n->op == CGXDILOpLet ? CGXDILBindLet : CGXDILBindConst;
        for (unsigned int i = 0; i < n->count; i++) {
            CGXDILNode *declarator = n->items[i];
            if (!declarator->b && mode == CGXDILBindVar) {
                CGXDILEnv *scope = env;
                while (scope->_parent && !scope->_functionScope) scope = scope->_parent;
                if ([scope->_vars objectForKey:declarator->a->value]) continue;
            }
            id value = declarator->b ? CGXDILEval(vm, declarator->b, env) : CGXDILU;
            if (!value) return NO;
            if (!CGXDILBind(vm, declarator->a, value, env, mode)) return NO;
        }
        return YES;
    }
    case CGXDILNodeFunctionDecl:
    case CGXDILNodeEmpty:
        return YES;
    case CGXDILNodeReturn: {
        id value = n->a ? CGXDILEval(vm, n->a, env) : CGXDILU;
        if (!value) return NO;
        CGXDILSetAbrupt(vm, CGXDILAbruptReturn, value);
        return NO;
    }
    case CGXDILNodeIf: {
        id test = CGXDILEval(vm, n->a, env);
        if (!test) return NO;
        if (CGXDILTruthy(test)) return CGXDILExec(vm, n->b, env);
        return n->c ? CGXDILExec(vm, n->c, env) : YES;
    }
    case CGXDILNodeBlock:
        return CGXDILExecBlock(vm, n, env);
    case CGXDILNodeFor:
        return CGXDILExecFor(vm, n, env);
    case CGXDILNodeForOf:
        return CGXDILExecForOf(vm, n, env);
    case CGXDILNodeWhile:
        return CGXDILExecWhile(vm, n, env, YES);
    case CGXDILNodeDoWhile:
        return CGXDILExecWhile(vm, n, env, NO);
    case CGXDILNodeBreak:
        CGXDILSetAbrupt(vm, CGXDILAbruptBreak, nil);
        return NO;
    case CGXDILNodeContinue:
        CGXDILSetAbrupt(vm, CGXDILAbruptContinue, nil);
        return NO;
    case CGXDILNodeThrow: {
        id value = CGXDILEval(vm, n->a, env);
        if (!value) return NO;
        CGXDILSetAbrupt(vm, CGXDILAbruptThrow, value);
        vm->_abruptPos = n->pos;
        return NO;
    }
    case CGXDILNodeTry:
        return CGXDILExecTry(vm, n, env);
    case CGXDILNodeSwitch:
        return CGXDILExecSwitch(vm, n, env);
    default:
        CGXDILThrow(vm, @"SyntaxError", @"Unexpected statement");
        return NO;
    }
}

#pragma mark - Built-ins

#define CGXDIL_ARG(i) ((i) < argc ? argv[(i)] : CGXDILU)

static NSString *CGXDILTrimString(NSString *s, BOOL leading, BOOL trailing)
{
    NSUInteger length = [s length], start = 0, end = length;
    while (leading && start < end) {
        unichar c = [s characterAtIndex:start];
        if (!(c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 0x0B || c == 0x0C || c == 0xA0 || c == 0xFEFF
              || c == 0x1680 || (c >= 0x2000 && c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000))
            break;
        start++;
    }
    while (trailing && end > start) {
        unichar c = [s characterAtIndex:end - 1];
        if (!(c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == 0x0B || c == 0x0C || c == 0xA0 || c == 0xFEFF
              || c == 0x1680 || (c >= 0x2000 && c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000))
            break;
        end--;
    }
    return [s substringWithRange:NSMakeRange(start, end - start)];
}

// Relative index (negative counts from the end), clamped to [0, length].
static NSUInteger CGXDILRelativeIndex(CGXDILRuntime *vm, id value, NSUInteger length, NSUInteger fallback)
{
    if (value == CGXDILU) return fallback;
    double d = CGXDILToInteger(vm, value);
    if (d < 0) d = d + length < 0 ? 0 : d + length;
    if (d > length) d = length;
    return (NSUInteger)d;
}

static NSUInteger CGXDILClampIndex(CGXDILRuntime *vm, id value, NSUInteger length, NSUInteger fallback)
{
    if (value == CGXDILU) return fallback;
    double d = CGXDILToInteger(vm, value);
    if (d < 0) d = 0;
    if (d > length) d = length;
    return (NSUInteger)d;
}

static NSString *CGXDILRepeat(CGXDILRuntime *vm, NSString *s, NSUInteger count)
{
    if (!count || ![s length]) return @"";
    if ((double)[s length] * count > CGXDILMaxString) {
        CGXDILFatal(vm, @"String is too long");
        return nil;
    }
    if (!CGXDILCharge(vm, [s length] * count)) return nil;
    NSMutableString *out = [NSMutableString stringWithCapacity:[s length] * count];
    for (NSUInteger i = 0; i < count; i++) [out appendString:s];
    return out;
}

static NSString *CGXDILPad(CGXDILRuntime *vm, NSString *s, id lengthValue, id fillValue, BOOL atStart)
{
    double target = CGXDILToInteger(vm, lengthValue);
    NSUInteger length = [s length];
    if (target <= length) return s;
    if (target > CGXDILMaxString) {
        CGXDILFatal(vm, @"String is too long");
        return nil;
    }
    NSString *fill = fillValue == CGXDILU ? @" " : CGXDILToString(vm, fillValue);
    if (!fill) return nil;
    if (![fill length]) return s;
    NSUInteger needed = (NSUInteger)target - length;
    if (!CGXDILCharge(vm, (NSUInteger)target)) return nil;
    NSMutableString *padding = [NSMutableString stringWithCapacity:needed];
    while ([padding length] < needed) [padding appendString:fill];
    [padding deleteCharactersInRange:NSMakeRange(needed, [padding length] - needed)];
    return atStart ? [padding stringByAppendingString:s] : [s stringByAppendingString:padding];
}

static NSString *CGXDILExpandReplacement(NSString *replacement, NSString *match, NSString *subject, NSUInteger position)
{
    if ([replacement rangeOfString:@"$"].location == NSNotFound) return replacement;
    NSMutableString *out = [NSMutableString string];
    NSUInteger length = [replacement length];
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [replacement characterAtIndex:i];
        if (c == '$' && i + 1 < length) {
            unichar next = [replacement characterAtIndex:i + 1];
            if (next == '$') { [out appendString:@"$"]; i++; continue; }
            if (next == '&') { [out appendString:match]; i++; continue; }
            if (next == '`') { [out appendString:[subject substringToIndex:position]]; i++; continue; }
            if (next == '\'') { [out appendString:[subject substringFromIndex:position + [match length]]]; i++; continue; }
        }
        [out appendFormat:@"%C", c];
    }
    return out;
}

static id CGXDILReplace(CGXDILRuntime *vm, NSString *s, id patternValue, id replacementValue, BOOL all)
{
    NSString *pattern = CGXDILToString(vm, patternValue);
    if (!pattern) return nil;
    BOOL functional = CGXDILIsCallable(replacementValue);
    NSString *replacement = functional ? nil : CGXDILToString(vm, replacementValue);
    if (!functional && !replacement) return nil;
    NSMutableString *out = [NSMutableString string];
    NSUInteger length = [s length], at = 0;
    BOOL done = NO;
    while (!done) {
        NSRange found;
        if (![pattern length]) found = at <= length ? NSMakeRange(at, 0) : NSMakeRange(NSNotFound, 0);
        else found = at <= length ? [s rangeOfString:pattern options:NSLiteralSearch range:NSMakeRange(at, length - at)] : NSMakeRange(NSNotFound, 0);
        if (found.location == NSNotFound) break;
        [out appendString:[s substringWithRange:NSMakeRange(at, found.location - at)]];
        NSString *piece;
        if (functional) {
            id result = CGXDILCall3(vm, replacementValue, pattern, CGXDILNumber(found.location), s);
            if (!result) return nil;
            piece = CGXDILToString(vm, result);
        } else {
            piece = CGXDILExpandReplacement(replacement, pattern, s, found.location);
        }
        if (!piece) return nil;
        if (!CGXDILCheckString(vm, [out length] + [piece length])) return nil;
        [out appendString:piece];
        if (![pattern length]) {
            if (found.location < length) [out appendString:[s substringWithRange:NSMakeRange(found.location, 1)]];
            at = found.location + 1;
        } else {
            at = found.location + found.length;
        }
        if (!all || at > length) done = YES;
    }
    if (at <= length) [out appendString:[s substringFromIndex:at]];
    if (!CGXDILCheckString(vm, [out length])) return nil;
    return out;
}

static id CGXDILStringMethod(CGXDILRuntime *vm, int code, NSString *s, id *argv, NSUInteger argc)
{
    NSUInteger length = [s length];
    switch (code) {
    case CGXDILFnStringToUpperCase: return [s uppercaseString];
    case CGXDILFnStringToLowerCase: return [s lowercaseString];
    case CGXDILFnStringTrim: return CGXDILTrimString(s, YES, YES);
    case CGXDILFnStringTrimStart: return CGXDILTrimString(s, YES, NO);
    case CGXDILFnStringTrimEnd: return CGXDILTrimString(s, NO, YES);
    case CGXDILFnStringSlice: {
        NSUInteger start = CGXDILRelativeIndex(vm, CGXDIL_ARG(0), length, 0);
        NSUInteger end = CGXDILRelativeIndex(vm, CGXDIL_ARG(1), length, length);
        return start < end ? [s substringWithRange:NSMakeRange(start, end - start)] : @"";
    }
    case CGXDILFnStringSubstring: {
        NSUInteger start = CGXDILClampIndex(vm, CGXDIL_ARG(0), length, 0);
        NSUInteger end = CGXDILClampIndex(vm, CGXDIL_ARG(1), length, length);
        if (start > end) { NSUInteger t = start; start = end; end = t; }
        return [s substringWithRange:NSMakeRange(start, end - start)];
    }
    case CGXDILFnStringSubstr: {
        NSUInteger start = CGXDILRelativeIndex(vm, CGXDIL_ARG(0), length, 0);
        double count = CGXDIL_ARG(1) == CGXDILU ? (double)length : CGXDILToInteger(vm, CGXDIL_ARG(1));
        if (count <= 0) return @"";
        NSUInteger end = start + count > length ? length : start + (NSUInteger)count;
        return [s substringWithRange:NSMakeRange(start, end - start)];
    }
    case CGXDILFnStringPadStart: return CGXDILPad(vm, s, CGXDIL_ARG(0), CGXDIL_ARG(1), YES);
    case CGXDILFnStringPadEnd: return CGXDILPad(vm, s, CGXDIL_ARG(0), CGXDIL_ARG(1), NO);
    case CGXDILFnStringSplit: {
        double limit = CGXDIL_ARG(1) == CGXDILU ? 4294967295.0 : CGXDILToInteger(vm, CGXDIL_ARG(1));
        NSMutableArray *parts = [NSMutableArray array];
        if (limit <= 0) return parts;
        if (CGXDIL_ARG(0) == CGXDILU) {
            [parts addObject:s];
            return parts;
        }
        NSString *separator = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!separator) return nil;
        if (![separator length]) {
            if (!CGXDILCheckArray(vm, length)) return nil;
            for (NSUInteger i = 0; i < length && [parts count] < limit; i++)
                [parts addObject:[s substringWithRange:NSMakeRange(i, 1)]];
            return parts;
        }
        NSArray *all = [s componentsSeparatedByString:separator];
        if (!CGXDILCheckArray(vm, [all count])) return nil;
        for (NSString *part in all) {
            if ([parts count] >= limit) break;
            [parts addObject:part];
        }
        return parts;
    }
    case CGXDILFnStringIncludes:
    case CGXDILFnStringIndexOf: {
        NSString *search = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!search) return nil;
        NSUInteger from = CGXDILClampIndex(vm, CGXDIL_ARG(1), length, 0);
        NSRange found = [search length] ? [s rangeOfString:search options:NSLiteralSearch range:NSMakeRange(from, length - from)]
                                        : NSMakeRange(from, 0);
        if (code == CGXDILFnStringIncludes) return CGXDILBool(found.location != NSNotFound);
        return CGXDILNumber(found.location == NSNotFound ? -1 : (double)found.location);
    }
    case CGXDILFnStringLastIndexOf: {
        NSString *search = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!search) return nil;
        double fromValue = CGXDILToNumber(vm, CGXDIL_ARG(1));
        NSUInteger from = isnan(fromValue) ? length : CGXDILClampIndex(vm, CGXDIL_ARG(1), length, length);
        NSUInteger end = from + [search length] > length ? length : from + [search length];
        if (![search length]) return CGXDILNumber(from);
        NSRange found = [s rangeOfString:search options:NSLiteralSearch | NSBackwardsSearch range:NSMakeRange(0, end)];
        return CGXDILNumber(found.location == NSNotFound ? -1 : (double)found.location);
    }
    case CGXDILFnStringStartsWith: {
        NSString *search = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!search) return nil;
        NSUInteger from = CGXDILClampIndex(vm, CGXDIL_ARG(1), length, 0);
        if (from + [search length] > length) return CGXDILBool(NO);
        return CGXDILBool([[s substringWithRange:NSMakeRange(from, [search length])] isEqualToString:search]);
    }
    case CGXDILFnStringEndsWith: {
        NSString *search = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!search) return nil;
        NSUInteger end = CGXDILClampIndex(vm, CGXDIL_ARG(1), length, length);
        if ([search length] > end) return CGXDILBool(NO);
        return CGXDILBool([[s substringWithRange:NSMakeRange(end - [search length], [search length])] isEqualToString:search]);
    }
    case CGXDILFnStringReplace: return CGXDILReplace(vm, s, CGXDIL_ARG(0), CGXDIL_ARG(1), NO);
    case CGXDILFnStringReplaceAll: return CGXDILReplace(vm, s, CGXDIL_ARG(0), CGXDIL_ARG(1), YES);
    case CGXDILFnStringRepeat: {
        double count = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (count < 0 || isinf(count)) return CGXDILThrow(vm, @"RangeError", @"Invalid count value: %@", CGXDILNumberString(count));
        if (count * length > CGXDILMaxString) return CGXDILFatal(vm, @"String is too long");
        return CGXDILRepeat(vm, s, (NSUInteger)count);
    }
    case CGXDILFnStringCharAt: {
        double index = CGXDILToInteger(vm, CGXDIL_ARG(0));
        return index >= 0 && index < length ? [s substringWithRange:NSMakeRange((NSUInteger)index, 1)] : @"";
    }
    case CGXDILFnStringCharCodeAt: {
        double index = CGXDILToInteger(vm, CGXDIL_ARG(0));
        return CGXDILNumber(index >= 0 && index < length ? [s characterAtIndex:(NSUInteger)index] : NAN);
    }
    case CGXDILFnStringCodePointAt: {
        double index = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (index < 0 || index >= length) return CGXDILU;
        unichar c = [s characterAtIndex:(NSUInteger)index];
        if (c >= 0xD800 && c <= 0xDBFF && index + 1 < length) {
            unichar d = [s characterAtIndex:(NSUInteger)index + 1];
            if (d >= 0xDC00 && d <= 0xDFFF) return CGXDILNumber(0x10000 + ((c - 0xD800) << 10) + (d - 0xDC00));
        }
        return CGXDILNumber(c);
    }
    case CGXDILFnStringAt: {
        double index = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (index < 0) index += length;
        return index >= 0 && index < length ? [s substringWithRange:NSMakeRange((NSUInteger)index, 1)] : CGXDILU;
    }
    case CGXDILFnStringConcat: {
        NSString *out = s;
        for (NSUInteger i = 0; i < argc; i++) {
            NSString *part = CGXDILToString(vm, argv[i]);
            if (!part) return nil;
            out = CGXDILConcat(vm, out, part);
            if (!out) return nil;
        }
        return out;
    }
    case CGXDILFnStringLocaleCompare: {
        NSString *other = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!other) return nil;
        return CGXDILNumber([s localizedCompare:other]);
    }
    case CGXDILFnStringToString: return s;
    case CGXDILFnStringNormalize: {
        NSString *form = CGXDIL_ARG(0) == CGXDILU ? @"NFC" : CGXDILToString(vm, CGXDIL_ARG(0));
        if ([form isEqualToString:@"NFC"]) return [s precomposedStringWithCanonicalMapping];
        if ([form isEqualToString:@"NFD"]) return [s decomposedStringWithCanonicalMapping];
        if ([form isEqualToString:@"NFKC"]) return [s precomposedStringWithCompatibilityMapping];
        if ([form isEqualToString:@"NFKD"]) return [s decomposedStringWithCompatibilityMapping];
        return CGXDILThrow(vm, @"RangeError", @"The normalization form should be one of NFC, NFD, NFKC, NFKD.");
    }
    default:
        return CGXDILThrow(vm, @"TypeError", @"Unsupported string method");
    }
}

static int CGXDILFractionOption(CGXDILRuntime *vm, id options, NSString *name, int fallback)
{
    if (![options isKindOfClass:[CGXDILObject class]]) return fallback;
    id value = [options valueForName:name];
    if (!value || value == CGXDILU) return fallback;
    double d = CGXDILToInteger(vm, value);
    if (d < 0 || d > 100) return -1;
    return (int)d;
}

static id CGXDILNumberMethod(CGXDILRuntime *vm, int code, double x, id *argv, NSUInteger argc)
{
    switch (code) {
    case CGXDILFnNumberToFixed: {
        double digits = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (digits < 0 || digits > 100) return CGXDILThrow(vm, @"RangeError", @"toFixed() digits argument must be between 0 and 100");
        return CGXDILNumberFixed(x, (int)digits);
    }
    case CGXDILFnNumberToPrecision: {
        if (CGXDIL_ARG(0) == CGXDILU) return CGXDILNumberString(x);
        double precision = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (!isfinite(x)) return CGXDILNumberString(x);
        if (precision < 1 || precision > 100) return CGXDILThrow(vm, @"RangeError", @"toPrecision() argument must be between 1 and 100");
        return CGXDILNumberPrecision(x, (int)precision);
    }
    case CGXDILFnNumberToString: {
        if (CGXDIL_ARG(0) == CGXDILU) return CGXDILNumberString(x);
        double radix = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (radix < 2 || radix > 36) return CGXDILThrow(vm, @"RangeError", @"toString() radix must be between 2 and 36");
        return CGXDILNumberRadixString(x, (int)radix);
    }
    case CGXDILFnNumberToLocaleString: {
        id localeValue = CGXDIL_ARG(0);
        if ([localeValue isKindOfClass:[NSArray class]]) localeValue = [localeValue count] ? [localeValue objectAtIndex:0] : CGXDILU;
        NSString *locale = CGXDILIsString(localeValue) ? localeValue : @"en-US";
        id options = CGXDIL_ARG(1);
        int minimum = CGXDILFractionOption(vm, options, @"minimumFractionDigits", 0);
        int maximum = CGXDILFractionOption(vm, options, @"maximumFractionDigits", minimum > 3 ? minimum : 3);
        if (minimum < 0 || maximum < 0 || maximum < minimum)
            return CGXDILThrow(vm, @"RangeError", @"maximumFractionDigits value is out of range.");
        return CGXDILNumberLocale(x, locale, minimum, maximum);
    }
    case CGXDILFnValueOf:
        return CGXDILNumber(x);
    default:
        return CGXDILThrow(vm, @"TypeError", @"Unsupported number method");
    }
}

// Stable bottom-up merge sort with a script comparator.
static BOOL CGXDILSortCompare(CGXDILRuntime *vm, id comparator, id a, id b, BOOL *after)
{
    if (comparator == CGXDILU) {
        if (a == CGXDILU || b == CGXDILU) {
            *after = a == CGXDILU && b != CGXDILU;
            return YES;
        }
        NSString *as = CGXDILToString(vm, a), *bs = CGXDILToString(vm, b);
        if (!as || !bs) return NO;
        *after = [as compare:bs options:NSLiteralSearch] == NSOrderedDescending;
        return YES;
    }
    id argv[2] = { a, b };
    id result = CGXDILCall(vm, comparator, CGXDILU, argv, 2);
    if (!result) return NO;
    *after = CGXDILToNumber(vm, result) > 0;
    return YES;
}

static NSMutableArray *CGXDILSorted(CGXDILRuntime *vm, NSArray *source, id comparator)
{
    if (comparator != CGXDILU && !CGXDILIsCallable(comparator)) {
        CGXDILThrow(vm, @"TypeError", @"The comparison function must be either a function or undefined");
        return nil;
    }
    NSArray *snapshot = [[source copy] autorelease];
    NSUInteger count = [snapshot count];
    NSMutableArray *result = [NSMutableArray arrayWithArray:snapshot];
    if (count < 2) return result;
    id *a = malloc(sizeof(id) * count), *b = malloc(sizeof(id) * count);
    if (!a || !b) {
        free(a);
        free(b);
        CGXDILFatal(vm, @"Out of memory");
        return nil;
    }
    [snapshot getObjects:a range:NSMakeRange(0, count)];
    BOOL ok = YES;
    for (NSUInteger width = 1; ok && width < count; width *= 2) {
        for (NSUInteger left = 0; ok && left < count; left += 2 * width) {
            NSUInteger middle = left + width < count ? left + width : count;
            NSUInteger right = left + 2 * width < count ? left + 2 * width : count;
            NSUInteger i = left, j = middle, k = left;
            while (i < middle && j < right) {
                BOOL after = NO;
                if (!CGXDILSortCompare(vm, comparator, a[i], a[j], &after)) { ok = NO; break; }
                b[k++] = after ? a[j++] : a[i++];
            }
            if (!ok) break;
            while (i < middle) b[k++] = a[i++];
            while (j < right) b[k++] = a[j++];
        }
        id *t = a; a = b; b = t;
    }
    if (ok) {
        [result removeAllObjects];
        for (NSUInteger i = 0; i < count; i++) [result addObject:a[i]];
    }
    free(a);
    free(b);
    return ok ? result : nil;
}

static BOOL CGXDILFlatten(CGXDILRuntime *vm, NSArray *source, double depth, NSMutableArray *out, int level)
{
    if (level > 64) {
        CGXDILFatal(vm, @"Array nesting is too deep");
        return NO;
    }
    for (id item in [[source copy] autorelease]) {
        if (depth >= 1 && [item isKindOfClass:[NSArray class]]) {
            if (!CGXDILFlatten(vm, item, depth - 1, out, level + 1)) return NO;
        } else {
            if (!CGXDILCheckArray(vm, [out count] + 1)) return NO;
            [out addObject:item];
        }
    }
    return YES;
}

static id CGXDILArrayMethod(CGXDILRuntime *vm, int code, NSMutableArray *array, id *argv, NSUInteger argc)
{
    NSUInteger count = [array count];
    BOOL mutableArray = [array isKindOfClass:[NSMutableArray class]];
    switch (code) {
    case CGXDILFnArrayMap: case CGXDILFnArrayFilter: case CGXDILFnArrayFind: case CGXDILFnArrayFindIndex:
    case CGXDILFnArraySome: case CGXDILFnArrayEvery: case CGXDILFnArrayForEach: case CGXDILFnArrayFlatMap: {
        id callback = CGXDIL_ARG(0);
        if (!CGXDILIsCallable(callback)) return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", CGXDILToString(vm, callback));
        NSMutableArray *out = (code == CGXDILFnArrayMap || code == CGXDILFnArrayFilter || code == CGXDILFnArrayFlatMap)
            ? [NSMutableArray arrayWithCapacity:code == CGXDILFnArrayMap ? count : 0] : nil;
        if (!CGXDILCharge(vm, count)) return nil;
        for (NSUInteger i = 0; i < count && i < [array count]; i++) {
            id item = CGXDILRetained([array objectAtIndex:i]);
            id result = CGXDILCall3(vm, callback, item, CGXDILNumber(i), array);
            if (!result) return nil;
            switch (code) {
            case CGXDILFnArrayMap: [out addObject:result]; break;
            case CGXDILFnArrayFilter: if (CGXDILTruthy(result)) [out addObject:item]; break;
            case CGXDILFnArrayFind: if (CGXDILTruthy(result)) return item; break;
            case CGXDILFnArrayFindIndex: if (CGXDILTruthy(result)) return CGXDILNumber(i); break;
            case CGXDILFnArraySome: if (CGXDILTruthy(result)) return CGXDILBool(YES); break;
            case CGXDILFnArrayEvery: if (!CGXDILTruthy(result)) return CGXDILBool(NO); break;
            case CGXDILFnArrayFlatMap:
                if ([result isKindOfClass:[NSArray class]]) {
                    if (!CGXDILCheckArray(vm, [out count] + [result count])) return nil;
                    [out addObjectsFromArray:result];
                } else {
                    [out addObject:result];
                }
                break;
            default: break;
            }
        }
        switch (code) {
        case CGXDILFnArrayFind: return CGXDILU;
        case CGXDILFnArrayFindIndex: return CGXDILNumber(-1);
        case CGXDILFnArraySome: return CGXDILBool(NO);
        case CGXDILFnArrayEvery: return CGXDILBool(YES);
        case CGXDILFnArrayForEach: return CGXDILU;
        default: return out;
        }
    }
    case CGXDILFnArrayFindLast: case CGXDILFnArrayFindLastIndex: {
        id callback = CGXDIL_ARG(0);
        if (!CGXDILIsCallable(callback)) return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", CGXDILToString(vm, callback));
        for (NSUInteger i = count; i-- > 0;) {
            if (i >= [array count]) continue;
            id item = CGXDILRetained([array objectAtIndex:i]);
            id result = CGXDILCall3(vm, callback, item, CGXDILNumber(i), array);
            if (!result) return nil;
            if (CGXDILTruthy(result)) return code == CGXDILFnArrayFindLast ? item : CGXDILNumber(i);
        }
        return code == CGXDILFnArrayFindLast ? CGXDILU : CGXDILNumber(-1);
    }
    case CGXDILFnArrayReduce: case CGXDILFnArrayReduceRight: {
        id callback = CGXDIL_ARG(0);
        if (!CGXDILIsCallable(callback)) return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", CGXDILToString(vm, callback));
        BOOL right = code == CGXDILFnArrayReduceRight;
        NSUInteger index = 0;
        id accumulator;
        if (argc >= 2) {
            accumulator = argv[1];
        } else {
            if (!count) return CGXDILThrow(vm, @"TypeError", @"Reduce of empty array with no initial value");
            accumulator = CGXDILRetained([array objectAtIndex:right ? count - 1 : 0]);
            index = 1;
        }
        for (; index < count; index++) {
            NSUInteger i = right ? count - 1 - index : index;
            if (i >= [array count]) continue;
            id argv4[4] = { accumulator, CGXDILRetained([array objectAtIndex:i]), CGXDILNumber(i), array };
            accumulator = CGXDILCall(vm, callback, CGXDILU, argv4, 4);
            if (!accumulator) return nil;
        }
        return accumulator;
    }
    case CGXDILFnArrayJoin: {
        NSString *separator = CGXDIL_ARG(0) == CGXDILU ? @"," : CGXDILToString(vm, CGXDIL_ARG(0));
        if (!separator) return nil;
        return CGXDILJoin(vm, array, separator, 0);
    }
    case CGXDILFnArrayToString:
        return CGXDILJoin(vm, array, @",", 0);
    case CGXDILFnArraySlice: {
        NSUInteger start = CGXDILRelativeIndex(vm, CGXDIL_ARG(0), count, 0);
        NSUInteger end = CGXDILRelativeIndex(vm, CGXDIL_ARG(1), count, count);
        NSMutableArray *out = [NSMutableArray array];
        if (start < end) [out addObjectsFromArray:[array subarrayWithRange:NSMakeRange(start, end - start)]];
        return CGXDILCharge(vm, [out count]) ? out : nil;
    }
    case CGXDILFnArrayConcat: {
        NSMutableArray *out = [NSMutableArray arrayWithArray:array];
        for (NSUInteger i = 0; i < argc; i++) {
            if ([argv[i] isKindOfClass:[NSArray class]]) {
                if (!CGXDILCheckArray(vm, [out count] + [argv[i] count])) return nil;
                [out addObjectsFromArray:argv[i]];
            } else {
                [out addObject:argv[i]];
            }
        }
        return CGXDILCheckArray(vm, [out count]) ? out : nil;
    }
    case CGXDILFnArrayIndexOf: case CGXDILFnArrayIncludes: {
        id search = CGXDIL_ARG(0);
        NSUInteger from = CGXDILRelativeIndex(vm, CGXDIL_ARG(1), count, 0);
        for (NSUInteger i = from; i < count; i++) {
            id item = [array objectAtIndex:i];
            if (code == CGXDILFnArrayIncludes ? CGXDILSameValueZero(item, search) : CGXDILStrictEquals(item, search))
                return code == CGXDILFnArrayIncludes ? CGXDILBool(YES) : CGXDILNumber(i);
        }
        return code == CGXDILFnArrayIncludes ? CGXDILBool(NO) : CGXDILNumber(-1);
    }
    case CGXDILFnArrayLastIndexOf: {
        id search = CGXDIL_ARG(0);
        NSUInteger from = argc > 1 ? CGXDILRelativeIndex(vm, argv[1], count, count) : count;
        if (argc > 1 && from < count) from++;
        for (NSUInteger i = from; i-- > 0;)
            if (i < count && CGXDILStrictEquals([array objectAtIndex:i], search)) return CGXDILNumber(i);
        return CGXDILNumber(-1);
    }
    case CGXDILFnArrayFlat: {
        double depth = CGXDIL_ARG(0) == CGXDILU ? 1 : CGXDILToInteger(vm, CGXDIL_ARG(0));
        NSMutableArray *out = [NSMutableArray array];
        return CGXDILFlatten(vm, array, depth, out, 0) ? out : nil;
    }
    case CGXDILFnArrayReverse: case CGXDILFnArrayToReversed: {
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:count];
        for (id item in [array reverseObjectEnumerator]) [out addObject:item];
        if (code == CGXDILFnArrayToReversed || !mutableArray) return CGXDILCharge(vm, count) ? out : nil;
        [array setArray:out];
        return array;
    }
    case CGXDILFnArraySort: case CGXDILFnArrayToSorted: {
        NSMutableArray *sorted = CGXDILSorted(vm, array, CGXDIL_ARG(0));
        if (!sorted) return nil;
        if (code == CGXDILFnArrayToSorted || !mutableArray) return CGXDILCharge(vm, count) ? sorted : nil;
        [array setArray:sorted];
        return array;
    }
    case CGXDILFnArrayAt: {
        double index = CGXDILToInteger(vm, CGXDIL_ARG(0));
        if (index < 0) index += count;
        return index >= 0 && index < count ? CGXDILRetained([array objectAtIndex:(NSUInteger)index]) : CGXDILU;
    }
    case CGXDILFnArrayKeys: case CGXDILFnArrayValues: case CGXDILFnArrayEntries: {
        if (!CGXDILCharge(vm, count)) return nil;
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:count];
        for (NSUInteger i = 0; i < count; i++) {
            if (code == CGXDILFnArrayKeys) [out addObject:CGXDILNumber(i)];
            else if (code == CGXDILFnArrayValues) [out addObject:[array objectAtIndex:i]];
            else [out addObject:[NSMutableArray arrayWithObjects:CGXDILNumber(i), [array objectAtIndex:i], nil]];
        }
        return out;
    }
    default:
        break;
    }
    if (!mutableArray) return CGXDILThrow(vm, @"TypeError", @"Cannot modify a read-only array");
    switch (code) {
    case CGXDILFnArrayPush:
        if (!CGXDILCheckArray(vm, count + argc)) return nil;
        for (NSUInteger i = 0; i < argc; i++) [array addObject:argv[i]];
        return CGXDILNumber([array count]);
    case CGXDILFnArrayUnshift:
        if (!CGXDILCheckArray(vm, count + argc)) return nil;
        for (NSUInteger i = argc; i-- > 0;) [array insertObject:argv[i] atIndex:0];
        return CGXDILNumber([array count]);
    case CGXDILFnArrayPop: {
        if (!count) return CGXDILU;
        id last = CGXDILRetained([array lastObject]);
        [array removeLastObject];
        return last;
    }
    case CGXDILFnArrayShift: {
        if (!count) return CGXDILU;
        id first = CGXDILRetained([array objectAtIndex:0]);
        [array removeObjectAtIndex:0];
        return first;
    }
    case CGXDILFnArraySplice: {
        NSUInteger start = CGXDILRelativeIndex(vm, CGXDIL_ARG(0), count, 0);
        NSUInteger deleteCount;
        if (argc == 0) deleteCount = 0;
        else if (argc == 1) deleteCount = count - start;
        else {
            double d = CGXDILToInteger(vm, argv[1]);
            deleteCount = d < 0 ? 0 : d > count - start ? count - start : (NSUInteger)d;
        }
        NSUInteger inserted = argc > 2 ? argc - 2 : 0;
        if (!CGXDILCheckArray(vm, count - deleteCount + inserted)) return nil;
        NSMutableArray *removed = [NSMutableArray arrayWithArray:[array subarrayWithRange:NSMakeRange(start, deleteCount)]];
        [array removeObjectsInRange:NSMakeRange(start, deleteCount)];
        for (NSUInteger i = 0; i < inserted; i++) [array insertObject:argv[2 + i] atIndex:start + i];
        return removed;
    }
    case CGXDILFnArrayFill: {
        id value = CGXDIL_ARG(0);
        NSUInteger start = CGXDILRelativeIndex(vm, CGXDIL_ARG(1), count, 0);
        NSUInteger end = CGXDILRelativeIndex(vm, CGXDIL_ARG(2), count, count);
        for (NSUInteger i = start; i < end; i++) [array replaceObjectAtIndex:i withObject:value];
        return array;
    }
    default:
        return CGXDILThrow(vm, @"TypeError", @"Unsupported array method");
    }
}

static BOOL CGXDILStringify(CGXDILRuntime *vm, id value, NSString *indent, NSString *current, NSMutableString *out, int depth);

static void CGXDILQuote(NSString *s, NSMutableString *out)
{
    [out appendString:@"\""];
    NSUInteger length = [s length];
    for (NSUInteger i = 0; i < length; i++) {
        unichar c = [s characterAtIndex:i];
        switch (c) {
        case '"': [out appendString:@"\\\""]; break;
        case '\\': [out appendString:@"\\\\"]; break;
        case '\n': [out appendString:@"\\n"]; break;
        case '\r': [out appendString:@"\\r"]; break;
        case '\t': [out appendString:@"\\t"]; break;
        case '\b': [out appendString:@"\\b"]; break;
        case '\f': [out appendString:@"\\f"]; break;
        default:
            if (c < 0x20) [out appendFormat:@"\\u%04x", c];
            else [out appendFormat:@"%C", c];
        }
    }
    [out appendString:@"\""];
}

static BOOL CGXDILIsStringifiable(id value)
{
    return value != CGXDILU && !CGXDILIsCallable(value) && ![value isKindOfClass:[CGXDILNative class]];
}

static BOOL CGXDILStringify(CGXDILRuntime *vm, id value, NSString *indent, NSString *current, NSMutableString *out, int depth)
{
    if (depth > 64) {
        CGXDILThrow(vm, @"TypeError", @"Converting circular structure to JSON");
        return NO;
    }
    if ([out length] > CGXDILMaxString) {
        CGXDILFatal(vm, @"String is too long");
        return NO;
    }
    if (value == CGXDILNull) { [out appendString:@"null"]; return YES; }
    if (CGXDILIsBool(value)) { [out appendString:value == (id)kCFBooleanTrue ? @"true" : @"false"]; return YES; }
    if ([value isKindOfClass:[NSNumber class]]) {
        double d = [value doubleValue];
        [out appendString:isfinite(d) ? CGXDILNumberString(d) : @"null"];
        return YES;
    }
    if ([value isKindOfClass:[NSString class]]) { CGXDILQuote(value, out); return YES; }
    NSString *inner = [indent length] ? [current stringByAppendingString:indent] : current;
    NSString *newline = [indent length] ? @"\n" : @"";
    if ([value isKindOfClass:[NSArray class]]) {
        NSArray *array = value;
        if (![array count]) { [out appendString:@"[]"]; return YES; }
        [out appendString:@"["];
        for (NSUInteger i = 0; i < [array count]; i++) {
            if (i) [out appendString:@","];
            [out appendFormat:@"%@%@", newline, inner];
            id item = [array objectAtIndex:i];
            if (!CGXDILIsStringifiable(item)) [out appendString:@"null"];
            else if (!CGXDILStringify(vm, item, indent, inner, out, depth + 1)) return NO;
        }
        [out appendFormat:@"%@%@]", newline, current];
        return YES;
    }
    CGXDILObject *object = nil;
    if ([value isKindOfClass:[CGXDILObject class]]) object = value;
    if ([value isKindOfClass:[CGXDILElement class]]) object = ((CGXDILElement *)value)->_props;
    if (!object) { [out appendString:@"{}"]; return YES; }
    BOOL any = NO;
    [out appendString:@"{"];
    for (NSString *key in [[object->_keys copy] autorelease]) {
        id item = [object valueForName:key];
        if (!CGXDILIsStringifiable(item)) continue;
        if (any) [out appendString:@","];
        any = YES;
        [out appendFormat:@"%@%@", newline, inner];
        CGXDILQuote(key, out);
        [out appendString:[indent length] ? @": " : @":"];
        if (!CGXDILStringify(vm, item, indent, inner, out, depth + 1)) return NO;
    }
    if (any) [out appendFormat:@"%@%@", newline, current];
    [out appendString:@"}"];
    return YES;
}

static NSArray *CGXDILOwnKeys(id value)
{
    if ([value isKindOfClass:[CGXDILObject class]]) return [[((CGXDILObject *)value)->_keys copy] autorelease];
    NSUInteger count = 0;
    if ([value isKindOfClass:[NSArray class]]) count = [value count];
    else if ([value isKindOfClass:[NSString class]]) count = [value length];
    NSMutableArray *keys = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [keys addObject:CGXDILNumberString(i)];
    return keys;
}

static id CGXDILStateKeyFor(CGXDILRuntime *vm, id options)
{
    if ([options isKindOfClass:[CGXDILObject class]]) {
        id key = [options valueForName:@"key"];
        if (key && key != CGXDILU && key != CGXDILNull) {
            NSString *name = CGXDILKeyString(vm, key);
            if (name) return [@"key:" stringByAppendingString:name];
        }
    }
    return [NSString stringWithFormat:@"#%lu", (unsigned long)vm->_hookIndex++];
}

static id CGXDILJSXElement(CGXDILRuntime *vm, id *argv, NSUInteger argc)
{
    id type = CGXDIL_ARG(0);
    id props = CGXDIL_ARG(1);
    NSMutableArray *children = [NSMutableArray array];
    for (NSUInteger i = 2; i < argc; i++) [children addObject:argv[i]];
    CGXDILObject *properties = [[[CGXDILObject alloc] init] autorelease];
    if ([props isKindOfClass:[CGXDILObject class]]) {
        CGXDILObject *source = props;
        for (NSString *key in [[source->_keys copy] autorelease]) [properties setValue:[source valueForName:key] forName:key];
    }
    if (argc <= 2) {
        id childrenProp = [properties valueForName:@"children"];
        if (childrenProp) {
            [children addObject:childrenProp];
            [properties removeName:@"children"];
        }
    }
    if (!CGXDILCharge(vm, [children count] + [properties count] + 1)) return nil;
    if ([type isKindOfClass:[CGXDILFunction class]]) {
        // A component written in the script: call it now with its props.
        if ([children count]) [properties setValue:[children count] == 1 ? [children objectAtIndex:0] : children forName:@"children"];
        return CGXDILCall1(vm, type, properties);
    }
    NSString *tag = nil;
    if ([type isKindOfClass:[NSString class]]) {
        tag = type;
    } else if ([type isKindOfClass:[CGXDILNative class]]) {
        CGXDILNative *native = type;
        if (native->_code == CGXDILFnComponent) tag = native->_name;
        else if (native->_code != CGXDILFnFragment) return CGXDILThrow(vm, @"TypeError", @"Invalid element type %@", native->_name);
    } else {
        return CGXDILThrow(vm, @"TypeError", @"Invalid element type: %@", CGXDILTypeOf(type));
    }
    CGXDILElement *element = [[[CGXDILElement alloc] init] autorelease];
    element->_type = [tag copy];
    element->_props = [properties retain];
    element->_children = [children copy];
    return element;
}

static id CGXDILMakeErrorValue(CGXDILRuntime *vm, NSString *type, id message)
{
    NSString *text = message == CGXDILU ? @"" : CGXDILToString(vm, message);
    if (!text) return nil;
    return CGXDILMakeError(type, text);
}

static id CGXDILCallNative(CGXDILRuntime *vm, CGXDILNative *native, id thisValue, id *argv, NSUInteger argc)
{
    (void)thisValue;
    if (!CGXDIL_STACK_OK(vm)) return CGXDILFatal(vm, @"Stack limit reached");
    int code = native->_code;
    id receiver = native->_receiver;
    if (code >= CGXDILFnArrayMap && code <= CGXDILFnArrayEntries) return CGXDILArrayMethod(vm, code, receiver, argv, argc);
    if (code >= CGXDILFnStringToUpperCase && code <= CGXDILFnStringNormalize) return CGXDILStringMethod(vm, code, receiver, argv, argc);
    switch (code) {
    case CGXDILFnNumberToFixed: case CGXDILFnNumberToLocaleString: case CGXDILFnNumberToString:
    case CGXDILFnNumberToPrecision:
        return CGXDILNumberMethod(vm, code, [receiver doubleValue], argv, argc);
    case CGXDILFnValueOf:
        return receiver ?: CGXDILU;
    case CGXDILFnBooleanToString:
        return receiver == (id)kCFBooleanTrue ? @"true" : @"false";
    case CGXDILFnHasOwnProperty: {
        NSString *key = CGXDILKeyString(vm, CGXDIL_ARG(0));
        if (!key) return nil;
        return CGXDILBool([receiver valueForName:key] != nil);
    }
    case CGXDILFnString: {
        if (!argc) return @"";
        NSString *s = CGXDILToString(vm, argv[0]);
        return s ? CGXDILStringValue(vm, s) : nil;
    }
    case CGXDILFnNumber: return CGXDILNumber(argc ? CGXDILToNumber(vm, argv[0]) : 0);
    case CGXDILFnBoolean: return CGXDILBool(CGXDILTruthy(CGXDIL_ARG(0)));
    case CGXDILFnArray: case CGXDILFnArrayOf: {
        if (code == CGXDILFnArray && argc == 1 && CGXDILIsNumber(argv[0])) {
            double length = [argv[0] doubleValue];
            if (length < 0 || length != floor(length)) return CGXDILThrow(vm, @"RangeError", @"Invalid array length");
            if (!CGXDILCheckArray(vm, (NSUInteger)fmin(length, (double)CGXDILMaxArray + 1))) return nil;
            NSMutableArray *array = [NSMutableArray arrayWithCapacity:(NSUInteger)length];
            for (NSUInteger i = 0; i < (NSUInteger)length; i++) [array addObject:CGXDILU];
            return array;
        }
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:argc];
        for (NSUInteger i = 0; i < argc; i++) [array addObject:argv[i]];
        return array;
    }
    case CGXDILFnObject: {
        id value = CGXDIL_ARG(0);
        if ([value isKindOfClass:[CGXDILObject class]] || CGXDILIsArray(value) || CGXDILIsCallable(value)) return value;
        return [[[CGXDILObject alloc] init] autorelease];
    }
    case CGXDILFnParseInt: {
        NSString *s = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!s) return nil;
        return CGXDILNumber(CGXDILParseInt(s, CGXDILToInt32(CGXDILToNumber(vm, CGXDIL_ARG(1)))));
    }
    case CGXDILFnParseFloat: {
        NSString *s = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!s) return nil;
        return CGXDILNumber(CGXDILParseFloat(s));
    }
    case CGXDILFnIsNaN: return CGXDILBool(isnan(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnIsFinite: return CGXDILBool(isfinite(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnError: case CGXDILFnTypeError: case CGXDILFnRangeError: case CGXDILFnSyntaxError:
        return CGXDILMakeErrorValue(vm, native->_name, CGXDIL_ARG(0));
    case CGXDILFnComponent: {
        // Calling a host component directly gives the same element as __dil.jsx(Component, props).
        id args[2] = { native, CGXDIL_ARG(0) };
        return CGXDILJSXElement(vm, args, 2);
    }
    case CGXDILFnMathRound: {
        double x = CGXDILToNumber(vm, CGXDIL_ARG(0));
        if (!isfinite(x) || x == 0) return CGXDILNumber(x);
        double r = floor(x);
        if (x - r >= 0.5) r += 1;
        if (r == 0 && x < 0) r = -0.0;
        return CGXDILNumber(r);
    }
    case CGXDILFnMathFloor: return CGXDILNumber(floor(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathCeil: return CGXDILNumber(ceil(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathTrunc: return CGXDILNumber(trunc(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathAbs: return CGXDILNumber(fabs(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathSqrt: return CGXDILNumber(sqrt(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathCbrt: return CGXDILNumber(cbrt(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathSin: return CGXDILNumber(sin(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathCos: return CGXDILNumber(cos(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathTan: return CGXDILNumber(tan(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathAsin: return CGXDILNumber(asin(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathAcos: return CGXDILNumber(acos(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathAtan: return CGXDILNumber(atan(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathAtan2: return CGXDILNumber(atan2(CGXDILToNumber(vm, CGXDIL_ARG(0)), CGXDILToNumber(vm, CGXDIL_ARG(1))));
    case CGXDILFnMathLog: return CGXDILNumber(log(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathLog10: return CGXDILNumber(log10(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathLog2: return CGXDILNumber(log2(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathExp: return CGXDILNumber(exp(CGXDILToNumber(vm, CGXDIL_ARG(0))));
    case CGXDILFnMathPow: {
        double a = CGXDILToNumber(vm, CGXDIL_ARG(0)), b = CGXDILToNumber(vm, CGXDIL_ARG(1));
        if (isnan(b) || (fabs(a) == 1 && isinf(b))) return CGXDILNumber(NAN);
        return CGXDILNumber(pow(a, b));
    }
    case CGXDILFnMathSign: {
        double x = CGXDILToNumber(vm, CGXDIL_ARG(0));
        return CGXDILNumber(isnan(x) || x == 0 ? x : x > 0 ? 1 : -1);
    }
    case CGXDILFnMathMin: case CGXDILFnMathMax: {
        BOOL max = code == CGXDILFnMathMax;
        double result = max ? -INFINITY : INFINITY;
        for (NSUInteger i = 0; i < argc; i++) {
            double x = CGXDILToNumber(vm, argv[i]);
            if (isnan(x)) result = NAN;
            if (isnan(result)) continue;
            if (max ? (x > result || (x == 0 && result == 0 && !signbit(x))) : (x < result || (x == 0 && result == 0 && signbit(x))))
                result = x;
        }
        return CGXDILNumber(result);
    }
    case CGXDILFnMathHypot: {
        double sum = 0;
        for (NSUInteger i = 0; i < argc; i++) {
            double x = CGXDILToNumber(vm, argv[i]);
            sum += x * x;
        }
        return CGXDILNumber(sqrt(sum));
    }
    case CGXDILFnMathRandom: return CGXDILNumber((double)arc4random() / 4294967296.0);
    case CGXDILFnJSONStringify: {
        id value = CGXDIL_ARG(0);
        if (!CGXDILIsStringifiable(value)) return CGXDILU;
        NSString *indent = @"";
        id space = CGXDIL_ARG(2);
        if (CGXDILIsNumber(space)) {
            double n = fmin(10, CGXDILToInteger(vm, space));
            indent = n >= 1 ? [@"" stringByPaddingToLength:(NSUInteger)n withString:@" " startingAtIndex:0] : @"";
        } else if (CGXDILIsString(space)) {
            indent = [space length] > 10 ? [space substringToIndex:10] : space;
        }
        NSMutableString *out = [NSMutableString string];
        if (!CGXDILStringify(vm, value, indent, @"", out, 0)) return nil;
        return CGXDILStringValue(vm, out);
    }
    case CGXDILFnJSONParse: {
        NSString *text = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!text) return nil;
        NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingAllowFragments error:NULL] : nil;
        if (!parsed) return CGXDILThrow(vm, @"SyntaxError", @"Unexpected token in JSON");
        if (!CGXDILCharge(vm, [text length])) return nil;
        return CGXDILFromFoundation(parsed);
    }
    case CGXDILFnObjectKeys: case CGXDILFnObjectValues: case CGXDILFnObjectEntries: {
        id value = CGXDIL_ARG(0);
        if (CGXDILIsNullish(value)) return CGXDILThrow(vm, @"TypeError", @"Cannot convert undefined or null to object");
        NSArray *keys = CGXDILOwnKeys(value);
        if (!CGXDILCheckArray(vm, [keys count])) return nil;
        if (code == CGXDILFnObjectKeys) return [NSMutableArray arrayWithArray:keys];
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[keys count]];
        for (NSString *key in keys) {
            id item = CGXDILGet(vm, value, key);
            if (!item) return nil;
            if (code == CGXDILFnObjectValues) [out addObject:item];
            else [out addObject:[NSMutableArray arrayWithObjects:key, item, nil]];
        }
        return out;
    }
    case CGXDILFnObjectAssign: {
        id target = CGXDIL_ARG(0);
        if (![target isKindOfClass:[CGXDILObject class]]) {
            if (CGXDILIsNullish(target)) return CGXDILThrow(vm, @"TypeError", @"Cannot convert undefined or null to object");
            return target;
        }
        for (NSUInteger i = 1; i < argc; i++) {
            if (CGXDILIsNullish(argv[i])) continue;
            for (NSString *key in CGXDILOwnKeys(argv[i])) {
                id item = CGXDILGet(vm, argv[i], key);
                if (!item || !CGXDILSet(vm, target, key, item)) return nil;
            }
        }
        return target;
    }
    case CGXDILFnObjectFromEntries: {
        id entries = CGXDIL_ARG(0);
        NSArray *items = CGXDILIterate(vm, entries);
        if (!items) return nil;
        CGXDILObject *object = [[[CGXDILObject alloc] init] autorelease];
        for (id entry in [[items copy] autorelease]) {
            if (![entry isKindOfClass:[NSArray class]]) return CGXDILThrow(vm, @"TypeError", @"Iterator value is not an entry object");
            NSString *key = CGXDILKeyString(vm, [entry count] ? [entry objectAtIndex:0] : CGXDILU);
            if (!key) return nil;
            [object setValue:[entry count] > 1 ? [entry objectAtIndex:1] : CGXDILU forName:key];
        }
        return CGXDILCharge(vm, [object count]) ? object : nil;
    }
    case CGXDILFnObjectFreeze: return CGXDIL_ARG(0);
    case CGXDILFnArrayIsArray: return CGXDILBool(CGXDILIsArray(CGXDIL_ARG(0)));
    case CGXDILFnArrayFrom: {
        id source = CGXDIL_ARG(0);
        id mapper = CGXDIL_ARG(1);
        if (mapper != CGXDILU && !CGXDILIsCallable(mapper)) return CGXDILThrow(vm, @"TypeError", @"Array.from: mapper is not a function");
        NSArray *items = nil;
        if (CGXDILIsArray(source) || CGXDILIsString(source)) {
            items = CGXDILIterate(vm, source);
            if (!items) return nil;
            items = [[items copy] autorelease];
        } else if ([source isKindOfClass:[CGXDILObject class]]) {
            id lengthValue = [source valueForName:@"length"];
            double length = lengthValue ? CGXDILToInteger(vm, lengthValue) : 0;
            if (length < 0) length = 0;
            if (length > CGXDILMaxArray) return CGXDILFatal(vm, @"Array is too long");
            NSMutableArray *values = [NSMutableArray arrayWithCapacity:(NSUInteger)length];
            for (NSUInteger i = 0; i < (NSUInteger)length; i++) {
                id item = [source valueForName:CGXDILNumberString(i)];
                [values addObject:item ?: CGXDILU];
            }
            items = values;
        } else if (CGXDILIsNullish(source)) {
            return CGXDILThrow(vm, @"TypeError", @"%@ is not iterable", CGXDILTypeOf(source));
        } else {
            items = [NSArray array];
        }
        if (!CGXDILCheckArray(vm, [items count])) return nil;
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:[items count]];
        for (NSUInteger i = 0; i < [items count]; i++) {
            id item = [items objectAtIndex:i];
            if (mapper != CGXDILU) {
                id argv2[2] = { item, CGXDILNumber(i) };
                item = CGXDILCall(vm, mapper, CGXDILU, argv2, 2);
                if (!item) return nil;
            }
            [out addObject:item];
        }
        return out;
    }
    case CGXDILFnNumberIsInteger: case CGXDILFnNumberIsSafeInteger: {
        id value = CGXDIL_ARG(0);
        if (!CGXDILIsNumber(value)) return CGXDILBool(NO);
        double d = [value doubleValue];
        BOOL integer = isfinite(d) && d == trunc(d);
        if (code == CGXDILFnNumberIsSafeInteger) integer = integer && fabs(d) <= 9007199254740991.0;
        return CGXDILBool(integer);
    }
    case CGXDILFnNumberIsFinite: return CGXDILBool(CGXDILIsNumber(CGXDIL_ARG(0)) && isfinite([CGXDIL_ARG(0) doubleValue]));
    case CGXDILFnNumberIsNaN: return CGXDILBool(CGXDILIsNumber(CGXDIL_ARG(0)) && isnan([CGXDIL_ARG(0) doubleValue]));
    case CGXDILFnStringFromCharCode: {
        if (!CGXDILCheckString(vm, argc)) return nil;
        unichar *chars = malloc(sizeof(unichar) * (argc + 1));
        if (!chars) return CGXDILFatal(vm, @"Out of memory");
        for (NSUInteger i = 0; i < argc; i++) chars[i] = (unichar)(uint32_t)CGXDILToInt32(CGXDILToNumber(vm, argv[i]));
        NSString *s = [NSString stringWithCharacters:chars length:argc];
        free(chars);
        return s;
    }
    case CGXDILFnUseState: {
        id slot = CGXDILStateKeyFor(vm, CGXDIL_ARG(1));
        id value = [vm->_state objectForKey:slot];
        if (!value) {
            value = CGXDIL_ARG(0);
            if (CGXDILIsCallable(value)) {
                id argvNone[1] = { nil };
                value = CGXDILCall(vm, value, CGXDILU, argvNone, 0);
                if (!value) return nil;
            }
            [vm->_state setObject:value forKey:slot];
        }
        CGXDILNative *setter = CGXDILNewNative(CGXDILFnSetState, @"setState", nil, slot);
        return [NSMutableArray arrayWithObjects:CGXDILRetained(value), setter, nil];
    }
    case CGXDILFnSetState: {
        id slot = native->_data;
        id old = [vm->_state objectForKey:slot] ?: CGXDILU;
        id value = CGXDIL_ARG(0);
        if (CGXDILIsCallable(value)) {
            value = CGXDILCall1(vm, value, CGXDILRetained(old));
            if (!value) return nil;
        }
        if (!CGXDILSameValue(old, value)) {
            [vm->_state setObject:value forKey:slot];
            vm->_stateChanged = YES;
        }
        return CGXDILU;
    }
    case CGXDILFnUseRef: {
        id slot = [NSString stringWithFormat:@"#%lu", (unsigned long)vm->_hookIndex++];
        id ref = [vm->_state objectForKey:slot];
        if (!ref) {
            ref = [[[CGXDILObject alloc] init] autorelease];
            [ref setValue:CGXDIL_ARG(0) forName:@"current"];
            [vm->_state setObject:ref forKey:slot];
        }
        return ref;
    }
    case CGXDILFnUseConstants: return vm->_constants ?: CGXDILU;
    case CGXDILFnUseAppData: {
        id appData = vm->_appData ?: CGXDILU;
        if (CGXDILIsCallable(CGXDIL_ARG(0))) return CGXDILCall1(vm, argv[0], appData);
        return appData;
    }
    case CGXDILFnUseMemo: {
        if (!CGXDILIsCallable(CGXDIL_ARG(0))) return CGXDILThrow(vm, @"TypeError", @"useMemo needs a function");
        id argvNone[1] = { nil };
        return CGXDILCall(vm, argv[0], CGXDILU, argvNone, 0);
    }
    case CGXDILFnUseCallback: return CGXDIL_ARG(0);
    case CGXDILFnUseEffect: return CGXDILU;
    case CGXDILFnRender: {
        id value = CGXDIL_ARG(0);
        [value retain];
        [vm->_rendered release];
        vm->_rendered = value;
        vm->_didRender = YES;
        return CGXDILU;
    }
    case CGXDILFnJSX: return CGXDILJSXElement(vm, argv, argc);
    case CGXDILFnCopy: {
        NSString *text = CGXDILToString(vm, CGXDIL_ARG(0));
        if (!text) return nil;
        if (vm->_copyHandler) vm->_copyHandler(text);
        return CGXDILU;
    }
    case CGXDILFnLog: return CGXDILU;
    default:
        return CGXDILThrow(vm, @"TypeError", @"%@ is not a function", native->_name ?: @"value");
    }
}

#pragma mark - Output

static id CGXDILToFoundation(CGXDILRuntime *vm, id value, int depth);

static BOOL CGXDILAppendNodes(CGXDILRuntime *vm, id value, NSMutableArray *out, int depth)
{
    if (depth > CGXDILMaxOutputDepth) {
        CGXDILFatal(vm, @"Element tree is too deep");
        return NO;
    }
    if (CGXDILIsNullish(value) || CGXDILIsBool(value)) return YES;
    if ([value isKindOfClass:[NSString class]]) {
        if ([value length]) [out addObject:[[value copy] autorelease]];
        return YES;
    }
    if ([value isKindOfClass:[NSNumber class]]) {
        [out addObject:CGXDILNumberString([value doubleValue])];
        return YES;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        for (id item in value)
            if (!CGXDILAppendNodes(vm, item, out, depth + 1)) return NO;
        return YES;
    }
    if ([value isKindOfClass:[CGXDILElement class]]) {
        CGXDILElement *element = value;
        if (!element->_type) {
            for (id item in element->_children)
                if (!CGXDILAppendNodes(vm, item, out, depth + 1)) return NO;
            return YES;
        }
        NSMutableArray *children = [NSMutableArray array];
        for (id item in element->_children)
            if (!CGXDILAppendNodes(vm, item, children, depth + 1)) return NO;
        NSDictionary *props = CGXDILToFoundation(vm, element->_props, depth + 1);
        if (!props) return NO;
        [out addObject:@{ @"type": element->_type, @"props": props, @"children": [[children copy] autorelease] }];
        return YES;
    }
    return YES;  // plain objects and functions are not renderable
}

static id CGXDILToFoundation(CGXDILRuntime *vm, id value, int depth)
{
    if (depth > CGXDILMaxOutputDepth) {
        CGXDILFatal(vm, @"Value is too deep");
        return nil;
    }
    if (value == CGXDILU || value == CGXDILNull) return [NSNull null];
    if (CGXDILIsBool(value)) return value;
    if ([value isKindOfClass:[NSNumber class]]) {
        double d = [value doubleValue];
        if (d == trunc(d) && fabs(d) < 9007199254740992.0 && !(d == 0 && signbit(d))) return [NSNumber numberWithLongLong:(long long)d];
        return [NSNumber numberWithDouble:d];
    }
    if ([value isKindOfClass:[NSString class]]) return [[value copy] autorelease];
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *array = [NSMutableArray arrayWithCapacity:[value count]];
        for (id item in value) {
            id converted = CGXDILToFoundation(vm, item, depth + 1);
            if (!converted) return nil;
            [array addObject:converted];
        }
        return [[array copy] autorelease];
    }
    if ([value isKindOfClass:[CGXDILObject class]]) {
        CGXDILObject *object = value;
        NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithCapacity:[object count]];
        for (NSString *key in object->_keys) {
            id item = [object valueForName:key];
            if (item == CGXDILU) continue;
            id converted = CGXDILToFoundation(vm, item, depth + 1);
            if (!converted) return nil;
            [dictionary setObject:converted forKey:key];
        }
        return [[dictionary copy] autorelease];
    }
    if ([value isKindOfClass:[CGXDILElement class]]) {
        NSMutableArray *nodes = [NSMutableArray array];
        if (!CGXDILAppendNodes(vm, value, nodes, depth + 1)) return nil;
        if ([nodes count] == 1) return [nodes objectAtIndex:0];
        return [[nodes copy] autorelease];
    }
    if (CGXDILIsCallable(value)) return value;  // opaque handle for -invoke:arguments:
    return [NSNull null];
}

#pragma mark - Runtime

@implementation CGXDILRuntime

@synthesize copyHandler = _copyHandler;
@synthesize stepBudget = _budget;

+ (void)initialize
{
    if (self != [CGXDILRuntime class]) return;
    CGXDILU = CGXDILUndefinedValue();
    CGXDILNull = [NSNull null];
    CGXDILChainBreak = [[NSObject alloc] init];
    CGXDILBuildTables();
}

- (id)initWithProgram:(CGXDILProgram *)program
{
    if ((self = [super init])) {
        _program = [program retain];
        _budget = 2000000;
        _captured = [[NSMutableArray alloc] init];
        _natives = [[NSMutableDictionary alloc] init];
        _state = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)discardRun
{
    for (CGXDILEnv *env in _captured) [env clear];
    [_captured removeAllObjects];
}

- (void)dealloc
{
    [self discardRun];
    [_program release];
    [_abruptValue release];
    [_captured release];
    [_natives release];
    [_state release];
    [_constants release];
    [_appData release];
    [_rendered release];
    [_copyHandler release];
    [super dealloc];
}

- (void)resetCounters
{
    _steps = 0;
    _allocated = 0;
    _callDepth = 0;
    _stateChanged = NO;
    _stackFloor = CGXDILStackFloor();
    CGXDILClearAbrupt(self);
}

- (NSString *)describeFailure
{
    NSString *location = [_program locationOf:_abruptPos];
    if (_abrupt == CGXDILAbruptFatal)
        return [NSString stringWithFormat:@"%@ (at %@)", _abruptValue, location];
    if (_abrupt == CGXDILAbruptThrow) {
        NSString *text = CGXDILToString(self, _abruptValue ?: CGXDILU);
        if (![_abruptValue isKindOfClass:[CGXDILError class]]) text = [@"Uncaught " stringByAppendingString:text ?: @"value"];
        return [NSString stringWithFormat:@"%@ (at %@)", text, location];
    }
    return [NSString stringWithFormat:@"Unexpected completion (at %@)", location];
}

- (NSArray *)renderWithConstants:(id)constants appData:(id)appData error:(NSString **)error
{
    if (error) *error = nil;
    [self discardRun];
    [self resetCounters];
    _hookIndex = 0;
    _didRender = NO;
    [_rendered release];
    _rendered = nil;
    NSArray *nodes = nil;
    NSString *failure = nil;
    @autoreleasepool {
        [_constants release];
        // Missing constants or app data read as empty objects, as the host page passes {}.
        _constants = [(constants && constants != [NSNull null] ? CGXDILFromFoundation(constants) : [[[CGXDILObject alloc] init] autorelease]) retain];
        [_appData release];
        _appData = [(appData && appData != [NSNull null] ? CGXDILFromFoundation(appData) : [[[CGXDILObject alloc] init] autorelease]) retain];
        CGXDILEnv *global = [[CGXDILEnv alloc] initWithParent:nil functionScope:YES];
        global->_registered = YES;
        [_captured addObject:global];
        CGXDILNode *root = _program.root;
        BOOL ok = CGXDILExecList(self, root->items, root->count, global);
        [global release];
        if (!ok && _abrupt == CGXDILAbruptReturn) {
            CGXDILClearAbrupt(self);
            ok = YES;
        }
        if (!ok) {
            failure = [[self describeFailure] retain];
        } else if (!_didRender) {
            failure = [@"The script did not call DIL.render" retain];
        } else {
            NSMutableArray *out = [NSMutableArray array];
            if (CGXDILAppendNodes(self, _rendered, out, 0)) nodes = [out copy];
            else failure = [[self describeFailure] retain];
        }
        CGXDILClearAbrupt(self);
    }
    if (error) *error = [failure autorelease];
    else [failure release];
    return [nodes autorelease];
}

- (BOOL)invoke:(id)callback arguments:(NSArray *)arguments error:(NSString **)error
{
    if (error) *error = nil;
    if (!CGXDILIsCallable(callback)) {
        if (error) *error = @"Not a function";
        return NO;
    }
    [self resetCounters];
    NSString *failure = nil;
    @autoreleasepool {
        NSUInteger argc = [arguments count];
        if (argc > 64) argc = 64;
        id argv[64];
        for (NSUInteger i = 0; i < argc; i++) argv[i] = CGXDILFromFoundation([arguments objectAtIndex:i]);
        id result = CGXDILCall(self, callback, CGXDILU, argv, argc);
        if (!result) failure = [[self describeFailure] retain];
        CGXDILClearAbrupt(self);
    }
    if (error) *error = [failure autorelease];
    else [failure release];
    return _stateChanged;
}

@end
