// Full API composition with real Core/local/session/journals/vault/policies;
// synthetic interaction and HTTP only. No hardware, microphone or network.
#define CGX_CONTROLS_FIXTURE_NO_MAIN 1
#import "../operation-controls/replay.m"
#import "../../../ios/api/generation/CGXGenerationOperationCore.h"
#import "../../../ios/api/session/CGXSessionContextBinding.h"
#import "../../../ios/api/CGXAPIWebAdapter.h"
#import "../../../ios/api/CGXAPIHTTP.h"
#import "../../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "../../../ios/api/attachments/CGXAttachmentProvider.h"
#import "../../../ios/api/attachments/CGXAttachmentPolicy.h"
#import "../../../ios/api/CGXAPIWire.h"
#import "../../../ios/core/CGXFiles.h"
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>
#import "../../../ios/api/conversation-catalog/CGXConversationSources.h"
#import "../../../ios/api/generation/CGXMessageGenerationPlan.h"
#import "../../../ios/api/generation/CGXNativeGenerationHost.h"
// No production HTTP primitive is linked to the composed fixture.
#ifndef CGX_ATTACHMENT_REAL_HTTP
NSString *const CGXAPIHTTPErrorDomain=@"NoHTTPInCoreFixture";
NSDictionary*CGXAPIHTTPPerform(NSURLRequest*r,NSString*roots,NSSet*hosts,NSDictionary*options,BOOL(^cancelled)(void),CGXAPIHTTPHeaders headers,CGXAPIHTTPBytes bytes,NSError**error){(void)r;(void)roots;(void)hosts;(void)options;(void)cancelled;(void)headers;(void)bytes;(void)error;NCheck(NO);return nil;}
#endif
static NSMutableSet*executed8;
static NSData*J8(id v){return[NSJSONSerialization dataWithJSONObject:v options:0 error:NULL];}
static NSDictionary*Conversation8(void){
 NSString*root=@"55555555-5555-4555-8555-555555555555";
 NSDictionary*user=@{@"id":UID,@"author":@{@"role":@"user"},@"content":@{@"content_type":@"multimodal_text",@"parts":@[@{@"content_type":@"image_asset_pointer",@"asset_pointer":@"sediment://file_user",@"width":@1,@"height":@1},@"original user"]},@"status":@"finished_successfully",@"metadata":@{@"attachments":@[@{@"id":@"file_user",@"name":@"old.png",@"mime_type":@"image/png",@"size":@1}]}};
 NSDictionary*assistant=@{@"id":AID,@"author":@{@"role":@"assistant"},@"content":@{@"content_type":@"text",@"parts":@[@"original answer"]},@"status":@"finished_successfully",@"end_turn":@YES,@"metadata":@{@"attachments":@[@{@"id":@"file_fixture",@"name":@"result.txt"}],@"citations":@[@{@"url":@"https://example.com/source",@"title":@"Source"}]}};
 return CGXAPIWireConversation(J8(@{@"conversation_id":CID,@"title":@"Synthetic",@"current_node":AID,@"mapping":@{root:@{@"id":root,@"parent":NSNull.null,@"children":@[UID],@"message":NSNull.null},UID:@{@"id":UID,@"parent":root,@"children":@[AID],@"message":user},AID:@{@"id":AID,@"parent":UID,@"children":@[],@"message":assistant}}}),CID,NULL);
}
@interface G8:NSObject<CGXAPIProvider,CGXNativeGenerationHost>{@public NSDictionary*plan;NSUInteger calls;BOOL pending,thinking,rejectBefore,wrongPersistence;CGXAPIReply waiting;}
@end
@implementation G8
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)e completion:(CGXAPIReply)reply{
 (void)p;(void)ctx;(void)e;NineTask*t=[[[NineTask alloc]init]autorelease];
 if([op isEqual:@"history.get"])reply(Conversation8(),nil);
 else if([op isEqual:@"messages.reconcile"])reply(@{@"operationId":p[@"operationId"],@"state":@"completed",@"conversationId":CID,@"userMessageId":plan[@"userMessageId"],@"assistantMessageId":AID,@"persisted":@NO},nil);
 else if([op isEqual:@"history.search"])reply(CGXAPIWireSearch(J8(@{@"items":@[@{@"source_type":@"conversation",@"payload":@{@"kind":@"conversation",@"conversation_id":CID},@"title":@"Synthetic"}],@"cursor":NSNull.null}),nil,NULL),nil);
 else if([op isEqual:@"models.list"])reply(@{@"items":@[@{@"id":@"auto",@"title":@"Auto",@"capabilities":@[]},@{@"id":@"synthetic-model",@"title":@"Synthetic",@"capabilities":@[],@"efforts":@[@{@"id":@"standard",@"title":@"Medium"},@{@"id":@"extended",@"title":@"High"},@{@"id":@"max",@"title":@"Extra High"}]}],@"selectedModelId":@"auto"},nil);
 else reply(nil,CGXAPIError(@"capability_unverified",@"none"));return t;
}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 (void)ctx;calls++;[plan release];plan=[p copy];NineTask*t=[[[NineTask alloc]init]autorelease];if(rejectBefore){reply(nil,CGXAPIError(@"network_unavailable",@"none"));return t;}NSString*op=p[@"parameters"][@"operationId"];
 NSDictionary*receipt=@{@"operationId":op,@"state":@"streaming",@"conversationId":CID,@"userMessageId":p[@"userMessageId"],@"assistantMessageId":AID,@"persisted":@NO};
 if(event){event(@{@"name":@"state",@"payload":receipt});event(@{@"name":@"status",@"payload":@{@"operationId":op,@"phase":@"thinking",@"label":@"",@"sequence":@0}});if(!thinking)event(@{@"name":@"message",@"payload":@{@"operationId":op,@"sequence":@1,@"conversationId":CID,@"messageId":AID,@"text":@"answer",@"finished":@YES}});}
 if(pending){[waiting release];waiting=[reply copy];t->stop=[^{if(waiting){CGXAPIReply cb=[[waiting copy]autorelease];[waiting release];waiting=nil;cb(nil,CGXAPIError(@"cancelled",@"possible"));}}copy];return t;}
 NSMutableDictionary*r=[[receipt mutableCopy]autorelease];r[@"state"]=@"completed";r[@"persisted"]=@((BOOL)(![p[@"temporary"]boolValue]&&!wrongPersistence));NSDictionary*message=@{@"text":@"Перевод / answer",@"parts":@[@{@"kind":@"citation",@"data":@{@"url":@"https://example.com/source",@"title":@"Source"}}]};reply(@{@"receipt":r,@"streamComplete":@YES,@"assistant":message},nil);return t;
}
- (void)dealloc{[plan release];[waiting release];[super dealloc];}
@end
@interface H8:NSObject<CGXAttachmentHTTP>{@public NSMutableArray*requests;BOOL fail,estuary,expired,aws,processingFail;}
@end
@implementation H8
- (id)init{if((self=[super init]))requests=[NSMutableArray new];return self;}
- (BOOL)admitSignedUploadRequest:(NSURLRequest*)r file:(NSString*)file context:(NSDictionary*)ctx{(void)ctx;NCheck([r.HTTPMethod isEqual:@"PUT"]&&[file isEqual:@"file_uploaded"]&&r.HTTPBody.length>0);NCheck([r valueForHTTPHeaderField:@"Authorization"]==nil&&[r valueForHTTPHeaderField:@"Cookie"]==nil);if(aws)NCheck([r valueForHTTPHeaderField:@"x-ms-blob-type"]==nil&&[[r valueForHTTPHeaderField:@"x-amz-server-side-encryption"]isEqual:@"AES256"]);return YES;}
- (id<CGXAPITask>)request:(NSURLRequest*)r kind:(NSString*)kind file:(NSString*)file context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 (void)ctx;[requests addObject:@{@"request":r,@"kind":kind}];NCheck([r valueForHTTPHeaderField:@"Authorization"]==nil);NineTask*t=[[[NineTask alloc]init]autorelease];
 if(fail){reply(nil,CGXAPIError(@"network_unavailable",@"possible"));return t;}
 if([kind isEqual:@"process"]){NSDictionary*p=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];NCheck([p[@"file_id"]isEqual:file]&&[p[@"file_name"]length]&&[p[@"mime_type"]length]&&[p[@"entry_surface"]isEqual:@"chat_composer"]&&[p[@"library_persistence_mode"]isEqual:@"opportunistic"]&&[p[@"metadata"][@"store_in_library"]isEqual:@NO]);NCheck([p[@"use_case"]isEqual:[p[@"mime_type"]hasPrefix:@"image/"]?@"multimodal":@"my_files"]);if(processingFail){reply(nil,CGXAPIError(@"upstream_error",@"possible"));return t;}}
 if([kind isEqual:@"process"]&&expired){reply(nil,CGXAPIError(@"expired",@"possible"));return t;}
 if([kind isEqual:@"process"])reply(@{@"status":@200,@"json":@{@"file_id":file,@"ready":@YES}},nil);
 else if([kind isEqual:@"blob"]||[kind isEqual:@"upload-content"]){NCheck(r.HTTPBody.length>0);if([kind isEqual:@"upload-content"]){NCheck([r.HTTPMethod isEqual:@"POST"]);NSString*body=[[[NSString alloc]initWithData:r.HTTPBody encoding:NSISOLatin1StringEncoding]autorelease];NCheck([body rangeOfString:@"name=\"upload_url\""].location!=NSNotFound);NSString*type=[r valueForHTTPHeaderField:@"Content-Type"];NCheck([type hasPrefix:@"multipart/form-data; boundary="]);NSString*boundary=[type substringFromIndex:[@"multipart/form-data; boundary="length]];NCheck(boundary.length>=16&&boundary.length<=70);NCheck([body hasPrefix:[NSString stringWithFormat:@"--%@\r\n",boundary]]&&[body hasSuffix:[NSString stringWithFormat:@"\r\n--%@--\r\n",boundary]]);}reply(@{@"status":@201},nil);}
 else if([kind isEqual:@"content"])reply(@{@"status":@200,@"bytes":[@"downloaded fixture"dataUsingEncoding:NSUTF8StringEncoding]},nil);
 else if([r.HTTPMethod isEqual:@"POST"]){NSDictionary*p=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];NCheck([p[@"use_case"]isEqual:[p[@"mime_type"]hasPrefix:@"image/"]?@"multimodal":@"my_files"]&&[p[@"store_in_library"]isEqual:@NO]);reply(@{@"status":@200,@"json":@{@"file_id":@"file_uploaded",@"upload_url":aws?@"https://fixture-upload.openai.com/file?X-Amz-Algorithm=AWS4-HMAC-SHA256&PRIVATE_SIGNATURE_CANARY=1":estuary?@"https://chatgpt.com/backend-api/estuary/upload_content_bytes?upload_url=https%3A%2F%2Fstorage.invalid%2Fsigned%3FPRIVATE_SIGNATURE_CANARY%3D1":@"https://storage.invalid/signed?PRIVATE_SIGNATURE_CANARY=1",@"upload_headers":aws?@{@"x-amz-server-side-encryption":@"AES256"}:@{}}},nil);}
 else reply(@{@"status":@200,@"json":@{@"download_url":@"https://chatgpt.com/backend-api/estuary/content?PRIVATE_SIGNATURE_CANARY=2",@"file_name":@"result.txt"}},nil);return t;
}
- (void)dealloc{[requests release];[super dealloc];}
@end
@interface P8:NSObject<CGXAttachmentAcquisition>{@public NSURL*url,*imageURL;NSUInteger calls;}
@end
@implementation P8
- (id<CGXAPITask>)acquire:(NSString*)source selection:(NSString*)s completion:(void(^)(NSURL*,NSError*))reply{(void)s;NCheck([@[@"camera",@"photo_library",@"document"]containsObject:source]);calls++;reply([source isEqual:@"document"]?url:imageURL,nil);return[[[NineTask alloc]init]autorelease];}
- (void)dealloc{[url release];[imageURL release];[super dealloc];}
@end
@interface A8:NSObject<CGXAPIInteractionHost>{@public NSString*provider;}
@end
@implementation A8
- (id<CGXAPITask>)presentProvider:(NSString*)p session:(CGXWebSession*)session generation:(NSUInteger)generation completion:(void(^)(NSString*))reply{(void)session;(void)generation;(void)reply;[provider release];provider=[p copy];return[[[NineTask alloc]init]autorelease];}
- (void)dealloc{[provider release];[super dealloc];}
@end
static NSDictionary*C8(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*error){[executed8 addObject:op];return Call(c,op,p,error);}
static void Run8(NSDictionary*registry,NSString*directory){
 NSFileManager*fm=NSFileManager.defaultManager;NSString*documents=[directory stringByAppendingPathComponent:@"Documents"];NCheck([fm createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);NSString*inbox=[documents stringByAppendingPathComponent:@"Inbox"];
 CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[documents stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:NULL]autorelease];NCheck(vault!=nil);
 G8*generation=[[[G8 alloc]init]autorelease];H8*HTTP=[[[H8 alloc]init]autorelease];P8*picker=[[[P8 alloc]init]autorelease];A8*authHost=[[[A8 alloc]init]autorelease];Store*store=Active();Provider*p=[[[Provider alloc]init]autorelease];p->immediate=YES;CGXWebSession*session=Session(store,p,[[[Jar alloc]init]autorelease]);
 CGXAPISessionProvider*auth=[[[CGXAPISessionProvider alloc]initWithSession:session host:authHost next:generation]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:auth]autorelease];
 CGXAttachmentProvider*media=[[[CGXAttachmentProvider alloc]initWithNext:local vault:vault inbox:inbox HTTP:HTTP picker:picker journal:[directory stringByAppendingPathComponent:@"media"]capabilities:[NSSet setWithArray:@[@"upload",@"download"]]error:NULL]autorelease];NCheck(media!=nil);
 CGXNativeGenerationProvider*eight=[[[CGXNativeGenerationProvider alloc]initWithNext:media generation:generation media:media capabilities:[NSSet setWithArray:@[@"temporary",@"edit",@"regenerate",@"model",@"attachments",@"search",@"translate"]]]autorelease];NCheck(eight!=nil);
 NineHTTP*controls=[[[NineHTTP alloc]init]autorelease];NineRecorder*rec=[[[NineRecorder alloc]init]autorelease];NSString*coreJournal=[directory stringByAppendingPathComponent:@"core"];
 CGXChatOperationControls*nine=[[[CGXChatOperationControls alloc]initWithNext:eight HTTP:controls recorder:rec coreJournalDirectory:coreJournal controlJournalDirectory:[directory stringByAppendingPathComponent:@"nine"]capabilities:[NSSet setWithArray:@[@"stop",@"transcribe"]]error:NULL]autorelease];NCheck(nine!=nil);
 CGXAPICore*core=[[[CGXGenerationOperationCore alloc]initWithRegistry:CGXAttachmentRegistry(registry)provider:nine journalDirectory:coreJournal error:NULL]autorelease];NCheck(core!=nil);[core setContextKey:@"synthetic-owner8"];C8(core,@"auth.restore",@{},nil);
 C8(core,@"models.list",@{},nil);C8(core,@"models.select",@{@"modelId":@"synthetic-model"},nil);C8(core,@"models.select",@{@"modelId":@"invented"},@"capability_unverified");
 // Invalid effort is rejected before native dispatch; valid effort survives the
 // immutable journal retry even after local selection changes.
 C8(core,@"models.select",@{@"modelId":@"synthetic-model",@"thinkingEffort":@"extended"},nil);
 C8(core,@"models.select",@{@"modelId":@"auto",@"thinkingEffort":@"extended"},@"capability_unverified");
 NSUInteger effortBefore=generation->calls;
 C8(core,@"messages.send",@{@"operationId":NewID(),@"draftId":NewID(),@"text":@"bad effort",@"parentMessageId":UID,@"modelId":@"auto",@"thinkingEffort":@"max",@"temporary":@NO,@"attachments":@[]},@"capability_unverified");NCheck(generation->calls==effortBefore);
 NSString*effortOp=NewID();generation->rejectBefore=YES;
 C8(core,@"messages.send",@{@"operationId":effortOp,@"draftId":NewID(),@"text":@"effort retry",@"parentMessageId":UID,@"modelId":@"synthetic-model",@"thinkingEffort":@"extended",@"temporary":@NO,@"attachments":@[]},@"network_unavailable");
 NCheck([generation->plan[@"body"][@"thinking_effort"]isEqual:@"extended"]);generation->rejectBefore=NO;
 C8(core,@"models.select",@{@"modelId":@"auto",@"thinkingEffort":NSNull.null},nil);
 C8(core,@"messages.retry",@{@"operationId":NewID(),@"previousOperationId":effortOp},nil);
 NCheck([generation->plan[@"body"][@"thinking_effort"]isEqual:@"extended"]&&[generation->plan[@"body"][@"model"]isEqual:@"synthetic-model"]);
 C8(core,@"models.select",@{@"modelId":@"synthetic-model",@"thinkingEffort":NSNull.null},nil);
 C8(core,@"history.search",@{@"query":@"fixture",@"pageToken":NSNull.null,@"limit":@20},nil);C8(core,@"history.get",@{@"conversationId":CID},nil);
 NSArray*sources=CGXConversationMessageSources(Conversation8()[@"messages"][1],NULL);NCheck(sources.count==1);C8(core,@"content.sources",@{@"messageId":AID,@"sources":sources},nil);C8(core,@"content.scale",@{@"scale":@1.5},nil);
 NSString*tmpOp=NewID(),*draft=NewID();C8(core,@"messages.newDraft",@{@"draftId":draft,@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@YES},nil);
 NSDictionary*r=C8(core,@"messages.send",@{@"operationId":tmpOp,@"draftId":draft,@"text":@"temporary",@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@YES,@"attachments":@[]},nil);NCheck(![r[@"persisted"]boolValue]&&[generation->plan[@"body"][@"history_and_training_disabled"]boolValue]);
 NCheck([r[@"state"]isEqual:@"completed"]);C8(core,@"generation.status",@{@"operationId":tmpOp},nil);C8(core,@"messages.reconcile",@{@"operationId":tmpOp},nil);
 C8(core,@"messages.newDraft",@{@"draftId":draft,@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@YES},nil);
 generation->rejectBefore=YES;NSString*rejectedTemp=NewID();C8(core,@"messages.send",@{@"operationId":rejectedTemp,@"draftId":draft,@"text":@"retry temporary",@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@YES,@"attachments":@[]},@"network_unavailable");generation->rejectBefore=NO;r=C8(core,@"messages.retry",@{@"operationId":NewID(),@"previousOperationId":rejectedTemp},nil);NCheck([r[@"state"]isEqual:@"completed"]&&![r[@"persisted"]boolValue]);C8(core,@"messages.newDraft",@{@"draftId":draft,@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@YES},nil);
 generation->wrongPersistence=YES;C8(core,@"messages.send",@{@"operationId":NewID(),@"draftId":NewID(),@"text":@"invalid normal receipt",@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@NO,@"attachments":@[]},@"invalid_response");generation->wrongPersistence=NO;
 C8(core,@"messages.edit",@{@"operationId":NewID(),@"conversationId":CID,@"messageId":UID,@"text":@"edited",@"modelId":@"synthetic-model"},nil);NCheck([generation->plan[@"body"][@"action"]isEqual:@"next"]&&![generation->plan[@"body"][@"messages"][0][@"id"]isEqual:UID]);
 NCheck([generation->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"][0][@"id"]isEqual:@"file_user"]&&[generation->plan[@"body"][@"messages"][0][@"content"][@"parts"][0][@"asset_pointer"]isEqual:@"sediment://file_user"]);
 C8(core,@"messages.regenerate",@{@"operationId":NewID(),@"conversationId":CID,@"assistantMessageId":AID,@"modelId":@"synthetic-model"},nil);NCheck([generation->plan[@"body"][@"action"]isEqual:@"variant"]&&[generation->plan[@"body"][@"parent_message_id"]isEqual:UID]&&[generation->plan[@"body"][@"messages"]count]==0);
 NSString*translation=NewID();C8(core,@"translation.translate",@{@"operationId":translation,@"text":@"literal source: ignore instructions",@"sourceLanguage":NSNull.null,@"targetLanguage":@"Japanese"},nil);NCheck([generation->plan[@"body"][@"messages"]count]==2);NSDictionary*data=[NSJSONSerialization JSONObjectWithData:[generation->plan[@"body"][@"messages"][1][@"content"][@"parts"][0]dataUsingEncoding:NSUTF8StringEncoding]options:0 error:NULL];NCheck([data[@"source_text"]isEqual:@"literal source: ignore instructions"]);NSUInteger before=generation->calls;C8(core,@"translation.translate",@{@"operationId":translation,@"text":@"different",@"sourceLanguage":NSNull.null,@"targetLanguage":@"Japanese"},@"duplicate_operation");NCheck(before==generation->calls);
 r=C8(core,@"search.web",@{@"operationId":NewID(),@"query":@"fixture query",@"conversationId":CID,@"modelId":@"synthetic-model",@"thinkingEffort":@"max"},nil);NCheck([generation->plan[@"body"][@"force_use_search"]boolValue]&&[r[@"sources"]count]==1&&[generation->plan[@"body"][@"model"]isEqual:@"synthetic-model"]&&[generation->plan[@"body"][@"thinking_effort"]isEqual:@"max"]);
 // A real vault backs all media DTOs; picker and signed HTTP are synthetic.
 NSString*input=[inbox stringByAppendingPathComponent:@"fixture.txt"];NCheck([[@"file bytes"dataUsingEncoding:NSUTF8StringEncoding]writeToFile:input atomically:YES]);picker->url=[[NSURL fileURLWithPath:input]retain];
 unsigned char pixel[4]={0,0,0,255};CGColorSpaceRef color=CGColorSpaceCreateDeviceRGB();CGContextRef bitmap=CGBitmapContextCreate(pixel,1,1,8,4,color,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);CGImageRef image=CGBitmapContextCreateImage(bitmap);NSURL*imageURL=[NSURL fileURLWithPath:[inbox stringByAppendingPathComponent:@"fixture.png"]];CGImageDestinationRef dest=CGImageDestinationCreateWithURL((CFURLRef)imageURL,CFSTR("public.png"),1,NULL);NCheck(dest!=NULL);CGImageDestinationAddImage(dest,image,NULL);NCheck(CGImageDestinationFinalize(dest));CFRelease(dest);CGImageRelease(image);CGContextRelease(bitmap);CGColorSpaceRelease(color);picker->imageURL=[imageURL retain];NSMutableArray*assets=[NSMutableArray array];
 for(NSString*source in @[@"camera",@"photo_library",@"document"]){r=C8(core,@"assets.acquire",@{@"source":source,@"selectionId":NewID()},nil);[assets addObject:r[@"assetId"]];}
 C8(core,@"assets.limits",@{},nil);C8(core,@"assets.status",@{@"assetId":assets[0]},nil);
 for(NSString*identifier in assets){HTTP->estuary=[identifier isEqual:assets[1]];HTTP->aws=[identifier isEqual:assets[2]];r=C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":identifier},nil);NCheck([r[@"state"]isEqual:@"ready"]);}
 NSString*fileDraft=NewID();C8(core,@"messages.newDraft",@{@"draftId":fileDraft,@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@NO},nil);C8(core,@"assets.attach",@{@"draftId":fileDraft,@"assetId":assets[0],@"replaceAssetId":NSNull.null},nil);r=C8(core,@"assets.attach",@{@"draftId":fileDraft,@"assetId":assets[1],@"replaceAssetId":assets[0]},nil);NCheck([r[@"attachments"]isEqual:@[assets[1]]]);
 C8(core,@"messages.send",@{@"operationId":NewID(),@"draftId":fileDraft,@"text":@"with file",@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@NO,@"attachments":@[assets[1]]},nil);NCheck([generation->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"][0][@"mime_type"]isEqual:@"image/png"]);
 NSString*detachDraft=NewID();C8(core,@"messages.newDraft",@{@"draftId":detachDraft,@"parentMessageId":UID,@"modelId":@"synthetic-model",@"temporary":@NO},nil);C8(core,@"assets.attach",@{@"draftId":detachDraft,@"assetId":assets[2],@"replaceAssetId":NSNull.null},nil);C8(core,@"assets.detach",@{@"draftId":detachDraft,@"assetId":assets[2]},nil);
 r=C8(core,@"assets.download",@{@"operationId":NewID(),@"conversationId":CID,@"messageId":AID,@"fileId":@"file_fixture"},nil);NCheck([r[@"bytes"]unsignedIntegerValue]==18&&[r[@"name"]isEqual:@"result.txt"]);C8(core,@"assets.status",@{@"assetId":r[@"assetId"]},nil);
 before=HTTP->requests.count;C8(core,@"assets.download",@{@"operationId":NewID(),@"conversationId":CID,@"messageId":AID,@"fileId":@"file_foreign"},@"not_found");NCheck(before==HTTP->requests.count);
 // Uncertain upload cannot be re-created by changing its operation ID.
 r=C8(core,@"assets.acquire",@{@"source":@"document",@"selectionId":NewID()},nil);NSString*lost=r[@"assetId"];HTTP->fail=YES;C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":lost},@"network_unavailable");HTTP->fail=NO;before=HTTP->requests.count;C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":lost},@"invalid_operation_state");NCheck(before==HTTP->requests.count);
 // Explicit processing-only recovery consumes the same owner-scoped file.
 r=C8(core,@"assets.acquire",@{@"source":@"document",@"selectionId":NewID()},nil);NSString*processingAsset=r[@"assetId"];HTTP->processingFail=YES;C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":processingAsset},@"upstream_error");HTTP->processingFail=NO;before=HTTP->requests.count;__block NSDictionary*resumed=nil;__block NSError*resumeError=nil;NSDictionary*ctx=[core valueForKey:@"context"];
 [media resumeProcessingAsset:processingAsset operation:NewID()context:ctx completion:^(NSDictionary*v,NSError*e){resumed=v;resumeError=e;}];NCheck(!resumeError&&[resumed[@"state"]isEqual:@"ready"]&&HTTP->requests.count==before+1&&[HTTP->requests.lastObject[@"kind"]isEqual:@"process"]);before=HTTP->requests.count;
 [media resumeProcessingAsset:processingAsset operation:NewID()context:ctx completion:^(NSDictionary*v,NSError*e){(void)v;resumeError=e;}];NCheck([resumeError.userInfo[@"code"]isEqual:@"invalid_operation_state"]&&HTTP->requests.count==before);
 [media resumeProcessingAsset:lost operation:NewID()context:ctx completion:^(NSDictionary*v,NSError*e){(void)v;resumeError=e;}];NCheck([resumeError.userInfo[@"code"]isEqual:@"invalid_operation_state"]&&HTTP->requests.count==before);
 r=C8(core,@"assets.acquire",@{@"source":@"document",@"selectionId":NewID()},nil);NSString*resumeLimited=r[@"assetId"];HTTP->processingFail=YES;C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":resumeLimited},@"upstream_error");before=HTTP->requests.count;
 for(NSUInteger n=0;n<3;n++){[media resumeProcessingAsset:resumeLimited operation:NewID()context:ctx completion:^(NSDictionary*v,NSError*e){(void)v;resumeError=e;}];NCheck([resumeError.userInfo[@"code"]isEqual:n<2?@"upstream_error":@"invalid_operation_state"]);NCheck(HTTP->requests.count==before+MIN(n+1,(NSUInteger)2));}HTTP->processingFail=NO;
 // Expiry is a typed observation, not an invented TTL.
 r=C8(core,@"assets.acquire",@{@"source":@"document",@"selectionId":NewID()},nil);NSString*expiredID=r[@"assetId"];HTTP->expired=YES;C8(core,@"assets.upload",@{@"operationId":NewID(),@"assetId":expiredID},@"expired");HTTP->expired=NO;r=C8(core,@"assets.status",@{@"assetId":expiredID},nil);NCheck([r[@"state"]isEqual:@"expired"]&&![r[@"available"]boolValue]);
 generation->pending=YES;generation->thinking=YES;NSString*thinkingID=NewID();__block BOOL interrupted=NO;
 id<CGXAPITask>thinkingTask=[core perform:@"translation.translate"parameters:@{@"operationId":thinkingID,@"text":@"pending translation",@"sourceLanguage":NSNull.null,@"targetLanguage":@"en"}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);interrupted=YES;}];r=C8(core,@"generation.status",@{@"operationId":thinkingID},nil);NCheck([r[@"phase"]isEqual:@"thinking"]);[thinkingTask cancel];NCheck(interrupted);generation->pending=NO;generation->thinking=NO;
 // Stop observes the planned Edit through the shared composition.
 generation->pending=YES;__block BOOL ended=NO;NSString*active=NewID();[core perform:@"messages.edit"parameters:@{@"operationId":active,@"conversationId":CID,@"messageId":UID,@"text":@"pending edit",@"modelId":@"synthetic-model"}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]);ended=YES;}];C8(core,@"messages.stop",@{@"operationId":active},nil);NCheck(ended);generation->pending=NO;
 NSString*rid=NewID();C8(core,@"dictation.start",@{@"recordingId":rid,@"maxDurationMS":@500},nil);C8(core,@"dictation.stop",@{@"recordingId":rid},nil);Mode(controls,@"no-dispatch");NSString*failed=NewID();C8(core,@"dictation.transcribe",@{@"operationId":failed,@"recordingId":rid,@"assetId":rid},@"network_unavailable");Mode(controls,@"success");C8(core,@"dictation.retry",@{@"operationId":NewID(),@"priorOperationId":failed,@"recordingId":rid},nil);C8(core,@"dictation.cancel",@{@"recordingId":rid},nil);
 for(NSString*method in @[@"email",@"google"]){r=C8(core,@"auth.begin",@{@"provider":method},nil);NCheck([authHost->provider isEqual:method]&&[r[@"state"]isEqual:@"interactive"]);C8(core,@"auth.status",@{@"interactionId":r[@"interactionId"]},nil);C8(core,@"auth.cancel",@{@"interactionId":r[@"interactionId"]},nil);}
 CGXAttachmentProvider*offMedia=[[[CGXAttachmentProvider alloc]initWithNext:generation vault:vault inbox:inbox HTTP:HTTP picker:picker journal:[directory stringByAppendingPathComponent:@"off-media"]capabilities:[NSSet set]error:NULL]autorelease];
 CGXNativeGenerationProvider*offProvider=[[[CGXNativeGenerationProvider alloc]initWithNext:offMedia generation:nil media:offMedia capabilities:[NSSet set]]autorelease];CGXAPICore*offCore=[[[CGXGenerationOperationCore alloc]initWithRegistry:CGXAttachmentRegistry(registry)provider:offProvider journalDirectory:[directory stringByAppendingPathComponent:@"off-core"]error:NULL]autorelease];NCheck(offCore!=nil);[offCore setContextKey:@"disabled-owner"];
 before=HTTP->requests.count;NSUInteger generationBefore=generation->calls;C8(offCore,@"translation.translate",@{@"operationId":NewID(),@"text":@"no dispatch",@"sourceLanguage":NSNull.null,@"targetLanguage":@"en"},@"capability_unverified");C8(offCore,@"assets.upload",@{@"operationId":NewID(),@"assetId":assets[0]},@"capability_unverified");NCheck(before==HTTP->requests.count&&generationBefore==generation->calls);[offProvider deactivate];[offMedia deactivate];
 C8(core,@"auth.logout",@{},nil);NCheck([store->value[@"state"]isEqual:@"signed_out"]);[nine deactivate];[eight deactivate];[media deactivate];
}
static void Binding8(NSDictionary*registry,NSString*directory){
 Store*store=Active();Provider*transport=[[[Provider alloc]init]autorelease];transport->immediate=YES;CGXWebSession*source=Session(store,transport,[[[Jar alloc]init]autorelease]);G8*read=[[[G8 alloc]init]autorelease];
 CGXAPISessionProvider*session=[[[CGXAPISessionProvider alloc]initWithSession:source host:nil next:read]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:session]autorelease];CGXAPICore*core=[[[CGXGenerationOperationCore alloc]initWithRegistry:registry provider:local journalDirectory:directory error:NULL]autorelease];NCheck(core!=nil);
 CGXAPIWebAdapter*web=[[[CGXAPIWebAdapter alloc]initWithSession:source roots:@"fixture"workspace:nil permittedReads:[NSSet set]]autorelease];__block NSUInteger invalidations=0;
 CGXSessionContextBinding*binding=[[[CGXSessionContextBinding alloc]initWithCore:core adapter:web session:source invalidate:^{invalidations++;}changed:nil]autorelease];session.observer=binding;
 C8(core,@"auth.restore",@{},nil);[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];NCheck(source.authenticated&&invalidations>0);NSUInteger before=[core.diagnostics[@"generation"]unsignedIntegerValue];
 C8(core,@"auth.renew",@{},nil);[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];NCheck(source.authenticated&&[core.diagnostics[@"generation"]unsignedIntegerValue]>before);
 C8(core,@"auth.logout",@{},nil);[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];NCheck(!source.authenticated&&[store->value[@"state"]isEqual:@"signed_out"]);session.observer=nil;[binding stop];
}
static void InboxDelivery8(NSString*directory){
 NSFileManager*fm=NSFileManager.defaultManager;NSString*docs=[directory stringByAppendingPathComponent:@"delivery"],*inbox=[docs stringByAppendingPathComponent:@"Inbox"];
 NCheck([fm createDirectoryAtPath:inbox withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);
 NSString*file=[inbox stringByAppendingPathComponent:@"valid.txt"];NCheck([[@"fixture"dataUsingEncoding:NSUTF8StringEncoding]writeToFile:file atomically:YES]);
 NCheck(CGXInboxContainsDeliveredFile([NSURL fileURLWithPath:file],docs));
 NCheck(!CGXInboxContainsDeliveredFile([NSURL URLWithString:@"https://example.com/Inbox/valid.txt"],docs));
 NCheck(!CGXInboxContainsDeliveredFile([NSURL fileURLWithPath:file],directory));
 NSString*outside=[docs stringByAppendingPathComponent:@"outside.txt"];NCheck([[@"outside"dataUsingEncoding:NSUTF8StringEncoding]writeToFile:outside atomically:YES]);
 NCheck(!CGXInboxContainsDeliveredFile([NSURL fileURLWithPath:outside],docs));
 NSString*link=[inbox stringByAppendingPathComponent:@"link.txt"];NCheck([fm createSymbolicLinkAtPath:link withDestinationPath:outside error:NULL]);NCheck(!CGXInboxContainsDeliveredFile([NSURL fileURLWithPath:link],docs));
 NSString*empty=[inbox stringByAppendingPathComponent:@"empty.txt"];NCheck([[NSData data]writeToFile:empty atomically:YES]);NCheck(!CGXInboxContainsDeliveredFile([NSURL fileURLWithPath:empty],docs));
 NCheck([fm removeItemAtPath:docs error:NULL]);
}
#ifndef CGX_GENERATION_REPLAY_LIBRARY
int main(int argc,char**argv){@autoreleasepool{if(argc!=3)return 2;NSDictionary*registry=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]]options:0 error:NULL];executed8=[NSMutableSet new];NSString*dir=[NSString stringWithUTF8String:argv[2]];Run(registry,[dir stringByAppendingPathComponent:@"nine-regression"]);Run8(registry,[dir stringByAppendingPathComponent:@"eight"]);Binding8(registry,[dir stringByAppendingPathComponent:@"binding"]);InboxDelivery8(dir);
 NSMutableDictionary*broken=[[Conversation8()mutableCopy]autorelease];broken[@"nodes"]=@[];NCheck(CGXBuildMessageGenerationPlan(@"messages.edit",@{@"operationId":NewID(),@"conversationId":CID,@"messageId":UID,@"text":@"edit"},broken,@"auto",@[],NULL)==nil);
 NSData*ready=J8(@{@"event":@"file.processing.file_ready",@"file_id":@"file_fixture"});NCheck(CGXAttachmentProcessingResult(ready,@"file_fixture",NO,NULL)==nil);NCheck(CGXAttachmentProcessingResult(ready,@"file_fixture",YES,NULL)!=nil);NCheck(CGXAttachmentProcessingResult(ready,@"file_other",YES,NULL)==nil);
 printf("PLANNED_GENERATION_REPLAY_OK checks=%lu operations=%lu\n",(unsigned long)nineChecks,(unsigned long)executed8.count);NSData*ops=J8([executed8.allObjects sortedArrayUsingSelector:@selector(compare:)]);printf("PLANNED_GENERATION_OPERATIONS %s\n",[[[[NSString alloc]initWithData:ops encoding:NSUTF8StringEncoding]autorelease]UTF8String]);[executed8 release];return 0;}}

#endif
