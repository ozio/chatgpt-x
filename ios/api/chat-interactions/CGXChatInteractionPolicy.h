#import "../CGXAPICore.h"
NSDictionary *CGXChatInteractionRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXChatInteractionCommand(NSString *operation);
BOOL CGXChatInteractionMutation(NSString *operation);
NSURLRequest *CGXChatInteractionRequest(NSString *operation,NSDictionary *parameters);
BOOL CGXChatInteractionAllowedRequest(NSURLRequest *request);
NSDictionary *CGXChatInteractionDecode(NSString *operation,id raw,NSDictionary *parameters,NSError **error);
