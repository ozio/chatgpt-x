#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// Share link preparation. shares.create needs the conversation's CURRENT node, which a list
// summary may lack or carry stale, so the sheet first reads it: one read-only history.get for
// the exact conversation in the current Core context. Nothing is created or published here.
// The reply must be the same conversation (id equal to the request), with a UUID currentNode
// that is one of its nodes; anything else fails closed. -createParametersForConversation:
// (asked at the Create tap) returns the shares.create parameters only while the prepared
// conversation, node and Core generation (owner/credential context) still match.
// One read at a time; -retry is only another READ after a failure that is not a stop signal or
// a context change. -cancel (dismissal, background) drops late/duplicate replies.
// phase: idle | preparing | ready | failed | cancelled
@interface CGXSharePreparation : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSString *phase, *conversationId, *currentNode;
@property (nonatomic, readonly) NSError *error;
@property (nonatomic, readonly) BOOL retryAvailable;
- (BOOL)prepareConversation:(NSString *)conversationId; // NO: invalid ID, already preparing, cancelled
- (BOOL)retry;
- (NSDictionary *)createParametersForConversation:(NSString *)conversationId; // {conversationId, currentNode, publish:YES} or nil
- (void)cancel;
- (NSDictionary *)diagnostics; // counts and phase only (no IDs)
@end
