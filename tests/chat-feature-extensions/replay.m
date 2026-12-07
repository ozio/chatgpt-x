#import <Foundation/Foundation.h>
#import "../../ios/api/chat-feature-extensions/CGXChatFeatureExtensions.h"
#import "../../ios/api/chat-interactions/CGXChatInteractionPolicy.h"
#import "../../ios/api/transport/CGXChatFeatureHTTPClient.h"
#import "../../ios/api/media/CGXSpeechAudioDecoder.h"
#import "../../ios/api/media/CGXLocalMediaPlatform.h"
#import "../../ios/core/CGXFiles.h"
#import <dispatch/dispatch.h>
#define CHECK(...) do{if(!(__VA_ARGS__)){fprintf(stderr,"FAIL %s:%d %s\n",__FILE__,__LINE__,#__VA_ARGS__);exit(9);}}while(0)
static NSString *Root,*CID=@"00000000-0000-4000-8000-000000000001",*MID=@"00000000-0000-4000-8000-000000000002";
static NSDictionary *Load(NSString*p){return [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[Root stringByAppendingPathComponent:p]] options:0 error:NULL];}
static NSDictionary *VectorNode(void){return @{@"id":@"libfile_vector",@"kind":@"file",@"name":@"Diagram.svg",@"parentId":NSNull.null,@"access":@"owned",@"trashedAt":NSNull.null,@"isRoot":@NO,@"fileId":@"file-vector",@"mediaType":@"image/svg+xml",@"bytes":@60,@"updatedAt":NSNull.null,@"artifactType":NSNull.null,@"canMutate":@YES};}
static NSDictionary *Node(void){return @{@"id":@"libfile_image",@"kind":@"file",@"name":@"Picture.png",@"parentId":NSNull.null,@"access":@"owned",@"trashedAt":NSNull.null,@"isRoot":@NO,@"fileId":@"file-image",@"mediaType":@"image/png",@"bytes":@68,@"updatedAt":NSNull.null,@"artifactType":NSNull.null,@"canMutate":@YES};}
@interface T:NSObject<CGXAPITask>{@public BOOL cancelled;}
@end
@implementation T
- (void)cancel{cancelled=YES;}
@end
@interface Next:NSObject<CGXAPIProvider>{@public NSUInteger calls;BOOL incomplete;NSDictionary*last;}
@end
@implementation Next
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)ctx;(void)event;calls++;[last release];last=[p copy];if([op isEqual:@"library.browse"])reply(@{@"items":@[Node(),VectorNode()],@"nextPageToken":NSNull.null,@"view":@{@"layout":@"grid",@"sort":@"server"},@"sortScope":@"page"},nil);else if([op isEqual:@"history.get"])reply(@{@"id":CID,@"messages":@[@{@"id":MID,@"role":@"assistant",@"status":incomplete?@"in_progress":@"finished_successfully",@"text":@"A test."}]},nil);else reply(nil,CGXAPIError(@"not_implemented",@"none"));return [[[T alloc]init]autorelease];}
- (void)dealloc{[last release];[super dealloc];}
@end
@interface HTTP:NSObject<CGXSessionRequestTransport>{@public NSUInteger calls;BOOL hold,malformed,challenge,enabled,unapproved,writeUnknown;CGXAPIReply pending;NSMutableArray*requests;}
@end
@implementation HTTP
- (id)init{if((self=[super init]))requests=[NSMutableArray new];enabled=YES;return self;}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{CHECK(CGXChatFeatureRequestAllowed(r));CHECK([ctx[@"accountId"]isEqual:@"account"]);calls++;[requests addObject:r];if(hold){[pending release];pending=[reply copy];return [[[T alloc]init]autorelease];}if(challenge){reply(nil,CGXAPIError(@"service_challenge",@"none"));return [[[T alloc]init]autorelease];}id raw=nil;BOOL binary=NO;NSString *p=r.URL.path;
 if(malformed)raw=@{@"items":@[@42]};
 else if([p hasPrefix:@"/backend-api/prompt_library"])raw=@{@"items":@[@{@"id":@"topic",@"title":@"A topic",@"description":@"A description",@"prompt":@"**Unsent**",@"destination":@"chat",@"auto_send":@YES}]};
 else if([p isEqual:@"/backend-api/settings/user"])raw=@{@"settings":@{@"training_allowed":@NO}};
 else if([p hasSuffix:@"generate_autocompletions"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];CHECK([b[@"history_and_training_disabled"]isEqual:@YES]);raw=@{@"completions":@[@"Complete this input"]};}
 else if([p isEqual:@"/backend-api/hazelnuts"])raw=@{@"hazelnuts":enabled?@[@{@"id":@"skill_test",@"name":@"A skill",@"enabled":@YES,@"permissions":@{@"can_read":@YES}}]:@[]};
 else if([p isEqual:@"/backend-api/hazelnuts/skill_test"])raw=@{@"id":@"skill_test",@"name":@"A skill",@"enabled":@(enabled),@"safety_check_status":unapproved?@"pending":@"approved"};
 else if([p isEqual:@"/backend-api/hazelnuts/skill_test/status"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];enabled=[b[@"enabled"]boolValue];if(writeUnknown){reply(nil,CGXAPIError(@"network_unavailable",@"possible"));return [[[T alloc]init]autorelease];}raw=NSNull.null;}
 else if([p isEqual:@"/backend-api/codex-app-server/prediction"]){CHECK([r.HTTPMethod isEqual:@"POST"]);NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];CHECK([b[@"generationTrigger"]isEqual:@"live"]||[b[@"generationTrigger"]isEqual:@"catch_up"]);raw=@{@"responseId":@"response_test",@"suggestion":@"Continue the real work."};}
 else if([p hasSuffix:@"/followup_suggestions"]){CHECK([r.HTTPMethod isEqual:@"POST"]&&[[r valueForHTTPHeaderField:@"Content-Type"]isEqual:@"application/json"]);NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];CHECK(b.count==1&&[b[@"assistant_message_id"]isEqual:[MID lowercaseString]]);raw=@{@"conversation_id":[CID lowercaseString],@"assistant_message_id":[MID lowercaseString],@"suggestions":@[@{@"id":@"s1",@"title":@"  Show   an example ",@"body":@"Show me an example of this.",@"tier":@"t1",@"source_id":@"src"},@{@"id":@"s2",@"title":@"No prompt",@"body":@"",@"tier":@"t9"},@{@"id":@"s3",@"title":@"Show an example",@"body":@"Duplicate label"},@{@"title":@"No id",@"body":@"x"},@42]};}
 else if([p isEqual:@"/backend-api/wham/tasks/list"])raw=@{@"items":@[@{@"id":@"task_test",@"title":@"Task",@"task_status_display":@{@"latest_turn_status_display":@{@"turn_id":@"turn_test",@"turn_status":@"completed"}}}],@"cursor":NSNull.null};
 else if([p isEqual:@"/backend-api/wham/environments"])raw=@[@{@"id":@"env_test",@"label":@"Repo"}];
 else if([p isEqual:@"/backend-api/wham/tasks/task_test"])raw=@{@"task":@{@"id":@"task_test",@"title":@"Task",@"task_status_display":@{@"latest_turn_status_display":@{@"turn_id":@"turn_test",@"turn_status":@"completed"}}},@"current_assistant_turn":NSNull.null};
 else if([p hasSuffix:@"with-creator-and-machine"])raw=@{@"id":@"env_test",@"label":@"Repo",@"description":@"Environment"};
 else if([p hasSuffix:@"content_url"])raw=@{@"content_url":[p rangeOfString:@"libfile_vector"].location!=NSNotFound?@"https://chatgpt.com/backend-api/estuary/content?id=vector&sig=opaque":@"https://chatgpt.com/backend-api/estuary/content?id=image&sig=opaque"};
 else if([p isEqual:@"/backend-api/estuary/content"]&&[r.URL.query hasPrefix:@"id=vector"]){raw=[@"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 10 10\"><rect width=\"10\" height=\"10\"/></svg>" dataUsingEncoding:NSUTF8StringEncoding];binary=YES;}
 else if([p isEqual:@"/backend-api/estuary/content"]){raw=[NSData dataWithContentsOfFile:[Root stringByAppendingPathComponent:@"tests/chat-feature-extensions/pixel.png"]];binary=YES;}
 else if([p isEqual:@"/backend-api/synthesize"]){raw=[NSData dataWithContentsOfFile:[Root stringByAppendingPathComponent:@"tests/chat-feature-extensions/tone.mp3"]];binary=YES;}
 else CHECK(NO);
 reply(@{@"status":@200,binary?@"data":@"json":raw?:NSNull.null},nil);return [[[T alloc]init]autorelease];}
