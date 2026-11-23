#import "../../ios/api/voice-realtime/CGXRealtimeVoiceProvider.h"
#import "../../ios/api/voice-realtime/CGXRealtimeNetwork.h"
#import "../../ios/api/CGXAPIWebAdapter.h"
#import "../../ios/voice/CGXRealtimeRuntime.h"
#define C(...) do{if(!(__VA_ARGS__)){fprintf(stderr,"provider:%d\n",__LINE__);exit(1);}}while(0)
static NSString*CID=@"11111111-1111-4111-8111-111111111111";static NSUInteger connects,history;static BOOL rateLimit,late;static CGXAPIReply held;static NSDictionary*lastSession;
@interface Done:NSObject<CGXAPITask>@end
@implementation Done
- (void)cancel{}
@end
@implementation CGXAPIWebAdapter
- (NSString*)contextKey{return @"fixture";}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)args context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)op;(void)args;(void)ctx;(void)event;reply(nil,CGXAPIError(@"capability_unverified",@"none"));return nil;}
@end
@interface Core:CGXAPICore@end
@implementation Core
- (NSDictionary*)diagnostics{return@{@"generation":@1};}
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{(void)p;(void)event;if([op isEqual:@"voice.settings.get"])reply(@{@"voiceId":@"glimmer",@"voiceEnabled":@YES,@"language":@"ru"},nil);else if([op isEqual:@"history.get"]){history++;reply(@{@"id":CID,@"currentNode":@"22222222-2222-4222-8222-222222222222"},nil);}else C(NO);return[[[Done alloc]init]autorelease];}
@end
static CGXRealtimeRuntime*runtime;
@interface CGXRealtimeRuntime(){BOOL _mic,_output,_active;void(^_events)(NSDictionary*);}
- (void)emit:(NSDictionary*)event;
@end
@implementation CGXRealtimeRuntime
- (id)init{if((self=[super init]))runtime=self;return self;}
- (void)offer:(void(^)(NSString*,NSError*))reply{reply(@"v=0\r\nfixture\r\n",nil);}
- (void)connect:(NSString*)answer event:(void(^)(NSDictionary*))event ready:(void(^)(void))ready failure:(void(^)(NSString*))failure{(void)answer;(void)failure;_events=[event copy];_active=YES;ready();}
- (void)setMicrophoneMuted:(BOOL)mic outputMuted:(BOOL)output{_mic=mic;_output=output;}
- (void)send:(NSDictionary*)e{C([e[@"type"]isEqual:@"track_state"]);}
- (void)flushOutput{}
- (void)stop{_active=NO;[_events release];_events=nil;}
- (BOOL)isQuiescent{return !_active;}
- (NSDictionary*)diagnostics{return@{@"active":@(_active),@"mic":@(_mic),@"output":@(_output)};}
- (void)emit:(NSDictionary*)event{if(_events)_events(event);}
- (void)dealloc{[self stop];if(runtime==self)runtime=nil;[super dealloc];}
@end
id<CGXAPITask> CGXRealtimeConnect(CGXAPIWebAdapter*a,NSString*roots,NSDictionary*ctx,NSDictionary*session,NSString*offer,CGXAPIReply reply){(void)a;(void)roots;(void)ctx;C([offer hasPrefix:@"v=0"]);connects++;[lastSession release];lastSession=[session copy];if(late){held=[reply copy];}else if(rateLimit)reply(nil,CGXAPIError(@"rate_limited",@"confirmed"));else reply(@{@"sdp":@"fixture"},nil);return[[[Done alloc]init]autorelease];}
static NSDictionary*Call(CGXRealtimeVoiceProvider*p,NSString*op,NSDictionary*args){__block NSDictionary*out=nil;__block NSError*error=nil;[p execute:op parameters:args context:@{@"key":@"fixture",@"generation":@1}event:nil completion:^(NSDictionary*r,NSError*e){out=[r retain];error=[e retain];}];C(!error);C(out);return[out autorelease];}
static void Message(NSString*ID,NSString*role,NSString*status,NSString*text){[runtime emit:@{@"type":@"chat_message_delta",@"payload":@{@"delta":@{@"c":@0,@"p":@"",@"o":@"add",@"v":@{@"message":@{@"id":ID,@"author":@{@"role":role},@"content":@{@"parts":@[@{@"text":text}]},@"status":status}}}}}];}
int main(void){@autoreleasepool{CGXAPIWebAdapter*a=[CGXAPIWebAdapter new];Core*c=[Core new];CGXRealtimeVoiceProvider*p=[[CGXRealtimeVoiceProvider alloc]initWithNext:nil adapter:a roots:@"fixture"];p.core=c;
 NSDictionary*s=Call(p,@"voice.start",@{@"operationId":@"first",@"conversationId":NSNull.null,@"modelId":@"fixture-model",@"voiceId":NSNull.null});NSString*sid=[[s[@"sessionId"]copy]autorelease];NSDictionary*key=@{@"sessionId":sid};C([s[@"state"]isEqual:@"listening"]&&connects==1);C([lastSession[@"voice_mode"]isEqual:@"wingman"]);C([lastSession[@"language_code"]isEqual:@"ru"]);
 [runtime emit:@{@"type":@"conversation_update",@"payload":@{@"conversation_id":CID}}];Message(@"user1",@"user",@"finished_successfully",@"First phrase");Message(@"assistant1",@"assistant",@"in_progress",@"Answer");[runtime emit:@{@"type":@"cgx_audio_activity",@"payload":@{@"active":@YES}}];s=Call(p,@"voice.state",key);C([s[@"state"]isEqual:@"speaking"]&&[s[@"transcript"]count]==1);
 s=Call(p,@"voice.interrupt",key);C([s[@"state"]isEqual:@"listening"]&&[runtime.diagnostics[@"output"]boolValue]);Message(@"assistant1",@"assistant",@"in_progress",@"Old continuation");C([runtime.diagnostics[@"output"]boolValue]);Message(@"assistant1",@"assistant",@"finished_successfully",@"Old final");Message(@"user2",@"user",@"finished_successfully",@"Followup");Message(@"assistant2",@"assistant",@"in_progress",@"New reply");C(![runtime.diagnostics[@"output"]boolValue]);
 s=Call(p,@"voice.mute",@{@"sessionId":sid,@"microphoneMuted":@YES,@"outputMuted":@YES});C([runtime.diagnostics[@"mic"]boolValue]&&[runtime.diagnostics[@"output"]boolValue]);Call(p,@"voice.end",key);C(![runtime.diagnostics[@"active"]boolValue]);NSUInteger n=connects;[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];C(connects==n);
 s=Call(p,@"voice.resume",@{@"sessionId":sid,@"operationId":@"resume"});C(connects==n+1&&history==1&&[lastSession[@"conversation_id"]isEqual:CID]&&[lastSession[@"parent_message_id"]isEqual:@"22222222-2222-4222-8222-222222222222"]);C([s[@"microphoneMuted"]boolValue]);[p pause];C(![runtime.diagnostics[@"active"]boolValue]);rateLimit=YES;s=Call(p,@"voice.resume",@{@"sessionId":sid,@"operationId":@"limited"});C([s[@"state"]isEqual:@"failed"]&&![s[@"canResume"]boolValue]);n=connects;[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];C(n==connects);
 [p deactivate];rateLimit=NO;late=YES;Call(p,@"voice.start",@{@"operationId":@"late",@"conversationId":NSNull.null,@"modelId":@"fixture-model",@"voiceId":NSNull.null});[p deactivate];held(@{@"sdp":@"late"},nil);C(![runtime.diagnostics[@"active"]boolValue]);[held release];held=nil;late=NO;
 for(NSString*code in @[@"rate_limit_exceeded",@"token_expired",@"service_challenge"]){[p deactivate];NSDictionary*opened=Call(p,@"voice.start",@{@"operationId":code,@"conversationId":NSNull.null,@"modelId":@"fixture-model",@"voiceId":NSNull.null});[runtime emit:@{@"type":@"error",@"payload":@{@"error":@{@"code":code}}}];NSDictionary*failed=Call(p,@"voice.state",@{@"sessionId":opened[@"sessionId"]});C([failed[@"state"]isEqual:@"failed"]&&![failed[@"canResume"]boolValue]&&![runtime.diagnostics[@"active"]boolValue]);}
 p.core=nil;[p release];[a release];[c release];[lastSession release];puts("REALTIME_PROVIDER_LIFECYCLE_OK");}return 0;}
