#import "../conversation-content-actions/CGXConversationContentPrivate.h"

@implementation CGXConversationContentProvider (WritingAndCanvas)
- (NSDictionary*)document:(NSString*)identifier{NSDictionary*d=_documents[identifier];NSUInteger index=[d[@"index"]unsignedIntegerValue];NSArray*v=d[@"versions"];return d?@{@"documentId":identifier,@"text":v[index],@"revision":d[@"revision"],@"canUndo":@((BOOL)(index>0)),@"canRedo":@((BOOL)(index+1<v.count)),@"scope":@"client_session",@"serverSaved":@NO}:nil;}
- (void)writing:(CGXConversationContentCall*)c{if([c->op isEqual:@"writing.editor.open"]){if(_documents.count>=8||!CGXNativeUUIDIsValid(c->p[@"conversationId"])||!CGXNativeUUIDIsValid(c->p[@"messageId"])){[self finish:c result:nil error:CGXAPIError(@"size_limit",@"none")];return;}[self next:@"history.get"parameters:@{@"conversationId":c->p[@"conversationId"]}call:c consume:^(NSDictionary*conversation){NSDictionary*found=nil;if([conversation[@"id"]isEqual:c->p[@"conversationId"]])for(NSDictionary*m in conversation[@"messages"])if([m[@"id"]isEqual:c->p[@"messageId"]]&&[m[@"role"]isEqual:@"assistant"]&&([m[@"finished"]isEqual:@YES]||[m[@"status"]isEqual:@"finished_successfully"])&&[m[@"text"]isKindOfClass:NSString.class]&&[m[@"text"]length]<=200000)found=m;if(!found){[self finish:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}NSString*identifier=CGXNewContentIdentifier();_documents[identifier]=@{@"versions":@[found[@"text"]],@"index":@0,@"revision":@1};[self finish:c result:[self document:identifier]error:nil];}];return;}
 NSString*identifier=c->p[@"documentId"];NSDictionary*d=_documents[identifier];if(!d){[self finish:c result:nil error:CGXAPIError(@"not_found",@"none")];return;}if([c->op hasSuffix:@".get"]){[self finish:c result:[self document:identifier]error:nil];return;}if(![d[@"revision"]isEqual:c->p[@"expectedRevision"]]){[self finish:c result:nil error:CGXAPIError(@"stale_context",@"none")];return;}if([c->op hasSuffix:@".export"]){[self finish:c result:@{@"text":[self document:identifier][@"text"],@"serverSaved":@NO}error:nil];return;}NSMutableArray*versions=[[d[@"versions"]mutableCopy]autorelease];NSUInteger index=[d[@"index"]unsignedIntegerValue];if([c->op hasSuffix:@".replace"]){while(versions.count>index+1)[versions removeLastObject];[versions addObject:c->p[@"text"]];index++;if(versions.count>16){[versions removeObjectAtIndex:0];index--;}}else if([c->op hasSuffix:@".undo"]){if(!index){[self finish:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}index--;}else{if(index+1>=versions.count){[self finish:c result:nil error:CGXAPIError(@"invalid_operation_state",@"none")];return;}index++;}_documents[identifier]=@{@"versions":versions,@"index":@(index),@"revision":@([d[@"revision"]unsignedIntegerValue]+1)};[self finish:c result:[self document:identifier]error:nil];}
- (void)canvas:(CGXConversationContentCall*)c{
 if(!CGXNativeUUIDIsValid(c->p[@"conversationId"])){[self finish:c result:nil error:CGXAPIError(@"invalid_request",@"none")];return;}
 [self next:@"history.get"parameters:@{@"conversationId":c->p[@"conversationId"]}call:c consume:^(NSDictionary*conversation){
  if(![conversation[@"id"]isEqual:c->p[@"conversationId"]]){[self finish:c result:nil error:CGXAPIError(@"stale_context",@"none")];return;}
  [self request:@"canvas"values:c->p call:c consume:^(id raw){
   if(![raw isKindOfClass:NSArray.class]||[raw count]>64){[self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",@"none")];return;}
   NSMutableArray*items=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];NSDictionary*selected=nil;
   for(id row in raw){NSDictionary*d=CGXContentDictionary(row);id identifier=d[@"id"],title=d[@"title"]?:NSNull.null,content=d[@"content"]?:NSNull.null;
    if(![identifier isKindOfClass:NSString.class]||![identifier length]||[identifier length]>128||[seen containsObject:identifier]||(title!=NSNull.null&&(![title isKindOfClass:NSString.class]||[title length]>4096))||(content!=NSNull.null&&(![content isKindOfClass:NSString.class]||[content length]>200000))){[self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",@"none")];return;}
    [seen addObject:identifier];[items addObject:@{@"documentId":identifier,@"title":title,@"contentAvailable":@((BOOL)(content!=NSNull.null))}];if([identifier isEqual:c->p[@"documentId"]])selected=d;
   }
   if([c->op isEqual:@"canvas.documents.list"]){[self finish:c result:@{@"items":items}error:nil];return;}
   if(!selected){[self finish:c result:nil error:CGXAPIError(@"not_found",@"none")];return;}
   if(![selected[@"content"]isKindOfClass:NSString.class]){[self finish:c result:nil error:CGXAPIError(@"capability_unavailable",@"none")];return;}
   if(_documents.count>=8){[self finish:c result:nil error:CGXAPIError(@"size_limit",@"none")];return;}
   NSString*local=CGXNewContentIdentifier();_documents[local]=@{@"versions":@[selected[@"content"]],@"index":@0,@"revision":@1};[self finish:c result:@{@"sourceDocumentId":selected[@"id"],@"editor":[self document:local]}error:nil];
  }];
 }];
}
@end
