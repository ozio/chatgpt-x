#import "../../ios/api/conversation-content-actions/CGXConversationContent.h"
#import "../../ios/api/CGXAPIHTTP.h"
#import <dispatch/dispatch.h>
static NSUInteger requests=0;static NSInteger mode=0,valueMode=0;static BOOL rpc=NO,canvas=NO;
static NSString*RPCValue(void){return @[@"[]",@"\"text\"",@"false",@"42",@"null",@"{\"error\":\"tool-output\"}"][valueMode];}
static void Check(BOOL ok,NSString*message){if(!ok){fprintf(stderr,"CONTENT_NETWORK_ASSERT %s\n",message.UTF8String);exit(1);}}
@interface ContentAdapter:NSObject{@public NSUInteger generation,cookies;BOOL owner,alter;NSMutableURLRequest*last;NSMutableData*authorizedBody;}
@end
@implementation ContentAdapter
- (id)init{if((self=[super init])){generation=1;owner=YES;}return self;}
- (NSUInteger)credentialGeneration{Check(NSThread.isMainThread,@"generation only on main");return generation;}
- (NSString*)contextKey{Check(NSThread.isMainThread,@"key only on main");return@"owner-account";}
- (BOOL)chatMatchesOwner:(NSString*)user{Check(NSThread.isMainThread,@"owner only on main");return owner&&[user isEqual:@"user-1"];}
- (NSURLRequest*)authorizeChatRequest:(NSURLRequest*)r expectedKey:(NSString*)key{Check([key isEqual:@"owner-account"],@"authorization context");[last release];last=[r mutableCopy];[last setValue:@"Bearer synthetic-fixture"forHTTPHeaderField:@"Authorization"];[authorizedBody release];authorizedBody=[r.HTTPBody mutableCopy];last.HTTPBody=authorizedBody;if(alter)last.URL=[NSURL URLWithString:@"https://evil.example/"];return last;}
- (BOOL)acceptChatCookies:(NSArray*)values expectedKey:(NSString*)key generation:(NSUInteger)expected{Check(NSThread.isMainThread&&expected==generation&&[key isEqual:@"owner-account"]&&[values isEqual:@[@"fixture-cookie"]],@"cookies only current successful owner");cookies++;return YES;}
- (void)dealloc{[last release];[authorizedBody release];[super dealloc];}
@end
static ContentAdapter*currentAdapter;
NSDictionary*CGXAPIHTTPPerform(NSURLRequest*r,NSString*roots,NSSet*hosts,NSDictionary*options,BOOL(^invalid)(void),CGXAPIHTTPHeaders headers,CGXAPIHTTPBytes bytes,NSError**error){
 (void)headers;(void)bytes;(void)error;Check(!NSThread.isMainThread&&[roots isEqual:@"fixture-roots"]&&[hosts isEqual:[NSSet setWithObject:@"chatgpt.com"]]&&[options[@"maxDecodedBytes"]integerValue]==1024*1024,@"private worker transport");requests++;Check(!invalid(),@"valid owner just before dispatch");Check([r.URL.host isEqual:@"chatgpt.com"]&&[r.HTTPMethod isEqual:canvas?@"GET":@"POST"]&&[[r valueForHTTPHeaderField:@"ChatGPT-Account-ID"]isEqual:@"account-1"],@"request semantics frozen");NSDictionary*body=r.HTTPBody?[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL]:nil;if(rpc)Check([body[@"app_uri"]isEqual:@"connectors://fixture_connector"]&&[body[@"method"]isEqual:@"tools/call"],@"native widget wire body");else if(canvas)Check(!r.HTTPBody.length&&[r.URL.path hasSuffix:@"/textdocs"],@"native Canvas GET");else Check([body isEqual:@{@"disableMemory":@YES}],@"mutable body frozen");
 if(mode==4){dispatch_sync(dispatch_get_main_queue(),^{currentAdapter->generation++;});Check(invalid(),@"transport cancellation sees owner generation change");}
 NSData*data=[(rpc?RPCValue():canvas?@"[{\"id\":\"canvas-1\",\"content\":\"text\"}]":@"{}")dataUsingEncoding:NSUTF8StringEncoding];if(mode==3)data=[@"[]"dataUsingEncoding:NSUTF8StringEncoding];if(mode==6)data=[@"{\"success\":false}"dataUsingEncoding:NSUTF8StringEncoding];
 return@{@"status":mode==1?@403:@200,@"certificateVerified":mode==2?@NO:@YES,@"setCookies":mode==7?@[@1]:@[@"fixture-cookie"],@"data":data,@"requestBytesSent":@100};
}
static NSMutableDictionary*Context(void){return[NSMutableDictionary dictionaryWithDictionary:@{@"key":@"owner-account",@"generation":@1,@"accountId":@"account-1",@"userId":@"user-1"}];}
static NSError*Invoke(CGXConversationContentNetwork*n,ContentAdapter*a,BOOL switchBeforeWorker,BOOL mutate){
 currentAdapter=a;__block BOOL done=NO;__block NSError*issue=nil;
 NSURLRequest*source=rpc?CGXConversationContentRequest(@"appRPC",@{@"app_uri":@"connectors://fixture_connector",@"method":@"tools/call",@"params":@{@"name":@"lookup",@"arguments":@{},@"_meta":@{@"openai/connector_id":@"fixture_connector",@"openai/action_name":@"lookup_action",@"openai/link_id":@"link:fixture:owner"}},@"conversation_id":@"00000000-0000-4000-a000-000000000001",@"message_id":@"00000000-0000-4000-a000-000000000002"},@{@"accountId":@"account-1"},NULL):canvas?CGXConversationContentRequest(@"canvas",@{@"conversationId":@"00000000-0000-4000-a000-000000000001"},@{@"accountId":@"account-1"},NULL):CGXConversationContentRequest(@"clear",@{},@{@"accountId":@"account-1"},NULL);NSMutableURLRequest*r=[[source mutableCopy]autorelease];NSMutableData*body=[[r.HTTPBody mutableCopy]autorelease];r.HTTPBody=body;NSMutableDictionary*ctx=Context();
 [n request:r context:ctx completion:^(NSDictionary*result,NSError*e){Check(NSThread.isMainThread,@"reply main");if(result){Check([result[@"status"]isEqual:@200],@"success status");if(rpc){id expected=[NSJSONSerialization JSONObjectWithData:[RPCValue()dataUsingEncoding:NSUTF8StringEncoding]options:NSJSONReadingAllowFragments error:NULL];Check([result[@"json"]isEqual:expected],@"arbitrary native widget JSONValue preserved");}if(canvas)Check([result[@"json"]isKindOfClass:NSArray.class],@"bare Canvas array preserved");}issue=[e retain];done=YES;}];
 if(switchBeforeWorker)a->generation++;
 if(mutate){[body setLength:0];r.URL=[NSURL URLWithString:@"https://evil.example/changed"];r.HTTPMethod=@"DELETE";[r setValue:@"other-account"forHTTPHeaderField:@"ChatGPT-Account-ID"];ctx[@"accountId"]=@"other-account";ctx[@"userId"]=@"other-user";a->last.URL=r.URL;[a->authorizedBody setLength:0];}
 NSDate*limit=[NSDate dateWithTimeIntervalSinceNow:3];while(!done&&[limit timeIntervalSinceNow]>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];Check(done,@"bounded network fixture completion");return[issue autorelease];
}
int main(void){@autoreleasepool{ContentAdapter*a=[[[ContentAdapter alloc]init]autorelease];CGXConversationContentNetwork*n=[[[CGXConversationContentNetwork alloc]initWithAdapter:(id)a roots:@"fixture-roots"]autorelease];Check(!Invoke(n,a,NO,YES),@"mutable request/authorization/body/context frozen");Check(requests==1&&a->cookies==1,@"success cookie acceptance");
 NSUInteger before=requests;Check([Invoke(n,a,YES,NO).userInfo[@"code"]isEqual:@"stale_context"],@"generation change before dispatch");Check(requests==before&&a->cookies==1,@"old queued mutation never dispatched or accepted cookies");
 a->alter=YES;Check([Invoke(n,a,NO,NO).userInfo[@"code"]isEqual:@"invalid_request"]&&requests==before,@"authorization semantics cannot redirect request");a->alter=NO;
 for(NSNumber*m in @[@1,@2,@3,@4,@6,@7]){mode=m.integerValue;Check(Invoke(n,a,NO,NO)!=nil,@"failed transport rejected");Check(a->cookies==1,@"no cookies on HTTP TLS shape service stale or malformed-cookie failure");}
 mode=0;a->owner=NO;before=requests;Check([Invoke(n,a,NO,NO).userInfo[@"code"]isEqual:@"owner_mismatch"]&&requests==before&&a->cookies==1,@"owner mismatch before authorization");a->owner=YES;rpc=YES;mode=0;for(valueMode=0;valueMode<6;valueMode++)Check(!Invoke(n,a,NO,NO),@"native widget JSONValue decode");rpc=NO;canvas=YES;Check(!Invoke(n,a,NO,NO),@"native Canvas bare-array decode");canvas=NO;
 puts("CONVERSATION_CONTENT_TRANSPORT_REPLAY_OK");return 0;}}
