#import "CGXDILScript.h"
#import "CGXDILRuntime.h"
#import "CGXDILSyntax.h"

@implementation CGXDILScript {
    CGXDILRuntime *_runtime;
    id _constants;
    id _appData;
    NSString *_lastError;
}

@synthesize lastError = _lastError;

+ (CGXDILScript *)answerScriptForVisual:(NSDictionary *)visual
{
    static NSMutableDictionary *scripts;
    static NSMutableArray *order;
    NSString *code = visual[@"code"];
    if (![code isKindOfClass:NSString.class] || !code.length) return nil;
    if (!scripts) { scripts = [NSMutableDictionary new]; order = [NSMutableArray new]; }
    // The same program can receive a longer paragraph in the next stream
    // snapshot. Never keep rendering its earlier constants or app data.
    CGXDILScript *script = scripts[code];
    id constants = visual[@"constants"], data = visual[@"appData"];
    if (!script || !(script->_constants == constants || [script->_constants isEqual:constants]) ||
                   !(script->_appData == data || [script->_appData isEqual:data])) {
        script = [[[CGXDILScript alloc] initWithCode:code constants:constants appData:data] autorelease];
        if (!script) return nil;
        scripts[code] = script;
    }
    [order removeObject:code];
    [order addObject:code];
    if (order.count > 24) { [scripts removeObjectForKey:order[0]]; [order removeObjectAtIndex:0]; }
    return script;
}

- (id)initWithCode:(NSString *)code constants:(id)constants appData:(id)appData
{
    if ((self = [super init])) {
        NSString *error = nil;
        CGXDILProgram *program = [CGXDILProgram programWithSource:code error:&error];
        if (!program) {
            [self release];
            return nil;
        }
        _runtime = [[CGXDILRuntime alloc] initWithProgram:program];
        _constants = [constants retain];
        _appData = [appData retain];
    }
    return self;
}

- (void)dealloc
{
    [_runtime release];
    [_constants release];
    [_appData release];
    [_lastError release];
    [super dealloc];
}

- (void (^)(NSString *))copyHandler
{
    return _runtime.copyHandler;
}

- (void)setCopyHandler:(void (^)(NSString *))copyHandler
{
    _runtime.copyHandler = copyHandler;
}

- (void)setLastError:(NSString *)error
{
    if (error == _lastError) return;
    [_lastError release];
    _lastError = [error copy];
}

- (NSArray *)render
{
    NSString *error = nil;
    NSArray *nodes = [_runtime renderWithConstants:_constants appData:_appData error:&error];
    [self setLastError:error];
    return nodes;
}

- (BOOL)invoke:(id)callback arguments:(NSArray *)arguments
{
    NSString *error = nil;
    BOOL changed = [_runtime invoke:callback arguments:arguments error:&error];
    [self setLastError:error];
    return changed;
}

@end
