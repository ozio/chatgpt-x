// Offline checks for the Codex session admission over the pairing relay: the
// computer's app-server must be signed in to the same ChatGPT account (email
// digest) and workspace (when it reports routing; null routing is allowed), and a
// rate-limit notification must not drop the session.
#import "../../ios/api/codex/OR6CodexSession.h"
#import "../../ios/api/codex/OR6CodexPolicy8.h"
static NSUInteger checks;
#define A(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"SESSION_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
@interface Fake:NSObject<OR6CodexTransport>{@public void(^_receive)(NSDictionary*);NSDictionary *_account;NSMutableArray *_sent;BOOL _closed;}
@end
@implementation Fake
- (id)init{if((self=[super init]))_sent=[NSMutableArray new];return self;}
- (void)open:(void(^)(NSDictionary*))receiver closed:(void(^)(NSError*))closed ready:(void(^)(NSError*))ready{
    (void)closed;[_receive release];_receive=[receiver copy];void(^r)(NSError*)=[[ready copy]autorelease];dispatch_async(dispatch_get_main_queue(),^{r(nil);});
}
- (BOOL)send:(NSDictionary*)m error:(NSError**)error{
    (void)error;[_sent addObject:m];id wire=m[@"id"];NSDictionary *result=nil;
    if([m[@"method"]isEqual:@"initialize"])result=@{@"codexHome":@"/Users/fixture/.codex",@"platformFamily":@"unix",@"platformOs":@"macos",@"userAgent":@"fixture"};
    else if([m[@"method"]isEqual:@"account/read"])result=_account;
    if(result&&wire){void(^rcv)(NSDictionary*)=[[_receive copy]autorelease];NSDictionary *reply=@{@"id":wire,@"result":result};dispatch_async(dispatch_get_main_queue(),^{rcv(reply);});}
    return YES;
}
- (void)close{_closed=YES;}
- (void)dealloc{[_receive release];[_account release];[_sent release];[super dealloc];}
@end
static NSDictionary *contracts;static NSString *base;
static NSDictionary *Run2(NSDictionary *account,NSDictionary *context,NSArray *notes,NSDictionary *later,BOOL *closed){
    Fake *t=[[Fake new]autorelease];t->_account=[account retain];NSError *e=nil;
    NSString *dir=[base stringByAppendingPathComponent:NSProcessInfo.processInfo.globallyUniqueString];[NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions:@0700}error:NULL];
    OR6CodexSession *s=[[[OR6CodexSession alloc]initWithTransport:t contracts:contracts context:context directory:dir error:&e]autorelease];if(!s)fprintf(stderr,"init: %s\n",[[e description]UTF8String]);A(s&&!e);
    __block NSDictionary *out=nil;__block BOOL done=NO;__block NSString *disconnected=nil;
    [s setEventHandler:^(NSDictionary *ev){if([ev[@"kind"]isEqual:@"disconnected"])disconnected=[ev[@"code"]copy];}];
    [s connect:^(NSDictionary *r,NSError *err){out=[(err?@{@"error":err.userInfo[@"code"]?:@"?"}:@{@"ok":@YES})retain];done=YES;}];
    for(int i=0;i<200&&!done;i++)[[NSRunLoop mainRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    A(done);
    if(later){[t->_account release];t->_account=[later retain];}
    if(notes.count&&out[@"ok"]){for(NSDictionary *n in notes)t->_receive(n);for(int i=0;i<20;i++)[[NSRunLoop mainRunLoop]runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];}
    if(closed)*closed=t->_closed;[s deactivate];return [out autorelease];
}
static NSDictionary *Run(NSDictionary *account,NSDictionary *context,NSArray *notes,BOOL *closed){return Run2(account,context,notes,nil,closed);}
int main(int argc,char **argv){NSAutoreleasePool *pool=[NSAutoreleasePool new];A(argc==2);
    contracts=[[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL]retain];A(contracts!=nil);
    char tmpl[]="/private/tmp/cxsession.XXXXXX";A(mkdtemp(tmpl));base=[@(tmpl) retain];
    NSDictionary *relay=@{@"owner":@"user-fixture",@"workspace":@"workspace-1",@"connection":@"codex-relay:env_fixture",@"credentialGeneration":@1,@"accountEmailDigest":OR6CodexDigest(@"me@example.com")};
    NSDictionary *mine=@{@"type":@"chatgpt",@"email":@"Me@Example.com",@"planType":@"plus"};
    BOOL closed=NO;
    // Same account, routing null (as a personal computer reports it): admitted.
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},relay,nil,&closed)[@"ok"]isEqual:@YES]&&!closed);
    // Same account and workspace: admitted. A rate-limit notification keeps the session.
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":@{@"chatgptAccountId":@"workspace-1",@"accountRoutingOverride":@"NO_CONSTRAINT",@"backendOrigin":@"https://chatgpt.com"}},relay,(@[@{@"method":@"account/rateLimits/updated",@"params":@{@"rateLimits":@{}}},@{@"method":@"configWarning",@"params":@{@"summary":@"x"},@"jsonrpc":@"2.0"},@{@"method":@"someFutureEvent"}]),&closed)[@"ok"]isEqual:@YES]&&!closed);
    // Live app-servers stamp notifications with emittedAtMs and announce their account
    // (account/updated) at start: the same account keeps the session.
    NSArray *start=@[@{@"method":@"configWarning",@"params":@{@"summary":@"x"},@"emittedAtMs":@1},@{@"method":@"remoteControl/status/changed",@"params":@{},@"emittedAtMs":@2},@{@"method":@"account/updated",@"params":@{@"authMode":@"chatgpt"},@"emittedAtMs":@3}];
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},relay,start,&closed)[@"ok"]isEqual:@YES]&&!closed);
    // The computer signing in to another account mid-session drops it.
    A([Run2(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},relay,@[@{@"method":@"account/updated",@"params":@{},@"emittedAtMs":@4}],@{@"account":@{@"type":@"chatgpt",@"email":@"other@example.com",@"planType":@"plus"},@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},&closed)[@"ok"]isEqual:@YES]&&closed);
    // Another ChatGPT account, another workspace, or no account: refused.
    A([Run(@{@"account":@{@"type":@"chatgpt",@"email":@"other@example.com",@"planType":@"plus"},@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},relay,nil,&closed)[@"error"]isEqual:@"owner_mismatch"]&&closed);
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":@{@"chatgptAccountId":@"workspace-2",@"accountRoutingOverride":@"NO_CONSTRAINT",@"backendOrigin":@"https://chatgpt.com"}},relay,nil,&closed)[@"error"]isEqual:@"owner_mismatch"]);
    A([Run(@{@"account":NSNull.null,@"requiresOpenaiAuth":@YES},relay,nil,&closed)[@"error"]isEqual:@"owner_mismatch"]);
    A([Run(@{@"account":@{@"type":@"apiKey"},@"requiresOpenaiAuth":@NO},relay,nil,&closed)[@"error"]isEqual:@"owner_mismatch"]);
    // Without a digest (direct SSH profiles) the original owner/workspace rule is unchanged.
    NSDictionary *ssh=@{@"owner":@"me@example.com",@"workspace":@"workspace-1",@"connection":@"codex-ssh",@"credentialGeneration":@1};
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":@{@"chatgptAccountId":@"workspace-1",@"accountRoutingOverride":@"NO_CONSTRAINT",@"backendOrigin":@"https://chatgpt.com"}},ssh,nil,&closed)[@"ok"]isEqual:@YES]);
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},ssh,nil,&closed)[@"error"]isEqual:@"owner_mismatch"]);
    [NSFileManager.defaultManager removeItemAtPath:base error:NULL];
    printf("CODEX_SESSION_OK assertions=%lu\n",(unsigned long)checks);[pool drain];return 0;
}
