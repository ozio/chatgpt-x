#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#import "../../ios/api/chat-interactions/CGXChatInteractionProvider.h"
#import "../../ios/api/chat-interactions/CGXChatInteractionPolicy.h"
#import "../../ios/api/chat-interactions/CGXChatInteractionCore.h"
#import "../../ios/api/CGXAPIOperations.h"
static NSUInteger checks;
#define Check(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"Chat interaction fixture failed line%d\n",__LINE__);exit(1);}}while(0)
static NSString*ID(void){CFUUIDRef v=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,v)autorelease];CFRelease(v);return s.lowercaseString;}
static NSDictionary*Ctx(CGXAPICore*c){return@{@"key":@"fixture-scope",@"generation":[c diagnostics][@"generation"]};}
@interface CGXChatInteractionTestTask:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation CGXChatInteractionTestTask
- (void)cancel{cancelled=YES;}
@end
@interface CGXChatInteractionTestNext:NSObject<CGXAPIProvider>{@public NSUInteger executes,validated,released;CGXAPICore*reenter;NSDictionary*lastParameters;NSString*lastOperation;}@end
@implementation CGXChatInteractionTestNext
- (id<CGXAPITask>)execute:(NSString*)o parameters:(NSDictionary*)p context:(NSDictionary*)c event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)c;(void)e;[lastParameters release];lastParameters=[p retain];[lastOperation release];lastOperation=[o retain];executes++;if([o isEqual:@"messages.send"])r(nil,CGXAPIErrorWithStage(CGXAPIError(@"unknown_wire_shape",@"none"),@"M2"));else if(r)r(@{@"ok":@YES},nil);return[[[CGXChatInteractionTestTask alloc]init]autorelease];}
- (void)didValidate:(NSString*)o result:(NSDictionary*)r context:(NSDictionary*)c{(void)o;(void)r;(void)c;validated++;if(reenter)[reenter setContextKey:@"other"];}
- (void)releaseCompletedDraft:(NSString*)d context:(NSDictionary*)c{(void)d;(void)c;released++;}
- (void)dealloc{[lastParameters release];[lastOperation release];[super dealloc];}
@end
@interface CGXChatInteractionTestHTTP:NSObject<CGXSessionRequestTransport>{@public BOOL hold,uncertain,background,backgroundError;NSUInteger requests,writes,status;CGXAPIReply pending;CGXChatInteractionTestTask*task;CGXAPIOperations*journal;NSString*operationId,*scope;dispatch_semaphore_t semaphore;}
- (void)resolve;
@end
@implementation CGXChatInteractionTestHTTP
- (id)init{if((self=[super init]))status=200;return self;}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 Check(NSThread.isMainThread&&CGXChatInteractionAllowedRequest(r));Check(![r valueForHTTPHeaderField:@"Authorization"]&&![r valueForHTTPHeaderField:@"Cookie"]);requests++;BOOL write=![r.HTTPMethod isEqual:@"GET"];if(write){writes++;if(operationId)Check([[[journal record:operationId scope:scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);}
 [task release];task=[CGXChatInteractionTestTask new];if(uncertain&&write){reply(nil,CGXAPIError(@"network_unavailable",@"possible"));return task;}
 id json=@{@"private_canary":@"PRIVATE_WIRE_CANARY"};NSString*path=r.URL.path;
 if([path isEqual:@"/backend-api/prompt_library"]||[path isEqual:@"/backend-api/prompt_library/"])json=@{@"items":@[@{@"id":@"prompt-one",@"title":@"Explain a topic",@"prompt":@"Explain **astronomy**",@"destination":@"chat",@"auto_send":@YES}],@"ui_style":@"two_line"};
 NSMutableDictionary*v=[NSMutableDictionary dictionaryWithDictionary:@{@"status":@(write?status:200),@"json":json}];
 if([r.URL.path isEqual:@"/backend-api/conversation/message_feedback"]&&[r.HTTPMethod isEqual:@"POST"]){id b=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];if(![b[@"rating"]isEqual:@"thumbsDown"]){fprintf(stderr,"FEEDBACK_RATING_NEGATIVE_CONTROL_CAUGHT\n");exit(3);}Check([b[@"conversation_id"]isEqual:@"11111111-1111-4111-8111-111111111111"]&&[b[@"text"]isEqual:@"Please improve **facts**"]);}
 if(background){BOOL fail=backgroundError;NSMutableString*code=[NSMutableString stringWithString:@"network_unavailable"],*sent=[NSMutableString stringWithString:@"possible"];NSError*failure=[NSError errorWithDomain:@"fixture"code:1 userInfo:@{@"code":code,@"dispatch":sent}];dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{NSAutoreleasePool*pool=[NSAutoreleasePool new];reply(fail?nil:v,fail?failure:nil);v[@"status"]=@500;[code setString:@"poisoned_error"];[sent setString:@"none"];reply(fail?nil:v,fail?failure:nil);if(semaphore)dispatch_semaphore_signal(semaphore);[pool drain];});}else if(hold){[pending release];pending=[reply copy];}else{reply(v,nil);reply(v,nil);}return task;
}
- (void)resolve{CGXAPIReply cb=[[pending copy]autorelease];[pending release];pending=nil;if(cb){cb(@{@"status":@200,@"json":@{}},nil);cb(@{@"status":@200,@"json":@{}},nil);}}
- (void)dealloc{[pending release];[task release];[super dealloc];}
@end
static NSDictionary*Feedback(void){return@{@"operationId":ID(),@"conversationId":@"11111111-1111-4111-8111-111111111111",@"messageId":@"22222222-2222-4222-8222-222222222222",@"rating":@"thumbsDown",@"text":@"Please improve **facts**",@"tags":@[@"incorrect"],@"consentToSendFeedback":@YES};}
static NSDictionary*Invoke(id<CGXAPIProvider>provider,NSString*op,NSDictionary*p,NSDictionary*ctx,NSString*code){__block NSUInteger count=0;__block NSDictionary*out=nil;[provider execute:op parameters:p context:ctx event:nil completion:^(NSDictionary*r,NSError*e){count++;Check(NSThread.isMainThread);if(code)Check([e.userInfo[@"code"]isEqual:code]);else Check(!e);out=[r retain];}];Check(count==1);return[out autorelease];}
static void Wait(BOOL(^condition)(void)){NSDate*until=[NSDate dateWithTimeIntervalSinceNow:3];while(!condition()){Check(until.timeIntervalSinceNow>0);[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];}}
static NSDictionary*CoreInvoke(CGXAPICore*core,NSString*op,NSDictionary*p,NSString*code){__block NSUInteger count=0;__block NSDictionary*out=nil;[core perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){count++;Check(NSThread.isMainThread);if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"op%s expected%s got%s\n",op.UTF8String,code.UTF8String,[e.userInfo[@"code"]UTF8String]);Check([e.userInfo[@"code"]isEqual:code]);}else{if(e)fprintf(stderr,"op%s error%s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String]);Check(!e);}out=[r retain];}];Check(count==1);return[out autorelease];}
static void MarkdownBoundaries(CGXChatInteractionCore*core,CGXChatInteractionTestHTTP*http){
 NSUInteger before=http->requests;
 for(NSString*unit in @[@"x",@"界",@"\n"]){
  NSString*text=[unit stringByPaddingToLength:65536 withString:unit startingAtIndex:0];Check(text.length==65536);
  Check(!CGXAPIJSONSnapshot(@{@"markdown":text},65536)&&CGXAPIJSONSnapshot(@{@"markdown":text},512*1024));
  __block NSUInteger count=0;[core perform:@"chat.copyMarkdown"parameters:@{@"markdown":text}event:nil completion:^(NSDictionary*r,NSError*e){count++;if(e||![r[@"markdown"]isEqual:text]){fprintf(stderr,"MARKDOWN_BOUNDARY_NEGATIVE_CONTROL_CAUGHT\n");exit(15);}Check(NSThread.isMainThread&&[r[@"markdown"]length]==65536);}];Check(count==1);
  CoreInvoke(core,@"chat.copyMarkdown",@{@"markdown":[text stringByAppendingString:unit]},@"invalid_request");
 }
 Check(http->requests==before);
}
static void Suggestions(CGXAPICore *core, CGXChatInteractionTestHTTP *http){
 http->operationId=nil;NSDictionary *r=CoreInvoke(core,@"compose.suggestions",@{},nil);NSDictionary*selected=CoreInvoke(core,@"compose.suggestions.select",@{@"catalogId":r[@"catalogId"],@"suggestionId":@"prompt-one"},nil);Check([selected[@"prompt"]isEqual:@"Explain **astronomy**"]&&[selected[@"sent"]isEqual:@NO]);CoreInvoke(core,@"compose.suggestions.select",@{@"catalogId":ID(),@"suggestionId":@"prompt-one"},@"invalid_request");
 NSMutableDictionary*bad=[[Feedback()mutableCopy]autorelease];bad[@"operationId"]=[bad[@"operationId"]uppercaseString];CoreInvoke(core,@"chat.feedback.set",bad,@"invalid_request");
}
int main(int argc,const char**argv){@autoreleasepool{
 Check(argc==4);NSDictionary*base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]]options:0 error:NULL],*ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[2]]]options:0 error:NULL];NSString*dir=[NSString stringWithUTF8String:argv[3]];NSError*e=nil;NSDictionary*reg=CGXChatInteractionRegistry(base,ext,&e);Check(reg&&!e);NSMutableSet*caps=[NSMutableSet set];for(NSDictionary*op in ext[@"operations"])[caps addObject:op[@"id"]];CGXChatInteractionTestNext*next=[[[CGXChatInteractionTestNext alloc]init]autorelease];CGXChatInteractionTestHTTP*http=[[[CGXChatInteractionTestHTTP alloc]init]autorelease];NSString*jdir=[dir stringByAppendingPathComponent:@"leaf"];CGXChatInteractionProvider*p=[[[CGXChatInteractionProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:jdir capabilities:caps error:&e]autorelease];Check(p&&!e);CGXChatInteractionCore*core=[[[CGXChatInteractionCore alloc]initWithRegistry:reg provider:p journalDirectory:[dir stringByAppendingPathComponent:@"core"]error:&e]autorelease];Check(core&&!e);[core setContextKey:@"fixture-scope"];NSDictionary*ctx=Ctx(core);Check([p bindIdentity:@{@"accountId":@"fixture-account",@"userId":@"fixture-user"}context:ctx]);
 http->journal=[[[CGXAPIOperations alloc]initWithDirectory:jdir error:&e]autorelease];http->scope=@"fixture-scope";
 Invoke(p,@"chat.copyMarkdown",@{@"markdown":@"initial scope"},ctx,nil);NSMutableString*largeBody=[NSMutableString stringWithCapacity:131072];for(NSUInteger i=0;i<131072;i++)[largeBody appendString:@"x"];NSMutableDictionary*largeInput=[NSMutableDictionary dictionaryWithObject:largeBody forKey:@"body"];NSMutableString*largeOperation=[NSMutableString stringWithString:@"unowned.large"];__block NSUInteger largeCallbacks=0;__block BOOL largeError=NO;[p execute:largeOperation parameters:largeInput context:ctx event:nil completion:^(NSDictionary*v,NSError*error){(void)v;largeCallbacks++;largeError=error!=nil;}];if(largeError||largeCallbacks!=1||[next->lastParameters[@"body"]length]!=131072){fprintf(stderr,"LARGE_FORWARD_REQUEST_NEGATIVE_CONTROL_CAUGHT\n");return 12;}[largeBody setString:@"poisoned"];[largeOperation setString:@"poisoned"];Check([next->lastParameters[@"body"]length]==131072&&[next->lastOperation isEqual:@"unowned.large"]);
 MarkdownBoundaries(core,http);
 __block NSUInteger stageReplies=0;
 [p execute:@"messages.send" parameters:@{} context:ctx event:nil completion:^(NSDictionary *result,NSError *error){
  Check(!result&&[error.userInfo[@"stage"]isEqual:@"M2"]&&[error.userInfo[@"dispatch"]isEqual:@"none"]);
  stageReplies++;
 }];
 Check(stageReplies==1);

 NSDictionary*f=Feedback();http->operationId=f[@"operationId"];NSDictionary*r=Invoke(p,@"chat.feedback.set",f,ctx,nil);Check([r[@"completed"]isEqual:@YES]&&[r.description rangeOfString:@"PRIVATE_WIRE_CANARY"].location==NSNotFound&&http->writes==1);Invoke(p,@"chat.feedback.set",f,ctx,@"duplicate_operation");Check(http->writes==1);
 http->status=403;f=Feedback();http->operationId=f[@"operationId"];Invoke(p,@"chat.feedback.set",f,ctx,@"service_challenge");Check([[[http->journal record:f[@"operationId"]scope:http->scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);http->status=200;
 http->uncertain=YES;f=Feedback();http->operationId=f[@"operationId"];Invoke(p,@"chat.feedback.set",f,ctx,@"network_unavailable");Invoke(p,@"chat.feedback.set",f,ctx,@"duplicate_operation");http->uncertain=NO;
 http->hold=YES;f=Feedback();http->operationId=f[@"operationId"];__block NSUInteger callbacks=0;id<CGXAPITask>task=[p execute:@"chat.feedback.set"parameters:f context:ctx event:nil completion:^(NSDictionary*v,NSError*error){(void)v;Check([error.userInfo[@"code"]isEqual:@"cancelled"]);callbacks++;}];[task cancel];Check(callbacks==1&&[p diagnostics][@"activeCount"]!=nil);[http resolve];Check(callbacks==1);http->hold=NO;
 NSMutableString*markdown=[NSMutableString stringWithString:@"# Original\n\n**bold** + `code`"],*op=[NSMutableString stringWithString:@"chat.copyMarkdown"];__block NSUInteger coreCallbacks=0;[core perform:op parameters:@{@"markdown":markdown}event:nil completion:^(NSDictionary*v,NSError*error){Check(!error&&[v[@"markdown"]isEqual:markdown]);coreCallbacks++;}];Check(coreCallbacks==1);[op setString:@"poison"];
 http->background=YES;f=Feedback();http->operationId=f[@"operationId"];http->semaphore=dispatch_semaphore_create(0);__block BOOL done=NO;[p execute:@"chat.feedback.set"parameters:f context:ctx event:nil completion:^(NSDictionary*v,NSError*error){if(!NSThread.isMainThread){fprintf(stderr,"HTTP_CALLBACK_QUEUE_NEGATIVE_CONTROL_CAUGHT\n");exit(6);}if(error){fprintf(stderr,"HTTP_RESULT_SNAPSHOT_NEGATIVE_CONTROL_CAUGHT\n");exit(7);}Check([v[@"completed"]isEqual:@YES]);done=YES;}];Check(dispatch_semaphore_wait(http->semaphore,dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC))==0);Wait(^BOOL{return done;});dispatch_release(http->semaphore);http->semaphore=NULL;http->background=NO;
 http->background=YES;http->backgroundError=YES;f=Feedback();http->operationId=f[@"operationId"];http->semaphore=dispatch_semaphore_create(0);done=NO;[core perform:@"chat.feedback.set"parameters:f event:nil completion:^(NSDictionary*v,NSError*error){if(v||![error.userInfo[@"code"]isEqual:@"network_unavailable"]||![error.userInfo[@"dispatch"]isEqual:@"possible"]){fprintf(stderr,"MUTABLE_ERROR_SNAPSHOT_NEGATIVE_CONTROL_CAUGHT\n");exit(13);}Check(NSThread.isMainThread);done=YES;}];Check(dispatch_semaphore_wait(http->semaphore,dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC))==0);Wait(^BOOL{return done;});dispatch_release(http->semaphore);http->semaphore=NULL;http->background=NO;http->backgroundError=NO;
 Suggestions(core,http);
 NSUInteger retiredRequests=http->requests, forwardedRequests=next->executes;
 Check(!CGXChatInteractionCommand(@"groups.create"));
 Check(!CGXChatInteractionAllowedRequest([NSURLRequest requestWithURL:[NSURL URLWithString:@"https://chatgpt.com/backend-api/calpico/chatgpt/rooms?limit=1"]]));
 CoreInvoke(core,@"groups.create",@{@"operationId":ID(),@"name":@"Retired group",@"memberIds":@[]},@"invalid_request");
 Check(http->requests==retiredRequests&&next->executes==forwardedRequests);
 // Unknown-operation observation must revoke the old native identity first.
 NSDictionary*other=@{@"key":@"other",@"generation":@3};__block NSUInteger unknownCallbacks=0;[p execute:@"unowned.operation"parameters:@{}context:other event:nil completion:^(NSDictionary*v,NSError*error){(void)v;Check(!error);unknownCallbacks++;}];NSUInteger before=http->requests;__block NSString*failure=nil;[p execute:@"chat.feedback.set"parameters:Feedback()context:ctx event:nil completion:^(NSDictionary*v,NSError*error){(void)v;failure=error.userInfo[@"code"];}];if(![failure isEqual:@"owner_mismatch"]||http->requests!=before){fprintf(stderr,"FORWARDED_CONTEXT_NEGATIVE_CONTROL_CAUGHT\n");return 4;}Check(unknownCallbacks==1);
 Check([p bindIdentity:@{@"accountId":@"fixture-account",@"userId":@"fixture-user"}context:ctx]);[p didValidate:@"unowned"result:@{}context:other];Invoke(p,@"chat.copyMarkdown",@{@"markdown":@"x"},other,@"owner_mismatch");Check(next->validated>=1);
 Check([p bindIdentity:@{@"accountId":@"fixture-account",@"userId":@"fixture-user"}context:ctx]);[p releaseCompletedDraft:@"draft"context:other];Invoke(p,@"chat.copyMarkdown",@{@"markdown":@"x"},other,@"owner_mismatch");Check(next->released==1);
 Check([p bindIdentity:@{@"accountId":@"fixture-account",@"userId":@"fixture-user"}context:ctx]);next->reenter=core;__block BOOL stale=NO;[core perform:@"chat.copyMarkdown"parameters:@{@"markdown":@"x"}event:nil completion:^(NSDictionary*v,NSError*error){Check(!v&&[error.userInfo[@"code"]isEqual:@"stale_context"]);stale=YES;}];Check(stale);next->reenter=nil;
 CGXChatInteractionProvider*empty=[[[CGXChatInteractionProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:[dir stringByAppendingPathComponent:@"empty"]capabilities:nil error:&e]autorelease];Check(empty);Invoke(empty,@"chat.copyMarkdown",@{@"markdown":@"x"},ctx,@"capability_unverified");Check([p diagnostics][@"activeCount"]&&[[p diagnostics][@"automaticReplay"]isEqual:@NO]);
 printf("CHAT_INTERACTIONS_REPLAY_OK checks=%lu writes=%lu\n",(unsigned long)checks,(unsigned long)http->writes);return 0;
}}
