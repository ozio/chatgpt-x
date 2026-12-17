#import <Foundation/Foundation.h>

typedef enum {
    CGXWebPortCold,
    CGXWebPortReuseBridge,
    CGXWebPortAddBridge,
    CGXWebPortActive,
    CGXWebPortPartial,
    CGXWebPortIncompatible,
    CGXWebPortRequiresCleanProcess
} CGXWebPortStart;

NSArray *CGXWebPortDormant(NSArray *images, NSString *identifier,
                           BOOL (^verified)(NSDictionary *), BOOL (^absent)(NSString *));
NSArray *CGXWebPortWithoutDormant(NSArray *images, NSArray *idle);

// A matching filename alone does not establish that a hook or engine is active.
CGXWebPortStart CGXWebPortPlan(NSArray *images, BOOL requireBundled,
                               BOOL (^verifiedSystemImage)(NSDictionary *image));
// Only consider a new system engine when the bundled compatibility layer is unnecessary.
BOOL CGXWebPortCanStartSystemEngine(CGXWebPortStart plan, BOOL requireBundled, BOOL modernUIKit);
// Returns the path for the JavaScript probe only after checking origin and
// completeness. A nil bundle root selects the verified system engine.
NSString *CGXWebPortCheckImages(NSArray *images, NSArray *before, NSString *bundleRoot,
                                 BOOL systemTLS, BOOL needTLS, NSString *origin, NSMutableDictionary *metrics);
NSString *CGXWebPortComponents(NSArray *images);
