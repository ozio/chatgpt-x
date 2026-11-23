#import "../CGXAPICore.h"
// Existing Core intentionally journals Send/Transcribe mutations. Stop shares
// the active Send ID; dictation.retry is journaled by the operation controls provider. Their
// cancellation/late-context errors still need conservative dispatch semantics.
@interface CGXRemoteOperationCore:CGXAPICore@end
