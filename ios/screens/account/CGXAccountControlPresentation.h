// Foundation-only logic of the account screens (CGXAccountControlsScreens.m): request building for the
// writes for memory, settings, account and sessions (exact contract parameters of
// contracts/account-controls and account-sessions contracts.json, without operationId — CGXJournaledMutation adds it),
// input validation and the honest texts of capacity, receipts and operation status.
// Tests: tests/account-controls/replay.m. No UIKit.
#import "../common/CGXJournaledMutation.h"
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
// memories.delete {expectedRevision, memoryId, confirmed:true}. The 6D provider checks expectedRevision
// against the revision of THIS memory (AccountControlMemory.revision), not the list revision. nil: malformed.
NSDictionary *CGXMemoryDeleteRequest(NSDictionary *memory);
// memories.prioritize {expectedRevision, memoryId} (memory revision); nil: malformed or already a priority.
NSDictionary *CGXMemoryPrioritizeRequest(NSDictionary *memory);
// memories.deleteAll {expectedRevision (AccountControlMemoryList.revision of memories.list), confirmed:true};
// nil: no revision, not the full list (a search result) or an empty list.
NSDictionary *CGXMemoryDeleteAllRequest(NSDictionary *list);
// A revision-bound switch (memories.management.update, preferences.set*, privacy.locationControls.update):
// {expectedRevision: state.revision, enabled}. nil: no revision.
NSDictionary *CGXSettingRequest(NSDictionary *state, BOOL enabled);
BOOL CGXMemoryIsPriority(NSDictionary *memory);       // status "warm" (what memories.prioritize sets)
// memories.search query: trimmed, at most 1000 UTF-16 units without splitting a character; nil when empty.
NSString *CGXMemorySearchQuery(NSString *typed);
// Instant local feedback while the server search runs: items whose content contains the query.
NSArray *CGXMemoryFilter(NSArray *items, NSString *query);
// AccountControlCapacity → «Memory is 42% full» or «1,200 of 8,000 tokens used»; nil when nothing is reported.
NSString *CGXMemoryCapacityText(NSDictionary *capacity);
BOOL CGXMemoryAlmostFull(NSDictionary *capacity);     // ≥ 80 % (percentUsed or used/max)

// Account requests (privacy.exportData / privacy.deleteAccount) without operationId.
extern NSString *const CGXDeleteConfirmationWord;     // "DELETE" (the 6D provider requires exactly this)
BOOL CGXDeleteConfirmationValid(NSString *typed);     // trimmed text equals the word (case-sensitive)
NSDictionary *CGXDeleteAccountRequest(NSString *typed); // {confirmed:true, confirmation:"DELETE"} or nil
NSDictionary *CGXExportRequest(void);                 // {confirmed:true}
// receipt.actionRequired → what the user has to do (localized); nil for null/unknown.
NSString *CGXAccountActionText(id actionRequired);
// AccountControlReceipt of an account request → one honest line. Deletion is only called done when verified.
NSString *CGXAccountReceiptText(NSDictionary *receipt, NSString *command);
// AccountControlOperationStatus (privacy.operationStatus) → one honest line; nil for a malformed status.
NSString *CGXAccountStatusText(NSDictionary *status);
BOOL CGXAccountStatusSettled(NSDictionary *status, NSString *operationId); // completed/rejected for this ID
#ifdef __cplusplus
}
#endif
