// Full offline provider replay: actual source planners, LocalProvider and file vault.
#import "../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "model-fixture.inc"
#import "../../ios/api/CGXAPIWire.h"
#import "../../ios/api/conversation-configuration/CGXConversationConfigurationProvider.h"
#import "../../ios/api/conversation-configuration/CGXConversationConfigurationClient.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/api/CGXAPIOperations.h"
#import <sys/stat.h>
static NSString*const CID=@"11111111-1111-4111-8111-111111111111",*const MID=@"22222222-2222-4222-8222-222222222222",*const SID=@"33333333-3333-4333-8333-333333333333";
static NSDictionary*Ctx(void){return @{ @"key":@"fixture-owner/workspace",@"generation":@1};}
@interface CGXConversationConfigurationReplayTask:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation CGXConversationConfigurationReplayTask
- (void)cancel{cancelled=YES;}
@end
@interface CGXConversationConfigurationReplayIO:NSObject<CGXConversationConfigurationPreviewHTTP,CGXAPIProvider,CGXNativeGenerationHost,CGXLocalMediaPlatform>{@public BOOL unpaid,failModels;NSMutableDictionary*settings,*bindings;NSMutableArray*requests,*plans;NSData*wav;NSUInteger searches,platformCalls;BOOL badGeneration,hold,failWrite,failPlay;CGXAPIReply held;NSDictionary*play;CGXConversationConfigurationProvider*deactivateOnPlay;}
@end
@implementation CGXConversationConfigurationReplayIO
- (id)init{if((self=[super init])){settings=[@{@"voice_name":@"alloy",@"voice_mode":@"advanced",@"voice_main_language":@"en",@"voice_enabled":@YES}mutableCopy];bindings=[NSMutableDictionary new];requests=[NSMutableArray new];plans=[NSMutableArray new];}return self;}
- (BOOL)bindPreviewURL:(NSURL*)u token:(NSString*)t context:(NSDictionary*)c error:(NSError**)e{(void)e;CHECK([u.absoluteString isEqual:@"https://audio.example.invalid/preview.wav"]);bindings[t]=@{@"url":u.absoluteString,@"context":c};return YES;}
- (void)clearPreviewBindings{[bindings removeAllObjects];}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)cb{
 CHECK(NSThread.isMainThread);[requests addObject:r];CGXConversationConfigurationReplayTask*task=[[[CGXConversationConfigurationReplayTask alloc]init]autorelease];if(hold){[held release];held=[cb copy];return task;}
 NSString*path=r.URL.path;NSDictionary*result=nil;if([r valueForHTTPHeaderField:@"X-CGX-Voice-Preview"]){NSString*t=[r valueForHTTPHeaderField:@"X-CGX-Voice-Preview"];CHECK([bindings[t][@"url"]isEqual:r.URL.absoluteString]&&[bindings[t][@"context"]isEqual:ctx]);[bindings removeObjectForKey:t];result=@{@"status":@200,@"data":wav,@"mediaType":@"audio/wav"};}
 else {CHECK(CGXConversationConfigurationAllowedRequest(r));if([path isEqual:@"/backend-api/models"])result=@{@"status":@200,@"json":Raw()};
 else if([path isEqual:@"/backend-api/me"])result=@{@"status":@200,@"json":@{@"id":@"fixture-owner"}};
 else if([path hasPrefix:@"/backend-api/accounts/check/"])result=@{@"status":@200,@"json":@{},@"accountBinding":@{@"id":@"account",@"personal":@YES,@"paidEligible":(unpaid?@NO:@YES)}};
 else if([path isEqual:@"/backend-api/settings/user"])result=@{@"status":@200,@"json":@{@"settings":settings}};
 else if([path isEqual:@"/backend-api/settings/voices"])result=@{@"status":@200,@"json":@{@"voices":@[@{@"voice":@"alloy",@"name":@"Alloy",@"description":@"Clear",@"accent":@"Neutral",@"preview_url":@"https://audio.example.invalid/preview.wav"}],@"selected":settings[@"voice_name"]}};
 else if([path isEqual:@"/backend-api/settings/account_user_setting"]){if(failWrite){cb(nil,CGXAPIError(@"network_unavailable",@"possible"));return task;}NSMutableDictionary*q=[NSMutableDictionary dictionary];for(NSString*s in[r.URL.query componentsSeparatedByString:@"&"]){NSArray*a=[s componentsSeparatedByString:@"="];q[a[0]]=[a[1]stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];}settings[q[@"feature"]]=q[@"value"];result=@{@"status":@204,@"json":NSNull.null};}
 else if([path hasPrefix:@"/backend-api/conversation/"])result=@{@"status":@200,@"json":@{@"conversation_id":CID,@"current_node":MID,@"mapping":@{MID:@{@"id":MID,@"parent":NSNull.null,@"message":@{@"id":MID,@"author":@{@"role":@"assistant"},@"recipient":@"all",@"channel":@"final",@"status":@"finished_successfully",@"content":@{@"content_type":@"text",@"parts":@[@"Visible research report"]},@"metadata":@{}}}}}};
 else if([path isEqual:@"/backend-api/export_doc/deep_research"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];CHECK([b isEqual:@{@"conversation_id":CID,@"message_id":MID}]);result=@{@"status":@200,@"data":[@"%PDF-1.4\n1 0 obj <<>> endobj\n%%EOF\n"dataUsingEncoding:NSASCIIStringEncoding],@"mediaType":@"application/pdf"};}
 else if([path isEqual:@"/backend-api/global/search"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];CHECK([b[@"limit"]isEqual:@40]&&[b[@"entrypoint"]isEqual:@"global_search"]);if(searches++)CHECK([b[@"cursor"]isEqual:@"server-cursor"]);result=@{@"status":@200,@"json":@{@"items":@[@{@"id":@"result",@"source_type":@"conversation",@"source_key":@"native",@"title":@"Title",@"snippet":@"Excerpt",@"match_kind":@"content",@"payload":@{@"conversation_id":CID,@"private_secret":@"DO_NOT_PROJECT",@"url":@"https://private.invalid/?token=DO_NOT_PROJECT"}}],@"cursor":searches==1?@"server-cursor":NSNull.null,@"source_statuses":@[@{@"source_type":@"conversation",@"source_key":@"native",@"status":@"ok",@"has_more":@((BOOL)(searches==1))}],@"partial_results":@NO}};}
 else CHECK(NO);}
 cb(result,nil);return task;}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)cb{(void)p;(void)ctx;(void)event;if([op isEqual:@"models.list"]&&failModels)cb(nil,CGXAPIError(@"unknown_wire_shape",@"confirmed"));else if([op isEqual:@"models.list"]){NSError*e=nil;NSDictionary *catalog=CGXAPIWireModels([NSJSONSerialization dataWithJSONObject:Raw() options:0 error:NULL],&e);cb(catalog,e);}else cb(nil,CGXAPIError(@"capability_unverified",@"none"));return[[[CGXConversationConfigurationReplayTask alloc]init]autorelease];}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)plan context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)cb{CHECK([ctx isEqual:Ctx()]);[plans addObject:plan];CHECK([plan[@"body"][@"action"]isEqual:@"next"]);NSString*oid=plan[@"parameters"][@"operationId"],*uid=plan[@"userMessageId"];event(@{@"name":@"state",@"payload":@{@"operationId":oid,@"state":@"streaming",@"conversationId":CID,@"userMessageId":uid,@"assistantMessageId":MID,@"persisted":@NO}});event(@{@"name":@"message",@"payload":@{@"operationId":oid,@"sequence":@1,@"conversationId":CID,@"messageId":MID,@"text":@"Actual fixture response",@"finished":@YES}});cb(@{@"streamComplete":@YES,@"assistant":@{@"text":@"Actual fixture response"},@"receipt":@{@"operationId":badGeneration?SID:oid,@"state":@"completed",@"conversationId":CID,@"userMessageId":uid,@"assistantMessageId":MID,@"persisted":@YES}},nil);return[[[CGXConversationConfigurationReplayTask alloc]init]autorelease];}
