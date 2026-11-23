#import <Foundation/Foundation.h>
BOOL OR6Live7Allowed(NSURLRequest *request,NSString *conversation,NSString *share);
NSDictionary *OR6Live7Limits(void);
BOOL OR6Live7Mutation(NSString *operation);
BOOL OR6Live7ResumeValid(id checkpoint,NSString *run);

BOOL OR6Live7NeedsReconcile(NSString *op,BOOL possible,NSUInteger sendsBefore,NSUInteger sendsAfter,NSUInteger writeAttempts);
BOOL OR6Live7Reconciled(NSDictionary *result, NSString *operationId);
BOOL OR6Live7OwnRecovery(id snapshot,NSString *conversation,NSString *user,NSString *scope,NSString *marker);
