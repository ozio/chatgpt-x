#import "CGXDILScript.h"
#import <dispatch/dispatch.h>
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
    NSString *code = visual[@"code"];
    if (![code isKindOfClass:NSString.class] || !code.length) return nil;
    return [[[self alloc] initWithCode:code constants:visual[@"constants"] appData:visual[@"appData"]] autorelease];
}

- (id)initWithCode:(NSString *)code constants:(id)constants appData:(id)appData
{
    if ((self = [super init])) {
        // Only the parsed program is reusable. Each message owns its state and callbacks.
        static NSCache *programs;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ programs = [NSCache new]; programs.countLimit = 24; });
        CGXDILProgram *program = code ? [programs objectForKey:code] : nil;
        if (!program) {
            NSString *error = nil;
            program = [CGXDILProgram programWithSource:code error:&error];
            if (!program) { [self release]; return nil; }
            [programs setObject:program forKey:[[code copy] autorelease]];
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
