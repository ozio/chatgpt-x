#import <Foundation/Foundation.h>
#import "CGXDILSyntax.h"

// Values of the DIL interpreter.
//   undefined     CGXDILUndefinedValue()
//   null          NSNull
//   boolean       kCFBooleanTrue / kCFBooleanFalse
//   number        any other NSNumber (read as double)
//   string        NSString
//   array         NSMutableArray
//   object        CGXDILObject
//   function      CGXDILFunction (script) or CGXDILNative (built in)
//   element       CGXDILElement (the result of __dil.jsx)

@class CGXDILEnv;

@interface CGXDILObject : NSObject {
@public
    NSMutableArray *_keys;          // integer-like keys first, ascending, then insertion order
    NSMutableDictionary *_values;
    NSUInteger _indexKeys;          // how many leading keys are integer-like
}
- (id)valueForName:(NSString *)name;  // nil when absent
- (void)setValue:(id)value forName:(NSString *)name;
- (void)removeName:(NSString *)name;
- (NSUInteger)count;
@end

@interface CGXDILEnv : NSObject {
@public
    CGXDILEnv *_parent;
    NSMutableDictionary *_vars;
    NSMutableSet *_constants;
    BOOL _functionScope;
    BOOL _registered;
}
- (id)initWithParent:(CGXDILEnv *)parent functionScope:(BOOL)functionScope;
- (void)clear;  // drops every binding, which breaks closure cycles
@end

@interface CGXDILFunction : NSObject {
@public
    CGXDILNode *_node;
    CGXDILEnv *_closure;
    id _thisValue;          // bound this for arrows (lexical), nil otherwise
    const void *_owner;     // the VM that created it; the tree is only valid there
}
@end

@interface CGXDILNative : NSObject {
@public
    int _code;
    NSString *_name;
    id _receiver;
    id _data;
}
@end

@interface CGXDILElement : NSObject {
@public
    id _type;               // NSString tag or component name; nil for a fragment
    CGXDILObject *_props;
    NSArray *_children;
}
@end

id CGXDILUndefinedValue(void);
id CGXDILBool(BOOL value);
BOOL CGXDILIsBool(id value);
BOOL CGXDILIsNumber(id value);   // NSNumber that is not a boolean
id CGXDILNumber(double value);
BOOL CGXDILIsCallable(id value);

// JS Number#toString().
NSString *CGXDILNumberString(double value);
// JS Number#toString(radix) for 2...36.
NSString *CGXDILNumberRadixString(double value, int radix);
// Number#toFixed(digits); digits 0...100.
NSString *CGXDILNumberFixed(double value, int digits);
// Number#toPrecision(precision); precision 1...100.
NSString *CGXDILNumberPrecision(double value, int precision);
// Number#toLocaleString(locale, {minimumFractionDigits, maximumFractionDigits}).
NSString *CGXDILNumberLocale(double value, NSString *locale, int minimumFraction, int maximumFraction);
// ToNumber for a string; NaN when it is not numeric.
double CGXDILStringToNumber(NSString *string);
// parseInt / parseFloat
double CGXDILParseInt(NSString *string, int radix);
double CGXDILParseFloat(NSString *string);

// Deep copy of Foundation data (JSON-like) into interpreter values.
id CGXDILFromFoundation(id value);
