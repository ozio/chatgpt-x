#import "../CGXAPICore.h"

extern NSString *const CGXPersonalizationModuleID;
NSDictionary *CGXPersonalizationRegistry(NSDictionary *base, NSDictionary *extension, NSError **error);
BOOL CGXIsPersonalizationMutation(NSString *operation);
BOOL CGXIsPersonalizationOperation(NSString *operation);
NSDictionary *CGXReadPersonalization(id raw, NSError **error);
NSDictionary *CGXReadMemorySettings(id raw, NSError **error);
NSDictionary *CGXReadPersonalizationCatalog(id raw, BOOL traits, NSError **error);
NSURLRequest *CGXPersonalizationReadRequest(NSString *operation);
NSURLRequest *CGXPersonalizationWriteRequest(NSString *category, NSDictionary *step);
BOOL CGXAllowsPersonalizationRequest(NSURLRequest *request);
// Plan contains private immutable wire target and bounded ordered steps.
NSDictionary *CGXBuildPersonalizationPlan(NSString *operation, NSDictionary *parameters, NSDictionary *snapshot, NSDictionary *catalog, NSDictionary *memoryPolicy, NSError **error);
BOOL CGXPersonalizationMatchesPlan(NSDictionary *plan, NSDictionary *snapshot);
