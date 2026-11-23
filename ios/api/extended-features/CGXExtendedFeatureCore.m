#import "CGXExtendedFeatureCore.h"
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
#import <dispatch/dispatch.h>
NSDictionary *CGXExtendedFeatureRegistry(NSDictionary *base,NSDictionary *x,NSError **error){
 if(![x isKindOfClass:NSDictionary.class]||x.count!=5){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 for(NSString *k in @[@"group-conversations",@"shared-library",@"study-tools",@"account-governance",@"family-safety"])if(![x[k]isKindOfClass:NSDictionary.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSDictionary *r=CGXGroupConversationRegistry(base,x[@"group-conversations"],error);
 if(r)r=CGXSharedLibraryRegistry(r,x[@"shared-library"],error);
 if(r)r=CGXStudyAndLearningRegistry(r,x[@"study-tools"],error);
 if(r)r=CGXAccountGovernanceRegistry(r,x[@"account-governance"],error);
 if(r)r=CGXFamilySafetyRegistry(r,x[@"family-safety"],error);
 return r;
}
static BOOL EarlierMutation(NSString*op,NSDictionary*p){
 return CGXIsConversationAccessMutation(op)||CGXWorkspaceIntegrationMutation(op)||CGXWorkspaceCollectionMutation(op)||CGXAccountControlsMutation(op)||CGXAccountSessionsMutation(op)||CGXConversationConfigurationMutation(op)||CGXIsConversationCatalogMutation(op)||CGXIsPersonalizationMutation(op)||CGXIsProjectConversationMutation(op)||CGXIsAccountPrivacyMutation(op)||CGXIsConversationToolMutation(op)||([op isEqual:@"images.export"]&&[p[@"destination"]isEqual:@"photos"])||[@[@"messages.send",@"messages.edit",@"messages.regenerate",@"messages.retry",@"assets.upload",@"dictation.transcribe",@"messages.stop",@"dictation.retry",@"translation.translate",@"search.web",@"assets.download"]containsObject:op];
}
@implementation CGXExtendedFeatureCore
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}
 if(![op isKindOfClass:NSString.class]||![p isKindOfClass:NSDictionary.class]){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 [[self retain]autorelease];NSUInteger generation=_generation;
 NSString *command=[[op copy]autorelease];NSDictionary *request=CGXAPIJSONSnapshot(p,512*1024);
 BOOL mutation=CGXGroupConversationMutation(command)||CGXSharedLibraryMutation(command)||CGXStudyAndLearningMutation(command)||CGXAccountGovernanceMutation(command)||CGXFamilySafetyMutation(command);
 BOOL finalMutation=mutation||EarlierMutation(command,request);
 return [super perform:command parameters:request event:event completion:^(NSDictionary *r,NSError *e){
  if(generation!=_generation){r=nil;e=CGXAPIError(@"stale_context",finalMutation||[e.userInfo[@"dispatch"]isEqual:@"possible"]?@"possible":@"none");}
  // Core invalidation can complete before cancellation reaches a child journal.
  // Preserve uncertainty until that provider's explicit reconciliation decides.
  if(mutation&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");
  if(reply)reply(r,e);
 }];
}
@end
