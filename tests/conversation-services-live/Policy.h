#import <Foundation/Foundation.h>
BOOL CGXConversationServiceProbeAllowed(NSURLRequest *request,NSString *conversation,NSString *share);
NSDictionary *CGXConversationServiceProbeLimits(void);
BOOL CGXConversationServiceProbeMutation(NSString *operation);
BOOL CGXConversationServiceProbeResumeValid(id checkpoint,NSString *run);

BOOL CGXConversationServiceProbeNeedsReconcile(NSString *op,BOOL possible,NSUInteger sendsBefore,NSUInteger sendsAfter,NSUInteger writeAttempts);
BOOL CGXConversationServiceProbeReconciled(NSDictionary *result, NSString *operationId);
BOOL CGXConversationServiceProbeOwnRecovery(id snapshot,NSString *conversation,NSString *user,NSString *scope,NSString *marker);
