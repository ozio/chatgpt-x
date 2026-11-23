#import "../CGXAPICore.h"
NSDictionary *CGXConversationAccessRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXIsConversationAccessOperation(NSString *operation);
BOOL CGXIsConversationAccessMutation(NSString *operation);
BOOL CGXIsLockedConversationPIN(id value);
NSDictionary *CGXDecodeLockedConversationStatus(id raw,NSError **error);
NSDictionary *CGXDecodeConversationAccess(NSString *operation,id raw,NSDictionary *parameters,NSError **error);
NSURLRequest *CGXConversationAccessRequest(NSString *operation,NSDictionary *parameters,NSDictionary *secrets);
BOOL CGXConversationAccessAllowsRequest(NSURLRequest *request);
NSString *CGXConversationAccessWireError(id raw);
