#import "../CGXAPICore.h"

extern NSString *const CGXConversationCatalogModuleID;
// Extension registry is loaded by the trusted host, never from the network.
NSDictionary *CGXConversationCatalogRegistry(NSDictionary *base, NSDictionary *extension, NSError **error);
BOOL CGXIsConversationCatalogMutation(NSString *operation);
BOOL CGXIsConversationCatalogOperation(NSString *operation);
NSURLRequest *CGXConversationCatalogRequest(NSString *operation, NSDictionary *parameters, NSError **error);
BOOL CGXAllowsConversationCatalogRequest(NSURLRequest *request);
NSDictionary *CGXReadShareLink(id value, NSString *expectedID, NSError **error);
NSDictionary *CGXCodeCopyPayload(NSDictionary *parameters, NSError **error);

// Public snapshots may omit the sole empty root parent; owned wire graphs remain strict.
NSDictionary *CGXReadSharedConversation(id value,NSString *shareId,NSError **error);
