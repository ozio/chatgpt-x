#import "../conversation-content-actions/CGXConversationContentPrivate.h"

@implementation CGXConversationContentProvider (AppBlocks)
- (void)setAppBlockAuthorityResolver:(BOOL(^)(NSDictionary*,NSString*,NSDictionary*,NSDictionary*))resolver{[_appAuthority release];_appAuthority=[resolver copy];}
- (NSString*)bindServiceAppBlockDescriptor:(NSDictionary*)descriptor context:(NSDictionary*)context error:(NSError**)error{
 NSDictionary*d=CGXAPIJSONSnapshot(descriptor,128*1024);
 NSDictionary*schema=@{@"type":@"object",@"properties":@{@"appURI":@{@"type":@"string",@"minLength":@1,@"maxLength":@4096},@"connectorId":@{@"type":@"string",@"minLength":@1,@"maxLength":@128},@"linkId":@{@"type":@"string",@"minLength":@1,@"maxLength":@256},@"actionName":@{@"type":@"string",@"minLength":@1,@"maxLength":@128},@"conversationId":@{@"type":@"string"},@"messageId":@{@"type":@"string"},@"toolName":@{@"type":@"string",@"minLength":@1,@"maxLength":@128},@"toolSchema":@{@"type":@"object"}},@"required":@[@"appURI",@"connectorId",@"linkId",@"actionName",@"conversationId",@"messageId",@"toolName",@"toolSchema"],@"additionalProperties":@NO};
 if(!NSThread.isMainThread||!_identity||![_context isEqual:context]||!CGXAPISchemaCheck(d,schema,@{})||!CGXNativeUUIDIsValid(d[@"conversationId"])||!CGXNativeUUIDIsValid(d[@"messageId"])||_appBlocks.count>=32){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 for(NSString*k in @[@"appURI",@"connectorId",@"linkId",@"actionName",@"toolName"])if(d[k]!=NSNull.null&&[d[k]rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}

 NSURL*app=[NSURL URLWithString:d[@"appURI"]];if(!CGXConversationContentLinkID(d[@"linkId"])||![app.scheme isEqual:@"connectors"]||![app.host isEqual:d[@"connectorId"]]||app.port||app.user||app.password||app.query||app.fragment||app.path.length){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}
 NSString*handle=CGXNewContentIdentifier();_appBlocks[handle]=@{@"descriptor":d,@"identity":_identity,@"context":_context};return handle;
}
- (void)appBlock:(CGXConversationContentCall*)c{
 NSDictionary*binding=_appBlocks[c->p[@"handle"]],*d=binding[@"descriptor"];
 if(!d||![binding[@"identity"]isEqual:_identity]||![binding[@"context"]isEqual:c->ctx]||!_appAuthority||!CGXAPISchemaCheck(c->p[@"arguments"],d[@"toolSchema"],@{})){
  [self finish:c result:nil error:CGXAPIError(@"permission_denied",@"none")];return;
 }
 [self next:@"history.get"parameters:@{@"conversationId":d[@"conversationId"]}call:c consume:^(NSDictionary*conversation){
  BOOL found=NO;if([conversation[@"id"]isEqual:d[@"conversationId"]])for(id row in conversation[@"messages"]){NSDictionary*m=CGXContentDictionary(row);if([m[@"id"]isEqual:d[@"messageId"]]&&[m[@"role"]isEqual:@"assistant"]&&([m[@"finished"]isEqual:@YES]||[m[@"status"]isEqual:@"finished_successfully"]))found=YES;}
  if(!found){[self finish:c result:nil error:CGXAPIError(@"stale_context",@"none")];return;}
  NSString*method=@"tools/call";
  NSDictionary*params=@{@"name":d[@"toolName"],@"arguments":c->p[@"arguments"],@"_meta":@{@"openai/connector_id":d[@"connectorId"],@"openai/action_name":d[@"actionName"],@"openai/link_id":d[@"linkId"]}};
  if(!_appAuthority||!_appAuthority(d,method,params,c->ctx)||![self current:c]){if(!c->terminal)[self finish:c result:nil error:CGXAPIError(@"permission_denied",@"none")];return;}
  NSDictionary*body=@{@"app_uri":d[@"appURI"],@"method":method,@"params":params,@"conversation_id":d[@"conversationId"],@"message_id":d[@"messageId"]};
  [self request:@"appRPC"values:body call:c consume:^(id raw){NSDictionary*r=CGXAPIJSONSnapshot(@{@"handle":c->p[@"handle"],@"value":raw?:NSNull.null,@"serverAcknowledged":@YES},256*1024);[self finish:c result:r error:r?nil:CGXAPIError(@"size_limit",@"possible")];}];
 }];
}
@end
