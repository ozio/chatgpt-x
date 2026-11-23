#import "../CGXAPICore.h"

extern NSString *const CGXAccountPrivacyModuleID;
NSDictionary *CGXAccountPrivacyRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXIsAccountPrivacyOperation(NSString *operation);
BOOL CGXIsAccountPrivacyMutation(NSString *operation);
NSDictionary *CGXReadPrivacySettings(id raw,NSError **error);
NSURLRequest *CGXSubscriptionPlansRequest(NSString *countryCode);
NSDictionary *CGXReadSubscriptionPlans(id raw,NSString *countryCode,NSError **error);
NSDictionary *CGXPrivacyCenterSummary(NSDictionary *settings,NSDictionary *age);
NSDictionary *CGXReadAgeStatus(id raw,NSError **error);
NSDictionary *CGXReadSecurityPolicy(id raw,NSError **error);
NSDictionary *CGXAccountAccessHandoff(NSString *operation,NSDictionary *parameters,NSError **error);
NSURLRequest *CGXAccountPrivacyReadRequest(NSString *operation);
NSURLRequest *CGXAccountPrivacyWriteRequest(NSDictionary *step);
BOOL CGXAllowsAccountPrivacyRequest(NSURLRequest *request);
NSDictionary *CGXBuildAccountPrivacyPlan(NSString *operation,NSDictionary *parameters,NSDictionary *snapshot,NSError **error);
BOOL CGXAccountPrivacyMatchesPlan(NSDictionary *plan,NSDictionary *snapshot);
