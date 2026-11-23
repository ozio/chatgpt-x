// Included by main.m: the real observed call → public tool image → hidden final shape.
static NSMutableDictionary *ImageRaw(NSDictionary *plan){
 NSString*u=plan[@"userMessageId"],*text=plan[@"parameters"][@"text"];
 NSDictionary*user=@{@"id":u,@"author":@{@"role":@"user"},@"content":@{@"content_type":@"text",@"parts":@[text]},@"metadata":@{@"system_hints":@[@"picture_v2"]},@"status":@"finished_successfully"};
 NSDictionary*call=@{@"id":PY_CALL,@"author":@{@"role":@"assistant"},@"channel":@"commentary",@"recipient":@"dynamic.image_tool",@"content":@{@"content_type":@"code",@"text":@"PRIVATE_CALL_CANARY"},@"status":@"finished_successfully",@"metadata":@{}};
 NSDictionary*tool=@{@"id":PY_TOOL,@"author":@{@"role":@"tool",@"name":@"dynamic.image_tool"},@"channel":@"commentary",@"recipient":@"all",@"content":@{@"content_type":@"multimodal_text",@"parts":@[@"PRIVATE_TOOL_TEXT_CANARY",@{@"content_type":@"image_asset_pointer",@"asset_pointer":@"sediment://file_fixture_generated",@"width":@1024,@"height":@1024}]},@"status":@"finished_successfully",@"metadata":@{}};
 NSDictionary*hidden=@{@"id":ANALYSIS_AID,@"author":@{@"role":@"assistant"},@"channel":@"final",@"content":@{@"content_type":@"text",@"parts":@[@"PRIVATE_HIDDEN_CANARY"]},@"status":@"in_progress",@"metadata":@{@"is_visually_hidden_from_conversation":@YES}};
 NSDictionary*prior=@{@"id":AID,@"author":@{@"role":@"assistant"},@"content":@{@"content_type":@"text",@"parts":@[@"Previous"]},@"status":@"finished_successfully",@"metadata":@{}};
 NSDictionary*raw=@{@"conversation_id":CID,@"title":@"Image fixture",@"current_node":ANALYSIS_AID,@"mapping":@{
  AID:@{@"id":AID,@"parent":NSNull.null,@"children":@[u],@"message":prior},
  u:@{@"id":u,@"parent":AID,@"children":@[PY_CALL],@"message":user},
  PY_CALL:@{@"id":PY_CALL,@"parent":u,@"children":@[PY_TOOL],@"message":call},
  PY_TOOL:@{@"id":PY_TOOL,@"parent":PY_CALL,@"children":@[ANALYSIS_AID],@"message":tool},
  ANALYSIS_AID:@{@"id":ANALYSIS_AID,@"parent":PY_TOOL,@"children":@[],@"message":hidden}}};
 return [NSJSONSerialization JSONObjectWithData:[NSJSONSerialization dataWithJSONObject:raw options:0 error:NULL]options:NSJSONReadingMutableContainers error:NULL];
}
static NSDictionary*ImageBinding(NSDictionary*plan){return @{@"conversationId":CID,@"userMessageId":plan[@"userMessageId"],@"textSHA256":CGXCNHash(plan[@"parameters"][@"text"]),@"parentMessageId":AID,@"existingConversation":@YES};}
static void ImageChecks(void){
 NSDictionary*plan=@{@"userMessageId":UID,@"parameters":@{@"text":@"One test image"}};NSDictionary*b=ImageBinding(plan);NSString*op=CGXNewToolOperationID();NSError*e=nil;
 NSDictionary*r=CGXReadImageCreationResult(ImageRaw(plan),b,op,&e);if(!r||e||![r[@"persisted"]boolValue])fprintf(stderr,"image diagnostic code=%s state=%s\n",[e.userInfo[@"code"]description].UTF8String,[r[@"state"]description].UTF8String);Check(r&&!e&&[r[@"persisted"]isEqual:@YES]&&[r[@"images"]count]==1&&[r[@"assistantMessageId"]isEqual:PY_TOOL]);
 Check([r[@"images"][0][@"fileId"]isEqual:@"file_fixture_generated"]&&![r[@"text"]length]&&[r.description rangeOfString:@"PRIVATE_"].location==NSNotFound);
 for(NSString*field in @[@"conversationId",@"userMessageId",@"textSHA256",@"parentMessageId"]){NSMutableDictionary*bad=[[b mutableCopy]autorelease];bad[field]=[field isEqual:@"textSHA256"]?CGXCNHash(@"wrong"):RID;Check(!CGXReadImageCreationResult(ImageRaw(plan),bad,op,NULL));}
 for(NSString*hidden in @[@"is_visually_hidden_from_conversation",@"is_visually_hidden_reasoning",@"is_visually_hidden_reasoning_group"]){NSMutableDictionary*raw=ImageRaw(plan);raw[@"mapping"][PY_TOOL][@"message"][@"metadata"][hidden]=@YES;r=CGXReadImageCreationResult(raw,b,op,NULL);Check(r&&[r[@"state"]isEqual:@"uncertain"]&&![r[@"images"]count]);}
 for(NSString*kind in @[@"foreign-tool",@"analysis-call",@"hidden-call",@"unfinished",@"reasoning-content"]){NSMutableDictionary*raw=ImageRaw(plan),*tool=raw[@"mapping"][PY_TOOL][@"message"],*call=raw[@"mapping"][PY_CALL][@"message"];
  if([kind isEqual:@"foreign-tool"])tool[@"author"][@"name"]=@"different.tool";
  if([kind isEqual:@"analysis-call"])call[@"channel"]=@"analysis";
  if([kind isEqual:@"hidden-call"])call[@"metadata"][@"is_visually_hidden_from_conversation"]=@YES;
  if([kind isEqual:@"unfinished"])tool[@"status"]=@"in_progress";
  if([kind isEqual:@"reasoning-content"])tool[@"content"][@"content_type"]=@"thoughts";
  r=CGXReadImageCreationResult(raw,b,op,NULL);Check(r&&![r[@"images"]count]&&[r.description rangeOfString:@"PRIVATE_"].location==NSNotFound);
 }
 for(NSString*pointer in @[@"https://evil.invalid/image.png",@"sediment://file_../secret",@"file-service://other-id"]){NSMutableDictionary*raw=ImageRaw(plan);raw[@"mapping"][PY_TOOL][@"message"][@"content"][@"parts"][1][@"asset_pointer"]=pointer;Check(!CGXReadImageCreationResult(raw,b,op,NULL));}
 NSMutableDictionary*raw=ImageRaw(plan);raw[@"mapping"][PY_TOOL][@"message"][@"content"][@"parts"][1][@"width"]=@YES;Check(!CGXReadImageCreationResult(raw,b,op,NULL));
 // A different current branch must not surface an image from its sibling.
 raw=ImageRaw(plan);raw[@"current_node"]=AID;r=CGXReadImageCreationResult(raw,b,op,NULL);Check(!r);
}
