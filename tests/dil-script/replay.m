// CGXDILScript over synthetic DIL scripts: every case in cases.json is rendered
// and compared with the tree node produced for it (reference.js), including
// state changes through event handlers, GenUI.copy and the failure modes.
#import "../../ios/ui/dil/CGXDILScript.h"
#include <math.h>
#include <pthread.h>

static NSUInteger checks = 0;
#define DCheck(condition, ...) do { checks++; if (!(condition)) { fprintf(stderr, "DIL_SCRIPT_CHECK_FAILED line=%d ", __LINE__); fprintf(stderr, __VA_ARGS__); fprintf(stderr, "\n"); exit(1); } } while (0)

static BOOL IsBoolean(id value)
{
    return value == (id)kCFBooleanTrue || value == (id)kCFBooleanFalse;
}

// The tree with handlers and non-finite numbers in the form reference.js writes.
static id Normalized(id value)
{
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *out = [NSMutableArray array];
        for (id item in value) [out addObject:Normalized(item)];
        return out;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *out = [NSMutableDictionary dictionary];
        for (id key in value) [out setObject:Normalized([value objectForKey:key]) forKey:key];
        return out;
    }
    if ([value isKindOfClass:[NSNumber class]] && !IsBoolean(value) && !isfinite([value doubleValue])) {
        double d = [value doubleValue];
        return isnan(d) ? @"NaN" : d > 0 ? @"Infinity" : @"-Infinity";
    }
    if ([value isKindOfClass:[NSString class]] || [value isKindOfClass:[NSNumber class]] || value == [NSNull null]) return value;
    return @"<function>";
}

static BOOL Same(id a, id b, NSString *path, NSMutableString *why)
{
    if ([a isKindOfClass:[NSNumber class]] && [b isKindOfClass:[NSNumber class]]) {
        if (IsBoolean(a) != IsBoolean(b)) { [why appendFormat:@"%@: boolean %@ vs %@", path, a, b]; return NO; }
        if (IsBoolean(a)) { if (a == b) return YES; [why appendFormat:@"%@: %@ vs %@", path, a, b]; return NO; }
        double x = [a doubleValue], y = [b doubleValue];
        if (x == y) return YES;
        [why appendFormat:@"%@: %.17g vs %.17g", path, x, y];
        return NO;
    }
    if ([a isKindOfClass:[NSString class]] && [b isKindOfClass:[NSString class]]) {
        if ([a isEqualToString:b]) return YES;
        [why appendFormat:@"%@: \"%@\" vs \"%@\"", path, a, b];
        return NO;
    }
    if ([a isKindOfClass:[NSArray class]] && [b isKindOfClass:[NSArray class]]) {
        if ([a count] != [b count]) { [why appendFormat:@"%@: %lu items vs %lu", path, (unsigned long)[a count], (unsigned long)[b count]]; return NO; }
        for (NSUInteger i = 0; i < [a count]; i++)
            if (!Same([a objectAtIndex:i], [b objectAtIndex:i], [NSString stringWithFormat:@"%@[%lu]", path, (unsigned long)i], why)) return NO;
        return YES;
    }
    if ([a isKindOfClass:[NSDictionary class]] && [b isKindOfClass:[NSDictionary class]]) {
        if (![[NSSet setWithArray:[a allKeys]] isEqualToSet:[NSSet setWithArray:[b allKeys]]]) {
            [why appendFormat:@"%@: keys %@ vs %@", path, [[a allKeys] sortedArrayUsingSelector:@selector(compare:)], [[b allKeys] sortedArrayUsingSelector:@selector(compare:)]];
            return NO;
        }
        for (id key in a)
            if (!Same([a objectForKey:key], [b objectForKey:key], [NSString stringWithFormat:@"%@.%@", path, key], why)) return NO;
        return YES;
    }
    if (a == [NSNull null] && b == [NSNull null]) return YES;
    [why appendFormat:@"%@: %@ vs %@", path, NSStringFromClass([a class]), NSStringFromClass([b class])];
    return NO;
}

