#import "../personalization/CGXPersonalizationCore.h"
// Module IDs identify the active extensions in registry and admission data.
NSArray *CGXConversationServiceModuleIDs(void);
NSString *CGXConversationServiceContractName(NSString *module);
NSString *CGXConversationServiceContractSource(NSString *module);
NSDictionary *CGXConversationServicesRegistry(NSDictionary *base,NSDictionary *extensions,NSError **error);
@interface CGXConversationServicesCore:CGXPersonalizationCore
@end
