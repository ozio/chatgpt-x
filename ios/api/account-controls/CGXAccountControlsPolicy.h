#import "../CGXAPICore.h"
NSDictionary *CGXAccountControlsRegistry(NSDictionary *base, NSDictionary *extension, NSError **error);
BOOL CGXAccountControlsCommand(NSString *operation);
BOOL CGXAccountControlsMutation(NSString *operation);
NSDictionary *CGXAccountControlsTask(id raw, NSError **error);
NSDictionary *CGXAccountControlsTasks(id raw, NSError **error);
NSDictionary *CGXAccountControlsMemory(id raw, NSError **error);
NSDictionary *CGXAccountControlsMemories(id raw, NSString *query, NSError **error);
NSDictionary *CGXAccountControlsCapacity(id raw, NSError **error);
NSDictionary *CGXAccountControlsAdvanced(id rawSettings, id rawContext, NSError **error);
NSDictionary *CGXAccountControlsLocation(id raw, NSError **error);
BOOL CGXAccountControlsIdentifier(id value);
NSDictionary *CGXAccountControlsManagement(id raw,NSError **error);
NSDictionary *CGXAccountControlsCitations(id raw,NSDictionary *parameters,NSDictionary *identity,NSError **error);
NSDictionary *CGXAccountControlsTaskBody(NSDictionary *raw,NSDictionary *draft,BOOL create,NSError **error);
NSURLRequest *CGXAccountControlsRequest(NSString *operation,NSDictionary *parameters,id body,NSDictionary *privateHeaders,NSString *cursor,NSError **error);
BOOL CGXAccountControlsAllowedRequest(NSURLRequest *request);
