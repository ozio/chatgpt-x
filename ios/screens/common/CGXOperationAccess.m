#import "CGXOperationAccess.h"
#import "../../api/conversation-services/CGXConversationServicesCore.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"

static NSDictionary *gTiers;

#ifdef CGX_CHAT_ACCEPTANCE
NSDictionary *CGXCurrentOperationTiers(void) { return gTiers; }
#endif
void CGXSetOperationTiers(NSDictionary *tiers) { NSDictionary *t = [tiers isKindOfClass:NSDictionary.class] ? [tiers copy] : nil; [gTiers release]; gTiers = t; }
NSString *CGXOperationTier(NSString *op) { id t = op ? gTiers[op] : nil; return [t isKindOfClass:NSString.class] ? t : nil; }
// Built once: the chat list asks for several tiers per row, and an array literal per call added up.
static NSSet *CGXGrantedTiers(void) {
    static NSSet *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[NSSet alloc] initWithObjects:@"local", @"candidate_read", @"handoff", @"user_action", @"live_verified", nil]; });
    return s;
}
static NSSet *CGXUnverifiedTiers(void) {
    static NSSet *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[NSSet alloc] initWithObjects:@"candidate_read", @"handoff", @"user_action", nil]; });
    return s;
}
BOOL CGXCanPerformOperation(CGXAPICore *core, NSString *op) {
    if (![core isKindOfClass:CGXConversationServicesCore.class]) return NO;
    NSString *t = CGXOperationTier(op);
    // An explicitly confirmed action grants access at its own tier.
    return t && [CGXGrantedTiers() containsObject:t];
}
BOOL CGXCanPerformAllOperations(CGXAPICore *core, NSArray *ops) { if (!ops.count) return NO; for (NSString *op in ops) if (!CGXCanPerformOperation(core, op)) return NO; return YES; }
BOOL CGXOperationIsUnverified(NSString *op) { NSString *t = CGXOperationTier(op); return t && [CGXUnverifiedTiers() containsObject:t]; }
NSUInteger CGXOperationContextGeneration(CGXAPICore *core) { return [core.diagnostics[@"generation"] unsignedIntegerValue]; }
NSString *CGXNewOperationID(void) { return [CGXChatUUID() lowercaseString]; }

NSString *CGXOperationErrorText(NSError *e) {
    NSString *code = e.userInfo[@"code"] ?: @"", *dispatch = e.userInfo[@"dispatch"];
    if ([code isEqual:@"capability_unverified"]) return CGXL(@"This function is not available in this build.");
    if ([code isEqual:@"permission_denied"] || [code isEqual:@"owner_mismatch"]) return CGXL(@"This account cannot change it from ChatGPT X.");
    if ([code isEqual:@"conflict"]) return CGXL(@"The data changed or another request is running. Read it again first.");
    if ([code isEqual:@"duplicate_operation"]) return CGXL(@"This request was already made. It is not sent again.");
    if ([code isEqual:@"unsupported_media"]) return CGXL(@"This kind of request is not supported in ChatGPT X.");
    if ([code isEqual:@"invalid_operation_state"] || [code isEqual:@"invalid_request"]) return CGXL(@"This action is not possible in the current state.");
    if ([dispatch isEqual:@"possible"] && ![code isEqual:@"uncertain_outcome"]) return [NSString stringWithFormat:@"%@ %@", CGXChatErrorText(e), CGXL(@"It may have been applied; it is not repeated.")];
    return CGXChatErrorText(e);
}
