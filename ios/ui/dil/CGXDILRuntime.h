#import <Foundation/Foundation.h>
#import "CGXDILSyntax.h"

// Tree-walking interpreter for a CGXDILProgram. Keeps DIL.useState state
// between renders. Not thread-safe: use one instance from one thread at a time.
@interface CGXDILRuntime : NSObject

- (id)initWithProgram:(CGXDILProgram *)program;

@property (nonatomic, copy) void (^copyHandler)(NSString *text);
@property (nonatomic, assign) NSUInteger stepBudget;  // per render or invoke; default 2,000,000

// Runs the whole script. Returns the flattened top-level nodes, or nil with
// *error set.
- (NSArray *)renderWithConstants:(id)constants appData:(id)appData error:(NSString **)error;

// Calls a function value taken from the last rendered tree. Returns YES when
// a state setter changed state. *error is set when the call threw.
- (BOOL)invoke:(id)callback arguments:(NSArray *)arguments error:(NSString **)error;

@end