static void Walk(NSArray *nodes, void (^visit)(NSDictionary *node))
{
    for (id node in nodes) {
        if (![node isKindOfClass:[NSDictionary class]]) continue;
        visit(node);
        Walk([node objectForKey:@"children"], visit);
    }
}

static id FindHandler(NSArray *nodes, NSDictionary *query)
{
    __block NSInteger seen = 0;
    __block id found = nil;
    NSInteger index = [[query objectForKey:@"index"] integerValue];
    Walk(nodes, ^(NSDictionary *node) {
        if (found || ![[node objectForKey:@"type"] isEqual:[query objectForKey:@"type"]]) return;
        if (seen++ == index) found = [[node objectForKey:@"props"] objectForKey:[query objectForKey:@"prop"]];
    });
    return found;
}

static NSArray *Render(CGXDILScript *script, NSString *name)
{
    NSArray *nodes = [script render];
    DCheck(nodes != nil, "%s: render failed: %s", [name UTF8String], [script.lastError UTF8String]);
    return nodes;
}

static void Expect(NSArray *nodes, id expected, NSString *name)
{
    NSMutableString *why = [NSMutableString string];
    DCheck(Same(Normalized(nodes), expected, name, why), "%s", [why UTF8String]);
}

static void RunCase(NSDictionary *spec, NSString *directory, NSUInteger *rendered)
{
    NSString *name = [spec objectForKey:@"name"];
    NSString *code = [NSString stringWithContentsOfFile:[directory stringByAppendingPathComponent:[@"cases" stringByAppendingPathComponent:[spec objectForKey:@"file"]]]
                                               encoding:NSUTF8StringEncoding error:NULL];
    DCheck(code != nil, "%s: missing script", [name UTF8String]);
    CGXDILScript *script = [[[CGXDILScript alloc] initWithCode:code constants:[spec objectForKey:@"constants"] appData:[spec objectForKey:@"appData"]] autorelease];
    if ([[spec objectForKey:@"parse"] isEqual:@NO]) {
        DCheck(script == nil, "%s: a syntax error must not give a script", [name UTF8String]);
        return;
    }
    DCheck(script != nil, "%s: does not parse", [name UTF8String]);
    NSMutableArray *copied = [NSMutableArray array];
    script.copyHandler = ^(NSString *text) { [copied addObject:text]; };
    NSString *error = [spec objectForKey:@"error"];
    if (error) {
        NSArray *nodes = [script render];
        DCheck(nodes == nil, "%s: should fail", [name UTF8String]);
        DCheck([script.lastError rangeOfString:error].location != NSNotFound, "%s: error \"%s\"", [name UTF8String], [script.lastError UTF8String]);
        // A failed render leaves the script usable: the same failure again, no crash.
        DCheck([script render] == nil && script.lastError != nil, "%s: second render", [name UTF8String]);
        return;
    }
    NSArray *nodes = Render(script, name);
    (*rendered)++;
    Expect(nodes, [spec objectForKey:@"expect"], name);
    NSUInteger stepIndex = 0;
    for (NSDictionary *step in [spec objectForKey:@"steps"]) {
        NSString *stepName = [NSString stringWithFormat:@"%@ step %lu", name, (unsigned long)stepIndex++];
        id handler = FindHandler(nodes, [step objectForKey:@"find"]);
        DCheck(handler != nil && ![handler isKindOfClass:[NSString class]], "%s: no handler", [stepName UTF8String]);
        [copied removeAllObjects];
        BOOL changed = [script invoke:handler arguments:[step objectForKey:@"args"]];
        DCheck(script.lastError == nil, "%s: %s", [stepName UTF8String], [script.lastError UTF8String]);
        DCheck(changed == [[step objectForKey:@"changed"] boolValue], "%s: changed=%d", [stepName UTF8String], changed);
        DCheck([copied isEqualToArray:[step objectForKey:@"copied"]], "%s: copied %s", [stepName UTF8String], [[copied description] UTF8String]);
        nodes = Render(script, stepName);
        (*rendered)++;
        Expect(nodes, [step objectForKey:@"expect"], stepName);
    }
}

