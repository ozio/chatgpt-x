#import "../CGXAPICore.h"

extern NSString *const CGXProjectConversationsModuleID;
NSDictionary *CGXProjectConversationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXIsProjectConversationOperation(NSString *operation);
BOOL CGXIsProjectConversationMutation(NSString *operation);
BOOL CGXIsProjectID(id value);
NSDictionary *CGXReadProject(id raw,NSString *expected,NSError **error);
NSArray *CGXReadProjectFiles(id raw,NSError **error);
NSDictionary *CGXReadProjectConversation(id raw,NSString *expected,NSError **error);
NSURLRequest *CGXProjectConversationRequest(NSString *operation,NSDictionary *parameters,id body,NSString *cursor,NSError **error);
BOOL CGXAllowsProjectConversationRequest(NSURLRequest *request);
