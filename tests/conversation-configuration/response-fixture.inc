// Responses must survive the same snapshot and contract checks as the API core.
static NSData *JSONBytes(id raw) {
 return [NSJSONSerialization dataWithJSONObject:raw options:0 error:NULL];
}
static NSString *Fill(NSUInteger n) {
 return [@"" stringByPaddingToLength:n withString:@"x" startingAtIndex:0];
}
static NSDictionary *CheckedDTO(NSDictionary *dto,NSString *name,NSDictionary *types) {
 NSDictionary *copy=CGXAPIJSONSnapshot(dto,8388608);
 CHECK(copy&&CGXAPISchemaCheck(copy,types[name],types));
 return copy;
}
static BOOL CompleteStream(NSString *event) {
 CGXAPIDeltaDecoder *d=[[CGXAPIDeltaDecoder new]autorelease];
 NSString *s=[NSString stringWithFormat:@"event: delta_encoding\ndata: \"v1\"\n\n%@\n\ndata: {\"type\":\"message_stream_complete\"}\n\ndata: [DONE]\n\n",event];
 return [d feed:[s dataUsingEncoding:NSUTF8StringEncoding] final:YES error:NULL]&&d.complete&&d.done;
}
static void CheckResponseVariants(NSDictionary *types) {
 caseName="history-optional-title";
 NSMutableDictionary *row=Mutable(@{@"id":CID,@"title":NSNull.null});
 NSDictionary *page=@{@"items":@[@{@"id":MID,@"title":@"Good"},row],@"offset":@0,@"limit":@20,@"total":@2};
 NSDictionary *history=CheckedDTO(CGXAPIWireHistory(JSONBytes(page),0,20,NULL),@"HistoryPage",types);
 CHECK([history[@"items"]count]==2&&[history[@"items"][1][@"title"]isEqual:@""]);
 row[@"title"]=[Fill(1999)stringByAppendingString:@"🌍"];
 history=CheckedDTO(CGXAPIWireHistory(JSONBytes(page),0,20,NULL),@"HistoryPage",types);
 CHECK([history[@"items"][1][@"title"]isEqual:Fill(1999)]);
 row[@"id"]=NSNull.null;
 CHECK(!CGXAPIWireHistory(JSONBytes(page),0,20,NULL));

 caseName="search-page-bindings";
 NSMutableDictionary *item=Mutable(@{@"source_type":@"conversation",@"source_key":@"native",@"id":CID,
  @"payload":@{@"conversation_id":CID,@"kind":@"conversation"},@"match_kind":@"title",@"title":NSNull.null,@"snippet":NSNull.null});
 NSMutableDictionary *search=[NSMutableDictionary dictionaryWithObject:@[item] forKey:@"items"];
 NSDictionary *last=CheckedDTO(CGXAPIWireSearch(JSONBytes(search),nil,NULL),@"SearchPage",types);
 CHECK(last[@"nextToken"]==NSNull.null&&[last[@"items"][0][@"snippet"]isEqual:@""]);
 CHECK([CGXConversationConfigurationProject(@"search.global",search,@{},NULL)[@"items"][0][@"snippet"]isEqual:@""]);
 search[@"cursor"]=Fill(4096);item[@"snippet"]=Fill(16001);
 NSDictionary *raw=CGXAPIWireSearch(JSONBytes(search),nil,NULL);
 NSMutableDictionary *bindings=[NSMutableDictionary dictionary];
 NSDictionary *bound=CheckedDTO(CGXAPIWireBindSearchPage(raw,bindings),@"SearchPage",types);
 CHECK([bindings[bound[@"nextToken"]]isEqual:search[@"cursor"]]&&[bound[@"items"][0][@"snippet"]length]==16000);
 CHECK([CGXConversationConfigurationProject(@"search.global",search,@{},NULL)[@"items"][0][@"snippet"]length]==8000);
 CHECK(!CGXAPIWireBindSearchPage(raw,bindings));
 CHECK(!CGXAPIWireSearch(JSONBytes(search),search[@"cursor"],NULL));
 search[@"cursor"]=Fill(4097);
 CHECK(!CGXAPIWireSearch(JSONBytes(search),nil,NULL));

 caseName="conversation-response-limits";
 NSMutableDictionary *m=Mutable(@{@"id":MID,@"author":@{@"role":@"assistant"},@"status":@"finished_successfully",
  @"content":@{@"content_type":@"text",@"parts":@[Fill(262144)]},@"metadata":@{@"model_slug":Fill(129)},@"create_time":@"2026-01-01T00:00:00Z"});
 NSMutableDictionary *chat=[NSMutableDictionary dictionaryWithDictionary:@{@"title":NSNull.null,@"conversation_id":CID,@"current_node":MID,
  @"mapping":@{MID:@{@"id":MID,@"message":m,@"parent":NSNull.null,@"children":@[]}}}];
 NSDictionary *(^read)(void)=^{
  return CheckedDTO(CGXAPIWireConversation(JSONBytes(chat),CID,NULL),@"Conversation",types)[@"messages"][0];
 };
 NSDictionary *message=read();
 CHECK([message[@"text"]length]==262144&&message[@"model"]==NSNull.null&&[message[@"createdAt"]isEqual:@1767225600]);
 m[@"content"][@"parts"]=@[Fill(262145)];
 CHECK(!CGXAPIWireConversation(JSONBytes(chat),CID,NULL));
 m[@"content"][@"parts"]=@[@"Visible"];

 caseName="visual-safe-fallback";
 NSMutableDictionary *constants=[NSMutableDictionary dictionary];
 for(int i=0;i<4097;i++)constants[@(i).stringValue]=@1;
 for(NSDictionary *dil in @[@{@"fallbackMarkdown":@"Safe",@"code":@"script",@"constants":constants},
                            @{@"fallbackMarkdown":@"Safe",@"code":Fill(262145)}]){
  m[@"metadata"]=@{@"model_dil_v2":dil};
  int before=CGXAPIWireVisualsDropped();
  message=read();
  CHECK([message[@"text"]isEqual:@"Safe"]&&[message[@"parts"]count]==1&&CGXAPIWireVisualsDropped()==before+1);
 }
 caseName="grouped-image-citations";
 NSMutableDictionary *ref=Mutable(@{@"type":@"image_group",@"alt":@"Alt",@"matched_text":@"marker",
  @"images":@[@{@"content_url":@"https://example.invalid/image.png"}]});
 m[@"metadata"]=@{@"content_references":@[ref]};
 for(NSNumber *grouped in @[@NO,@YES]){
  if(grouped.boolValue)ref[@"items"]=@[@{@"url":@"https://example.invalid/"}];
  NSUInteger images=0,alts=0;
  for(NSDictionary *part in read()[@"parts"]){
   images+=[part[@"data"][@"images"]count];if([part[@"data"][@"alt"]isEqual:@"Alt"])alts++;
  }
  CHECK(images==1&&alts==1);
 }
 caseName="unsupported-attachments-preserve-visible-branch";
 m[@"metadata"]=@{@"attachments":@{}};
 CHECK([read()[@"parts"][1][@"kind"]isEqual:@"unsupported"]);
 NSString *root=@"client-created-root";NSMutableDictionary *other=Mutable(m);other[@"id"]=SID;
 other[@"content"][@"parts"]=@[@"Sibling"];m[@"metadata"]=@{};
 chat[@"mapping"]=@{root:@{@"id":root,@"parent":NSNull.null,@"children":@[MID,SID]},
  MID:@{@"id":MID,@"parent":root,@"message":m,@"children":@[]},SID:@{@"id":SID,@"parent":root,@"message":other,@"children":@[]}};
 CHECK([read()[@"text"]isEqual:@"Visible"]);
 other[@"metadata"][@"is_visually_hidden_from_conversation"]=@"invalid";
 CHECK(!CGXAPIWireConversation(JSONBytes(chat),CID,NULL));

 caseName="voice-language-null";
 for(id lang in @[@{},@{@"voice_main_language":NSNull.null},@{@"voice_main_language":@"en"}]){
  NSDictionary *voice=CGXConversationConfigurationProject(@"voice.settings.get",@{@"settings":lang},@{},NULL);
  CHECK([voice[@"language"]isEqual:[lang[@"voice_main_language"]isEqual:@"en"]?@"en":@"auto"]);
 }
 CHECK(!CGXConversationConfigurationProject(@"voice.settings.get",@{@"settings":@{@"voice_enabled":@"yes"}},@{},NULL));
 caseName="sse-explicit-pings-only";
 CHECK(CompleteStream(@": ping")&&CompleteStream(@"event: ping\ndata: ping")&&CompleteStream(@"event: ping\ndata: null"));
 CHECK(!CompleteStream(@"event: delta\ndata: ping"));
 CHECK(!CompleteStream(@"event: ping\ndata: {\"error\":{\"code\":\"rate_limited\"}}"));
 CHECK(!CompleteStream(@"event: error\ndata: null"));
}