- (void)dealloc{[pending release];[requests release];[super dealloc];}
@end
@interface Platform:NSObject<CGXLocalMediaPlatform>{@public NSString*state,*asset;NSUInteger starts,suspends;}
@end
@implementation Platform
- (NSDictionary*)playback:(NSString*)action assetURL:(NSURL*)URL assetId:(NSString*)identifier rate:(NSNumber*)rate error:(NSError**)error{(void)error;if([action isEqual:@"start"]){NSData*d=[NSData dataWithContentsOfURL:URL];CHECK(d.length>44);CHECK(!memcmp(d.bytes,"RIFF",4));[asset release];asset=[identifier copy];starts++;}[state release];state=[([action isEqual:@"pause"]?@"paused":[action isEqual:@"stop"]?@"stopped":@"playing")copy];return @{@"assetId":asset?:NSNull.null,@"state":state,@"position":@0,@"duration":@0.15,@"rate":rate?:@1};}
- (id<CGXAPITask>)saveImages:(NSArray*)URLs completion:(CGXAPIReply)completion{(void)URLs;completion(nil,CGXAPIError(@"unavailable",@"none"));return nil;}
- (void)suspend{suspends++;[state release];state=[@"idle"copy];}
- (void)dealloc{[state release];[asset release];[super dealloc];}
@end
@interface Adapter:NSObject{@public NSUInteger generation,cookies;NSString*key;BOOL switchOnCookies;}
@end
@implementation Adapter
- (id)init{if((self=[super init])){generation=1;key=[@"owner"copy];}return self;}
- (NSUInteger)credentialGeneration{return generation;}
- (NSString*)contextKey{return key;}
- (BOOL)chatMatchesOwner:(NSString*)owner{return[owner isEqual:@"user"];}
- (NSURLRequest*)authorizeChatRequest:(NSURLRequest*)request expectedKey:(NSString*)expected{return[key isEqual:expected]?request:nil;}
- (BOOL)acceptChatCookies:(NSArray*)values expectedKey:(NSString*)expected generation:(NSUInteger)g{(void)values;if(![key isEqual:expected]||g!=generation)return NO;cookies++;if(switchOnCookies)generation++;return YES;}
- (void)dealloc{[key release];[super dealloc];}
@end
extern NSUInteger ChatFeatureStatusMode;
static void NetworkCase(NSUInteger mode){ChatFeatureStatusMode=mode>=5?mode:0;Adapter*a=[[[Adapter alloc]init]autorelease];CGXChatFeatureHTTPClient*n=[[[CGXChatFeatureHTTPClient alloc]initWithAdapter:(id)a roots:@"fixture"]autorelease];NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:mode==3?@"https://evil.example/backend-api/settings/user":@"https://chatgpt.com/backend-api/settings/user"]];if(mode==5||mode==6){r.URL=[NSURL URLWithString:@"https://chatgpt.com/backend-api/hazelnuts/skill_test/status"];r.HTTPMethod=@"POST";r.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"enabled":@YES}options:0 error:NULL];[r setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];}[r setValue:@"account"forHTTPHeaderField:@"ChatGPT-Account-Id"];NSDictionary*ctx=@{@"key":@"owner",@"generation":@1,@"accountId":@"account",@"userId":@"user"};__block BOOL done=NO;__block NSError*error=nil;__block NSDictionary*value=nil;a->switchOnCookies=mode==4;id<CGXAPITask>task=[n request:r context:ctx completion:^(NSDictionary*v,NSError*e){CHECK(!done);CHECK(NSThread.isMainThread);done=YES;error=[e retain];value=[v retain];}];if(mode==1)[task cancel];if(mode==2)a->generation++;NSDate*deadline=[NSDate dateWithTimeIntervalSinceNow:3];while(!done&&deadline.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];CHECK(done);if(!mode||mode==5||mode==6)CHECK(value&&!error&&a->cookies==1);else if(mode==7)CHECK([error.userInfo[@"code"]isEqual:@"unknown_wire_shape"]);else CHECK([error.userInfo[@"code"]isEqual:mode==1?@"cancelled":mode==3?@"invalid_request":@"stale_context"]);if(mode==1||mode==2||mode==3)CHECK(a->cookies==0);[error release];[value release];}
static NSDictionary *Invoke(CGXAPICore *core,NSString*op,NSDictionary*p,NSString*code){__block BOOL done=NO;__block NSDictionary*r=nil;__block NSError*e=nil;[core perform:op parameters:p event:nil completion:^(NSDictionary*v,NSError*error){CHECK(!done);done=YES;r=[v retain];e=[error retain];}];NSDate*until=[NSDate dateWithTimeIntervalSinceNow:8];while(!done&&until.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];CHECK(done);if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"OP %s expected %s got %s\n",op.UTF8String,code.UTF8String,e.description.UTF8String);CHECK([e.userInfo[@"code"]isEqual:code]);}else{if(e)fprintf(stderr,"ERROR %s: %s\n",op.UTF8String,e.description.UTF8String);CHECK(r&&!e);} [e release];return [r autorelease];}
static NSDictionary *OperationIndex(NSDictionary *registry) {
    NSMutableDictionary *index = [NSMutableDictionary dictionary];
    for (NSDictionary *op in registry[@"operations"]) {
        CHECK(!index[op[@"id"]]);
        index[op[@"id"]] = op;
    }
    return index;
}
static void CheckFullAndFallbackRegistry(NSDictionary *base, NSDictionary *fallback) {
    NSDictionary *suggestions = Load(@"contracts/chat-interactions/contracts.json");
    NSDictionary *skills = Load(@"contracts/skill-autocomplete/contracts.json");
    NSError *error = nil;
    NSDictionary *extended = CGXChatInteractionRegistry(base, suggestions, &error);
    CHECK(extended && !error);
    NSDictionary *full = CGXChatFeatureRegistry(extended, suggestions, skills, &error);
    CHECK(full && !error);
    NSDictionary *fullOps = OperationIndex(full), *fallbackOps = OperationIndex(fallback);
    CHECK(fullOps.count > fallbackOps.count);
    for (NSString *operation in CGXChatFeatureTiers()) {
        CHECK(fallbackOps[operation]);
        CHECK([fullOps[operation] isEqual:fallbackOps[operation]]);
    }
    CHECK(!CGXChatFeatureRegistry(base, suggestions, nil, &error));
    CHECK([error.userInfo[@"code"] isEqual:@"invalid_request"]);
    CHECK(!OperationIndex(base)[@"skills.install"]);
}
int main(int argc,char**argv){@autoreleasepool{CHECK(argc==4);Root=[NSString stringWithUTF8String:argv[3]];NSString*temp=[NSString stringWithUTF8String:argv[2]];NSDictionary*base=Load(@"contracts/native-api/contracts.json");NSMutableDictionary*b=[[base mutableCopy]autorelease],*types=[[base[@"types"]mutableCopy]autorelease];for(NSString*path in @[@"contracts/local-conversation/contracts.json",@"contracts/workspace-collections/contracts.json"])[types addEntriesFromDictionary:Load(path)[@"types"]];b[@"types"]=types;NSMutableArray*ops=[[base[@"operations"]mutableCopy]autorelease];for(NSDictionary*o in Load(@"contracts/local-conversation/contracts.json")[@"operations"])if([o[@"id"]hasPrefix:@"playback."])[ops addObject:o];b[@"operations"]=ops;NSError*e=nil;NSDictionary*registry=CGXChatFeatureRegistry(b,Load(@"contracts/chat-interactions/contracts.json"),Load(@"contracts/skill-autocomplete/contracts.json"),&e);CHECK(registry&&!e);CheckFullAndFallbackRegistry(b, registry);NSMutableSet*mapped=[NSMutableSet set];for(NSDictionary*f in registry[@"featureMap"])[mapped addObject:f[@"featureId"]];for(NSString*f in @[@"chat.copy_markdown",@"compose.suggestions",@"compose.autocomplete",@"compose.work_prediction",@"tools.skills",@"audio.read_aloud",@"images.library",@"images.gallery",@"codex.home"])CHECK([mapped containsObject:f]);
 NSString*docs=[temp stringByAppendingPathComponent:@"Documents"],*inbox=[docs stringByAppendingPathComponent:@"Inbox"];CHECK([NSFileManager.defaultManager createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:nil error:&e]);CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[docs stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:&e]autorelease];CHECK(vault&&!e);Next*next=[[[Next alloc]init]autorelease];HTTP*http=[[[HTTP alloc]init]autorelease];Platform*platform=[[[Platform alloc]init]autorelease];CGXChatFeatureProvider*provider=[[[CGXChatFeatureProvider alloc]initWithNext:next HTTP:http registry:registry vault:vault inboxDirectory:inbox journalDirectory:[temp stringByAppendingPathComponent:@"skills-journal"] platform:platform]autorelease];CHECK(provider);CGXAPICore*core=[[[CGXAPICore alloc]initWithRegistry:registry provider:provider journalDirectory:[temp stringByAppendingPathComponent:@"journal"]error:&e]autorelease];CHECK(core&&!e);[core setContextKey:@"owner"];NSDictionary*ctx=@{@"key":@"owner",@"generation":core.diagnostics[@"generation"]};CHECK([provider bindIdentity:@{@"accountId":@"account",@"userId":@"user"}context:ctx]);
 NSString*md=@"## Heading\n**Raw** `code`\n";CHECK([Invoke(core,@"chat.copyMarkdown",@{@"markdown":md},nil)[@"markdown"]isEqual:md]);CHECK(http->calls==0);
 NSDictionary*s=Invoke(core,@"compose.suggestions",@{},nil);CHECK([s[@"items"]count]==1);NSDictionary*choice=Invoke(core,@"compose.suggestions.select",@{@"catalogId":s[@"catalogId"],@"suggestionId":@"topic"},nil);CHECK([choice[@"prompt"]isEqual:@"**Unsent**"]&&[choice[@"sent"]isEqual:@NO]);CHECK(http->calls==1);Invoke(core,@"compose.suggestions.select",@{@"catalogId":CID,@"suggestionId":@"topic"},@"stale_context");
 NSDictionary*a=Invoke(core,@"compose.autocomplete.get",@{@"inputText":@"Complete"},nil);NSString*ref=a[@"items"][0][@"referenceId"];Invoke(core,@"compose.autocomplete.select",@{@"inputText":@"Edited",@"referenceId":ref},@"stale_context");CHECK([Invoke(core,@"compose.autocomplete.select",@{@"inputText":@"Complete",@"referenceId":ref},nil)[@"submitted"]isEqual:@NO]);Invoke(core,@"compose.autocomplete.select",@{@"inputText":@"Complete",@"referenceId":ref},@"stale_context");
 CHECK([Invoke(core,@"skills.list",@{@"scope":@"installed"},nil)[@"items"][0][@"safety"]isEqual:@"unknown"]);CHECK([Invoke(core,@"skills.get",@{@"skillId":@"skill_test"},nil)[@"id"]isEqual:@"skill_test"]);
 NSString*removeId=@"00000000-0000-4000-8000-000000000011",*installId=@"00000000-0000-4000-8000-000000000012",*unknownId=@"00000000-0000-4000-8000-000000000013";CHECK([Invoke(core,@"skills.remove",@{@"operationId":removeId,@"skillId":@"skill_test"},nil)[@"verified"]isEqual:@YES]);Invoke(core,@"skills.remove",@{@"operationId":removeId,@"skillId":@"skill_test"},@"duplicate_operation");http->unapproved=YES;Invoke(core,@"skills.install",@{@"operationId":installId,@"skillId":@"skill_test"},@"permission_denied");http->unapproved=NO;Invoke(core,@"skills.install",@{@"operationId":installId,@"skillId":@"skill_test"},nil);http->writeUnknown=YES;Invoke(core,@"skills.remove",@{@"operationId":unknownId,@"skillId":@"skill_test"},@"network_unavailable");http->writeUnknown=NO;CHECK([Invoke(core,@"skills.pending",@{@"skillId":@"skill_test"},nil)[@"operationId"]isEqual:unknownId]);Invoke(core,@"skills.install",@{@"operationId":@"00000000-0000-4000-8000-000000000014",@"skillId":@"skill_test"},@"conflict");CHECK([Invoke(core,@"skills.reconcile",@{@"operationId":unknownId},nil)[@"enabled"]isEqual:@NO]);CHECK(Invoke(core,@"skills.pending",@{@"skillId":@"skill_test"},nil)[@"operationId"]==NSNull.null);
 NSDictionary*prediction=Invoke(core,@"compose.workPrediction.get",@{@"conversationId":CID,@"expectedMessageId":MID,@"generationTrigger":@"catch_up"},nil);CHECK([Invoke(core,@"compose.workPrediction.select",@{@"responseId":prediction[@"responseId"]},nil)[@"text"]isEqual:prediction[@"suggestion"]]);Invoke(core,@"compose.workPrediction.select",@{@"responseId":prediction[@"responseId"]},@"stale_context");
 NSDictionary*shelf=Invoke(core,@"chat.followupShelf.get",@{@"conversationId":CID,@"messageId":MID},nil);NSArray*si=shelf[@"items"];CHECK(si.count==2);CHECK([si[0][@"label"]isEqual:@"Show an example"]&&[si[0][@"prompt"]isEqual:@"Show me an example of this."]&&[si[0][@"tier"]isEqual:@"t1"]&&[si[0][@"sourceId"]isEqual:@"src"]);CHECK([si[1][@"prompt"]isEqual:@"No prompt"]&&si[1][@"tier"]==NSNull.null&&si[1][@"sourceId"]==NSNull.null);
 Invoke(core,@"chat.followupShelf.get",@{@"conversationId":@"not-a-uuid",@"messageId":MID},@"invalid_request");CHECK(CGXFollowupShelfDecode(@{@"assistant_message_id":@"other",@"suggestions":@[]},MID)==nil);CHECK(CGXFollowupShelfDecode(@{@"suggestions":@{}},MID)==nil);CHECK([CGXFollowupShelfDecode(@{},MID)[@"items"]count]==0);CHECK([CGXFollowupShelfDecode(@{@"assistantMessageId":MID,@"suggestions":@[@{@"id":@"c",@"title":@"Camel",@"body":@"Camel case",@"sourceId":@"s"}]},MID)[@"items"][0][@"sourceId"]isEqual:@"s"]);
 CHECK([Invoke(core,@"codex.home",@{@"pageToken":NSNull.null},nil)[@"environments"]count]==1);CHECK([Invoke(core,@"codex.task.get",@{@"taskId":@"task_test"},nil)[@"id"]isEqual:@"task_test"]);CHECK([Invoke(core,@"codex.environment.get",@{@"environmentId":@"env_test"},nil)[@"label"]isEqual:@"Repo"]);
 Invoke(core,@"images.library",@{@"pageToken":NSNull.null},nil);CHECK([next->last[@"source"]isEqual:@"generated"]&&[next->last[@"category"]isEqual:@"images"]);NSDictionary*image=Invoke(core,@"images.library.open",@{@"libraryId":@"libfile_image"},nil);CHECK([provider imagePreviewDataForAsset:image[@"assetId"]].length>0);CHECK([provider imagePreviewDataForAsset:@"libfile_image"].length>0);NSUInteger imageReads=http->calls;CHECK([Invoke(core,@"images.library.open",@{@"libraryId":@"libfile_image"},nil)[@"assetId"]isEqual:image[@"assetId"]]);CHECK(http->calls==imageReads);Invoke(core,@"images.gallery.prepare",@{@"assetId":image[@"assetId"]},nil);Invoke(core,@"images.library.open",@{@"libraryId":@"libfile_unknown"},@"not_found");NSDictionary*vector=Invoke(core,@"images.library.open",@{@"libraryId":@"libfile_vector"},nil);NSData*svg=[provider imagePreviewDataForAsset:vector[@"assetId"]];CHECK(svg.length>0&&[[[[NSString alloc]initWithData:svg encoding:NSUTF8StringEncoding]autorelease]hasPrefix:@"<svg"]);
 next->incomplete=YES;NSUInteger before=http->calls;Invoke(core,@"audio.readAloud",@{@"conversationId":CID,@"messageId":MID},@"invalid_operation_state");CHECK(http->calls==before);next->incomplete=NO;NSDictionary*audio=Invoke(core,@"audio.readAloud",@{@"conversationId":CID,@"messageId":MID},nil);CHECK([audio[@"playback"][@"state"]isEqual:@"playing"]&&platform->starts==1);NSUInteger audioReads=http->calls;Invoke(core,@"audio.readAloud",@{@"conversationId":CID,@"messageId":MID},nil);CHECK(http->calls==audioReads&&platform->starts==2);Invoke(core,@"playback.pause",@{},nil);Invoke(core,@"playback.resume",@{},nil);Invoke(core,@"playback.rate",@{@"rate":@1.5},nil);Invoke(core,@"playback.stop",@{},nil);
 http->challenge=YES;before=http->calls;Invoke(core,@"compose.suggestions",@{},@"service_challenge");CHECK(http->calls==before+1);http->challenge=NO;http->malformed=YES;Invoke(core,@"compose.suggestions",@{},@"unknown_wire_shape");http->malformed=NO;
 http->hold=YES;__block BOOL cancelled=NO;[core perform:@"compose.suggestions"parameters:@{}event:nil completion:^(NSDictionary*r,NSError*error){(void)r;CHECK(error!=nil);cancelled=YES;}];[core setContextKey:@"different-owner"];CHECK(cancelled);[provider deactivate];CHECK(![provider imagePreviewDataForAsset:image[@"assetId"]]);if(http->pending)http->pending(@{@"status":@200,@"json":@{@"items":@[]}},nil);CHECK([core.diagnostics[@"activeCount"]unsignedIntegerValue]==0);
 CHECK(!CGXChatFeatureRequestAllowed([NSURLRequest requestWithURL:[NSURL URLWithString:@"https://evil.example/backend-api/wham/environments"]]));NSMutableURLRequest*bad=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://chatgpt.com/backend-api/hazelnuts/skill_test/status"]];bad.HTTPMethod=@"POST";CHECK(!CGXChatFeatureRequestAllowed(bad));
 for(NSUInteger mode=0;mode<8;mode++)NetworkCase(mode);
 printf("CHAT_FEATURE_EXTENSIONS_REPLAY_OK\n");}return 0;}
