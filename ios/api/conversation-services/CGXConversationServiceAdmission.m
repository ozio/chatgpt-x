#import "CGXConversationServiceAdmission.h"
#import "CGXConversationServicesCore.h"
#import "../conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../personalization/CGXPersonalizationPolicy.h"
#import "../projects/CGXProjectConversationPolicy.h"
#import "../account-privacy/CGXAccountPrivacyPolicy.h"
#import "../conversation-tools/CGXConversationToolsPolicy.h"
#import "../local-conversation/CGXLocalConversationProvider.h"

NSString*const CGXConversationAdmissionLocal=@"local",*const CGXConversationAdmissionRead=@"candidate_read",*const CGXConversationAdmissionHandoff=@"handoff",*const CGXConversationAdmissionVerified=@"live_verified",*const CGXConversationAdmissionDenied=@"denied",*const CGXConversationAdmissionUserAction=@"user_action";
static NSSet*Handoffs(void){return[NSSet setWithArray:@[@"security.reauthenticate",@"security.passwordChange",@"security.emailChange",@"security.mfaSetup",@"security.recovery",@"privacy.openCenter",@"privacy.requestsHelp",@"safety.ageVerify",@"subscription.openPlans"]];}
BOOL CGXIsConversationServiceWrite(NSString*op){
 if(![op isKindOfClass:NSString.class])return NO;
 return CGXIsConversationCatalogMutation(op)||CGXIsPersonalizationMutation(op)||CGXIsProjectConversationMutation(op)||CGXIsAccountPrivacyMutation(op)||CGXIsConversationToolMutation(op)||[@[@"library.attach",@"library.detach",@"projects.newDraft",@"dictation.streaming"]containsObject:op];
}
static NSDictionary*Fail(NSError**error){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
static BOOL Evidence(id e){
 if(![e isKindOfClass:NSDictionary.class]||[e count]!=3)return NO;
 for(NSString*k in @[@"date",@"reference",@"scope"])if(![e[k]isKindOfClass:NSString.class]||![e[k]length]||[e[k]length]>512)return NO;
 return YES;
}
// Source-backed explicit user actions. Per-provider fresh revision/catalog,
// owner/project, ready-file and durable operation guards still decide each call.
// No entry here proves live acceptance. Memory/text-training writes require the
// fresh personal-policy preflight; file-add requires fresh upload binding.
static NSSet*UserActions(void){return[NSSet setWithArray:@[@"chat.continue",@"compose.clarifications.respond",@"tools.actionApproval.respond",@"tools.deepResearch",@"tools.deepResearch.cancel",@"projects.newDraft",@"projects.send",@"instructions.update",@"profile.update",@"personality.update",@"traits.update",@"library.attach",@"library.detach",@"projects.moveConversation",@"projects.memoryUpdate",@"projects.filesRemove",@"projects.filesAdd",@"safety.sensitiveContent.set",@"tools.dataAnalysis",@"memory.setEnabled",@"memory.setHistory",@"privacy.training.setText"]];}
static NSString*Tier(id entry,NSString*op,BOOL local,NSError**error){
 if(![entry isKindOfClass:NSDictionary.class])return nil;NSString*t=entry[@"tier"];
 NSSet*keys=[NSSet setWithArray:[entry allKeys]],*allowed=[NSSet setWithArray:@[@"module",@"tier",@"reason",@"evidence",@"source",@"requiresUserAction",@"requiresConfirmation"]];if(![keys isSubsetOfSet:allowed])return nil;
 if([t isEqual:CGXConversationAdmissionLocal])return local?t:nil;
 if(local)return nil; // a local operation never becomes a service capability
 if([t isEqual:CGXConversationAdmissionDenied])return t;
 if([t isEqual:CGXConversationAdmissionVerified])return Evidence(entry[@"evidence"])?t:nil;
 if([t isEqual:CGXConversationAdmissionUserAction]){NSString*module=entry[@"module"];return[UserActions()containsObject:op]&&CGXIsConversationServiceWrite(op)&&[entry[@"requiresUserAction"]isEqual:@YES]&&[entry[@"requiresConfirmation"]isEqual:@YES]&&[entry[@"source"]isEqual:CGXConversationServiceContractSource(module)]?t:nil;}
 if(CGXIsConversationServiceWrite(op))return nil; // remaining writes require live evidence
 if([t isEqual:CGXConversationAdmissionHandoff])return[Handoffs()containsObject:op]?t:nil;
 if([t isEqual:CGXConversationAdmissionRead])return[Handoffs()containsObject:op]?nil:t;
 (void)error;return nil;
}
NSDictionary*CGXConversationServiceAdmission(NSDictionary*m,NSDictionary*x,NSError**error){
 if(![m isKindOfClass:NSDictionary.class]||![m[@"schema"]isEqual:@1]||![m[@"operations"]isKindOfClass:NSDictionary.class]||![m[@"streaming"]isKindOfClass:NSDictionary.class]||![x isKindOfClass:NSDictionary.class])return Fail(error);
 NSMutableDictionary*tiers=[NSMutableDictionary dictionary],*granted=[NSMutableDictionary dictionary];NSMutableSet*all=[NSMutableSet set];
 for(NSString*k in CGXConversationServiceModuleIDs()){
  NSArray*ops=[x[k]isKindOfClass:NSDictionary.class]?x[k][@"operations"]:nil;if(![ops isKindOfClass:NSArray.class])return Fail(error);
  NSMutableSet*caps=[NSMutableSet set];
  for(NSDictionary*o in ops){NSString*op=[o isKindOfClass:NSDictionary.class]?o[@"id"]:nil;if(![op isKindOfClass:NSString.class]||[all containsObject:op])return Fail(error);[all addObject:op];
   BOOL local=[k isEqual:CGXLocalConversationModuleID]||[op isEqual:@"content.copyCode"];id entry=m[@"operations"][op];
   if(entry&&![entry[@"module"]?:k isEqual:k])return Fail(error);
   NSString*t=Tier(entry,op,local,error);if(!t)return Fail(error);tiers[op]=t;
   if([t isEqual:CGXConversationAdmissionRead]||[t isEqual:CGXConversationAdmissionHandoff]||[t isEqual:CGXConversationAdmissionVerified]||[t isEqual:CGXConversationAdmissionUserAction])[caps addObject:op];}
  granted[k]=caps;
 }
 if(![[NSSet setWithArray:[m[@"operations"]allKeys]]isEqualToSet:all])return Fail(error); // exactly the registered inventory
 if([m[@"streaming"]count]!=1)return Fail(error);NSString*s=Tier(m[@"streaming"][@"dictation.streaming"],@"dictation.streaming",NO,error);if(!s)return Fail(error);
 tiers[@"dictation.streaming"]=s;
 return @{@"operations":tiers,@"granted":granted,@"streaming":@([s isEqual:CGXConversationAdmissionVerified])};
}
