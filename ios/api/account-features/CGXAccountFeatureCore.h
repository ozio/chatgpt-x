#import "../conversation-services/CGXConversationServicesCore.h"
// The input is the complete earlier registry. Extensions: 6a through 6f.
NSDictionary *CGXAccountFeatureRegistry(NSDictionary *base,NSDictionary *extensions,NSError **error);
@interface CGXAccountFeatureCore:CGXConversationServicesCore
@end
