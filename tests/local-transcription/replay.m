#import "../../ios/api/offline-transcription/CGXOfflineTranscription.h"
#import "../../ios/api/offline-transcription/CGXOfflineTranscriptionEngine.h"
#import "../../ios/core/CGXFiles.h"
#import <dispatch/dispatch.h>
static NSUInteger checks;
#define C(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"Offline transcription fixture line %d: %s\n",__LINE__,#__VA_ARGS__);exit(1);}}while(0)
static NSDictionary*Ctx(void){return @{@"key":@"fixture",@"generation":@1};}
static NSDictionary*Identity(void){return @{@"accountId":@"account",@"userId":@"user"};}
@interface Media:NSObject
@end
@implementation Media
- (BOOL)bindContext:(NSDictionary*)c{return[c isEqual:Ctx()];}
@end
@interface Next:NSObject<CGXAPIProvider>
@end
@implementation Next
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)p;(void)ctx;(void)event;if(reply)reply(@{@"op":op},nil);return nil;}
@end
static void Pump(BOOL(^done)(void)){NSDate*until=[NSDate dateWithTimeIntervalSinceNow:30];while(!done()&&until.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];C(done());}
static void Drain(double s){NSDate*until=[NSDate dateWithTimeIntervalSinceNow:s];while(until.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];}
static NSDictionary*Call(CGXOfflineTranscriptionProvider*p,NSDictionary*args,NSString*code){__block NSUInteger n=0;__block NSDictionary*out=nil;__block NSError*err=nil;[p execute:@"audio.localTranscription.transcribe"parameters:args context:Ctx()event:nil completion:^(NSDictionary*r,NSError*e){C(NSThread.isMainThread);n++;out=[r retain];err=[e retain];}];Pump(^BOOL{return n>0;});C(n==1);if(code){if(![err.userInfo[@"code"]isEqual:code])fprintf(stderr,"got %s wanted %s\n",[err.userInfo[@"code"]UTF8String],code.UTF8String);C(!out&&[err.userInfo[@"code"]isEqual:code]);}else{if(err)fprintf(stderr,"unexpected:%s\n",err.description.UTF8String);C(out&&!err);}[err release];return[out autorelease];}
static NSDictionary*Args(NSString*asset){return @{@"assetId":asset,@"language":@"en-US"};}
static NSDictionary*Import(CGXFiles*v,NSString*root,NSString*fixture){NSString*path=[root stringByAppendingPathComponent:[@"Inbox/"stringByAppendingString:fixture.lastPathComponent]];C([[NSData dataWithContentsOfFile:fixture]writeToFile:path atomically:YES]);NSDictionary*a=[v importInboxURL:[NSURL fileURLWithPath:path]error:NULL];C(a);return a;}
int main(int argc,char**argv){@autoreleasepool{
 C(argc==5);NSString*fixtures=@(argv[3]),*models=@(argv[4]),*root=@(argv[2]);NSError*e=nil;NSDictionary*r=CGXOfflineTranscriptionRegistry(@{@"operations":@[],@"featureMap":@[],@"types":@{}},&e);C(r&&!e&&[r[@"operations"]count]==1);C(!CGXOfflineTranscriptionRegistry(r,NULL));C(!CGXOfflineTranscriptionRegistry((id)@[],NULL));C(!CGXOfflineTranscriptionRegistry(@{@"operations":@[],@"featureMap":@[@1],@"types":@{}},NULL));C(!CGXOfflineTranscriptionMutation(@"audio.localTranscription.transcribe"));
 CGXFiles*v=[[[CGXFiles alloc]initWithDirectory:[root stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:[root stringByAppendingPathComponent:@"Inbox"]error:&e]autorelease];C(v&&!e);Next*n=[[[Next alloc]init]autorelease];Media*m=[[[Media alloc]init]autorelease];CGXOfflineTranscriptionProvider*p=[[[CGXOfflineTranscriptionProvider alloc]initWithNext:n registry:r vault:v media:(id)m modelsDirectory:models error:&e]autorelease];C(p&&!e);C(![[[CGXOfflineTranscriptionProvider alloc]initWithNext:n registry:(id)@1 vault:v media:(id)m modelsDirectory:models error:NULL]autorelease]);
 NSDictionary*a=Import(v,root,[fixtures stringByAppendingPathComponent:@"goforward.wav"]),*aac=Import(v,root,[fixtures stringByAppendingPathComponent:@"goforward.m4a"]),*silent=Import(v,root,[fixtures stringByAppendingPathComponent:@"silence.wav"]),*bad=Import(v,root,[fixtures stringByAppendingPathComponent:@"malformed.wav"]),*longAudio=Import(v,root,[fixtures stringByAppendingPathComponent:@"too-long.wav"]),*stereo=Import(v,root,[fixtures stringByAppendingPathComponent:@"stereo.wav"]);
 Call(p,Args(a[@"id"]),@"stale_context");C(![p bindIdentity:@{@"accountId":@"account",@"userId":@"user",@"extra":@1}context:Ctx()]);C(![p bindIdentity:Identity()context:@{@"key":@"fixture",@"generation":@YES}]);C([p bindIdentity:Identity()context:Ctx()]);Call(p,Args(a[@"id"]),@"owner_mismatch");C(![p bindAssets:@[a]context:@{@"key":@"foreign",@"generation":@1}]);NSMutableDictionary*forged=[[a mutableCopy]autorelease];forged[@"sha256"]=@"not-the-hash";C(![p bindAssets:@[forged]context:Ctx()]);C([p bindAssets:@[a,aac,silent,bad,longAudio,stereo]context:Ctx()]);
 Call(p,@{@"assetId":a[@"id"],@"language":@"ru-RU"},@"invalid_request");Call(p,@{@"assetId":a[@"id"],@"language":@"en-US",@"path":@"/private"},@"invalid_request");
 NSDictionary*decoded=Call(p,Args(a[@"id"]),nil);C([decoded[@"text"]isEqual:@"go forward ten years"]&&[decoded[@"speechDetected"]isEqual:@YES]&&[decoded[@"offline"]isEqual:@YES]);C([Call(p,Args(aac[@"id"]),nil)[@"text"]isEqual:@"go forward ten years"]);NSDictionary*s=Call(p,Args(silent[@"id"]),nil);C([s[@"text"]isEqual:@""]&&[s[@"speechDetected"]isEqual:@NO]);C([Call(p,Args(stereo[@"id"]),nil)[@"text"]hasPrefix:@"go forward"]);Call(p,Args(bad[@"id"]),@"unsupported_media");Call(p,Args(longAudio[@"id"]),@"unsupported_media");
 // Frozen input/callback, exactly once and main-thread delivery.
 __block NSUInteger delivered=0;NSMutableDictionary*mutable=[[Args(a[@"id"])mutableCopy]autorelease];id<CGXAPITask>completed=[[p execute:@"audio.localTranscription.transcribe"parameters:mutable context:Ctx()event:nil completion:^(NSDictionary*out,NSError*error){C(NSThread.isMainThread&&out&&!error&&[out[@"assetId"]isEqual:a[@"id"]]);delivered++;}]retain];mutable[@"assetId"]=bad[@"id"];Pump(^BOOL{return delivered>0;});[completed cancel];[completed cancel];C(delivered==1);[completed release];
 // Real asynchronous cancellation: one error, no later transcript, next job recovers.
 __block NSUInteger canceled=0;id<CGXAPITask>task=[[p execute:@"audio.localTranscription.transcribe"parameters:Args(a[@"id"])context:Ctx()event:nil completion:^(NSDictionary*out,NSError*error){C(NSThread.isMainThread&&!out&&[error.userInfo[@"code"]isEqual:@"cancelled"]);canceled++;}]retain];Call(p,Args(a[@"id"]),@"conflict");[task cancel];[task cancel];C(canceled==1);[task release];Pump(^BOOL{return![[p diagnostics][@"workerBusy"]boolValue];});C([Call(p,Args(a[@"id"]),nil)[@"text"]hasPrefix:@"go forward"]);C(canceled==1);
 // Namespace switch stops ongoing inference and clears all native asset authority.
 __block NSUInteger stale=0;[p execute:@"audio.localTranscription.transcribe"parameters:Args(a[@"id"])context:Ctx()event:nil completion:^(NSDictionary*out,NSError*error){C(!out&&[error.userInfo[@"code"]isEqual:@"stale_context"]);stale++;}];C([p bindIdentity:@{@"accountId":@"foreign",@"userId":@"user"}context:Ctx()]);C(stale==1);Call(p,Args(a[@"id"]),@"owner_mismatch");C([p bindIdentity:Identity()context:Ctx()]);Call(p,Args(a[@"id"]),@"owner_mismatch");C([p bindAssets:@[a]context:Ctx()]);C([p bindIdentity:Identity()context:@{@"key":@"fixture",@"generation":@2}]);C([p bindIdentity:Identity()context:Ctx()]);Call(p,Args(a[@"id"]),@"owner_mismatch");C([p bindAssets:@[a]context:Ctx()]);
 Pump(^BOOL{return![[p diagnostics][@"workerBusy"]boolValue];});
 // Corrupted vault bytes cannot survive metadata/hash validation.
 NSURL*u=[v URLForAssetID:a[@"id"]error:NULL];C(u);NSData*original=[NSData dataWithContentsOfURL:u];NSMutableData*changed=[[original mutableCopy]autorelease];((unsigned char*)changed.mutableBytes)[changed.length-1]^=1;C([changed writeToURL:u atomically:NO]);Call(p,Args(a[@"id"]),@"storage_failure");C([original writeToURL:u atomically:NO]);C([Call(p,Args(a[@"id"]),nil)[@"text"]hasPrefix:@"go forward"]);
 // Exercise cancellation from inside the actual C inference path, not only
 // a task canceled before its background queue begins. Baseline polling count
 // places cancellation three boundaries before the end of the same recording.
 NSData*known=[NSData dataWithContentsOfFile:[fixtures stringByAppendingPathComponent:@"goforward.wav"]];__block NSUInteger polls=0;NSError*decodeError=nil;C(CGXOfflineTranscriptionDecode(known,models,^BOOL{polls++;return NO;},&decodeError)&&!decodeError);C(polls>32);NSUInteger cancelAt=polls-3;polls=0;C(!CGXOfflineTranscriptionDecode(known,models,^BOOL{return++polls>=cancelAt;},&decodeError));C([decodeError.userInfo[@"code"]isEqual:@"cancelled"]&&polls>=cancelAt);
 // Missing/tampered model fails closed; model paths/hashes never accepted via API.
 CGXOfflineTranscriptionProvider*unavailable=[[[CGXOfflineTranscriptionProvider alloc]initWithNext:n registry:r vault:v media:(id)m modelsDirectory:[root stringByAppendingPathComponent:@"no-model"]error:NULL]autorelease];C([unavailable bindIdentity:Identity()context:Ctx()]&&[unavailable bindAssets:@[a]context:Ctx()]);Call(unavailable,Args(a[@"id"]),@"unavailable");[unavailable deactivate];[p deactivate];Call(p,Args(a[@"id"]),@"stale_context");Drain(0.2);C(stale==1&&canceled==1&&delivered==1);
 printf("LOCAL_TRANSCRIPTION_REPLAY_OK %lu checks\n",(unsigned long)checks);return 0;
}}
