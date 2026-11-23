#import "CGXAccountFeatureCore.h"
#import "CGXAccountFeatureAdmission.h"
#import "../conversation-access/CGXConversationAccessPolicy.h"
#import "../workspace-integrations/CGXWorkspaceIntegrationPolicy.h"
#import "../workspace-collections/CGXWorkspaceCollectionPolicy.h"
#import "../account-controls/CGXAccountControlsPolicy.h"
#import "../account-sessions/CGXAccountSessionsPolicy.h"
#import "../conversation-configuration/CGXConversationConfigurationPolicy.h"
#import <dispatch/dispatch.h>
NSDictionary *CGXAccountFeatureRegistry(NSDictionary *base,NSDictionary *x,NSError **error){
 if(![x isKindOfClass:NSDictionary.class]||x.count!=6){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 for(NSString *k in CGXAccountFeatureModuleIDs())if(![x[k]isKindOfClass:NSDictionary.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSDictionary *r=CGXConversationAccessRegistry(base,x[@"conversation-access"],error);
 if(r)r=CGXWorkspaceIntegrationRegistry(r,x[@"workspace-integrations"],error);
 if(r)r=CGXWorkspaceCollectionRegistry(r,x[@"workspace-collections"],error);
 if(r)r=CGXAccountControlsRegistry(r,x[@"account-controls"],error);
 if(r)r=CGXAccountSessionsRegistry(r,x[@"account-sessions"],error);
 if(r)r=CGXConversationConfigurationRegistry(r,x[@"conversation-configuration"],error);
 return r;
}
@implementation CGXAccountFeatureCore
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}
 if(![op isKindOfClass:NSString.class]||![p isKindOfClass:NSDictionary.class]){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 NSString *command=[[op copy]autorelease];NSDictionary *request=CGXAPIJSONSnapshot(p,512*1024);
 BOOL mutation=CGXIsConversationAccessMutation(command)||CGXWorkspaceIntegrationMutation(command)||CGXWorkspaceCollectionMutation(command)||CGXAccountControlsMutation(command)||CGXAccountSessionsMutation(command)||CGXConversationConfigurationMutation(command);
 return [super perform:command parameters:request event:event completion:^(NSDictionary *r,NSError *e){
  // Core invalidation can complete before cancellation reaches a child journal.
  // Preserve uncertainty until that provider's explicit reconciliation decides.
  if(mutation&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");
  if(reply)reply(r,e);
 }];
}
@end
