#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// One remote mutation with an immutable operation ID.
// phase: idle | running | done | failed (proven not dispatched: a NEW explicit attempt is
// allowed) | blocked (service stop signal) | uncertain (possibly applied: only the read-only
// reconcile operation is offered, never a resend).
@interface CGXJournaledMutation : NSObject
- (id)initWithCore:(CGXAPICore *)core reconcile:(NSString *)reconcileOperation;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSString *phase, *operationId, *operation, *intent;
@property (nonatomic, readonly) NSDictionary *receipt;
@property (nonatomic, readonly) NSError *error;
@property (nonatomic, readonly) BOOL verified;  // receipt.verified (read-back proof), not just acknowledged
// parameters without operationId; intent: the unresolved key (refused while unresolved).
- (BOOL)perform:(NSString *)operation parameters:(NSDictionary *)parameters intent:(NSString *)intent;
// The same with an operation ID the trusted host already bound private data to (PIN secrets, account
// authorization): the ID must be a UUID and is used unchanged for the write and its reconcile.
- (BOOL)perform:(NSString *)operation parameters:(NSDictionary *)parameters intent:(NSString *)intent operationId:(NSString *)operationId;
- (BOOL)reconcile; // uncertain/unverified only: read-only check with the same operation ID
- (void)cancel;    // a running write becomes uncertain (it may have been applied)
@end
