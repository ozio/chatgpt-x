#import "CGXModelConfiguration.h"
#import "../conversation-configuration/CGXConversationConfigurationPolicy.h"
#import "../generation/CGXMessageGenerationPlan.h"

NSDictionary *CGXConversationConfigurationModelPlan(NSDictionary *selection,NSDictionary *parameters,NSError **error) {
 if (!CGXModelPlanInputsValid(selection,parameters) || !CGXConversationConfigurationUUID(parameters[@"operationId"]) ||
     !CGXConversationConfigurationUUID(parameters[@"draftId"]) || !CGXConversationConfigurationUUID(parameters[@"parentMessageId"]) ||
     (parameters[@"conversationId"] && parameters[@"conversationId"]!=NSNull.null && !CGXConversationConfigurationUUID(parameters[@"conversationId"]))) {
  if (error) *error=CGXAPIError(@"invalid_request",@"none");
  return nil;
 }
 NSMutableDictionary *params=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":parameters[@"operationId"],@"draftId":parameters[@"draftId"],@"parentMessageId":parameters[@"parentMessageId"],@"text":parameters[@"text"],@"modelId":selection[@"modelId"],@"temporary":selection[@"temporary"],@"thinkingEffort":selection[@"thinkingEffort"]?:(id)NSNull.null,@"attachments":@[]}];
 id conversation=parameters[@"conversationId"]; if (conversation && conversation!=NSNull.null) params[@"conversationId"]=conversation;
 return CGXBuildMessageGenerationPlan(@"messages.send",params,nil,selection[@"modelId"],@[],error);
}
