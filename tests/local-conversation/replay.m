#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <unistd.h>
#import "../../ios/api/local-conversation/CGXLocalConversationProvider.h"
#import "../../ios/api/CGXAPICore.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/api/CGXAPIHTTP.h"
static NSUInteger checks;
static NSString *previewRoot;
@interface TestLocalProvider : CGXLocalConversationProvider
@end
@implementation TestLocalProvider
- (NSString *)previewRoot { return previewRoot; }
@end
#define CHECK(x) do{checks++;if(!(x)){fprintf(stderr,"G fixture line %d: %s\n",__LINE__,#x);exit(1);}}while(0)
@interface GT:NSObject<CGXAPITask>{@public BOOL cancelled;}
@end
@implementation GT
- (void)cancel{cancelled=YES;}
@end
@interface GN:NSObject<CGXAPIProvider>
@end
@implementation GN
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)op;(void)p;(void)ctx;(void)event;reply(nil,CGXAPIError(@"capability_unavailable",@"none"));return[[[GT alloc]init]autorelease];}
@end
@interface GP:NSObject<CGXLocalMediaPlatform>{@public NSMutableDictionary*state;NSUInteger starts,saves;}
@end
@implementation GP
- (id)init{if((self=[super init]))state=[@{@"assetId":NSNull.null,@"state":@"idle",@"position":@0,@"duration":@1,@"rate":@1}mutableCopy];return self;}
- (NSDictionary*)playback:(NSString*)action assetURL:(NSURL*)URL assetId:(NSString*)asset rate:(NSNumber*)rate error:(NSError**)error{(void)error;if([action isEqual:@"start"]){CHECK(URL.isFileURL);CHECK([[NSData dataWithContentsOfURL:URL]length]>44);starts++;state[@"assetId"]=asset;state[@"state"]=@"playing";}else if([action isEqual:@"pause"])state[@"state"]=@"paused";else if([@[@"resume",@"retry"]containsObject:action])state[@"state"]=@"playing";else if([action isEqual:@"stop"])state[@"state"]=@"stopped";else if([action isEqual:@"rate"])state[@"rate"]=rate;return state;}
- (id<CGXAPITask>)saveImages:(NSArray*)URLs completion:(CGXAPIReply)completion{for(NSURL*u in URLs)CHECK(u.isFileURL);saves+=URLs.count;completion(@{@"saved":@(URLs.count),@"completed":@YES},nil);return[[[GT alloc]init]autorelease];}
- (void)suspend{state[@"assetId"]=NSNull.null;state[@"state"]=@"idle";}
- (void)dealloc{[state release];[super dealloc];}
@end
@interface GS:NSObject<CGXDictationStream>{@public CGXAPIEvent event;CGXAPIReply reply;NSDictionary*p;GT*task;NSUInteger starts;}
- (void)emit:(NSString*)text sequence:(NSUInteger)sequence;
- (void)complete;
@end
@implementation GS
- (id<CGXAPITask>)start:(NSDictionary*)parameters context:(NSDictionary*)ctx event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)ctx;starts++;[event release];event=[e copy];[reply release];reply=[r copy];[p release];p=[parameters copy];[task release];task=[GT new];[self emit:@""sequence:1];return task;}
- (void)emit:(NSString*)text sequence:(NSUInteger)sequence{if(event)event(@{@"recordingId":p[@"recordingId"],@"state":@"recording",@"text":text,@"visible":@YES,@"sequence":@(sequence),@"final":@NO});}
- (BOOL)stop:(NSError**)error{(void)error;return YES;}
- (void)complete{CGXAPIReply r=[[reply copy]autorelease];[reply release];reply=nil;if(r)r(@{},nil);}
- (void)cancel{[task cancel];}
- (void)dealloc{[event release];[reply release];[p release];[task release];[super dealloc];}
@end
static NSDictionary*Invoke(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*code){__block NSDictionary*r=nil;__block NSUInteger n=0;[c perform:op parameters:p event:nil completion:^(NSDictionary*v,NSError*e){n++;if(code)CHECK([e.userInfo[@"code"]isEqual:code]);else {if(e)fprintf(stderr,"op=%s code=%s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String]);CHECK(!e);}r=[v retain];}];CHECK(n==1);return[r autorelease];}
static NSData *PreviewData(CGXLocalConversationProvider *provider, NSString *asset, NSDictionary *context) {
 CGXAssetDataReader read = [provider imagePreviewReaderForAsset:asset context:context];
 return read ? read() : nil;
}
static NSString*const UUID=@"11111111-1111-4111-8111-111111111111";
static void LE16(unsigned char*p,unsigned n){p[0]=n;p[1]=n>>8;}
static void LE32(unsigned char*p,unsigned n){p[0]=n;p[1]=n>>8;p[2]=n>>16;p[3]=n>>24;}
static NSData*WAV(void){NSMutableData*d=[NSMutableData dataWithLength:44+32000];unsigned char*p=d.mutableBytes;memcpy(p,"RIFF",4);LE32(p+4,32036);memcpy(p+8,"WAVEfmt ",8);LE32(p+16,16);LE16(p+20,1);LE16(p+22,1);LE32(p+24,16000);LE32(p+28,32000);LE16(p+32,2);LE16(p+34,16);memcpy(p+36,"data",4);LE32(p+40,32000);return d;}
int main(int argc,char**argv){@autoreleasepool{
 CHECK(argc==5);NSDictionary*base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL],*ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[2])]options:0 error:NULL];NSString*root=@(argv[3]);NSError*e=nil;
 NSString*documents=[root stringByAppendingPathComponent:@"Documents"],*inbox=[documents stringByAppendingPathComponent:@"Inbox"],*state=[root stringByAppendingPathComponent:@"Interaction"];
 CHECK([NSFileManager.defaultManager createDirectoryAtPath:documents withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);CHECK([NSFileManager.defaultManager createDirectoryAtPath:state withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);
 CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[documents stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:&e]autorelease];CHECK(vault&&!e);GN*next=[[[GN alloc]init]autorelease];GP*platform=[[[GP alloc]init]autorelease];GS*stream=[[[GS alloc]init]autorelease];previewRoot=root;CGXLocalConversationProvider*provider=[[[TestLocalProvider alloc]initWithNext:next extension:ext directory:state vault:vault platform:platform streaming:stream error:&e]autorelease];CHECK(provider&&!e);NSDictionary*registry=CGXLocalConversationRegistry(base,ext,&e);CHECK(registry&&!e);CGXAPICore*core=[[[CGXAPICore alloc]initWithRegistry:registry provider:provider journalDirectory:[root stringByAppendingPathComponent:@"Journal"]error:&e]autorelease];CHECK(core&&!e);[core setContextKey:@"owner/workspace"];NSDictionary*ctx=@{@"key":@"owner/workspace",@"generation":core.diagnostics[@"generation"]};
 NSDictionary*editor=@{@"draftId":UUID,@"text":@"Hello 🐾\nworld",@"selectionStart":@6,@"selectionLength":@2,@"expanded":@YES};NSDictionary*r=Invoke(core,@"composer.editor.set",editor,nil);CHECK([r isEqual:editor]);CHECK([Invoke(core,@"composer.editor.get",@{@"draftId":UUID},nil)isEqual:editor]);NSMutableDictionary*bad=[[editor mutableCopy]autorelease];bad[@"selectionStart"]=@7;bad[@"selectionLength"]=@0;Invoke(core,@"composer.editor.set",bad,@"invalid_request");bad[@"selectionStart"]=@100;Invoke(core,@"composer.editor.set",bad,@"invalid_request");
 NSDictionary*mail=@{@"id":UUID,@"sender":@"me@example.com",@"to":@[@"to@example.com"],@"cc":@[@"cc@example.com"],@"bcc":@[],@"subject":@"Привет & status",@"body":@"First\nSecond"};Invoke(core,@"emailDraft.set",mail,nil);CHECK([Invoke(core,@"emailDraft.get",@{@"id":UUID},nil)isEqual:mail]);r=Invoke(core,@"emailDraft.prepare",@{@"id":UUID},nil);CHECK([r[@"sent"]isEqual:@NO]);CHECK([r[@"url"]hasPrefix:@"mailto:"]);CHECK([r[@"url"]rangeOfString:@"%0A"].location!=NSNotFound);bad=[[mail mutableCopy]autorelease];bad[@"sender"]=@"x@example.com\r\nBcc: theft@example.com";Invoke(core,@"emailDraft.set",bad,@"invalid_request");bad=[[mail mutableCopy]autorelease];bad[@"to"]=@[@"A@example.com",@"a@example.com"];Invoke(core,@"emailDraft.set",bad,@"invalid_request");
 r=Invoke(core,@"translation.languages",@{},nil);CHECK([r[@"items"]count]>100&&[r[@"items"]count]<=1024);Invoke(core,@"translation.configure",@{@"sourceLanguage":@"ru",@"targetLanguage":@"en"},nil);r=Invoke(core,@"translation.swapLanguages",@{},nil);CHECK([r[@"sourceLanguage"]isEqual:@"en"]&&[r[@"targetLanguage"]isEqual:@"ru"]);Invoke(core,@"translation.configure",@{@"sourceLanguage":@"auto",@"targetLanguage":@"en"},nil);Invoke(core,@"translation.swapLanguages",@{},@"invalid_operation_state");Invoke(core,@"translation.configure",@{@"sourceLanguage":@"xx_bad",@"targetLanguage":@"en"},@"invalid_request");for(NSString*op in @[@"translation.copy",@"translation.share"]){r=Invoke(core,op,@{@"text":@"Translation 🐾"},nil);CHECK([r[@"text"]isEqual:@"Translation 🐾"]);}
 r=Invoke(core,@"clientPreferences.get",@{},nil);CHECK([r[@"systemThemeAvailable"]isEqual:@NO]);Invoke(core,@"clientPreferences.theme",@{@"theme":@"dark"},nil);r=Invoke(core,@"clientPreferences.language",@{@"language":@"ru"},nil);CHECK([r[@"effectiveLanguage"]isEqual:@"ru"]&&[r[@"effectiveTheme"]isEqual:@"dark"]);Invoke(core,@"clientPreferences.theme",@{@"theme":@"bogus"},@"invalid_request");
 for(NSString*url in @[@"chatgpt://",@"openai://c/11111111-1111-4111-8111-111111111111",@"com.openai.chat://project/g-p-fixture",@"chatgpt://compose?text=hello%20world",@"codex://"]){r=Invoke(core,@"routes.resolve",@{@"url":url},nil);CHECK(r[@"destination"]!=nil);}for(NSString*url in @[@"file:///etc/passwd",@"https://other.invalid",@"chatgpt://user:secret@c/x",@"chatgpt://c/../secret",@"codex://thread/abc",@"chatgpt://compose?text=x&steal=1"]){Invoke(core,@"routes.resolve",@{@"url":url},@"invalid_request");}
 for(NSString *folder in @[@"SourceFavicons-v1", @"ImageLibraryThumbnails-v1"]){
  NSString *dir=[root stringByAppendingPathComponent:folder];
  CHECK([NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:NO attributes:nil error:NULL]);
  for(int i=0;i<70;i++){
   NSString *name=[NSString stringWithFormat:@"sample-%d.%@",i,[folder hasPrefix:@"Source"]?@"png":(i%2?@"jpg":@"svg")];
   CHECK([[@"x" dataUsingEncoding:NSUTF8StringEncoding]writeToFile:[dir stringByAppendingPathComponent:name]atomically:YES]);
  }
 }
 NSString*cached=[state stringByAppendingPathComponent:@"Cache-v1/11111111-1111-4111-8111-111111111111.cache"],*untouched=[state stringByAppendingPathComponent:@"Cache-v1/unrelated.bin"];CHECK([[NSData dataWithBytes:"abc"length:3]writeToFile:cached atomically:YES]);CHECK([[NSData dataWithBytes:"keep"length:4]writeToFile:untouched atomically:YES]);r=Invoke(core,@"cache.status",@{},nil);CHECK([r[@"bytes"]isEqual:@143]&&[r[@"files"]isEqual:@141]);r=Invoke(core,@"cache.clear",@{},nil);CHECK([r[@"files"]isEqual:@0]&&[r[@"cleared"]isEqual:@YES]);CHECK([NSFileManager.defaultManager fileExistsAtPath:untouched]);CHECK(symlink(untouched.fileSystemRepresentation,cached.fileSystemRepresentation)==0);Invoke(core,@"cache.clear",@{},@"storage_failure");CHECK([NSFileManager.defaultManager removeItemAtPath:cached error:NULL]);
 NSString*wav=[inbox stringByAppendingPathComponent:@"tone.wav"];CHECK([WAV()writeToFile:wav atomically:YES]);NSDictionary*audio=[vault importInboxURL:[NSURL fileURLWithPath:wav]error:&e];CHECK(audio&&!e);CHECK([provider bindAssets:@[audio]context:ctx]);Invoke(core,@"playback.start",@{@"assetId":audio[@"id"]},nil);for(NSString*op in @[@"playback.pause",@"playback.resume",@"playback.retry",@"playback.status",@"playback.stop"])Invoke(core,op,@{},nil);r=Invoke(core,@"playback.rate",@{@"rate":@1.5},nil);CHECK([r[@"rate"]isEqual:@1.5]);Invoke(core,@"playback.rate",@{@"rate":@3},@"invalid_request");CHECK(platform->starts==1);
 NSString*png=[inbox stringByAppendingPathComponent:@"image.png"];CHECK([[NSData dataWithContentsOfFile:@(argv[4])]writeToFile:png atomically:YES]);NSDictionary*image=[vault importInboxURL:[NSURL fileURLWithPath:png]error:&e];CHECK(image&&!e);CHECK([provider bindAssets:@[image]context:ctx]);CHECK([PreviewData(provider, image[@"id"], ctx)isEqual:[NSData dataWithContentsOfFile:png]]);CHECK(!PreviewData(provider, audio[@"id"], ctx));CHECK((!PreviewData(provider, image[@"id"], @{@"key":@"foreign",@"generation":@1})));CHECK(!PreviewData(provider, nil, ctx));r=Invoke(core,@"images.export",@{@"assetIds":@[image[@"id"]],@"destination":@"share"},nil);CHECK([r[@"completed"]isEqual:@NO]&&[r[@"saved"]isEqual:@0]);CHECK([[r description]rangeOfString:@"file://"].location==NSNotFound);CHECK([[provider takeExportURLs:r[@"token"]context:ctx]count]==1);CHECK(![provider takeExportURLs:r[@"token"]context:ctx]);r=Invoke(core,@"images.export",@{@"assetIds":@[image[@"id"]],@"destination":@"photos"},nil);CHECK([r[@"completed"]isEqual:@YES]&&platform->saves==1);Invoke(core,@"images.export",@{@"assetIds":@[image[@"id"],image[@"id"]],@"destination":@"share"},@"unsupported_media");Invoke(core,@"images.export",@{@"assetIds":@[audio[@"id"]],@"destination":@"share"},@"unsupported_media");
 // A real Core keeps streaming start active until terminal, so future partial
 // events remain observable. Visibility never drops accumulated transcript.
 __block NSUInteger events=0,finished=0;__block NSDictionary*transcript=nil;id<CGXAPITask>running=[core perform:@"dictation.stream.start"parameters:@{@"recordingId":UUID,@"language":@"ru",@"visible":@YES}event:^(NSDictionary*v){events++;[transcript release];transcript=[v[@"payload"]retain];}completion:^(NSDictionary*v,NSError*error){if(error)fprintf(stderr,"stream=%s\n",[error.userInfo[@"code"]UTF8String]);CHECK(!error);CHECK([v[@"final"]isEqual:@YES]);finished++;}];CHECK(running&&events==1&&finished==0);[stream emit:@"Промежуточный"sequence:2];CHECK(events==2&&[transcript[@"text"]isEqual:@"Промежуточный"]);Invoke(core,@"dictation.stream.visibility",@{@"recordingId":UUID,@"visible":@NO},nil);[stream emit:@"Готовый текст"sequence:3];CHECK([transcript[@"visible"]isEqual:@NO]);Invoke(core,@"dictation.stream.stop",@{@"recordingId":UUID},nil);[stream complete];CHECK(finished==1);r=Invoke(core,@"dictation.stream.status",@{@"recordingId":UUID},nil);CHECK([r[@"state"]isEqual:@"completed"]&&[r[@"text"]isEqual:@"Готовый текст"]);[stream complete];CHECK(finished==1);[transcript release];transcript=nil;
 __block NSUInteger cancelled=0;running=[core perform:@"dictation.stream.start"parameters:@{@"recordingId":UUID,@"language":NSNull.null,@"visible":@YES}event:nil completion:^(NSDictionary*v,NSError*error){(void)v;CHECK([error.userInfo[@"code"]isEqual:@"cancelled"]);cancelled++;}];[running cancel];CHECK(cancelled==1&&stream->task->cancelled);[stream emit:@"LATE"sequence:4];[stream complete];CHECK(cancelled==1);
 // Terminal completion can immediately start another recording. A final
 // event is still inside the old invocation and rejects reentrant start.
 NSString*B=@"22222222-2222-4222-8222-222222222222";__block NSUInteger aDone=0,bDone=0,bEvents=0;
 [core perform:@"dictation.stream.start"parameters:@{@"recordingId":UUID,@"language":NSNull.null,@"visible":@YES}event:^(NSDictionary*v){if([v[@"payload"][@"state"]isEqual:@"completed"])Invoke(core,@"dictation.stream.start",@{@"recordingId":B,@"language":NSNull.null,@"visible":@YES},@"conflict");}completion:^(NSDictionary*v,NSError*error){CHECK(!error&&[v[@"recordingId"]isEqual:UUID]);aDone++;[core perform:@"dictation.stream.start"parameters:@{@"recordingId":B,@"language":NSNull.null,@"visible":@YES}event:^(NSDictionary*event){(void)event;bEvents++;}completion:^(NSDictionary*value,NSError*issue){CHECK(!issue&&[value[@"recordingId"]isEqual:B]);bDone++;}];}];
 [stream complete];CHECK(aDone==1&&bDone==0&&bEvents==1);r=Invoke(core,@"dictation.stream.status",@{@"recordingId":B},nil);CHECK([r[@"state"]isEqual:@"recording"]);[stream emit:@"Second recording"sequence:2];[stream complete];CHECK(bDone==1&&bEvents==3);
 // Cancelling A through the public cancel operation can start B in A's
 // cancellation callback; returning the cancel receipt must not overwrite B.
 __block id<CGXAPITask>second=nil;__block NSUInteger cancellationA=0,cancellationB=0;
 [core perform:@"dictation.stream.start"parameters:@{@"recordingId":UUID,@"language":NSNull.null,@"visible":@YES}event:nil completion:^(NSDictionary*value,NSError*issue){(void)value;CHECK([issue.userInfo[@"code"]isEqual:@"cancelled"]);cancellationA++;second=[core perform:@"dictation.stream.start"parameters:@{@"recordingId":B,@"language":NSNull.null,@"visible":@YES}event:nil completion:^(NSDictionary*unused,NSError*problem){(void)unused;CHECK([problem.userInfo[@"code"]isEqual:@"cancelled"]);cancellationB++;}];}];
 r=Invoke(core,@"dictation.stream.cancel",@{@"recordingId":UUID},nil);CHECK([r[@"recordingId"]isEqual:UUID]&&[r[@"state"]isEqual:@"cancelled"]);CHECK(cancellationA==1&&cancellationB==0);r=Invoke(core,@"dictation.stream.status",@{@"recordingId":B},nil);CHECK([r[@"state"]isEqual:@"recording"]);[second cancel];CHECK(cancellationB==1);
 // Replacing an ancestor with a symlink must not redirect preferences/cache.
 NSString*target=[root stringByAppendingPathComponent:@"Replacement"],*old=[root stringByAppendingPathComponent:@"Interaction-old"];CHECK([NSFileManager.defaultManager createDirectoryAtPath:[target stringByAppendingPathComponent:@"Cache-v1"]withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);NSString*sentinel=[target stringByAppendingPathComponent:@"preferences.json"],*targetCache=[target stringByAppendingPathComponent:@"Cache-v1/11111111-1111-4111-8111-111111111111.cache"];NSData*keep=[NSData dataWithBytes:"KEEP"length:4];CHECK([keep writeToFile:sentinel atomically:YES]);CHECK([keep writeToFile:targetCache atomically:YES]);CHECK(rename(state.fileSystemRepresentation,old.fileSystemRepresentation)==0);CHECK(symlink(target.fileSystemRepresentation,state.fileSystemRepresentation)==0);Invoke(core,@"clientPreferences.theme",@{@"theme":@"light"},@"storage_failure");Invoke(core,@"cache.clear",@{},@"storage_failure");CHECK([[NSData dataWithContentsOfFile:sentinel]isEqual:keep]&&[NSFileManager.defaultManager fileExistsAtPath:targetCache]);CHECK(unlink(state.fileSystemRepresentation)==0);CHECK(rename(old.fileSystemRepresentation,state.fileSystemRepresentation)==0);
 [core setContextKey:@"other-owner"];Invoke(core,@"composer.editor.get",@{@"draftId":UUID},@"not_found");Invoke(core,@"emailDraft.get",@{@"id":UUID},@"not_found");r=Invoke(core,@"playback.status",@{},nil);CHECK(r[@"assetId"]==NSNull.null);Invoke(core,@"images.export",@{@"assetIds":@[image[@"id"]],@"destination":@"share"},@"not_found");Invoke(core,@"playback.start",@{@"assetId":audio[@"id"]},@"not_found");CHECK(platform->starts==1);CHECK(vault.assets.count==2);CHECK([[provider diagnostics][@"networkRequests"]isEqual:@0]);[provider deactivate];CHECK(!PreviewData(provider, image[@"id"], ctx));
 printf("LOCAL_CONVERSATION_REPLAY_OK checks=%lu\n",(unsigned long)checks);
}return 0;}
