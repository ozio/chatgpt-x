#import <Foundation/Foundation.h>

// Build semantic descriptions from already rendered content. The UI owns focus and activation.
NSArray *CGXAccessibleContent(NSDictionary *presentation, NSError **error);
NSDictionary *CGXAccessibleControl(NSString *identifier, NSString *label, NSString *hint, NSString *action, BOOL enabled, BOOL selected, NSError **error);
