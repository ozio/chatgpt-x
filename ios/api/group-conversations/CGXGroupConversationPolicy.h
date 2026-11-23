#import "../CGXAPICore.h"
NSDictionary *CGXGroupConversationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXGroupConversationCommand(NSString *operation);
BOOL CGXGroupConversationMutation(NSString *operation);
NSURLRequest *CGXGroupConversationRequest(NSString *operation,NSDictionary *parameters);
BOOL CGXGroupConversationAllowedRequest(NSURLRequest *request);
NSDictionary *CGXGroupConversationDecode(NSString *operation,id raw,NSDictionary *parameters,NSError **error);
// Private native GG invitation parser; never place this dictionary in a Core DTO.
NSDictionary *CGXGroupConversationInvitation(NSString *URL);
