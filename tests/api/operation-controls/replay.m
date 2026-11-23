// Synthetic data only: real Core/local/session/operation control providers, fake recorder
// and fake transport. No service, clipboard, audio capture or device operations.
#define main CGXEmbeddedSessionFixtureMain
#import "../../web-session/CoreFixture.m"
#undef main
#import <CoreFoundation/CoreFoundation.h>
#import "../../../ios/api/generation/CGXChatOperationControls.h"
#import "../../../ios/api/generation/CGXRemoteOperationCore.h"
#import "../../../ios/api/content/CGXContentAccessibility.h"
#import "../../../ios/api/generation/CGXStopGenerationRequest.h"
#import "../../../ios/api/dictation/CGXDictationUpload.h"
#import "../../../ios/api/CGXAPICore.h"
#import "../../../ios/api/CGXAPILocalProvider.h"
#import "../../../ios/api/CGXAPISessionProvider.h"
static NSUInteger nineChecks;
#define NCheck(...) do{nineChecks++;if(!(__VA_ARGS__)){fprintf(stderr,"operation control fixture failed line %d\n",__LINE__);exit(1);}}while(0)
static NSString*const CID=@"11111111-1111-4111-8111-111111111111",*const AID=@"22222222-2222-4222-8222-222222222222",*const UID=@"33333333-3333-4333-8333-333333333333",*const RID=@"44444444-4444-4444-8444-444444444444";
static NSString*NewID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s;}
static NSData*WAV(void){unsigned char h[44]={ 'R','I','F','F',0x64,1,0,0,'W','A','V','E','f','m','t',' ',16,0,0,0,1,0,1,0,0x80,0x3e,0,0,0,0x7d,0,0,2,0,16,0,'d','a','t','a',0x40,1,0,0 };NSMutableData*d=[NSMutableData dataWithBytes:h length:44];[d increaseLengthBy:320];return d;}
@interface NineTask:NSObject<CGXAPITask>{@public BOOL cancelled;void(^stop)(void);}
@end
@implementation NineTask
- (void)cancel{if(!cancelled){cancelled=YES;void(^cb)(void)=[[stop copy]autorelease];[stop release];stop=nil;if(cb)cb();}}
- (void)dealloc{[stop release];[super dealloc];}
@end
@interface NineSend:NSObject<CGXAPIProvider>{@public NSString*mode;NSUInteger calls;NSDictionary*last;CGXAPIReply pending;NineTask*task;}
@end
@implementation NineSend
- (id)init{if((self=[super init]))mode=[@"success"copy];return self;}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 (void)ctx;NineTask*t=[[[NineTask alloc]init]autorelease];if(![op isEqual:@"messages.send"]){reply(nil,CGXAPIError(@"capability_unverified",@"none"));return t;}calls++;[last release];last=[p copy];
 if([mode isEqual:@"rejected"]||[mode isEqual:@"uncertain"]){reply(nil,CGXAPIError(@"network_unavailable",[mode isEqual:@"rejected"]?@"none":@"possible"));return t;}
 NSString*operation=p[@"operationId"];NSDictionary*receipt=@{@"operationId":operation,@"state":[mode isEqual:@"pending-no-assistant"]?@"streaming":@"dispatching",@"conversationId":CID,@"userMessageId":UID,@"assistantMessageId":[mode isEqual:@"pending-no-assistant"]?(id)NSNull.null:AID,@"persisted":@NO};if(event){event(@{@"name":@"state",@"payload":receipt});if(![mode hasPrefix:@"pending-no-"])event(@{@"name":@"message",@"payload":@{@"operationId":operation,@"sequence":@1,@"conversationId":CID,@"messageId":AID,@"text":@"Partial reply",@"finished":@NO}});}
 if([mode hasPrefix:@"pending"]){[pending release];pending=[reply copy];[task release];task=[t retain];t->stop=[^{if(pending){CGXAPIReply cb=[[pending copy]autorelease];[pending release];pending=nil;cb(nil,CGXAPIError(@"cancelled",@"possible"));}}copy];}
 else{NSMutableDictionary*r=[[receipt mutableCopy]autorelease];r[@"state"]=@"completed";r[@"persisted"]=@YES;reply(r,nil);}return t;
}
- (void)dealloc{[mode release];[last release];[pending release];[task release];[super dealloc];}
@end
@interface NineHTTP:NSObject<CGXChatControlHTTP>{@public NSUInteger calls;NSURLRequest*last;NSString*mode;void(^pending)(NSDictionary*,NSError*);}
- (void)resolve;
@end
@implementation NineHTTP
- (id)init{if((self=[super init]))mode=[@"success"copy];return self;}
- (id<CGXAPITask>)performRequest:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(void(^)(NSDictionary*,NSError*))completion{
 (void)ctx;calls++;[last release];last=[r copy];NCheck(r.HTTPBody.length>0);NCheck([r valueForHTTPHeaderField:@"Authorization"]==nil);NineTask*t=[[[NineTask alloc]init]autorelease];
 if([mode isEqual:@"pending"]){[pending release];pending=[completion copy];}
 else if([mode isEqual:@"no-dispatch"])completion(nil,CGXAPIError(@"network_unavailable",@"none"));
 else if([mode isEqual:@"uncertain"])completion(nil,CGXAPIError(@"network_unavailable",@"possible"));
 else if([mode isEqual:@"challenge"])completion(nil,CGXAPIError(@"service_challenge",@"possible"));
 else if([r.URL.path isEqual:@"/backend-api/transcribe"])completion(@{@"status":@200,@"json":@{@"text":@"Проверка диктовки 🙂"}},nil);
 else completion(@{@"status":@204,@"json":NSNull.null},nil);return t;
}
- (void)resolve{NCheck(pending!=nil);void(^cb)(NSDictionary*,NSError*)=[[pending copy]autorelease];[pending release];pending=nil;cb(@{@"status":@204,@"json":NSNull.null},nil);}
- (void)dealloc{[last release];[mode release];[pending release];[super dealloc];}
@end
@interface NineRecorder:NSObject<CGXDictationRecorder>{@public NSString*identifier,*state;NSUInteger starts,stops,cancels,suspends;NSData*data;BOOL cancelFails;}
@end
@implementation NineRecorder
- (id)init{if((self=[super init])){state=[@"idle"copy];data=[WAV()retain];}return self;}
- (BOOL)start:(NSString*)rid maxDurationMS:(NSUInteger)max error:(NSError**)e{(void)e;NCheck(max>0&&max<=60000);starts++;[identifier release];identifier=[rid copy];[state release];state=[@"recording"copy];return YES;}
- (void)stop{stops++;[state release];state=[@"stopped"copy];}
- (void)cancel{cancels++;if(cancelFails)return;[identifier release];identifier=nil;[state release];state=[@"idle"copy];}
- (void)suspend{suspends++;if([state isEqual:@"recording"])[self stop];}
- (NSDictionary*)snapshot{return @{@"state":state,@"recordingId":identifier?:(id)NSNull.null,@"assetId":[state isEqual:@"stopped"]?identifier:(id)NSNull.null,@"durationMS":[state isEqual:@"stopped"]?@10:@0,@"bytes":[state isEqual:@"stopped"]?@(data.length):@0};}
- (NSData*)recordingData:(NSString*)rid error:(NSError**)e{(void)e;NCheck([rid isEqual:identifier]);return data;}
- (void)dealloc{[identifier release];[state release];[data release];[super dealloc];}
@end
static NSDictionary*Call(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*expected){__block BOOL done=NO;__block NSDictionary*result=nil;[c perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){NCheck(NSThread.isMainThread);if((expected&&![e.userInfo[@"code"]isEqual:expected])||(!expected&&e))fprintf(stderr,"operation %s expected %s got %s\n",op.UTF8String,expected.UTF8String?:"success",[e.userInfo[@"code"]UTF8String]?:"success");if(expected)NCheck([e.userInfo[@"code"]isEqual:expected]);else NCheck(e==nil);result=[r retain];done=YES;}];NCheck(done);return[result autorelease];}
static NSDictionary*Send(NSString*op){return @{@"operationId":op,@"draftId":NewID(),@"text":@"Immutable original text",@"modelId":@"web-current",@"parentMessageId":UID,@"temporary":@NO,@"attachments":@[]};}
static void Mode(id value,NSString*s){[value setValue:s forKey:@"mode"];}
static CGXAPICore*Compose(NSDictionary*registry,NSString*directory,NSSet*caps,NineSend**send,NineHTTP**http,NineRecorder**rec,CGXChatOperationControls**outer,Store**store){
 *send=[[[NineSend alloc]init]autorelease];*http=[[[NineHTTP alloc]init]autorelease];*rec=[[[NineRecorder alloc]init]autorelease];*store=Active();Provider*p=[[[Provider alloc]init]autorelease];p->immediate=YES;CGXWebSession*session=Session(*store,p,[[[Jar alloc]init]autorelease]);CGXAPISessionProvider*auth=[[[CGXAPISessionProvider alloc]initWithSession:session host:nil next:*send]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:auth]autorelease];
 *outer=[[[CGXChatOperationControls alloc]initWithNext:local HTTP:*http recorder:*rec coreJournalDirectory:[directory stringByAppendingPathComponent:@"core"]controlJournalDirectory:[directory stringByAppendingPathComponent:@"controls"]capabilities:caps error:NULL]autorelease];NCheck(*outer!=nil);CGXAPICore*core=[[[CGXRemoteOperationCore alloc]initWithRegistry:registry provider:*outer journalDirectory:[directory stringByAppendingPathComponent:@"core"]error:NULL]autorelease];NCheck(core!=nil);[core setContextKey:@"fixture-owner-workspace"];return core;
}
static void Run(NSDictionary*registry,NSString*directory){
 NineSend*send;NineHTTP*HTTP;NineRecorder*rec;CGXChatOperationControls*outer;Store*store;CGXAPICore*core=Compose(registry,directory,[NSSet setWithArray:@[@"stop",@"transcribe"]],&send,&HTTP,&rec,&outer,&store);
 NSDictionary*r=Call(core,@"auth.restore",@{},nil);NCheck([r[@"authenticated"]boolValue]);
 NSString*text=@"A🙂 e\u0301 **bold**\n\n```c\nint x = 1;\n```\n[link](https://example.com)";r=Call(core,@"content.copy",@{@"messageId":@"m",@"text":text},nil);NCheck([r[@"text"]isEqual:text]);
 r=Call(core,@"content.select",@{@"messageId":@"m",@"text":@"A🙂B",@"start":@1,@"length":@1},nil);NCheck([r[@"selectedText"]isEqual:@"🙂"]&&[r[@"length"]integerValue]==2);Call(core,@"content.select",@{@"messageId":@"m",@"text":@"x",@"start":@1,@"length":@2},@"invalid_request");
 r=Call(core,@"content.present",@{@"messageId":@"m",@"text":text,@"format":@"markdown"},nil);BOOL code=NO,link=NO;for(NSDictionary*b in r[@"blocks"]){code|=[b[@"kind"]isEqual:@"code"];link|=[b[@"kind"]isEqual:@"link"];}NCheck(code&&link);NSArray*accessible=CGXAccessibleContent(r,NULL);NCheck(accessible.count>0);Call(core,@"content.accessibility",@{@"messageId":@"m",@"elements":accessible},nil);
 NSDictionary*control=CGXAccessibleControl(@"remove-file",@"Удалить вложение",@"",@"remove",NO,YES,NULL);NCheck([control[@"traits"]containsObject:@"disabled"]);Call(core,@"content.accessibility",@{@"messageId":@"media",@"elements":@[control]},nil);NCheck(CGXAccessibleControl(@"bad",@"bad",@"",@"execute-code",YES,NO,NULL)==nil);
 NSString*original=NewID();NSDictionary*request=Send(original);Call(core,@"messages.newDraft",@{@"draftId":request[@"draftId"],@"parentMessageId":UID,@"modelId":@"web-current",@"temporary":@NO},nil);Mode(send,@"rejected");Call(core,@"messages.send",request,@"network_unavailable");NSUInteger calls=send->calls;NSString*retry=NewID();Call(core,@"messages.retry",@{@"operationId":retry,@"previousOperationId":original},@"network_unavailable");NCheck(send->calls==calls+1);Mode(send,@"success");NSString*retry2=NewID();r=Call(core,@"messages.retry",@{@"operationId":retry2,@"previousOperationId":retry},nil);NCheck([r[@"persisted"]boolValue]);NCheck([send->last[@"text"]isEqual:request[@"text"]]&&[send->last[@"operationId"]isEqual:retry2]);
 // Completed retry releases the SAME draft through Core validation, not early.
 Call(core,@"messages.newDraft",@{@"draftId":request[@"draftId"],@"parentMessageId":UID,@"modelId":@"web-current",@"temporary":@NO},nil);Call(core,@"messages.retry",@{@"operationId":retry2,@"previousOperationId":retry},@"duplicate_operation");
 NSUInteger afterRetry=send->calls;NSString*stale=NewID();Call(core,@"messages.retry",@{@"operationId":stale,@"previousOperationId":original},@"invalid_operation_state");Call(core,@"messages.retry",@{@"operationId":NewID(),@"previousOperationId":stale},@"invalid_operation_state");NCheck(send->calls==afterRetry);
 Mode(send,@"uncertain");NSString*uncertain=NewID();Call(core,@"messages.send",Send(uncertain),@"network_unavailable");calls=send->calls;Call(core,@"messages.retry",@{@"operationId":NewID(),@"previousOperationId":uncertain},@"invalid_operation_state");NCheck(send->calls==calls);
 Mode(send,@"pending");NSString*active=NewID();__block BOOL sendEnded=NO;[core perform:@"messages.send"parameters:Send(active)event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]);sendEnded=YES;}];NCheck(!sendEnded);NCheck([outer bindConduitToken:@"fixture-private-conduit"operation:active context:@{@"key":@"fixture-owner-workspace",@"generation":core.diagnostics[@"generation"]}]);
 Mode(HTTP,@"pending");__block BOOL stopped=NO;[core perform:@"messages.stop"parameters:@{@"operationId":active}event:nil completion:^(NSDictionary*v,NSError*e){NCheck(!e&&[v[@"serverStopConfirmed"]boolValue]&&[v[@"localConsumptionStopped"]boolValue]&&![v[@"persisted"]boolValue]);stopped=YES;}];NCheck(!stopped&&!sendEnded);NCheck([HTTP->last.URL.path isEqual:@"/backend-api/stop_conversation"]);NSDictionary*body=[NSJSONSerialization JSONObjectWithData:HTTP->last.HTTPBody options:0 error:NULL];NCheck([body[@"conversation_id"]isEqual:CID]&&[body[@"exclude_async_types"]isEqual:@[]]);NCheck([[HTTP->last valueForHTTPHeaderField:@"x-conduit-token"]isEqual:@"fixture-private-conduit"]);NSUInteger network=HTTP->calls;Call(core,@"messages.stop",@{@"operationId":active},@"duplicate_operation");NCheck(HTTP->calls==network);[HTTP resolve];NCheck(stopped&&sendEnded);
 // A rejected Stop leaves the original stream alive. A late acknowledgement
 // for an older stream never closes a later Send.
 NSString*older=NewID();__block BOOL olderEnded=NO;
 id<CGXAPITask>olderTask=[core perform:@"messages.send" parameters:Send(older) event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]);olderEnded=YES;}];
 Mode(HTTP,@"challenge");Call(core,@"messages.stop",@{@"operationId":older},@"service_challenge");NCheck(!olderEnded);[olderTask cancel];NCheck(olderEnded);
 NSString*oldID=NewID();__block BOOL oldEnded=NO;
 id<CGXAPITask>oldTask=[core perform:@"messages.send" parameters:Send(oldID) event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck(e!=nil);oldEnded=YES;}];
 Mode(HTTP,@"pending");__block BOOL lateStop=NO;
 [core perform:@"messages.stop" parameters:@{@"operationId":oldID} event:nil completion:^(NSDictionary*v,NSError*e){NCheck(!e&&[v[@"serverStopConfirmed"]boolValue]&&![v[@"localConsumptionStopped"]boolValue]);lateStop=YES;}];
 [oldTask cancel];NCheck(oldEnded);NSString*newer=NewID();__block BOOL newerEnded=NO;
 id<CGXAPITask>newerTask=[core perform:@"messages.send" parameters:Send(newer) event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck(e!=nil);newerEnded=YES;}];
 [HTTP resolve];NCheck(lateStop&&!newerEnded);
 // Core cancellation must preserve a possible remote dispatch classification.
 __block BOOL stopCancelled=NO;
 id<CGXAPITask>stopTask=[core perform:@"messages.stop" parameters:@{@"operationId":newer} event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);stopCancelled=YES;}];
 [stopTask cancel];NCheck(stopCancelled&&!newerEnded);[HTTP resolve];NCheck(!newerEnded);[newerTask cancel];NCheck(newerEnded);
 // A server-observed conversation ID is enough before any assistant ID/text.
 Mode(send,@"pending-no-assistant");Mode(HTTP,@"success");NSString*beforeText=NewID();__block BOOL earlyEnded=NO;
 [core perform:@"messages.send" parameters:Send(beforeText) event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]);earlyEnded=YES;}];
 r=Call(core,@"messages.stop",@{@"operationId":beforeText},nil);NCheck(earlyEnded&&[r[@"serverStopConfirmed"]boolValue]);
 // Recording and transcription are separate explicit operations; no Send.
 Mode(HTTP,@"success");r=Call(core,@"dictation.start",@{@"recordingId":RID,@"maxDurationMS":@1000},nil);NCheck([r[@"state"]isEqual:@"recording"]&&rec->starts==1);Call(core,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":RID,@"assetId":RID},@"invalid_operation_state");r=Call(core,@"dictation.stop",@{@"recordingId":RID},nil);NCheck([r[@"state"]isEqual:@"stopped"]&&[r[@"assetId"]isEqual:RID]);calls=send->calls;NSString*transcribe=NewID();r=Call(core,@"dictation.transcribe",@{@"operationId":transcribe,@"recordingId":RID,@"assetId":RID},nil);NCheck([r[@"text"]isEqual:@"Проверка диктовки 🙂"]&&[r[@"editable"]boolValue]&&![r[@"insertedIntoDraft"]boolValue]);NCheck(send->calls==calls);NCheck([HTTP->last.URL.path isEqual:@"/backend-api/transcribe"]);NCheck([HTTP->last.HTTPBody rangeOfData:WAV()options:0 range:NSMakeRange(0,HTTP->last.HTTPBody.length)].location!=NSNotFound);Call(core,@"dictation.transcribe",@{@"operationId":transcribe,@"recordingId":RID,@"assetId":RID},@"duplicate_operation");
 network=HTTP->calls;r=Call(core,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":RID,@"assetId":RID},nil);NCheck([r[@"editable"]boolValue]&&HTTP->calls==network);rec->cancelFails=YES;Call(core,@"dictation.cancel",@{@"recordingId":RID},@"storage_failure");NCheck([outer.diagnostics[@"hasOwnedRecording"]boolValue]);rec->cancelFails=NO;Call(core,@"dictation.cancel",@{@"recordingId":RID},nil);
 NSString*r2=NewID().lowercaseString;Call(core,@"dictation.start",@{@"recordingId":r2,@"maxDurationMS":@500},nil);Call(core,@"dictation.stop",@{@"recordingId":r2},nil);
 Mode(HTTP,@"no-dispatch");NSString*failed=NewID();Call(core,@"dictation.transcribe",@{@"operationId":failed,@"recordingId":r2,@"assetId":r2},@"network_unavailable");Mode(HTTP,@"success");r=Call(core,@"dictation.retry",@{@"operationId":NewID(),@"priorOperationId":failed,@"recordingId":r2},nil);NCheck([r[@"editable"]boolValue]);Call(core,@"dictation.cancel",@{@"recordingId":r2},nil);
 NSString*r3=NewID().lowercaseString;Call(core,@"dictation.start",@{@"recordingId":r3,@"maxDurationMS":@500},nil);Call(core,@"dictation.stop",@{@"recordingId":r3},nil);
 Mode(HTTP,@"uncertain");NSString*lost=NewID();Call(core,@"dictation.transcribe",@{@"operationId":lost,@"recordingId":r3,@"assetId":r3},@"network_unavailable");network=HTTP->calls;Call(core,@"dictation.retry",@{@"operationId":NewID(),@"priorOperationId":lost,@"recordingId":r3},@"invalid_operation_state");Call(core,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":r3,@"assetId":r3},@"invalid_operation_state");NCheck(HTTP->calls==network);Call(core,@"dictation.cancel",@{@"recordingId":r3},nil);NCheck(rec->identifier==nil);
 // Cancelling an explicit safe ASR retry makes its dispatch uncertain forever,
 // including for a new operation ID after restart/context renewal.
 NSString*r4=NewID().lowercaseString;Call(core,@"dictation.start",@{@"recordingId":r4,@"maxDurationMS":@500},nil);Call(core,@"dictation.stop",@{@"recordingId":r4},nil);
 Mode(HTTP,@"no-dispatch");NSString*safeFailure=NewID();Call(core,@"dictation.transcribe",@{@"operationId":safeFailure,@"recordingId":r4,@"assetId":r4},@"network_unavailable");
 Mode(HTTP,@"pending");__block BOOL retryCancelled=NO;NSString*cancelledRetry=NewID();
 id<CGXAPITask>retryTask=[core perform:@"dictation.retry" parameters:@{@"operationId":cancelledRetry,@"priorOperationId":safeFailure,@"recordingId":r4} event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);retryCancelled=YES;}];
 [retryTask cancel];NCheck(retryCancelled);[HTTP resolve];network=HTTP->calls;
 Call(core,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":r4,@"assetId":r4},@"invalid_operation_state");NCheck(network==HTTP->calls);Call(core,@"dictation.cancel",@{@"recordingId":r4},nil);
 // Recording cancellation also terminates its pending transcription.
 NSString*r5=NewID().lowercaseString;Call(core,@"dictation.start",@{@"recordingId":r5,@"maxDurationMS":@500},nil);Call(core,@"dictation.stop",@{@"recordingId":r5},nil);Mode(HTTP,@"pending");__block BOOL captureCancelled=NO;
 [core perform:@"dictation.transcribe" parameters:@{@"operationId":NewID(),@"recordingId":r5,@"assetId":r5} event:nil completion:^(NSDictionary*v,NSError*e){(void)v;NCheck([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);captureCancelled=YES;}];
 Call(core,@"dictation.cancel",@{@"recordingId":r5},nil);NCheck(captureCancelled);[HTTP resolve];
 // Simulate a new process with the same owner's finalized recorder snapshot.
 NSString*recovered=NewID().lowercaseString;Call(core,@"dictation.start",@{@"recordingId":recovered,@"maxDurationMS":@500},nil);Call(core,@"dictation.stop",@{@"recordingId":recovered},nil);
 NineSend*savedSend;NineHTTP*savedHTTP;NineRecorder*savedRecorder;CGXChatOperationControls*savedOuter;Store*savedStore;
 CGXAPICore*restored=Compose(registry,directory,[NSSet setWithObject:@"transcribe"],&savedSend,&savedHTTP,&savedRecorder,&savedOuter,&savedStore);
 [savedRecorder start:recovered maxDurationMS:500 error:NULL];[savedRecorder stop];Mode(savedHTTP,@"success");
 NSDictionary*recoveredResult=Call(restored,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":recovered,@"assetId":recovered},nil);NCheck([recoveredResult[@"editable"]boolValue]&&savedHTTP->calls==1&&savedRecorder->starts==1);
 Call(restored,@"dictation.cancel",@{@"recordingId":recovered},nil);[savedOuter deactivate];Call(core,@"dictation.cancel",@{@"recordingId":recovered},nil);
 // Real session provider writes the durable local logout barrier.
 r=Call(core,@"auth.logout",@{},nil);NCheck([r[@"state"]isEqual:@"signed_out"]&&[store->value[@"state"]isEqual:@"signed_out"]);NCheck([outer.diagnostics.description rangeOfString:@"fixture-private-conduit"].location==NSNotFound);
 [outer deactivate];
 // Default capabilities cannot dispatch even a source-known remote candidate.
 NSString*other=[directory stringByAppendingString:@"-disabled"];CGXAPICore*c2=Compose(registry,other,[NSSet set],&send,&HTTP,&rec,&outer,&store);Call(c2,@"messages.stop",@{@"operationId":NewID()},@"capability_unverified");Call(c2,@"dictation.transcribe",@{@"operationId":NewID(),@"recordingId":RID,@"assetId":RID},@"capability_unverified");NCheck(HTTP->calls==0);[outer deactivate];
}
#ifndef CGX_CONTROLS_FIXTURE_NO_MAIN
int main(int argc,char**argv){@autoreleasepool{if(argc!=3)return 2;NSData*d=[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];NSDictionary*r=[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];NCheck(r!=nil);NSData*wave=WAV();NCheck([CGXDictationWAVInfo(wave,NULL)[@"durationMS"]integerValue]==10);NSMutableData*bad=[[wave mutableCopy]autorelease];((unsigned char*)bad.mutableBytes)[20]=3;NCheck(CGXDictationWAVInfo(bad,NULL)==nil);NCheck(CGXDictationTranscriptionRequest(wave,@"bad\r\nheader",NULL)==nil);NCheck(CGXDictationWAVInfo([wave subdataWithRange:NSMakeRange(0,wave.length-1)],NULL)==nil);
 NSMutableData*stereo=[[wave mutableCopy]autorelease];((unsigned char*)stereo.mutableBytes)[22]=2;NCheck(CGXDictationWAVInfo(stereo,NULL)==nil);
 NSMutableData*longWave=[[wave subdataWithRange:NSMakeRange(0,44)]mutableCopy];[longWave increaseLengthBy:60*16000*2+2];unsigned char*lp=longWave.mutableBytes;uint32_t sizes[2]={(uint32_t)longWave.length-8,(uint32_t)longWave.length-44};for(NSUInteger j=0;j<4;j++){lp[4+j]=(unsigned char)(sizes[0]>>(8*j));lp[40+j]=(unsigned char)(sizes[1]>>(8*j));}NCheck(CGXDictationWAVInfo(longWave,NULL)==nil);[longWave release];
 NCheck(CGXStopGenerationRequest(CID,@"token\r\nInjected: yes",NULL)==nil);
 Run(r,[NSString stringWithUTF8String:argv[2]]);printf("OPERATION_CONTROLS_REPLAY_OK checks=%lu\n",(unsigned long)nineChecks);return 0;}}

#endif
