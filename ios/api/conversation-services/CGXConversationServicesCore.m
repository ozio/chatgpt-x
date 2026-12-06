#import "CGXConversationServicesCore.h"
#import "../conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../personalization/CGXPersonalizationPolicy.h"
#import "../library/CGXRemoteLibraryPolicy.h"
#import "../projects/CGXProjectConversationPolicy.h"
#import "../account-privacy/CGXAccountPrivacyPolicy.h"
#import "../conversation-tools/CGXConversationToolsPolicy.h"
#import "../local-conversation/CGXLocalConversationProvider.h"
NSArray *CGXConversationServiceModuleIDs(void) {
 return @[CGXConversationCatalogModuleID, CGXPersonalizationModuleID, CGXRemoteLibraryModuleID, CGXProjectConversationsModuleID, CGXAccountPrivacyModuleID, CGXConversationToolsModuleID, CGXLocalConversationModuleID];
}

NSString *CGXConversationServiceContractName(NSString *module) {
 return [@"contracts-" stringByAppendingString:module];
}

NSString *CGXConversationServiceContractSource(NSString *module) {
 NSDictionary *namedSources = @{CGXConversationCatalogModuleID: @"contracts/conversation-catalog/contracts.json",
                                CGXPersonalizationModuleID: @"contracts/personalization/contracts.json",
                                CGXProjectConversationsModuleID: @"contracts/projects/conversation-contracts.json",
                                CGXRemoteLibraryModuleID: @"contracts/library/remote-file-contracts.json",
                                CGXAccountPrivacyModuleID: @"contracts/account-privacy/contracts.json",
                                CGXConversationToolsModuleID: @"contracts/conversation-tools/contracts.json",
                                CGXLocalConversationModuleID: @"contracts/local-conversation/contracts.json"};
 return module ? namedSources[module] : nil;
}

NSDictionary*CGXConversationServicesRegistry(NSDictionary*base,NSDictionary*x,NSError**error){
 NSArray*modules=CGXConversationServiceModuleIDs();
 if(![x isKindOfClass:NSDictionary.class]||x.count!=modules.count){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 for(NSString*k in modules)if(![x[k]isKindOfClass:NSDictionary.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSDictionary*r=CGXConversationCatalogRegistry(base,x[CGXConversationCatalogModuleID],error);if(r)r=CGXPersonalizationRegistry(r,x[CGXPersonalizationModuleID],error);if(r)r=CGXRemoteLibraryRegistry(r,x[CGXRemoteLibraryModuleID],error);if(r)r=CGXProjectConversationRegistry(r,x[CGXProjectConversationsModuleID],error);if(r)r=CGXAccountPrivacyRegistry(r,x[CGXAccountPrivacyModuleID],error);if(r)r=CGXConversationToolsRegistry(r,x[CGXConversationToolsModuleID],error);if(r)r=CGXLocalConversationRegistry(r,x[CGXLocalConversationModuleID],error);return r;
}
@implementation CGXConversationServicesCore
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 return[super perform:op parameters:p event:event completion:^(NSDictionary*r,NSError*e){
  // Parent Core invalidation can finish before child cancellation. Every new
  // service-mutating provider has its own durable journal; do not claim unsent
  // at that earlier boundary. A local Photos request may already be submitted.
  BOOL mutation=CGXIsProjectConversationMutation(op)||CGXIsAccountPrivacyMutation(op)||CGXIsConversationToolMutation(op)||([op isEqual:@"images.export"]&&[p[@"destination"]isEqual:@"photos"]);
  if(mutation&&[@[@"cancelled",@"stale_context",@"invalid_response"]containsObject:e.userInfo[@"code"]]&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");if(reply)reply(r,e);
 }];
}
@end
