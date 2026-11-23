#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
extern NSString *const CGXConversationAdmissionLocal,*const CGXConversationAdmissionRead,*const CGXConversationAdmissionHandoff,*const CGXConversationAdmissionVerified,*const CGXConversationAdmissionDenied,*const CGXConversationAdmissionUserAction;
// Remote mutation or generation (also library attach/detach and the project draft preflight).
BOOL CGXIsConversationServiceWrite(NSString *operation);
// Validated {operations:{op:tier}, granted:{module:NSSet}, streaming:BOOL}; nil + error on any
// unknown/missing operation, unknown tier, write in a read tier or live_verified without evidence.
NSDictionary *CGXConversationServiceAdmission(NSDictionary *manifest,NSDictionary *extensions,NSError **error);
#ifdef __cplusplus
}
#endif
