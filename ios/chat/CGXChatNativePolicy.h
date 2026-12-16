#import <Foundation/Foundation.h>
BOOL CGXNativeUUIDIsValid(id value);
BOOL CGXCNSameUUID(id a,id b);
// Updates owned message ID and text together. A rejected snapshot leaves all three values unchanged.
BOOL CGXCNApplyAssistantSnapshot(NSDictionary *message, BOOL allowReplacement,
                                 NSString **messageID, NSString **text, BOOL *finished);
NSString *CGXCNHash(NSString *value);
NSDictionary *CGXCNHeaders(id value);
NSDictionary *CGXCNBody(NSString *text,NSString *user,NSString *parent,NSString *conversation,NSString *model);
NSString *CGXCNReadback(NSDictionary *conversation,NSString *cid,NSString *uid,NSString *aid,NSString *hash);
// Identity-bound recovery snapshot; may still be in progress.
NSDictionary *CGXCNRecoveryMessage(NSDictionary *conversation,NSString *cid,NSString *uid,NSString *aid,NSString *hash);
NSTimeInterval CGXCNRecoveryDelay(NSUInteger completedReads);

// Canonical visible final answer of a planned turn, bound to the original user/hash.
/* Seconds before the next history read while a tool answer (an image being made) is not written yet. */
NSTimeInterval CGXCNToolAnswerDelay(NSUInteger completedReads);
NSString *CGXCNPlanReadback(NSDictionary *conversation, NSString *conversationID, NSString *userID, NSString *textHash);
// A prepared plan carries its own admitted model. Session and service stops still apply.
BOOL CGXCNBlocksGeneration(NSString *issue);
BOOL CGXCNModelLoadRequired(NSDictionary *plan, NSString *issue);
// An interrupted ordinary stream with known identities permits history reads only.
NSUInteger CGXCNInterruptedReads(NSString *issue, BOOL planned, NSString *cid, NSString *aid,
                                 NSUInteger characters, BOOL finished);
