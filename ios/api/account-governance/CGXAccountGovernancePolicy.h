#import "../CGXAPICore.h"
NSDictionary *CGXAccountGovernanceRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXAccountGovernanceCommand(NSString *operation);
BOOL CGXAccountGovernanceMutation(NSString *operation);
BOOL CGXAccountGovernanceText(id value,NSUInteger limit);
NSDictionary *CGXAccountGovernanceHandoff(NSString *operation);
NSURLRequest *CGXAccountGovernanceRequest(NSString *operation,NSDictionary *parameters,NSString *account);
BOOL CGXAccountGovernanceAllowedRequest(NSURLRequest *request);
NSDictionary *CGXAccountGovernanceDecode(NSString *operation,id raw,NSError **error);
