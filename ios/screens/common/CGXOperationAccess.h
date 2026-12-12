#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

// A missing tier disables operations that require admission.
#ifdef CGX_CHAT_ACCEPTANCE
NSDictionary *CGXCurrentOperationTiers(void);
#endif
void CGXSetOperationTiers(NSDictionary *tiers);
NSString *CGXOperationTier(NSString *operation);           // local | candidate_read | handoff | live_verified | denied | nil
BOOL CGXCanPerformOperation(CGXAPICore *core, NSString *operation); // composed AllCore and a granted tier (no stage check)
BOOL CGXCanPerformAllOperations(CGXAPICore *core, NSArray *operations);
BOOL CGXOperationIsUnverified(NSString *operation);          // candidate_read/handoff (inventory/diagnostics label; screens show plain states)
NSString *CGXNewOperationID(void);                   // new lowercase UUID
// Core context generation: changes with every owner/credential transition (setContextKey) and cancelAll.
NSUInteger CGXOperationContextGeneration(CGXAPICore *core);
NSString *CGXOperationErrorText(NSError *error);
