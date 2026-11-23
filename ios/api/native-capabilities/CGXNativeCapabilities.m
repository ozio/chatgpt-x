#import "CGXNativeCapabilities.h"
#import "../offline-transcription/CGXOfflineTranscription.h"
#import <dispatch/dispatch.h>
#import "../device-integrations/CGXDeviceIntegration.h"
#import "../content-tools/CGXContentTools.h"
#import "../passkeys/CGXPasskeyManagement.h"
#import "../group-conversations/CGXGroupConversationPolicy.h"
#import "../shared-library/CGXSharedLibraryPolicy.h"
#import "../study-tools/CGXStudyAndLearningPolicy.h"
#import "../account-governance/CGXAccountGovernancePolicy.h"
#import "../family-safety/CGXFamilySafetyPolicy.h"
#import "../conversation-access/CGXConversationAccessPolicy.h"
#import "../workspace-integrations/CGXWorkspaceIntegrationPolicy.h"
#import "../workspace-collections/CGXWorkspaceCollectionPolicy.h"
#import "../account-controls/CGXAccountControlsPolicy.h"
#import "../account-sessions/CGXAccountSessionsPolicy.h"
#import "../conversation-configuration/CGXConversationConfigurationPolicy.h"
#import "../conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../personalization/CGXPersonalizationPolicy.h"
#import "../projects/CGXProjectConversationPolicy.h"
#import "../account-privacy/CGXAccountPrivacyPolicy.h"
#import "../conversation-tools/CGXConversationToolsPolicy.h"
#import "../conversation-content-actions/CGXConversationContent.h"
NSDictionary *CGXNativeCapabilityRegistry(NSDictionary *base,NSError **error){NSDictionary*r=CGXDeviceIntegrationRegistry(base,error);if(r)r=CGXContentToolsRegistry(r,error);if(r)r=CGXPasskeyManagementRegistry(r,error);if(r)r=CGXOfflineTranscriptionRegistry(r,error);return r;}
NSDictionary *CGXNativeCapabilityTiers(void){NSMutableDictionary*r=[NSMutableDictionary dictionaryWithDictionary:CGXDeviceIntegrationTiers()];[r addEntriesFromDictionary:CGXContentToolsTiers()];[r addEntriesFromDictionary:CGXPasskeyManagementTiers()];[r addEntriesFromDictionary:CGXOfflineTranscriptionTiers()];return[[r copy]autorelease];}
static BOOL ExtendedFeatureMutation(NSString *op){return CGXGroupConversationMutation(op)||CGXSharedLibraryMutation(op)||CGXStudyAndLearningMutation(op)||CGXAccountGovernanceMutation(op)||CGXFamilySafetyMutation(op);}
NSDictionary *CGXExtendedFeatureCapabilities(NSDictionary *extensions){
 if(![extensions isKindOfClass:NSDictionary.class])return nil;
 NSMutableDictionary *caps=[NSMutableDictionary dictionary];
 for(NSString *module in @[@"group-conversations",@"shared-library",@"study-tools",@"account-governance",@"family-safety"]){
  NSDictionary *extension=extensions[module];if(![extension isKindOfClass:NSDictionary.class])return nil;NSArray *ops=extension[@"operations"];if(![ops isKindOfClass:NSArray.class])return nil;NSMutableSet *values=[NSMutableSet set];
  for(id entry in ops){if(![entry isKindOfClass:NSDictionary.class])return nil;NSDictionary *op=entry;NSString *value=[@[@"study-tools",@"family-safety"]containsObject:module]?op[@"capability"]:op[@"id"];if(![value isKindOfClass:NSString.class]||!value.length)return nil;[values addObject:value];}
  caps[module]=[NSSet setWithSet:values];
 }
 return[[caps copy]autorelease];
}
NSDictionary *CGXExtendedFeatureTiers(NSDictionary *extensions){
 if(!CGXExtendedFeatureCapabilities(extensions))return nil;
 NSSet *local=[NSSet setWithArray:@[@"chat.copyMarkdown",@"compose.suggestions.select",@"study.deck.grid",@"study.card.draft",@"study.card.draft.get",@"study.session.start",@"study.session.get",@"study.session.undo",@"study.session.shuffle",@"study.session.orientation",@"study.session.flip",@"study.session.rate",@"study.session.restart",@"preferences.start_screen.get",@"preferences.start_screen.set",@"preferences.spelling.get",@"preferences.spelling.set",@"safety.study_hours.new_chat"]];
 NSSet *handoff=[NSSet setWithArray:@[@"security.sms.open",@"security.advanced.open"]];NSMutableDictionary *tiers=[NSMutableDictionary dictionary];
 for(NSString *module in @[@"group-conversations",@"shared-library",@"study-tools",@"account-governance",@"family-safety"])for(NSDictionary *op in extensions[module][@"operations"]){NSString *name=op[@"id"];tiers[name]=[local containsObject:name]?@"local":[handoff containsObject:name]?@"handoff":ExtendedFeatureMutation(name)||[name isEqual:@"language.block.translate"]?@"user_action":@"candidate_read";}
 return[[tiers copy]autorelease];
}
static BOOL InheritedMutation(NSString*op,NSDictionary*p){
 return CGXIsConversationAccessMutation(op)||CGXWorkspaceIntegrationMutation(op)||CGXWorkspaceCollectionMutation(op)||CGXAccountControlsMutation(op)||CGXAccountSessionsMutation(op)||CGXConversationConfigurationMutation(op)||CGXIsConversationCatalogMutation(op)||CGXIsPersonalizationMutation(op)||CGXIsProjectConversationMutation(op)||CGXIsAccountPrivacyMutation(op)||CGXIsConversationToolMutation(op)||CGXConversationContentMutation(op)||([op isEqual:@"images.export"]&&[p[@"destination"]isEqual:@"photos"])||[@[@"messages.send",@"messages.edit",@"messages.regenerate",@"messages.retry",@"assets.upload",@"assets.processing.resume",@"dictation.transcribe",@"messages.stop",@"dictation.retry",@"translation.translate",@"search.web",@"assets.download",@"assets.attach",@"assets.detach",@"library.attach",@"library.detach",@"projects.newDraft",@"skills.install",@"skills.remove",@"audio.readAloud",@"compose.autocomplete.get",@"compose.workPrediction.get"]containsObject:op];
}
@implementation CGXNativeCapabilityCore{NSDictionary*(^_live)(void);}
- (void)setLiveContextSource:(NSDictionary*(^)(void))source{[_live release];_live=[source copy];}
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}
 NSString *command=[op isKindOfClass:NSString.class]?[[op copy]autorelease]:nil;
 NSString*expected=[[_context[@"key"]copy]autorelease];BOOL auth=[command hasPrefix:@"auth."];NSDictionary*live=_live?_live():nil;NSString*expectedUser=[live[@"userId"]isKindOfClass:NSString.class]?[[live[@"userId"]copy]autorelease]:nil;
 if(command&&!auth&&_live&&(![live[@"valid"]isEqual:@YES]||![live[@"key"]isEqual:expected])){if(reply)reply(nil,CGXAPIError(@"stale_context",@"none"));return nil;}
 BOOL mutation=command&&(InheritedMutation(command,p)||ExtendedFeatureMutation(command)||CGXDeviceIntegrationMutation(command)||CGXContentToolsMutation(command)||CGXPasskeyManagementMutation(command));NSUInteger generation=_generation;
 return[super perform:command parameters:p event:event?^(NSDictionary*value){NSDictionary*current=_live?_live():nil;if(!_live||auth||([current[@"valid"]isEqual:@YES]&&[current[@"key"]isEqual:expected]))event(value);}:nil completion:^(NSDictionary *result,NSError *error){
  if(generation!=_generation){result=nil;error=CGXAPIError(@"stale_context",mutation||[error.userInfo[@"dispatch"]isEqual:@"possible"]?@"possible":@"none");}
  if(mutation&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:error.userInfo[@"code"]]&&[error.userInfo[@"dispatch"]isEqual:@"none"])error=CGXAPIError(error.userInfo[@"code"],@"possible");
  NSDictionary*current=_live?_live():nil;
  BOOL selected=expectedUser&&[current[@"userId"]isEqual:expectedUser]&&[command isEqual:@"workspaces.select"]&&[result[@"selected"]isEqual:@YES]&&[current[@"valid"]isEqual:@YES]&&[current[@"accountId"]isEqual:result[@"selectedWorkspaceId"]];
  if(_live&&!auth&&!selected&&(![current[@"valid"]isEqual:@YES]||![current[@"key"]isEqual:expected])){result=nil;error=CGXAPIError(@"stale_context",mutation||[error.userInfo[@"dispatch"]isEqual:@"possible"]?@"possible":@"none");}
  if(reply)reply(result,error);
 }];
}
- (void)dealloc{[_live release];[super dealloc];}
@end