- (NSDictionary*)playback:(NSString*)a assetURL:(NSURL*)u assetId:(NSString*)identifier rate:(NSNumber*)rate error:(NSError**)e{(void)e;platformCalls++;if([a isEqual:@"start"]){CHECK(u.isFileURL&&[[NSData dataWithContentsOfURL:u]isEqual:wav]);[play release];play=[@{@"assetId":identifier,@"state":@"playing",@"position":@0,@"duration":@1,@"rate":rate}copy];if(deactivateOnPlay)[deactivateOnPlay deactivate];if(failPlay){if(e)*e=CGXAPIError(@"unavailable",@"possible");return nil;}}else if([a isEqual:@"stop"]){CHECK([play[@"assetId"]isEqual:identifier]);NSMutableDictionary*m=[[play mutableCopy]autorelease];m[@"state"]=@"stopped";[play release];play=[m copy];}return play?:@{@"assetId":NSNull.null,@"state":@"idle",@"position":@0,@"duration":@0,@"rate":@1};}
- (id<CGXAPITask>)saveImages:(NSArray*)u completion:(CGXAPIReply)r{(void)u;(void)r;CHECK(NO);return nil;}
- (void)suspend{CHECK(NO);}
- (void)dealloc{[settings release];[bindings release];[requests release];[plans release];[held release];[play release];[wav release];[super dealloc];}
@end
@interface CGXConversationConfigurationFailingJournal:CGXAPIOperations@end
@implementation CGXConversationConfigurationFailingJournal
- (BOOL)finish:(NSString*)identifier scope:(NSString*)scope state:(NSString*)state metadata:(NSDictionary*)metadata error:(NSError**)error{if([state isEqual:@"completed"]&&metadata[@"asset"]){if(error)*error=CGXAPIError(@"storage_failure",@"possible");return NO;}return[super finish:identifier scope:scope state:state metadata:metadata error:error];}
@end
static NSDictionary*Call(CGXConversationConfigurationProvider*f,NSString*op,NSDictionary*p,NSString*code){__block NSUInteger callbacks=0;__block NSDictionary*out=nil;[f execute:op parameters:p context:Ctx()event:^(NSDictionary*e){CHECK([e[@"payload"][@"operationId"]isEqual:p[@"operationId"]]);}completion:^(NSDictionary*r,NSError*e){CHECK(NSThread.isMainThread);callbacks++;if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"unexpected error op=%s code=%s expected=%s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String],code.UTF8String);CHECK([e.userInfo[@"code"]isEqual:code]);}else{if(e)fprintf(stderr,"op=%s error=%s\n",op.UTF8String,e.description.UTF8String);CHECK(!e&&r);out=[r retain];}}];CHECK(callbacks==1);return[out autorelease];}
static NSString*UUID(void){return CGXConversationConfigurationNewUUID();}
static NSDictionary*Write(NSString*key,id value){return@{@"operationId":UUID(),key:value};}
// Exercise the actual models.list projection, not the model-controls mock.
static NSDictionary *ChatModels(NSDictionary *raw,NSDictionary *types) {
 NSData *bytes=[NSJSONSerialization dataWithJSONObject:raw options:0 error:NULL];
 NSDictionary *catalog=CGXAPIWireModels(bytes,NULL);
 CHECK(catalog&&CGXAPISchemaCheck(catalog,types[@"ModelCatalog"],types));
 return catalog;
}
static void CheckChatModels(NSDictionary *types) {
 caseName="chat-models-optional-availability";
 NSMutableDictionary *raw=Raw();
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 raw[@"versions"][0][@"enabled"]=@YES;
 for(NSMutableDictionary *model in raw[@"models"])model[@"is_work_mode_model"]=@NO;
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 for(NSMutableDictionary *preset in raw[@"versions"][0][@"intelligence_presets"])[preset removeObjectForKey:@"preset_type"];
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 raw[@"versions"][0][@"intelligence_presets"][0][@"preset_type"]=NSNull.null;
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 caseName="chat-models-nullable-labels-and-default";
 raw=Raw();raw[@"models"][2][@"title"]=NSNull.null;raw[@"default_model_slug"]=NSNull.null;
 raw[@"categories"][0][@"human_category_name"]=NSNull.null;raw[@"categories"][0][@"title"]=@"Auto";
 [raw[@"models"][0]removeObjectForKey:@"tags"];
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 raw=Raw();raw[@"categories"]=@[];raw[@"models"][2][@"configurable_thinking_effort"]=@NO;
 raw[@"versions"][0][@"intelligence_presets"]=@[Preset(@"thinking-wire",@"thinking",@"max")];
 raw[@"default_model_slug"]=@"thinking-wire";
 NSDictionary *fixed=ChatModels(raw,types);
 CHECK([fixed[@"selectedModelId"]isEqual:@"thinking-wire"]&&[fixed[@"items"][0][@"efforts"][0][@"id"]isEqual:@"max"]);
 raw=Raw();[raw[@"versions"][0][@"intelligence_presets"]addObject:@{@"model_slug":@"auto-wire",@"lane":@"auto",@"preset_type":@"unavailable"}];
 CHECK(ChatModels(raw,types)[@"selectedModelId"]==NSNull.null);
 CHECK(!CGXConversationConfigurationResolveModel(CGXModelConfiguration(raw,NO,NULL),@{},YES,YES,NULL));
 raw=Raw();raw[@"categories"][1][@"disabled_by_admin"]=@YES;
 raw[@"categories"][1][@"supported_models"]=@[@"instant-wire",@"thinking-wire"];
 CHECK(![ChatModels(raw,types)[@"items"]count]);
 caseName="chat-models-stale-default-or-unrelated-malformed-model";
 raw=Raw();raw[@"default_model_slug"]=@"retired";
 raw[@"models"][2][@"tags"]=@[@123];
 NSDictionary *usable=ChatModels(raw,types);
 CHECK([usable[@"selectedModelId"]isEqual:@"auto-wire"]&&[usable[@"items"]count]==2);
 [raw[@"models"]addObject:Model(@"thinking-wire")];
 CHECK([ChatModels(raw,types)[@"items"]count]==2); // a duplicate cannot undo a rejected row
 raw=Raw();raw[@"default_model_slug"]=@"retired";
 raw[@"models"][0][@"tags"]=@[@"hidden"];
 CHECK(ChatModels(raw,types)[@"selectedModelId"]==NSNull.null);
 raw=Raw();raw[@"default_model_slug"]=@"retired";
 [raw[@"models"]addObject:Model(@"second-auto")];
 [raw[@"versions"][0][@"slugs"]addObject:@"second-auto"];
 [raw[@"versions"][0][@"intelligence_presets"]addObjectsFromArray:@[Preset(@"auto-wire",@"auto",NSNull.null),Preset(@"second-auto",@"auto",NSNull.null)]];
 CHECK(ChatModels(raw,types)[@"selectedModelId"]==NSNull.null);
 caseName="chat-models-explicit-default-only";
 for(id presets in @[@[],NSNull.null,@[NSNull.null,NSNull.null]]){
  raw=Raw();raw[@"versions"][0][@"intelligence_presets"]=presets;
  NSDictionary *catalog=ChatModels(raw,types);
  CHECK([catalog[@"selectedModelId"]isEqual:@"auto-wire"]&&[catalog[@"items"]count]==1);
  CHECK([catalog[@"items"][0][@"id"]isEqual:@"auto-wire"]);
  [raw removeObjectForKey:@"default_model_slug"];
  CHECK(![ChatModels(raw,types)[@"items"]count]);
 }
 raw=Raw();[raw[@"versions"][0]removeObjectForKey:@"intelligence_presets"];
 CHECK([ChatModels(raw,types)[@"selectedModelId"]isEqual:@"auto-wire"]);
 caseName="chat-models-no-unavailable-fallback";
 for(id invalid in @[@{},@"broken",@{@"model_slug":@"auto-wire",@"lane":@"auto",@"preset_type":@"unavailable"}]){
  raw=Raw();raw[@"versions"][0][@"intelligence_presets"]=@[NSNull.null,invalid];
  CHECK(![ChatModels(raw,types)[@"items"]count]);
 }
 raw=Raw();
 for(NSMutableDictionary *preset in raw[@"versions"][0][@"intelligence_presets"])preset[@"preset_type"]=@"unavailable";
 CHECK(![ChatModels(raw,types)[@"items"]count]);
 for(NSString *reason in @[@"hidden",@"work",@"admin",@"internal",@"disabled",@"inactive",@"ungrouped",@"no-category"]){
  raw=Raw();raw[@"versions"][0][@"intelligence_presets"]=@[];
  if([reason isEqual:@"hidden"])raw[@"models"][0][@"tags"]=@[@"hidden"];
  if([reason isEqual:@"work"])raw[@"models"][0][@"is_work_mode_model"]=@YES;
  if([reason isEqual:@"admin"])raw[@"categories"][0][@"disabled_by_admin"]=@YES;
  if([reason isEqual:@"internal"])raw[@"internal_groups"]=@[@{@"model_ids":@[@"auto-wire"]}];
  if([reason isEqual:@"disabled"])raw[@"versions"][0][@"disabled"]=@YES;
  if([reason isEqual:@"inactive"])raw[@"versions"][0][@"enabled"]=@NO;
  if([reason isEqual:@"ungrouped"])raw[@"versions"][0][@"slugs"]=@[@"thinking-wire"];
  if([reason isEqual:@"no-category"])raw[@"categories"]=@[];
  NSDictionary *catalog=ChatModels(raw,types);
  CHECK(catalog[@"selectedModelId"]==NSNull.null&&![catalog[@"items"]count]);
 }
}
#import "response-fixture.inc"
int main(int argc,char**argv){@autoreleasepool{CHECK(argc==6);NSDictionary*ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[2])]options:0 error:NULL];NSString*root=@(argv[3]);CGXConversationConfigurationReplayIO*io=[[[CGXConversationConfigurationReplayIO alloc]init]autorelease];io->wav=[[NSData dataWithContentsOfFile:@(argv[4])]retain];NSData*png=[NSData dataWithContentsOfFile:@(argv[5])];CHECK(io->wav&&png);NSError*e=nil;NSFileManager*fm=NSFileManager.defaultManager;NSString*docs=[root stringByAppendingPathComponent:@"Documents"];CHECK([fm createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:&e]);CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[docs stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:[docs stringByAppendingPathComponent:@"Inbox"]error:&e]autorelease];CHECK(vault&&!e);CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:io]autorelease];CGXNativeGenerationProvider *gen=[[[CGXNativeGenerationProvider alloc]initWithNext:local generation:io media:nil capabilities:[NSSet setWithObjects:@"temporary",@"model",nil]]autorelease];
 NSSet*caps=[NSSet setWithArray:[ext[@"operations"]valueForKey:@"id"]];CGXConversationConfigurationProvider*f=[[[CGXConversationConfigurationProvider alloc]initWithNext:gen HTTP:io generation:io extension:ext journalDirectory:[root stringByAppendingPathComponent:@"journal"]vault:vault inboxDirectory:[docs stringByAppendingPathComponent:@"Inbox"]platform:io capabilities:caps error:&e]autorelease];CHECK(f&&!e);
 NSDictionary *base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL];
 CheckConfigurationModels(base,ext);
 CheckChatModels(base[@"types"]);
 CheckResponseVariants(base[@"types"]);
 caseName="malformed-constructor";for(id broken in @[NSNull.null,@{@"id":NSNull.null},@{@"id":@7}]){NSMutableDictionary*bad=Mutable(ext);bad[@"operations"][0]=broken;NSError*problem=nil;CGXConversationConfigurationProvider*rejected=[[CGXConversationConfigurationProvider alloc]initWithNext:local HTTP:nil generation:nil extension:bad journalDirectory:[root stringByAppendingPathComponent:@"bad"]vault:nil inboxDirectory:nil platform:nil capabilities:[NSSet set]error:&problem];CHECK(!rejected&&[problem.userInfo[@"code"]isEqual:@"invalid_request"]);[rejected release];}
 caseName="empty-default-capabilities";CGXConversationConfigurationProvider*disabled=[[[CGXConversationConfigurationProvider alloc]initWithNext:local HTTP:nil generation:nil extension:ext journalDirectory:[root stringByAppendingPathComponent:@"disabled"]vault:nil inboxDirectory:nil platform:nil capabilities:[NSSet set]error:&e]autorelease];CHECK(disabled);Call(disabled,@"voice.settings.get",@{},@"capability_unverified");CHECK(io->requests.count==0&&io->plans.count==0&&io->platformCalls==0);
 caseName="settings-read-preserves-generation-model";
 io->unpaid=YES;
 void (^sendTemporary)(void)=^{
  NSDictionary *params=@{@"operationId":UUID(),@"draftId":UUID(),@"parentMessageId":UUID(),@"modelId":@"web-current",@"text":@"Synthetic",@"temporary":@YES,@"attachments":@[]};
  NSUInteger before=io->plans.count;
  __block BOOL completed=NO;
  [gen execute:@"messages.send" parameters:params context:Ctx() event:nil completion:^(NSDictionary *result,NSError *error){
   CHECK(result&&!error);completed=YES;
  }];
  CHECK(completed&&io->plans.count==before+1&&[[io->plans lastObject][@"body"][@"model"]isEqual:@"auto-wire"]);
 };
 sendTemporary();
 CHECK([Call(f,@"modelControls.autoPreference.get",@{@"temporary":@NO},nil)[@"eligible"]isEqual:@NO]);
 sendTemporary();
 Call(f,@"modelControls.catalog",@{@"temporary":@YES},nil);
 sendTemporary();
 // Finish an older settings request after a newer chat catalog.
 io->hold=YES;
 __block BOOL received=NO;
 [f execute:@"modelControls.catalog" parameters:@{@"temporary":@NO} context:Ctx() event:nil completion:^(NSDictionary *result,NSError *error){
  CHECK(result&&!error);received=YES;
 }];
 CHECK(!received&&io->held);
 io->hold=NO;
 NSDictionary *latest=ChatModels(Raw(),base[@"types"]);
 [gen didValidate:@"models.list" result:latest context:Ctx()];
 io->held(@{@"status":@200,@"json":Raw()},nil);[io->held release];io->held=nil;
 CHECK(received);
 sendTemporary();
 // A missing default should guide the user to the picker, without dispatch.
 [gen didValidate:@"models.list" result:@{@"items":latest[@"items"],@"selectedModelId":NSNull.null} context:Ctx()];
 NSDictionary *params=@{@"operationId":UUID(),@"draftId":UUID(),@"parentMessageId":UUID(),@"modelId":@"web-current",@"text":@"Synthetic",@"temporary":@YES,@"attachments":@[]};
 NSUInteger before=io->plans.count;
 __block BOOL rejected=NO;
 [gen execute:@"messages.send" parameters:params context:Ctx() event:nil completion:^(NSDictionary *result,NSError *error){
  CHECK(!result&&[error.userInfo[@"stage"]isEqual:@"M2"]&&[error.userInfo[@"dispatch"]isEqual:@"none"]);rejected=YES;
 }];
 CHECK(rejected&&io->plans.count==before);
 [gen didValidate:@"models.list" result:@{@"items":@[],@"selectedModelId":NSNull.null} context:Ctx()];
 io->failModels=YES;rejected=NO;
 [gen execute:@"messages.send" parameters:params context:Ctx() event:nil completion:^(NSDictionary *result,NSError *error){
  CHECK(!result&&[error.userInfo[@"stage"]isEqual:@"M1"]&&[error.userInfo[@"dispatch"]isEqual:@"none"]);rejected=YES;
 }];
 CHECK(rejected&&io->plans.count==before);
 io->failModels=NO;
 [gen didValidate:@"models.list" result:latest context:Ctx()];
 io->unpaid=NO;[io->plans removeAllObjects];[io->requests removeAllObjects];
 caseName="settings-catalogue-preflight-readback";CHECK([Call(f,@"voice.settings.get",@{},nil)[@"voiceId"]isEqual:@"alloy"]);CHECK([Call(f,@"voice.modes.list",@{},nil)[@"items"]count]==3);CHECK([Call(f,@"voice.languages.list",@{},nil)[@"items"]count]>60);NSDictionary*catalog=Call(f,@"voice.catalog.list",@{@"mode":@"advanced",@"language":@"en"},nil);CHECK([catalog[@"items"]count]==1);NSDictionary*voiceWrite=@{@"operationId":UUID(),@"catalogId":catalog[@"catalogId"],@"voiceId":@"alloy"};CHECK([Call(f,@"voice.catalog.select",voiceWrite,nil)[@"confirmed"]isEqual:@YES]);NSUInteger count=io->requests.count;Call(f,@"voice.catalog.select",voiceWrite,@"duplicate_operation");CHECK(io->requests.count==count);Call(f,@"voice.catalog.select",@{@"operationId":UUID(),@"catalogId":catalog[@"catalogId"],@"voiceId":@"foreign"},@"capability_unavailable");CHECK([Call(f,@"voice.modes.select",@{@"operationId":UUID(),@"mode":@"wingman",@"language":@"en"},nil)[@"confirmed"]isEqual:@YES]);CHECK([Call(f,@"voice.languages.select",Write(@"language",@"ja"),nil)[@"confirmed"]isEqual:@YES]);count=io->requests.count;Call(f,@"voice.languages.select",Write(@"language",@"xx-private"),@"invalid_request");CHECK(count==io->requests.count);
 caseName="preview-actual-ack-owned-only";NSDictionary*playing=Call(f,@"voice.preview.start",@{@"operationId":UUID(),@"catalogId":catalog[@"catalogId"],@"voiceId":@"alloy"},nil);CHECK([playing[@"state"]isEqual:@"playing"]);CHECK([Call(f,@"voice.preview.status",@{},nil)[@"assetId"]isEqual:playing[@"assetId"]]);CHECK([Call(f,@"voice.preview.stop",@{},nil)[@"state"]isEqual:@"stopped"]);
 caseName="uncertain-preview-exact-asset-no-foreign-observation";io->failPlay=YES;NSString*failedPreview=UUID();Call(f,@"voice.preview.start",@{@"operationId":failedPreview,@"catalogId":catalog[@"catalogId"],@"voiceId":@"alloy"},@"unavailable");io->failPlay=NO;NSString*candidate=[[io->play[@"assetId"]copy]autorelease];[io->play release];io->play=[@{@"assetId":SID,@"state":@"playing",@"position":@0,@"duration":@1,@"rate":@1}copy];NSUInteger platformBefore=io->platformCalls;NSDictionary*uncertainPreview=Call(f,@"configuration.operation.reconcile",@{@"operationId":failedPreview},nil);if(io->platformCalls!=platformBefore)fprintf(stderr,"FOREIGN_PREVIEW_OBSERVATION_CAUGHT\n");CHECK(io->platformCalls==platformBefore&&[uncertainPreview[@"confirmed"]isEqual:@NO]&&[uncertainPreview[@"resourceId"]isEqual:candidate]);
 caseName="trusted-session-presentation-and-limit-fallback";CHECK([f bindVoiceSession:SID conversationId:CID context:Ctx()error:&e]);CHECK([Call(f,@"voice.transcript.get",@{@"sessionId":SID},nil)[@"visible"]isEqual:@NO]);CHECK([Call(f,@"voice.transcript.set",@{@"sessionId":SID,@"visible":@YES},nil)[@"uiShown"]isEqual:@NO]);CHECK([Call(f,@"voice.usage.get",@{@"sessionId":SID},nil)[@"observed"]isEqual:@NO]);CHECK([f applyVoiceEvent:@{@"type":@"usage_update",@"payload":@{@"conversation_id":CID,@"rate_limit_message":@{@"exceed_limit_message":@{@"title":@"Limit",@"description_markdown":@"Try standard",@"buttons":@[@{@"action":@"switch_to_standard"}]}},@"instructions":@{@"hang_up":@YES}}}sessionId:SID sequence:1 context:Ctx()error:&e]);CHECK([f applyVoiceEvent:@{@"type":@"conversation_detail_metadata",@"payload":@{@"conversation_id":CID,@"banner_info":@{@"resets_after":@"2026-11-12T01:02:03Z"}}}sessionId:SID sequence:2 context:Ctx()error:&e]);NSDictionary*usage=Call(f,@"voice.usage.get",@{@"sessionId":SID},nil);CHECK([usage[@"hangUp"]isEqual:@YES]&&[usage[@"resetsAfter"]isEqual:@"2026-11-12T01:02:03Z"]);NSDictionary*fallback=@{@"operationId":UUID(),@"sessionId":SID,@"noticeId":usage[@"exceeded"][@"id"]};CHECK([Call(f,@"voice.usage.useStandard",fallback,nil)[@"confirmed"]isEqual:@YES]);Call(f,@"voice.usage.useStandard",@{@"operationId":UUID(),@"sessionId":SID,@"noticeId":usage[@"exceeded"][@"id"]},@"conflict");
 caseName="real-model-admission-and-wire-generation";CHECK([Call(f,@"modelControls.catalog",@{@"temporary":@NO},nil)[@"items"]count]==3);NSDictionary*selection=@{@"operationId":UUID(),@"versionId":@"latest",@"lane":@"thinking",@"thinkingEffort":@"extended",@"temporary":@NO};CHECK([Call(f,@"modelControls.select",selection,nil)[@"thinkingEffort"]isEqual:@"extended"]);NSString*draft=UUID(),*parent=UUID();Call(f,@"modelControls.newDraft",@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent},nil);NSDictionary*send=@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent,@"conversationId":NSNull.null,@"text":@"Compute with the selected model"};CHECK([Call(f,@"modelControls.send",send,nil)[@"persisted"]isEqual:@YES]);CHECK([io->plans.lastObject[@"body"][@"model"]isEqual:@"thinking-wire"]&&[io->plans.lastObject[@"body"][@"thinking_effort"]isEqual:@"extended"]);CHECK([io->plans.lastObject[@"body"][@"parent_message_id"]isEqual:parent]);
 caseName="auto-preference-applies-real-model";CHECK([Call(f,@"modelControls.autoPreference.get",@{@"temporary":@NO},nil)[@"prefersAuto"]isEqual:@YES]);CHECK([Call(f,@"modelControls.autoPreference.set",@{@"operationId":UUID(),@"prefersAuto":@NO,@"temporary":@NO},nil)[@"selection"][@"modelId"]isEqual:@"instant-wire"]);draft=UUID();parent=UUID();Call(f,@"modelControls.newDraft",@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent},nil);Call(f,@"modelControls.send",@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent,@"conversationId":NSNull.null,@"text":@"Instant model prompt"},nil);CHECK([io->plans.lastObject[@"body"][@"model"]isEqual:@"instant-wire"]);Call(f,@"modelControls.autoPreference.set",@{@"operationId":UUID(),@"prefersAuto":@YES,@"temporary":@NO},nil);CHECK([Call(f,@"modelControls.autoPreference.get",@{@"temporary":@NO},nil)[@"selection"][@"modelId"]isEqual:@"auto-wire"]);
 caseName="native-receipt-identity-negative";draft=UUID();parent=UUID();Call(f,@"modelControls.newDraft",@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent},nil);io->badGeneration=YES;Call(f,@"modelControls.send",@{@"operationId":UUID(),@"draftId":draft,@"parentMessageId":parent,@"conversationId":NSNull.null,@"text":@"Bound receipt"},@"uncertain_outcome");io->badGeneration=NO;
 caseName="exact-pdf-bytes-vault-oneuse-export";NSString*exportOp=UUID();NSDictionary*export=Call(f,@"research.exportPDF",@{@"operationId":exportOp,@"conversationId":CID,@"messageId":MID},nil);CHECK([export[@"asset"][@"mediaType"]isEqual:@"application/pdf"]);NSArray*urls=[f takeExportURLs:export[@"exportToken"]context:Ctx()];CHECK(urls.count==1&&[[NSData dataWithContentsOfURL:urls[0]]isEqual:[@"%PDF-1.4\n1 0 obj <<>> endobj\n%%EOF\n"dataUsingEncoding:NSASCIIStringEncoding]]);CHECK([f takeExportURLs:export[@"exportToken"]context:Ctx()]==nil);CHECK([Call(f,@"configuration.operation.reconcile",@{@"operationId":exportOp},nil)[@"confirmed"]isEqual:@YES]);
 caseName="durable-pdf-candidate-recovery-after-publication-failure";CGXAPIOperations*original=[[f valueForKey:@"journal"]retain];CGXConversationConfigurationFailingJournal*failure=[[[CGXConversationConfigurationFailingJournal alloc]initWithDirectory:[root stringByAppendingPathComponent:@"journal"]error:&e]autorelease];CHECK(failure);[f setValue:failure forKey:@"journal"];NSString*uncertainExport=UUID();Call(f,@"research.exportPDF",@{@"operationId":uncertainExport,@"conversationId":CID,@"messageId":MID},@"storage_failure");[f setValue:original forKey:@"journal"];[original release];CGXConversationConfigurationProvider*reopened=[[[CGXConversationConfigurationProvider alloc]initWithNext:gen HTTP:io generation:io extension:ext journalDirectory:[root stringByAppendingPathComponent:@"journal"]vault:vault inboxDirectory:[docs stringByAppendingPathComponent:@"Inbox"]platform:io capabilities:[NSSet setWithObject:@"configuration.operation.reconcile"]error:&e]autorelease];CHECK(reopened);NSUInteger readbackRequests=io->requests.count;NSDictionary*recovered=Call(reopened,@"configuration.operation.reconcile",@{@"operationId":uncertainExport},nil);CHECK([recovered[@"confirmed"]isEqual:@YES]&&[vault assetForID:recovered[@"resourceId"]error:&e]&&io->requests.count==readbackRequests);NSUInteger noPlayback=io->platformCalls;CHECK([Call(reopened,@"configuration.operation.reconcile",@{@"operationId":failedPreview},nil)[@"resourceId"]isEqual:candidate]&&io->platformCalls==noPlayback);[reopened deactivate];
 caseName="global-search-bound-private-cursor";NSMutableDictionary*search=[@{@"query":@"Report",@"filter":@"all",@"includeFolders":@YES,@"includeSpaces":@YES,@"providers":@[@"native",@"native_shared"],@"pageToken":NSNull.null}mutableCopy];NSDictionary*found=Call(f,@"search.global",search,nil);CHECK([found[@"items"]count]==1&&[found.description rangeOfString:@"DO_NOT_PROJECT"].location==NSNotFound);search[@"pageToken"]=found[@"nextPageToken"];NSMutableDictionary*wrong=[[search mutableCopy]autorelease];wrong[@"query"]=@"Foreign query";Call(f,@"search.global",wrong,@"invalid_request");CHECK(Call(f,@"search.global",search,nil)[@"nextPageToken"]==NSNull.null);[search release];
 caseName="staged-scan-confirm-keep-discard-owned-only";NSDictionary*staged=[f stageScanPages:@[png]context:Ctx()error:&e];CHECK(staged&&!e);NSString*scan=staged[@"draftId"];CHECK([Call(f,@"scanDraft.status",@{@"draftId":scan},nil)[@"pageCount"]isEqual:@1]);NSDictionary*leave=Call(f,@"scanDraft.leave",@{@"draftId":scan},nil);CHECK([leave[@"title"]isEqual:@"Leave without saving?"]);Call(f,@"scanDraft.keep",@{@"draftId":scan,@"confirmationToken":leave[@"confirmationToken"]},nil);Call(f,@"scanDraft.discard",@{@"operationId":UUID(),@"draftId":scan,@"confirmationToken":leave[@"confirmationToken"],@"confirm":@YES},@"conflict");leave=Call(f,@"scanDraft.leave",@{@"draftId":scan},nil);CHECK([Call(f,@"scanDraft.discard",@{@"operationId":UUID(),@"draftId":scan,@"confirmationToken":leave[@"confirmationToken"],@"confirm":@YES},nil)[@"discarded"]isEqual:@YES]);CHECK([Call(f,@"scanDraft.status",@{@"draftId":scan},nil)[@"state"]isEqual:@"discarded"]);staged=[f stageScanPages:@[png]context:Ctx()error:&e];CHECK(staged);NSArray*transferred=[f takeScanPages:staged[@"draftId"]context:Ctx()error:&e];CHECK(transferred.count==1);CHECK([Call(f,@"scanDraft.leave",@{@"draftId":staged[@"draftId"]},nil)[@"requiresConfirmation"]isEqual:@NO]);
 caseName="uncertain-write-reconcile-no-auto-retry";io->failWrite=YES;NSString*writeOp=UUID();Call(f,@"voice.languages.select",@{@"operationId":writeOp,@"language":@"ja"},@"network_unavailable");io->failWrite=NO;CHECK([Call(f,@"configuration.operation.reconcile",@{@"operationId":writeOp},nil)[@"confirmed"]isEqual:@YES]);
 caseName="scope-invalidation-and-reentrant-playback";io->deactivateOnPlay=f;Call(f,@"voice.preview.start",@{@"operationId":UUID(),@"catalogId":catalog[@"catalogId"],@"voiceId":@"alloy"},@"cancelled");io->deactivateOnPlay=nil;CHECK(![io->play[@"state"]isEqual:@"playing"]);CHECK([fm fileExistsAtPath:[transferred[0]path]]);CHECK([vault assetForID:export[@"asset"][@"assetId"]error:&e]);Call(f,@"voice.catalog.select",@{@"operationId":UUID(),@"catalogId":catalog[@"catalogId"],@"voiceId":@"alloy"},@"stale_context");CHECK([f diagnostics][@"activeCount"]&&[[f diagnostics][@"activeCount"]unsignedIntegerValue]==0);[f deactivate];printf("CONVERSATION_CONFIGURATION_REPLAY_OK checks=%lu operations=27\n",(unsigned long)checks);return 0;}}