static NSString *Repeated(NSString *piece, NSUInteger count)
{
    NSMutableString *out = [NSMutableString stringWithCapacity:[piece length] * count];
    for (NSUInteger i = 0; i < count; i++) [out appendString:piece];
    return out;
}

static NSString *Wrapped(NSString *body)
{
    return [NSString stringWithFormat:@"DIL.render(__dil.jsx(()=>{%@},{\"key\":\"body:0\"}));", body];
}

static void CheckShapes(void)
{
    NSString *program = Wrapped(@"return __dil.jsx(\"text\",null,DIL.useConstants().tail,DIL.useAppData().end)");
    NSDictionary *early = @{@"code":program, @"constants":@{@"tail":@"P"}, @"appData":@{@"end":@"!"}};
    CGXDILScript *partial = [CGXDILScript answerScriptForVisual:early];
    DCheck(partial && partial != [CGXDILScript answerScriptForVisual:early], "independent cards shared a runtime");
    NSMutableDictionary *later = [[early mutableCopy] autorelease];
    later[@"constants"] = @{@"tail":@"PPU"};
    CGXDILScript *complete = [CGXDILScript answerScriptForVisual:later];
    DCheck(complete != partial, "stale streamed constants");
    later[@"appData"] = @{@"end":@" enters VBlank."};
    CGXDILScript *final = [CGXDILScript answerScriptForVisual:later];
    DCheck(final != complete, "stale streamed app data");
    NSArray *words = Render(final, @"final snapshot")[0][@"children"];
    DCheck([[words componentsJoinedByString:@""] isEqual:@"PPU enters VBlank."], "lost end of answer");

    // Foundation types of props, handles for handlers, stale handlers.
    NSString *code = Wrapped(@"const [n,setN]=DIL.useState(1);return __dil.jsx(\"box\",{\"on\":true,\"off\":false,\"count\":n,\"half\":0.5,"
                             "\"nothing\":null,\"skip\":undefined,\"text\":\"t\",\"onClick\":()=>setN(v=>v+1),\"set\":setN},n)");
    CGXDILScript *script = [CGXDILScript answerScriptForVisual:@{@"code":code}];
    CGXDILScript *second = [CGXDILScript answerScriptForVisual:@{@"code":code}];
    NSArray *nodes = Render(script, @"shapes");
    NSDictionary *box = [nodes objectAtIndex:0];
    NSDictionary *props = [box objectForKey:@"props"];
    DCheck([props objectForKey:@"on"] == (id)kCFBooleanTrue && [props objectForKey:@"off"] == (id)kCFBooleanFalse, "booleans are CFBoolean");
    DCheck([[props objectForKey:@"count"] isEqual:@1] && !IsBoolean([props objectForKey:@"count"]), "integer prop");
    DCheck([[props objectForKey:@"half"] doubleValue] == 0.5, "fraction prop");
    DCheck([props objectForKey:@"nothing"] == [NSNull null] && ![props objectForKey:@"skip"], "null kept, undefined dropped");
    DCheck([[box objectForKey:@"children"] isEqual:@[@"1"]], "number child becomes a string");
    id onClick = [props objectForKey:@"onClick"], setter = [props objectForKey:@"set"];
    DCheck(onClick && ![onClick isKindOfClass:[NSString class]] && ![onClick isKindOfClass:[NSNumber class]], "handler is opaque");
    NSArray *secondNodes = Render(second, @"another message");
    DCheck([script invoke:onClick arguments:nil], "updater changes state");
    DCheck([Render(second, @"independent")[0][@"children"] isEqual:@[@"1"]], "state crossed messages");
    DCheck(secondNodes.count == 1, "missing second card");
    DCheck([script invoke:setter arguments:@[@2]] == NO && script.lastError == nil, "same value is no change");
    DCheck([script invoke:setter arguments:@[@5]], "setter value");
    nodes = Render(script, @"shapes rerender");
    DCheck([[[nodes objectAtIndex:0] objectForKey:@"children"] isEqual:@[@"5"]], "state survives render");
    // The handler from the previous render no longer runs (its scope is gone) but does not crash.
    [script invoke:onClick arguments:nil];
    DCheck([script invoke:@"not a function" arguments:nil] == NO && script.lastError != nil, "invoke of a non-function");
    CGXDILScript *other = [[[CGXDILScript alloc] initWithCode:code constants:nil appData:nil] autorelease];
    Render(other, @"other");
    DCheck([other invoke:[[[[script render] objectAtIndex:0] objectForKey:@"props"] objectForKey:@"onClick"] arguments:nil] == NO
           && other.lastError != nil, "a handler from another script is refused");
}

