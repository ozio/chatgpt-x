#import "../../ios/api/account-subscription/CGXAccountSubscription.h"
#import "../../ios/api/CGXAPIWebAdapter.h"
#import "../../ios/api/CGXAPIHTTP.h"
static NSUInteger checks=0,requests=0;static NSInteger status=200;static BOOL tls=YES;static NSString *expectedAccount=@"acct-1";
#define CHECK(x) do{checks++;if(!(x)){fprintf(stderr,"FAIL:%d %s\n",__LINE__,#x);exit(3);}}while(0)
@interface Adapter:NSObject{@public NSString *key;NSUInteger generation;BOOL owner,changeURL;NSUInteger cookies;}
@end
@implementation Adapter
- (id)init{if((self=[super init])){key=[@"owner-key"copy];generation=1;owner=YES;}return self;}
- (BOOL)chatMatchesOwner:(NSString*)user{return owner&&[user isEqual:@"user-1"];}
- (NSUInteger)credentialGeneration{return generation;}
- (NSString*)contextKey{return key;}
- (NSURLRequest*)authorizeChatRequest:(NSURLRequest*)r expectedKey:(NSString*)k{CHECK([key isEqual:k]);NSMutableURLRequest *m=[[r mutableCopy]autorelease];[m setValue:@"Bearer fixture-private"forHTTPHeaderField:@"Authorization"];if(changeURL)m.URL=[NSURL URLWithString:@"https://evil.example/"];return m;}
- (BOOL)acceptChatCookies:(NSArray*)v expectedKey:(NSString*)k generation:(NSUInteger)g{CHECK([k isEqual:key]&&g==generation&&[v isEqual:@[]]);cookies++;return YES;}
- (void)dealloc{[key release];[super dealloc];}
@end
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *r,NSString *roots,NSSet *hosts,NSDictionary *options,BOOL(^cancelled)(void),CGXAPIHTTPHeaders headers,CGXAPIHTTPBytes bytes,NSError **error){(void)headers;(void)bytes;(void)error;CHECK(!NSThread.isMainThread);CHECK([roots isEqual:@"roots-fixture"]);CHECK([hosts isEqual:[NSSet setWithObject:@"chatgpt.com"]]);CHECK([options[@"maxDecodedBytes"]integerValue]<=8*1024*1024);CHECK([[r valueForHTTPHeaderField:@"Authorization"]isEqual:@"Bearer fixture-private"]);CHECK([[r valueForHTTPHeaderField:@"ChatGPT-Account-ID"]isEqual:expectedAccount]);CHECK(!cancelled());requests++;return @{@"status":@(status),@"certificateVerified":@(tls),@"setCookies":@[],@"data":[@"{\"plan_type\":\"plus\"}"dataUsingEncoding:NSUTF8StringEncoding],@"requestBytesSent":@100};}
static NSDictionary *context(void){return @{@"key":@"owner-key",@"generation":@1,@"accountId":@"acct-1",@"userId":@"user-1"};}
static NSError *invoke(CGXAccountSubscriptionNetwork *network,NSURLRequest *r,NSDictionary *ctx){__block BOOL done=NO;__block NSError *issue=nil;[network request:r context:ctx completion:^(NSDictionary *v,NSError *e){CHECK(NSThread.isMainThread);if(v)CHECK(!v[@"Authorization"]&&[v[@"status"]isEqual:@200]);issue=[e retain];done=YES;}];NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];while(!done&&[deadline timeIntervalSinceNow]>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];CHECK(done);return[issue autorelease];}
int main(void){NSAutoreleasePool *pool=[NSAutoreleasePool new];Adapter *adapter=[Adapter new];CGXAccountSubscriptionNetwork *n=[[CGXAccountSubscriptionNetwork alloc]initWithAdapter:(id)adapter roots:@"roots-fixture"];NSURLRequest *r=CGXAccountSubscriptionRequest(@"subscription",@{@"accountId":@"acct-1",@"userId":@"user-1"});CHECK(!invoke(n,r,context()));CHECK(requests==1&&adapter->cookies==1);
 adapter->owner=NO;CHECK([invoke(n,r,context()).userInfo[@"code"]isEqual:@"owner_mismatch"]);CHECK(requests==1);adapter->owner=YES;
 adapter->changeURL=YES;CHECK([invoke(n,r,context()).userInfo[@"code"]isEqual:@"invalid_request"]);CHECK(requests==1);adapter->changeURL=NO;
 NSMutableURLRequest *bad=[[r mutableCopy]autorelease];[bad setValue:@"acct-2"forHTTPHeaderField:@"ChatGPT-Account-ID"];CHECK([invoke(n,bad,context()).userInfo[@"code"]isEqual:@"invalid_request"]);CHECK(requests==1);
 for(NSNumber *s in @[@401,@403,@429,@503]){status=s.integerValue;NSError *e=invoke(n,r,context());CHECK(e);CHECK(adapter->cookies==1);}status=200;tls=NO;CHECK([invoke(n,r,context()).userInfo[@"code"]isEqual:@"tls"]);CHECK(adapter->cookies==1);tls=YES;
 [n release];[adapter release];fprintf(stdout,"ACCOUNT_SUBSCRIPTION_TRANSPORT_REPLAY_OK %lu\n",(unsigned long)checks);[pool drain];return 0;}
