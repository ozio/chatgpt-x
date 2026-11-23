#import "../CGXAPICore.h"
BOOL CGXConversationConfigurationCommand(NSString *operation);
BOOL CGXConversationConfigurationMutation(NSString *operation);
BOOL CGXConversationConfigurationUUID(id value);
NSString *CGXConversationConfigurationNewUUID(void);
BOOL CGXConversationConfigurationID(id value);
NSArray *CGXConversationConfigurationLanguages(void);
NSURLRequest *CGXConversationConfigurationRequest(NSString *operation,NSDictionary *parameters,NSError **error);
BOOL CGXConversationConfigurationAllowedRequest(NSURLRequest *request);
NSDictionary *CGXConversationConfigurationProject(NSString *operation,id raw,NSDictionary *parameters,NSError **error);
NSDictionary *CGXConversationConfigurationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
