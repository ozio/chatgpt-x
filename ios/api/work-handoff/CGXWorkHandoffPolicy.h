#import "../CGXAPICore.h"
NSArray *CGXWorkHandoffConversationBranch(id raw,NSString *conversation,NSError **error);
NSString *CGXWorkHandoffMessageText(NSDictionary *message);
NSDictionary *CGXDecodeWorkModels(id raw,NSString *selected,NSError **error);
NSDictionary *CGXDecodeWorkHandoff(id raw,NSString *conversation,NSError **error);
NSString *CGXWorkHandoffResultID(NSString *handoff);
NSDictionary *CGXWorkHandoffMessage(NSDictionary *binding,BOOL accept,NSError **error);
