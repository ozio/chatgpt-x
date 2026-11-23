#import "../attachments/CGXDraftAttachments.h"
#import <Foundation/Foundation.h>

// Truthful generation.status text: no invented reasoning, no ETA. nil for
// writing/complete (the streamed text itself is the progress).
NSString *CGXGenerationStatusTitle(NSString *phase);

// While a safe Retry of a refused send waits: the attachments model and the state keep the
// reserved draft's options (CGXChatConversationState.optionsLocked). Called by the conversation
// screen after every Send/Retry receipt; returns the lock.
@class CGXChatConversationState, CGXGenerationActions, CGXDraftAttachments;
BOOL CGXSyncGenerationRetryLock(CGXChatConversationState *state, CGXGenerationActions *actions, CGXDraftAttachments *files, BOOL retryStage);
