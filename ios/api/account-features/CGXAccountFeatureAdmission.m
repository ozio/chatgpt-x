#import "CGXAccountFeatureAdmission.h"
#import "../conversation-access/CGXConversationAccessPolicy.h"
#import "../workspace-integrations/CGXWorkspaceIntegrationPolicy.h"
#import "../workspace-collections/CGXWorkspaceCollectionPolicy.h"
#import "../account-controls/CGXAccountControlsPolicy.h"
#import "../account-sessions/CGXAccountSessionsPolicy.h"
#import "../conversation-configuration/CGXConversationConfigurationPolicy.h"

NSArray *CGXAccountFeatureModuleIDs(void){return @[@"conversation-access",@"workspace-integrations",@"workspace-collections",@"account-controls",@"account-sessions",@"conversation-configuration"];}

static id AdmissionFailure(NSError **error){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
static BOOL AdmissionText(id value){return[value isKindOfClass:NSString.class]&&[value length]&&[value length]<=2048;}
NSDictionary *CGXAccountFeatureAdmission(NSDictionary *manifest,NSDictionary *extensions,NSError **error){
 if(![manifest isKindOfClass:NSDictionary.class]||![manifest[@"schema"]isEqual:@1]||![manifest[@"operations"]isKindOfClass:NSDictionary.class]||![extensions isKindOfClass:NSDictionary.class]||extensions.count!=CGXAccountFeatureModuleIDs().count)return AdmissionFailure(error);
 NSDictionary *entries=manifest[@"operations"];NSMutableDictionary *tiers=[NSMutableDictionary dictionary],*granted=[NSMutableDictionary dictionary];
 NSSet *known=[NSSet setWithArray:@[@"local",@"candidate_read",@"handoff",@"user_action",@"live_verified",@"denied"]];
 NSSet *readEffects=[NSSet setWithArray:@[@"locked.pin.verify",@"voice.preview.start",@"research.exportPDF"]];
 for(NSString *module in CGXAccountFeatureModuleIDs()){
  id extension=extensions[module];if(![extension isKindOfClass:NSDictionary.class])return AdmissionFailure(error);
  id operations=extension[@"operations"];if(![operations isKindOfClass:NSArray.class])return AdmissionFailure(error);
  NSMutableSet *caps=[NSMutableSet set];
  for(id raw in operations){
   NSDictionary *op=[raw isKindOfClass:NSDictionary.class]?raw:nil;NSString *identifier=op[@"id"];
   if(!AdmissionText(identifier)||tiers[identifier])return AdmissionFailure(error);
   id entry=entries[identifier];if(![entry isKindOfClass:NSDictionary.class])return AdmissionFailure(error);
   NSString *tier=entry[@"tier"];if(![tier isKindOfClass:NSString.class]||![known containsObject:tier]||![entry[@"module"]isEqual:module])return AdmissionFailure(error);
   NSDictionary *wire=[op[@"wire"]isKindOfClass:NSDictionary.class]?op[@"wire"]:@{};
   BOOL mutation=CGXIsConversationAccessMutation(identifier)||CGXWorkspaceIntegrationMutation(identifier)||CGXWorkspaceCollectionMutation(identifier)||CGXAccountControlsMutation(identifier)||CGXAccountSessionsMutation(identifier)||CGXConversationConfigurationMutation(identifier);
   BOOL local=[wire[@"status"]isEqual:@"local"]||[wire[@"method"]isEqual:@"LOCAL"];
   BOOL remote=mutation&&!local&&![readEffects containsObject:identifier];
   if(([tier isEqual:@"local"]&&!local)||([tier isEqual:@"candidate_read"]&&remote)||([tier isEqual:@"handoff"]&&![wire[@"method"]isEqual:@"BROWSER_HANDOFF"]))return AdmissionFailure(error);
   NSString *source=[NSString stringWithFormat:@"contracts/%@/contracts.json",module];
   if([tier isEqual:@"user_action"]&&(!remote||![entry[@"requiresUserAction"]isEqual:@YES]||![entry[@"requiresConfirmation"]isEqual:@YES]||![entry[@"source"]isEqual:source]))return AdmissionFailure(error);
   if([tier isEqual:@"live_verified"]){id evidence=entry[@"evidence"];if(![evidence isKindOfClass:NSDictionary.class]||!AdmissionText(evidence[@"date"])||!AdmissionText(evidence[@"reference"])||!AdmissionText(evidence[@"scope"]))return AdmissionFailure(error);}
   tiers[identifier]=tier;if(![tier isEqual:@"denied"])[caps addObject:identifier];
  }
  granted[module]=[[caps copy]autorelease];
 }
 if(tiers.count!=entries.count)return AdmissionFailure(error);
 return @{@"tiers":[[tiers copy]autorelease],@"granted":[[granted copy]autorelease]};
}
