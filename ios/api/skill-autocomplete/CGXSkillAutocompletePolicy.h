#import "../CGXAPICore.h"
NSDictionary *CGXSkillAutocompleteRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXSkillAutocompleteCommand(NSString *operation);
BOOL CGXSkillAutocompleteMutation(NSString *operation);
BOOL CGXIsFeatureServiceIdentifier(id value);
BOOL CGXIsCanonicalOperationUUID(id value);
NSURLRequest *CGXSkillAutocompleteRequest(NSString *operation,NSDictionary *parameters,NSDictionary *identity);
BOOL CGXSkillAutocompleteRequestAllowed(NSURLRequest *request);
NSDictionary *CGXReadSkill(id raw,NSDictionary *policy,NSError **error);
NSDictionary *CGXSkillAutocompleteAutomation(id raw,NSError **error);