// Runs a block on a thread with a 512 KB stack, like a background queue on the device.
static void *CallBlock(void *block)
{
    @autoreleasepool {
        ((void (^)(void))block)();
    }
    return NULL;
}

static void OnSmallStack(void (^block)(void))
{
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setstacksize(&attributes, 512 * 1024);
    pthread_t thread;
    DCheck(pthread_create(&thread, &attributes, CallBlock, block) == 0, "thread");
    pthread_join(thread, NULL);
    pthread_attr_destroy(&attributes);
}

static void CheckHostile(void)
{
    // Deep nesting fails to parse instead of overflowing the stack.
    NSString *deepParens = [NSString stringWithFormat:@"%@1%@", Repeated(@"(", 200000), Repeated(@")", 200000)];
    NSString *deepArrays = [NSString stringWithFormat:@"const a=%@%@;", Repeated(@"[", 100000), Repeated(@"]", 100000)];
    NSString *deepArrows = [NSString stringWithFormat:@"const f=%@1;", Repeated(@"()=>", 100000)];
    __block BOOL parsed = NO;
    OnSmallStack(^{
        for (NSString *source in @[deepParens, deepArrays, deepArrows]) {
            CGXDILScript *script = [[CGXDILScript alloc] initWithCode:source constants:nil appData:nil];
            if (script) parsed = YES;
            [script release];
        }
    });
    DCheck(!parsed, "deep nesting must not parse on a small stack");
    // A deep tree that parsed on a large stack fails cleanly when rendered on a small one.
    NSString *deepSum = [NSString stringWithFormat:@"DIL.render(__dil.jsx(\"text\",null,%@0%@))", Repeated(@"1+(", 4000), Repeated(@")", 4000)];
    CGXDILScript *deep = [[[CGXDILScript alloc] initWithCode:deepSum constants:nil appData:nil] autorelease];
    DCheck(deep != nil, "deep sum parses on the main thread");
    __block BOOL renderedDeep = YES;
    OnSmallStack(^{ renderedDeep = [deep render] != nil; });
    DCheck(!renderedDeep && [deep.lastError rangeOfString:@"Stack"].location != NSNotFound, "small stack: %s", [deep.lastError UTF8String]);
    // Unbalanced or truncated input.
    for (NSString *bad in @[@"", @"(", @"}", @"`${", @"\"abc", @"/* x", @"a ?", @"const", @"x => ", @"[1,2", @"{a:}", @"1..2",
                            @"let [a] ;", @"for (const x of) {}", @"a?.b = 1", @"\\u0061", @"class A {}", @"label: 1"]) {
        CGXDILScript *script = [[[CGXDILScript alloc] initWithCode:bad constants:nil appData:nil] autorelease];
        DCheck(script == nil || [script render] == nil, "bad input %s", [bad UTF8String]);
    }
    // A script that does not render a tree fails cleanly.
    CGXDILScript *empty = [[[CGXDILScript alloc] initWithCode:@"1+1" constants:nil appData:nil] autorelease];
    DCheck(empty && [empty render] == nil && empty.lastError, "no render");
    // Long but flat expressions are fine.
    NSString *longSum = [NSString stringWithFormat:@"DIL.render(__dil.jsx(\"text\",null,0%@))", Repeated(@"+1", 20000)];
    CGXDILScript *sum = [[[CGXDILScript alloc] initWithCode:longSum constants:nil appData:nil] autorelease];
    DCheck(sum != nil, "long flat expression parses");
    NSArray *nodes = [sum render];
    DCheck(nodes == nil || [[[[nodes objectAtIndex:0] objectForKey:@"children"] objectAtIndex:0] isEqualToString:@"20000"],
           "long flat expression: %s", [sum.lastError UTF8String]);
    // Deep recursion through the jsx of nested components fails the render.
    NSString *nestedComponents = Wrapped(@"const C=({d})=>__dil.jsx(\"box\",null,__dil.jsx(C,{d:d+1}));return __dil.jsx(C,{d:0})");
    CGXDILScript *recursive = [[[CGXDILScript alloc] initWithCode:nestedComponents constants:nil appData:nil] autorelease];
    DCheck([recursive render] == nil && recursive.lastError, "recursive components");
    // Self-referencing values do not hang the conversions.
    NSString *cycle = Wrapped(@"const a=[1];a.push(a);const o={};o.self=o;let s;try{s=JSON.stringify(o)}catch(e){s=e.name}"
                              "return __dil.jsx(\"text\",{\"o\":0},String(a).length>0?\"ok\":\"\",s)");
    CGXDILScript *cyclic = [[[CGXDILScript alloc] initWithCode:cycle constants:nil appData:nil] autorelease];
    nodes = [cyclic render];
    DCheck(nodes && [[[nodes objectAtIndex:0] objectForKey:@"children"] isEqual:(@[@"ok", @"TypeError"])], "cycles: %s", [cyclic.lastError UTF8String]);
    NSString *cyclicProp = Wrapped(@"const o={};o.self=o;return __dil.jsx(\"box\",{\"value\":o})");
    CGXDILScript *cyclicProps = [[[CGXDILScript alloc] initWithCode:cyclicProp constants:nil appData:nil] autorelease];
    DCheck([cyclicProps render] == nil && cyclicProps.lastError, "cyclic prop fails the render");
    // Exponential string growth hits the memory budget, not the device.
    NSString *growth = Wrapped(@"let parts=[];for(let i=0;i<200000;i++){parts.push(\"abcdefghij\".repeat(100))}return __dil.jsx(\"text\",null,parts.length)");
    CGXDILScript *grower = [[[CGXDILScript alloc] initWithCode:growth constants:nil appData:nil] autorelease];
    DCheck([grower render] == nil && [grower.lastError rangeOfString:@"budget"].location != NSNotFound, "memory budget: %s", [grower.lastError UTF8String]);
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "usage: replay <tests/dil-script>\n");
            return 2;
        }
        NSString *directory = [NSString stringWithUTF8String:argv[1]];
        NSData *data = [NSData dataWithContentsOfFile:[directory stringByAppendingPathComponent:@"cases.json"]];
        NSArray *cases = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        DCheck([cases count] > 0, "no cases");
        NSUInteger rendered = 0;
        for (NSDictionary *spec in cases) {
            @autoreleasepool {
                RunCase(spec, directory, &rendered);
            }
        }
        CheckShapes();
        CheckHostile();
        printf("DIL_SCRIPT_REPLAY_OK cases=%lu renders=%lu checks=%lu\n", (unsigned long)[cases count], (unsigned long)rendered, (unsigned long)checks);
    }
    return 0;
}
