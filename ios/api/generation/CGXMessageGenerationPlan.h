#import <Foundation/Foundation.h>

// Private generation plans carry inert request data and opaque attachment IDs.
NSDictionary *CGXBuildMessageGenerationPlan(NSString *operation, NSDictionary *parameters,
                                            NSDictionary *conversation, NSString *model,
                                            NSArray *attachments, NSError **error);
