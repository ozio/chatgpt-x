#import "../CGXAPICore.h"
NSDictionary *CGXWorkspaceIntegrationRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXWorkspaceIntegrationCommand(NSString *operation);
BOOL CGXWorkspaceIntegrationMutation(NSString *operation);
BOOL CGXWorkspaceIntegrationID(id value);
// Opaque link IDs may contain a colon; encode them as one URL path component.
BOOL CGXWorkspaceIntegrationLinkID(id value);
NSString *CGXWorkspaceIntegrationUUID(void);
NSURLRequest *CGXWorkspaceIntegrationRequest(NSString *operation,NSDictionary *parameters,NSError **error);
BOOL CGXWorkspaceIntegrationAllowedRequest(NSURLRequest *request);
NSDictionary *CGXWorkspaceIntegrationProject(NSString *operation,id raw,NSDictionary *parameters,NSError **error);
NSDictionary *CGXWorkspaceIntegrationPlan(NSString *operation,NSDictionary *parameters,NSDictionary *admission,NSDictionary *conversation,NSError **error);
NSArray *CGXWorkspaceIntegrationLinks(id raw,NSError **error);
BOOL CGXWorkspaceIntegrationEditableLink(NSDictionary *link,NSDictionary *identity);
