#import "../CGXAPICore.h"

extern NSString *const CGXConversationToolsModuleID;
NSDictionary *CGXConversationToolsRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXIsConversationToolOperation(NSString *operation);
BOOL CGXIsConversationToolMutation(NSString *operation);
NSString *CGXNewToolOperationID(void);
NSDictionary *CGXBuildConversationToolPlan(NSString *operation,NSDictionary *parameters,NSDictionary *conversation,NSString *model,NSString *hint,NSDictionary *challenge,NSError **error);
NSDictionary *CGXReadPendingToolAction(NSString *operation,NSDictionary *raw,NSString *conversation,NSString *message,NSError **error);
NSURLRequest *CGXConversationToolRequest(NSString *operation,NSDictionary *parameters,NSError **error);
BOOL CGXAllowsConversationToolRequest(NSURLRequest *request);
NSDictionary *CGXReadConversationToolResult(NSDictionary *receipt,NSDictionary *assistant,NSError **error);
NSDictionary *CGXReadImageCreationResult(id raw,NSDictionary *binding,NSString *operationId,NSError **error);
// Authoritative active-branch history only: startup prose/stream COMPLETE never prove a research report.
NSDictionary *CGXReadResearchResult(NSDictionary *conversation,NSDictionary *binding,NSString *operationId,NSError **error);
