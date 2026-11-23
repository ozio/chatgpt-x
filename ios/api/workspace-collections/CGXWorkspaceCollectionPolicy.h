#import "../CGXAPICore.h"
NSDictionary *CGXWorkspaceCollectionRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXWorkspaceCollectionCommand(NSString *operation);
BOOL CGXWorkspaceCollectionMutation(NSString *operation);
BOOL CGXWorkspaceCollectionNativeID(id value);
BOOL CGXWorkspaceCollectionProjectID(id value);
BOOL CGXWorkspaceCollectionExternalID(id value,NSString *provider);
NSDictionary *CGXWorkspaceCollectionProject(id raw,NSString *expected,NSDictionary *identity,NSError **error);
NSDictionary *CGXWorkspaceCollectionNode(id raw,NSString *expected,BOOL fileResponse,NSError **error);
NSArray *CGXWorkspaceCollectionNodes(id raw,BOOL fileResponse,NSError **error);
NSDictionary *CGXWorkspaceCollectionCapabilities(id raw,NSError **error);
NSDictionary *CGXWorkspaceCollectionFavorite(id raw,NSString *target,NSError **error);
NSDictionary *CGXWorkspaceCollectionAutoContext(id raw,NSError **error);
NSURLRequest *CGXWorkspaceCollectionRequest(NSString *operation,NSDictionary *parameters,id body,NSString *cursor,NSError **error);
BOOL CGXWorkspaceCollectionAllowedRequest(NSURLRequest *request);

NSDictionary*CGXWorkspaceCollectionEntityDescriptor(id raw,NSError**error);
NSString*CGXWorkspaceCollectionEntityKey(NSDictionary*target);
NSDictionary*CGXWorkspaceCollectionEntityStatus(id raw,NSDictionary*descriptor,NSString*reference,NSError**error);
NSString*CGXWorkspaceCollectionFavoriteKind(NSDictionary*raw);

NSArray*CGXWorkspaceCollectionResponses(id raw,NSError**error);
