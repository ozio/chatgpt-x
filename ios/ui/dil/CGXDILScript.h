#import <Foundation/Foundation.h>

// Runs a model_dil_v2 script; the result is a plain tree for a native renderer.
//
// A node is either an NSString (text) or an element:
//   @{ @"type": NSString,        // tag ("box", "text", "svg", ...) or component name ("Entity", "Cite", "Link", ...)
//      @"props": NSDictionary,   // NSString, NSNumber (booleans are kCFBooleanTrue/False), NSNull, NSArray, NSDictionary;
//                                // event handlers are opaque objects to pass back to -invoke:arguments:
//      @"children": NSArray }    // nodes; fragments and nested arrays are already flattened
//
// State from DIL.useState survives between renders. Event handlers stay valid
// until the next -render. Not thread-safe: use an instance from one thread at a time.
@interface CGXDILScript : NSObject
// Main-thread answer cards and their measuring copies share state for identical inputs.
+ (CGXDILScript *)answerScriptForVisual:(NSDictionary *)visual;
- (id)initWithCode:(NSString *)code constants:(id)constants appData:(id)appData; // nil if it does not parse
@property (nonatomic, copy) void (^copyHandler)(NSString *text);  // GenUI.copy
@property (nonatomic, readonly) NSString *lastError;               // why the last render or invoke failed
- (NSArray *)render;   // the top-level nodes, or nil when the script fails
- (BOOL)invoke:(id)callback arguments:(NSArray *)arguments; // an onClick/onChange/... value from the tree; YES when state changed and -render should run again
@end
