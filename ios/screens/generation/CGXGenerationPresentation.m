#import "CGXGenerationPresentation.h"
#import "../../chat/CGXChatUIState.h"
#import "CGXGenerationActions.h"
#import "../attachments/CGXDraftAttachments.h"
#import "../../localization/CGXLocalization.h"

NSString *CGXGenerationStatusTitle(NSString *phase) {
    if ([phase isEqual:@"queued"]) return CGXL(@"Queued…");
    if ([phase isEqual:@"preparing"]) return CGXL(@"Preparing the request…");
    if ([phase isEqual:@"thinking"]) return CGXL(@"Thinking…");
    if ([phase isEqual:@"searching"]) return CGXL(@"Searching the web…");
    if ([phase isEqual:@"making_image"]) return CGXL(@"Creating image…");
    if ([phase isEqual:@"interrupted"]) return CGXL(@"Interrupted");
    if ([phase isEqual:@"unknown"]) return CGXL(@"Status unknown");
    return nil;
}

BOOL CGXSyncGenerationRetryLock(CGXChatConversationState *state, CGXGenerationActions *actions, CGXDraftAttachments *files, BOOL retryStage) {
    BOOL lock = retryStage && actions.canRetry;
    state.optionsLocked = lock; files.locked = lock;
    return lock;
}
