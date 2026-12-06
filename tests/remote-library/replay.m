#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../../ios/api/library/CGXRemoteLibraryProvider.h"
#import "../../ios/api/library/CGXRemoteLibraryPolicy.h"
#import "../../ios/api/personalization/CGXPersonalizationCore.h"
#import "../../ios/api/personalization/CGXPersonalizationPolicy.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "../../ios/api/generation/CGXChatOperationControls.h"
#import "../../ios/api/CGXAPILocalProvider.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/api/CGXAPIHTTP.h"
#import "../../ios/api/generation/CGXNativeGenerationHost.h"
static NSUInteger checks;
#define Check(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"Remote library fixture line %d\n",__LINE__);exit(1);}}while(0)
#ifndef CGX_REMOTE_LIBRARY_REAL_HTTP
NSString*const CGXAPIHTTPErrorDomain=@"OfflineLibraryFixture";
NSDictionary*CGXAPIHTTPPerform(NSURLRequest*r,NSString*roots,NSSet*hosts,NSDictionary*options,BOOL(^cancelled)(void),CGXAPIHTTPHeaders headers,CGXAPIHTTPBytes bytes,NSError**error){(void)r;(void)roots;(void)hosts;(void)options;(void)cancelled;(void)headers;(void)bytes;(void)error;Check(NO);return nil;}
#endif
static NSString*const CID=@"11111111-1111-4111-8111-111111111111";
static NSString*ID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}
@interface CT:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation CT
- (void)cancel{cancelled=YES;}
@end
@interface CG:NSObject<CGXAPIProvider,CGXNativeGenerationHost>{@public NSDictionary*plan;NSUInteger calls;BOOL rejectBefore;}
@end
@implementation CG
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)p;(void)ctx;(void)event;if([op isEqual:@"models.list"])reply(@{@"items":@[@{@"id":@"auto",@"title":@"Auto",@"capabilities":@[]}],@"selectedModelId":@"auto"},nil);else reply(nil,CGXAPIError(@"capability_unverified",@"none"));return[[[CT alloc]init]autorelease];}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 (void)ctx;(void)event;calls++;[plan release];plan=[p copy];if(rejectBefore){reply(nil,CGXAPIError(@"network_unavailable",@"none"));return[[[CT alloc]init]autorelease];}NSDictionary*r=@{@"operationId":p[@"parameters"][@"operationId"],@"state":@"completed",@"conversationId":CID,@"userMessageId":p[@"userMessageId"],@"assistantMessageId":@"22222222-2222-4222-8222-222222222222",@"persisted":@YES};reply(@{@"receipt":r,@"streamComplete":@YES,@"assistant":@{@"text":@"Synthetic",@"parts":@[]}},nil);return[[[CT alloc]init]autorelease];
}
- (void)dealloc{[plan release];[super dealloc];}
@end
static NSDictionary*Raw(NSString*identifier,NSString*file){return@{@"id":identifier,@"file_id":file,@"file_name":@"Отчёт.pdf",@"mime_type":@"application/pdf",@"file_size_bytes":@1234,@"state":@"ready",@"access_kind":@"owned",@"provider":@"native",@"library_artifact_type":NSNull.null,@"download_url":@"https://untrusted.invalid/?PRIVATE_CANARY"};}
@interface CH:NSObject<CGXSessionRequestTransport>{@public NSMutableDictionary*files;NSMutableArray*requests;BOOL hold,cycle,malformed,notFound,detailMissing;NSString*replyError;CGXAPIReply pending;NSDictionary*pendingResult;CT*task;NSString*pageCursor;}
- (void)resolve;
@end
@implementation CH
- (id)init{if((self=[super init])){files=[NSMutableDictionary new];files[@"libfile_a"]=Raw(@"libfile_a",@"file_fixture_a");files[@"libfile_b"]=Raw(@"libfile_b",@"file_fixture_b");files[@"libfile_fde1_fixture"]=Raw(@"libfile_fde1_fixture",@"file_encrypted");requests=[NSMutableArray new];}return self;}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 (void)ctx;Check(CGXAllowsRemoteLibraryRequest(r));Check(![r valueForHTTPHeaderField:@"Authorization"]);[requests addObject:r];[task release];task=[CT new];if(replyError){reply(nil,CGXAPIError(replyError,@"possible"));return task;}NSDictionary*value=nil;
 if([r.HTTPMethod isEqual:@"POST"]){NSDictionary*b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];Check([b[@"state"]isEqual:@"ready"]);BOOL next=b[@"cursor"]!=NSNull.null;value=@{@"items":@[files[next?@"libfile_b":@"libfile_a"]],@"cursor":(next&&!cycle)?(id)NSNull.null:(pageCursor?:@"PRIVATE_CURSOR=1&utf=雪")};}
 else if([r.URL.path hasPrefix:@"/backend-api/conversations/"])value=@{@"items":@[files[@"libfile_b"]],@"cursor":NSNull.null};
 else{NSString*identifier=[r.URL.path.lastPathComponent isEqual:@"node"]?r.URL.path.stringByDeletingLastPathComponent.lastPathComponent:r.URL.path.lastPathComponent;value=files[identifier];if([r.URL.path.lastPathComponent isEqual:@"node"]&&value){NSMutableDictionary*v=[[value mutableCopy]autorelease];v[@"kind"]=@"file";v[@"name"]=v[@"file_name"];value=v;}}
 if(malformed)value=@{@"items":@[@{@"id":@"bad"}],@"cursor":NSNull.null};NSInteger status=(!value||notFound||(detailMissing&&![r.URL.path hasSuffix:@"/node"]))?404:200;
 NSDictionary*v=@{@"status":@(status),@"json":value?:@{}};if(hold){[pending release];pending=[reply copy];[pendingResult release];pendingResult=[v retain];}else reply(v,nil);return task;
}
- (void)resolve{CGXAPIReply cb=[[pending copy]autorelease];NSDictionary*v=[[pendingResult retain]autorelease];[pending release];pending=nil;[pendingResult release];pendingResult=nil;if(cb){cb(v,nil);cb(v,nil);}}
- (void)dealloc{[files release];[requests release];[pending release];[pendingResult release];[task release];[pageCursor release];[super dealloc];}
@end
static NSDictionary*Invoke(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*code){__block NSUInteger n=0;__block NSDictionary*answer=nil;[c perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){n++;if(code)Check([e.userInfo[@"code"]isEqual:code]);else Check(!e);answer=[r retain];}];Check(n==1);return[answer autorelease];}
static NSDictionary*Draft(CGXAPICore*c){return Invoke(c,@"messages.newDraft",@{@"draftId":ID(),@"modelId":@"web-current",@"parentMessageId":ID(),@"temporary":@NO},nil);}
static NSDictionary*Attach(CGXAPICore*c,NSString*file,NSDictionary*d){return Invoke(c,@"library.attach",@{@"libraryId":file,@"draftId":d[@"draftId"],@"replaceAssetId":NSNull.null},nil);}
static NSDictionary*Send(NSDictionary*d){return@{@"operationId":ID(),@"draftId":d[@"draftId"],@"modelId":@"web-current",@"parentMessageId":d[@"parentMessageId"],@"temporary":@NO,@"text":@"Read the selected document",@"attachments":d[@"attachments"]};}
int main(int argc,char**argv){@autoreleasepool{
 Check(argc==6);NSMutableArray*registries=[NSMutableArray array];for(int i=1;i<=4;i++)[registries addObject:[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[i])]options:0 error:NULL]];NSString*root=@(argv[5]);NSError*error=nil;
 NSDictionary*registry=CGXRemoteLibraryRegistry(CGXPersonalizationRegistry(CGXConversationCatalogRegistry(registries[0],registries[1],&error),registries[2],&error),registries[3],&error);Check(registry&&!error);
 NSString*documents=[root stringByAppendingPathComponent:@"Documents"];Check([NSFileManager.defaultManager createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);NSString*inbox=[documents stringByAppendingPathComponent:@"Inbox"];
 CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[documents stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:&error]autorelease];Check(vault&&!error);
 CG*gen=[[[CG alloc]init]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:gen]autorelease];CGXAttachmentProvider*media=[[[CGXAttachmentProvider alloc]initWithNext:local vault:vault inbox:inbox HTTP:nil picker:nil journal:[root stringByAppendingPathComponent:@"media"]capabilities:[NSSet set]error:&error]autorelease];Check(media&&!error);
 CGXNativeGenerationProvider*eight=[[[CGXNativeGenerationProvider alloc]initWithNext:media generation:gen media:media capabilities:[NSSet setWithObject:@"attachments"]]autorelease];CH*http=[[[CH alloc]init]autorelease];NSMutableSet*caps=[NSMutableSet set];for(NSDictionary*o in registries[3][@"operations"])[caps addObject:o[@"id"]];__block NSTimeInterval now=100;
 CGXChatOperationControls*nine=[[[CGXChatOperationControls alloc]initWithNext:eight HTTP:nil recorder:nil coreJournalDirectory:[root stringByAppendingPathComponent:@"core"]controlJournalDirectory:[root stringByAppendingPathComponent:@"controls"]capabilities:[NSSet set]error:&error]autorelease];Check(nine&&!error);
 CGXRemoteLibraryProvider*library=[[[CGXRemoteLibraryProvider alloc]initWithNext:nine HTTP:http media:media extension:registries[3]capabilities:caps clock:^NSTimeInterval{return now;}error:&error]autorelease];Check(library&&!error);
 CGXPersonalizationCore*core=[[[CGXPersonalizationCore alloc]initWithRegistry:registry provider:library journalDirectory:[root stringByAppendingPathComponent:@"core"]error:&error]autorelease];Check(core&&!error);NSString*owner=@"owner/workspace";[core setContextKey:owner];Invoke(core,@"models.list",@{},nil);
 NSDictionary*page=Invoke(core,@"library.list",@{@"pageToken":NSNull.null,@"limit":@1},nil);NSString*token=page[@"nextPageToken"];Check([token isKindOfClass:NSString.class]&&[token rangeOfString:@"PRIVATE_CURSOR"].location==NSNotFound);Check([page[@"items"][0][@"canAttach"]isEqual:@YES]);
 Check([[page description]rangeOfString:@"PRIVATE_CANARY"].location==NSNotFound);
 page=Invoke(core,@"library.list",@{@"pageToken":token,@"limit":@1},nil);Check(page[@"nextPageToken"]==NSNull.null);Check([page[@"items"][0][@"id"]isEqual:@"libfile_b"]);
 NSUInteger requests=http->requests.count;Invoke(core,@"library.search",@{@"pageToken":token,@"limit":@1,@"query":@"report"},@"invalid_request");Invoke(core,@"library.list",@{@"pageToken":token,@"limit":@2},@"invalid_request");Check(http->requests.count==requests);
 Invoke(core,@"library.search",@{@"pageToken":NSNull.null,@"limit":@1,@"query":@"отчёт 🐾"},nil);NSDictionary*body=[NSJSONSerialization JSONObjectWithData:((NSURLRequest*)http->requests.lastObject).HTTPBody options:0 error:NULL];Check([body[@"q"]isEqual:@"отчёт 🐾"]);
 page=Invoke(core,@"library.conversationFiles",@{@"conversationId":CID,@"pageToken":NSNull.null,@"limit":@1},nil);Check([page[@"items"]count]==1);Check([((NSURLRequest*)http->requests.lastObject).URL.path isEqual:[NSString stringWithFormat:@"/backend-api/conversations/%@/files",CID]]);
 Invoke(core,@"library.get",@{@"libraryId":@"libfile_fde1_fixture"},nil);Check([((NSURLRequest*)http->requests.lastObject).URL.path hasSuffix:@"/node"]);
 // Actual Media/Generation composition: a Library handle resolves into remote
 // file metadata, without copying bytes into the local vault or uploading.
 NSDictionary*d=Attach(core,@"libfile_a",Draft(core));NSString*handle=d[@"attachments"][0];Check(CGXIsRemoteLibraryHandle(handle));Check(vault.assets.count==0);requests=http->requests.count;
 NSDictionary*r=Invoke(core,@"messages.send",Send(d),nil);Check([r[@"persisted"]isEqual:@YES]);Check(http->requests.count==requests+1&&gen->calls==1);
 NSDictionary*wire=gen->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"][0];Check([wire[@"id"]isEqual:@"file_fixture_a"]&&[wire[@"mime_type"]isEqual:@"application/pdf"]&&[wire[@"size"]isEqual:@1234]);Check([[library diagnostics][@"selections"]integerValue]==0&&vault.assets.count==0);
 // Real API9 retry calls API8 internally, bypassing the outer Library provider.
 // Preparation at Media/Generation still performs the exact same fresh read.
 NSDictionary*retryDraft=Attach(core,@"libfile_b",Draft(core));NSDictionary*original=Send(retryDraft);gen->rejectBefore=YES;Invoke(core,@"messages.send",original,@"network_unavailable");gen->rejectBefore=NO;
 NSMutableDictionary*updated=[[http->files[@"libfile_b"]mutableCopy]autorelease];updated[@"file_id"]=@"file_new_version";http->files[@"libfile_b"]=updated;NSUInteger attempted=gen->calls;requests=http->requests.count;
 Invoke(core,@"messages.retry",@{@"operationId":ID(),@"previousOperationId":original[@"operationId"]},@"conflict");Check(gen->calls==attempted&&http->requests.count==requests+1);
 http->files[@"libfile_b"]=Raw(@"libfile_b",@"file_fixture_b");r=Invoke(core,@"messages.retry",@{@"operationId":ID(),@"previousOperationId":original[@"operationId"]},nil);Check([r[@"persisted"]isEqual:@YES]);Check([gen->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"][0][@"id"]isEqual:@"file_fixture_b"]);
 // A fresh read immediately before Send rejects changed/deleted metadata.
 d=Attach(core,@"libfile_a",Draft(core));NSMutableDictionary*changed=[[http->files[@"libfile_a"]mutableCopy]autorelease];changed[@"file_id"]=@"file_changed";http->files[@"libfile_a"]=changed;NSUInteger sends=gen->calls;Invoke(core,@"messages.send",Send(d),@"conflict");Check(gen->calls==sends);http->files[@"libfile_a"]=Raw(@"libfile_a",@"file_fixture_a");
 NSDictionary*ctx=@{@"key":owner,@"generation":core.diagnostics[@"generation"]};handle=d[@"attachments"][0];Check([library remoteAsset:handle draft:d[@"draftId"]context:ctx error:NULL]);now+=301;Check(![library remoteAsset:handle draft:d[@"draftId"]context:ctx error:&error]&&[error.userInfo[@"code"]isEqual:@"expired"]);error=nil;
 Invoke(core,@"library.detach",@{@"draftId":d[@"draftId"],@"assetId":handle},nil);Check(![library remoteAsset:handle draft:d[@"draftId"]context:ctx error:NULL]);
 d=Attach(core,@"libfile_b",Draft(core));NSDictionary*foreign=Draft(core);NSMutableDictionary*badSend=[[Send(foreign)mutableCopy]autorelease];badSend[@"attachments"]=d[@"attachments"];requests=http->requests.count;Invoke(core,@"messages.send",badSend,@"invalid_operation_state");Check(http->requests.count==requests&&gen->calls==sends);
 Invoke(core,@"library.attach",@{@"libraryId":@"libfile_b",@"draftId":d[@"draftId"],@"replaceAssetId":NSNull.null},@"conflict");
 r=Invoke(core,@"library.attach",@{@"libraryId":@"libfile_a",@"draftId":d[@"draftId"],@"replaceAssetId":d[@"attachments"][0]},nil);Check([r[@"attachments"]count]==1);
 // Explicitly unsupported access/state/media never become generation inputs.
 for(NSDictionary*change in @[@{@"access_kind":@"shared"},@{@"provider":@"google_drive",@"access_kind":@"mounted"},@{@"state":@"expired"},@{@"mime_type":@"image/png"},@{@"mime_type":@"IMAGE/PNG"},@{@"file_size_bytes":@(8*1024*1024+1)}]){NSMutableDictionary*v=[[Raw(@"libfile_blocked",@"file_blocked")mutableCopy]autorelease];[v addEntriesFromDictionary:change];http->files[@"libfile_blocked"]=v;NSDictionary*item=Invoke(core,@"library.get",@{@"libraryId":@"libfile_blocked"},nil);Check([item[@"canAttach"]isEqual:@NO]);Invoke(core,@"library.attach",@{@"libraryId":@"libfile_blocked",@"draftId":foreign[@"draftId"],@"replaceAssetId":NSNull.null},@"unsupported_media");}
 // Same-file selection while a detail read is in flight cannot race into
 // duplicate draft attachments. The rejected duplicate performs no HTTP I/O.
 http->hold=YES;__block NSDictionary*selected=nil;__block NSUInteger selectedCallbacks=0;
 [core perform:@"library.attach"parameters:@{@"libraryId":@"libfile_a",@"draftId":foreign[@"draftId"],@"replaceAssetId":NSNull.null}event:nil completion:^(NSDictionary*v,NSError*e){Check(!e);selectedCallbacks++;selected=[v retain];}];
 requests=http->requests.count;Invoke(core,@"library.attach",@{@"libraryId":@"libfile_a",@"draftId":foreign[@"draftId"],@"replaceAssetId":NSNull.null},@"conflict");Check(requests==http->requests.count&&selectedCallbacks==0);[http resolve];http->hold=NO;Check(selectedCallbacks==1&&[selected[@"attachments"]count]==1);
 Invoke(core,@"library.detach",@{@"draftId":foreign[@"draftId"],@"assetId":selected[@"attachments"][0]},nil);[selected release];
 // Media enforces the combined four-attachment draft limit, rolling back the
 // temporary remote handle when the fifth Library selection is rejected.
 NSDictionary*full=Draft(core);for(NSUInteger i=0;i<5;i++){NSString*k=[NSString stringWithFormat:@"libfile_limit%lu",(unsigned long)i];http->files[k]=Raw(k,[NSString stringWithFormat:@"file_limit%lu",(unsigned long)i]);
  if(i<4)full=Attach(core,k,full);else{NSUInteger count=[[library diagnostics][@"selections"]unsignedIntegerValue];Invoke(core,@"library.attach",@{@"libraryId":k,@"draftId":full[@"draftId"],@"replaceAssetId":NSNull.null},@"size_limit");Check([[library diagnostics][@"selections"]unsignedIntegerValue]==count);}}
 Check([full[@"attachments"]count]==4);for(NSString*h in full[@"attachments"])Invoke(core,@"library.detach",@{@"draftId":full[@"draftId"],@"assetId":h},nil);
 // Cursor loops and malformed/foreign details fail closed.
 http->cycle=YES;page=Invoke(core,@"library.list",@{@"pageToken":NSNull.null,@"limit":@1},nil);Invoke(core,@"library.list",@{@"pageToken":page[@"nextPageToken"],@"limit":@1},@"unknown_wire_shape");http->cycle=NO;http->malformed=YES;Invoke(core,@"library.list",@{@"pageToken":NSNull.null,@"limit":@1},@"unknown_wire_shape");http->malformed=NO;
 http->files[@"libfile_wrong"]=Raw(@"different_id",@"file_wrong");Invoke(core,@"library.get",@{@"libraryId":@"libfile_wrong"},@"unknown_wire_shape");
 http->notFound=YES;requests=http->requests.count;Invoke(core,@"library.get",@{@"libraryId":@"libfile_a"},@"not_found");Check(http->requests.count==requests+2);http->notFound=NO;
 // The recovered first-party client falls back once from detail404 to /node.
 http->detailMissing=YES;requests=http->requests.count;NSDictionary*nodeFallback=Invoke(core,@"library.get",@{@"libraryId":@"libfile_a"},nil);Check([nodeFallback[@"id"]isEqual:@"libfile_a"]&&http->requests.count==requests+2);Check([((NSURLRequest*)http->requests.lastObject).URL.path hasSuffix:@"/libfile_a/node"]);http->detailMissing=NO;
 // /node404 is terminal; first-party fallback never handles challenge/auth/rate/network errors.
 http->notFound=YES;requests=http->requests.count;Invoke(core,@"library.get",@{@"libraryId":@"libfile_fde1_fixture"},@"not_found");Check(http->requests.count==requests+1);http->notFound=NO;
 for(NSString*stop in @[@"service_challenge",@"not_authenticated",@"rate_limited",@"network_unavailable"]){http->replyError=stop;requests=http->requests.count;Invoke(core,@"library.get",@{@"libraryId":@"libfile_a"},stop);Check(http->requests.count==requests+1);}http->replyError=nil;
 // Cancellation produces one terminal callback and cannot attach a late read.
 http->hold=YES;__block NSUInteger cancelled=0;NSUInteger selections=[[library diagnostics][@"selections"]unsignedIntegerValue];id<CGXAPITask>task=[core perform:@"library.attach"parameters:@{@"libraryId":@"libfile_a",@"draftId":foreign[@"draftId"],@"replaceAssetId":NSNull.null}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;cancelled++;Check([e.userInfo[@"code"]isEqual:@"cancelled"]);}];[task cancel];[http resolve];Check(cancelled==1&&[[library diagnostics][@"selections"]unsignedIntegerValue]==selections);http->hold=NO;
 [core setContextKey:@"foreign-owner"];requests=http->requests.count;Invoke(core,@"library.list",@{@"pageToken":token,@"limit":@1},@"invalid_request");Check(http->requests.count==requests);Check(![library remoteAsset:r[@"attachments"][0]draft:r[@"draftId"]context:ctx error:NULL]);
 // URL/body allowlist: server cursors are escaped as data, never URLs.
 // Actual service search produced a 1026-character cursor, while list's was1006.
 // Both pages must decode and the opaque cursor must survive the next request.
 NSString*cursor1026=[@"" stringByPaddingToLength:1026 withString:@"c" startingAtIndex:0];
 Check([CGXReadRemoteLibraryPage(@{@"items":@[Raw(@"libfile_a",@"file_fixture_a")],@"cursor":cursor1026},1,NULL)[@"cursor"]isEqual:cursor1026]);
 http->pageCursor=[cursor1026 copy];
 NSDictionary*longPage=Invoke(core,@"library.search",@{@"pageToken":NSNull.null,@"limit":@1,@"query":@"4"},nil);
 NSString*longToken=longPage[@"nextPageToken"];Check([longToken isKindOfClass:NSString.class]&&longToken.length==36);
 longPage=Invoke(core,@"library.search",@{@"pageToken":longToken,@"limit":@1,@"query":@"4"},nil);Check(longPage[@"nextPageToken"]==NSNull.null);
 NSDictionary*longBody=[NSJSONSerialization JSONObjectWithData:((NSURLRequest*)http->requests.lastObject).HTTPBody options:0 error:NULL];Check([longBody[@"cursor"]isEqual:cursor1026]);
 [http->pageCursor release];http->pageCursor=nil;
 NSString*cursor4096=[@"" stringByPaddingToLength:4096 withString:@"x" startingAtIndex:0],*cursor4097=[cursor4096 stringByAppendingString:@"x"];
 Check(CGXReadRemoteLibraryPage(@{@"items":@[Raw(@"libfile_a",@"file_fixture_a")],@"cursor":cursor4096},1,NULL)!=nil);
 Check(!CGXReadRemoteLibraryPage(@{@"items":@[Raw(@"libfile_a",@"file_fixture_a")],@"cursor":cursor4097},1,NULL));
 NSURLRequest*longRequest=CGXRemoteLibraryRequest(@"library.search",@{@"query":@"4",@"limit":@25},cursor4096,NULL);Check(longRequest&&CGXAllowsRemoteLibraryRequest(longRequest));
 Check(!CGXRemoteLibraryRequest(@"library.search",@{@"query":@"4",@"limit":@25},cursor4097,NULL));
 Check(!CGXRemoteLibraryRequest(@"library.search",@{@"query":@"4",@"limit":@25},[cursor1026 stringByAppendingString:@"\n"],NULL));
 NSURLRequest*q=CGXRemoteLibraryRequest(@"library.conversationFiles",@{@"conversationId":CID,@"limit":@20},@"x&other=1雪",NULL);Check(CGXAllowsRemoteLibraryRequest(q));Check([q.URL.query rangeOfString:@"%26"].location!=NSNotFound);
 NSMutableURLRequest*bad=[[q mutableCopy]autorelease];bad.URL=[NSURL URLWithString:@"https://other.invalid/backend-api/files/library"];Check(!CGXAllowsRemoteLibraryRequest(bad));Check(!CGXRemoteLibraryRequest(@"library.get",@{@"libraryId":@"../secret"},nil,NULL));
 Check(!CGXRemoteLibraryRequest(@"library.get",@{@"libraryId":@"external-drive:123"},nil,NULL));Check(!CGXRemoteLibraryRequest(@"library.search",@{@"query":@"  ",@"limit":@1},nil,NULL));
 NSMutableDictionary*large=[[Raw(@"libfile_large",@"file_large")mutableCopy]autorelease];large[@"file_size_bytes"]=@4294967296ULL;Check(CGXReadRemoteLibraryItem(large,NO,nil,NULL)!=nil);large[@"file_size_bytes"]=@YES;Check(!CGXReadRemoteLibraryItem(large,NO,nil,NULL));
 printf("REMOTE_LIBRARY_REPLAY_OK checks=%lu\n",(unsigned long)checks);
}return 0;}
