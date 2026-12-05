// Offline checks for the Codex session admission over the pairing relay: the
// computer's app-server must be signed in to the same ChatGPT account (email
// digest) and workspace (when it reports routing; null routing is allowed), and a
// rate-limit notification must not drop the session.
#import "../../ios/api/codex/CGXCodexSession.h"
#import "../../ios/api/codex/CGXCodexRequestPolicy.h"
#import "../../ios/api/codex/CGXCodexAutomations.h"
#import "../../ios/api/codex/CGXCodexCloud.h"
static NSUInteger checks;
#define A(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"SESSION_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
@interface Fake:NSObject<CGXCodexTransport>{@public void(^_receive)(NSDictionary*);NSDictionary *_account;NSMutableArray *_sent;BOOL _closed;}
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

@interface CloudFixture : Fake <CGXCodexCloudIO> {
@public
    NSString *lastRead;
    CGXAPIReply pendingRead;
}
@end

@implementation CloudFixture
- (id<CGXAPITask>)readPath:(NSString *)path completion:(CGXAPIReply)completion {
    A(!pendingRead);
    [lastRead release];
    lastRead = [path copy];
    pendingRead = [completion copy];
    return nil;
}
- (BOOL)send:(NSDictionary *)message error:(NSError **)error {
    NSString *method = message[@"method"];
    if (![method isEqual:@"thread/list"] && ![method isEqual:@"thread/read"]) {
        return [super send:message error:error];
    }
    [_sent addObject:message];
    NSDictionary *thread = @{
        @"id": @"fixture-thread", @"preview": @"Fixture", @"ephemeral": @NO,
        @"modelProvider": @"openai", @"createdAt": @1, @"updatedAt": @1,
        @"cwd": @"/fixture", @"cliVersion": @"1", @"projectId": NSNull.null,
        @"source": @"appServer", @"sessionId": @"fixture-session",
        @"status": @{@"type": @"idle"}, @"turns": @[]
    };
    NSDictionary *result = [method isEqual:@"thread/list"]
        ? @{@"data": @[thread], @"nextCursor": @"fixture-thread-page"}
        : @{@"thread": thread};
    NSDictionary *reply = @{@"id": message[@"id"], @"result": result};
    dispatch_async(dispatch_get_main_queue(), ^{ _receive(reply); });
    return YES;
}
- (void)dealloc {
    [lastRead release];
    [pendingRead release];
    [super dealloc];
}
@end

static void DeliverCloudPage(CloudFixture *wire, NSString *identifier, id cursor) {
    CGXAPIReply reply = [[wire->pendingRead retain] autorelease];
    A(reply);
    [wire->pendingRead release];
    wire->pendingRead = nil;
    reply(@{@"data": @[@{@"id": identifier, @"name": @"Fixture", @"version_id": @"fixture-version",
                          @"config": @{@"unprojected": @YES}}], @"next_cursor": cursor}, nil);
}

static NSDictionary *CloudRead(CGXCodexCloud *cloud, NSString *operation, NSDictionary *parameters) {
    __block BOOL done = NO;
    __block NSDictionary *result = nil;
    [cloud perform:operation parameters:parameters event:nil completion:^(NSDictionary *value, NSError *error) {
        A(!done && value && !error);
        result = [value retain];
        done = YES;
    }];
    for (NSUInteger i = 0; i < 200 && !done; i++) {
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    A(done);
    return [result autorelease];
}

static void CheckCloudReads(void) {
    CloudFixture *wire = [[[CloudFixture alloc] init] autorelease];
    NSMutableDictionary *context = [NSMutableDictionary dictionaryWithDictionary:
        @{@"owner": @"fixture-owner", @"workspace": @"fixture-workspace", @"connection": @"codex-cloud",
          @"credentialGeneration": @1}];
    NSNumber *expiry = @([[NSDate date] timeIntervalSince1970] + 600);
    NSError *error = nil;
    NSString *directory = [base stringByAppendingPathComponent:@"cloud"];
    A([NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:NO
                                               attributes:@{NSFilePosixPermissions: @0700} error:&error]);
    CGXCodexCloud *cloud = [[[CGXCodexCloud alloc] initWithIO:wire credentials:^NSDictionary *{
        return @{@"context": context, @"userId": @"fixture-user", @"accessToken": @"fixture-only", @"expiresAt": expiry};
    } contracts:contracts privateDirectory:directory error:&error] autorelease];
    A(cloud && !error);
    A(CloudRead(cloud, @"codex.session.connect", @{}));
    A([CloudRead(cloud, @"codex.tasks.list", @{@"limit": @1})[@"nextCursor"] isEqual:@"fixture-thread-page"]);
    A([CloudRead(cloud, @"codex.tasks.read", @{@"threadId": @"fixture-thread"})[@"thread"][@"id"] isEqual:@"fixture-thread"]);

    __block NSString *cursor = nil;
    [cloud perform:@"codex.cloud.environments.list" parameters:@{@"scope": @"user"} event:nil
        completion:^(NSDictionary *value, NSError *issue) {
            A(!issue && value[@"nextCursor"] && [value[@"scope"] isEqual:@"user"]);
            A([value[@"data"][0][@"id"] isEqual:@"first"] && !value[@"data"][0][@"config"]);
            cursor = [[value[@"nextCursor"] copy] autorelease];
        }];
    A([wire->lastRead isEqual:@"/v1/environment-configs?scope=user&limit=100&omitDraft=true"]);
    DeliverCloudPage(wire, @"first", @"upstream-page");
    A(cursor && ![cursor isEqual:@"upstream-page"]);
    [cloud perform:@"codex.cloud.environments.list" parameters:@{@"scope": @"workspace", @"cursor": cursor}
             event:nil completion:^(NSDictionary *value, NSError *issue) {
        A(!value && [issue.userInfo[@"code"] isEqual:@"stale_context"]);
    }];
    A(!wire->pendingRead);

    __block BOOL stale = NO;
    [cloud perform:@"codex.cloud.environments.list" parameters:@{@"scope": @"user", @"cursor": cursor}
             event:nil completion:^(NSDictionary *value, NSError *issue) {
        A(!value && [issue.userInfo[@"code"] isEqual:@"stale_context"]);
        stale = YES;
    }];
    A([wire->lastRead hasSuffix:@"&cursor=upstream-page"]);
    context[@"credentialGeneration"] = @2;
    DeliverCloudPage(wire, @"second", NSNull.null);
    A(stale && wire->_closed);
    [cloud deactivate];
}

static NSDictionary *Run2(NSDictionary *account,NSDictionary *context,NSArray *notes,NSDictionary *later,BOOL *closed){
    Fake *t=[[Fake new]autorelease];t->_account=[account retain];NSError *e=nil;
    NSString *dir=[base stringByAppendingPathComponent:NSProcessInfo.processInfo.globallyUniqueString];[NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:NO attributes:@{NSFilePosixPermissions:@0700}error:NULL];
    CGXCodexSession *s=[[[CGXCodexSession alloc]initWithTransport:t contracts:contracts context:context directory:dir error:&e]autorelease];if(!s)fprintf(stderr,"init: %s\n",[[e description]UTF8String]);A(s&&!e);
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
    NSDictionary *relay=@{@"owner":@"user-fixture",@"workspace":@"workspace-1",@"connection":@"codex-relay:env_fixture",@"credentialGeneration":@1,@"accountEmailDigest":CGXCodexDigest(@"me@example.com")};
    NSDictionary *mine=@{@"type":@"chatgpt",@"email":@"Me@Example.com",@"planType":@"plus"};
    BOOL closed=NO;
    // Same account, routing null (as a personal computer reports it): admitted.
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":NSNull.null},relay,nil,&closed)[@"ok"]isEqual:@YES]&&!closed);
    // Same account and workspace: admitted. A rate-limit notification keeps the session.
    A([Run(@{@"account":mine,@"requiresOpenaiAuth":@YES,@"workspaceRouting":@{@"chatgptAccountId":@"workspace-1",@"accountRoutingOverride":@"NO_CONSTRAINT",@"backendOrigin":@"https://chatgpt.com"}},relay,(@[@{@"method":@"account/rateLimits/updated",@"params":@{@"rateLimits":@{}}},@{@"method":@"configWarning",@"params":@{@"summary":@"x"},@"jsonrpc":@"2.0"},@{@"method":@"someFutureEvent"}]),&closed)[@"ok"]isEqual:@YES]&&!closed);
    // Live app-servers stamp notifications with emittedAtMs and announce their account
    // (account/updated) at start: the same account keeps the session.
    NSArray *start=@[@{@"method":@"configWarning",@"params":@{@"summary":@"x"},@"emittedAtMs":@1},@{@"method":@"warning",@"params":@{@"message":@"Thread resumed",@"threadId":@"t1"},@"emittedAtMs":@1},@{@"method":@"remoteControl/status/changed",@"params":@{},@"emittedAtMs":@2},@{@"method":@"account/updated",@"params":@{@"authMode":@"chatgpt"},@"emittedAtMs":@3}];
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
    // An item already running when the history is read streams deltas the phone has no
    // start for; that is not a gap, and item/completed brings the whole item.
    {CGXCodexTranscript *x=[[CGXCodexTranscript new]autorelease];
     A([x mergeTurns:@[@{@"id":@"turn-1",@"status":@"inProgress",@"items":@[]}] thread:@"thread-1" beforeRevision:0]);
     A([x mergeItems:@[] thread:@"thread-1" beforeRevision:[x revision]]);
     A([[x snapshot:@"thread-1"][@"needsReadback"]isEqual:@NO]);
     A([x consume:@"item/commandExecution/outputDelta" parameters:@{@"threadId":@"thread-1",@"turnId":@"turn-1",@"itemId":@"item-9",@"delta":@"ok\n"}]);
     A([x consume:@"item/agentMessage/delta" parameters:@{@"threadId":@"thread-1",@"turnId":@"turn-1",@"itemId":@"item-8",@"delta":@"Hi"}]);
     A([[x snapshot:@"thread-1"][@"needsReadback"]isEqual:@NO]);
     A([x consume:@"item/completed" parameters:@{@"threadId":@"thread-1",@"turnId":@"turn-1",@"item":@{@"id":@"item-9",@"type":@"commandExecution",@"command":@"ls",@"exitCode":NSNull.null}}]);
     A([[x snapshot:@"thread-1"][@"items"]count]==1);
     // A tool call with a result over 64 KB keeps the fields that name it.
     NSMutableArray *big=[NSMutableArray array];for(int n=0;n<2000;n++)[big addObject:@{@"type":@"text",@"text":@"0123456789012345678901234567890123456789"}];
     A([x consume:@"item/completed" parameters:@{@"threadId":@"thread-1",@"turnId":@"turn-1",@"item":@{@"id":@"item-7",@"type":@"mcpToolCall",@"server":@"github",@"tool":@"search",@"status":@"completed",@"arguments":@{@"q":@"x"},@"result":@{@"content":big}}}]);
     NSDictionary *tool=[[x snapshot:@"thread-1"][@"items"]lastObject][@"item"];
     A([tool[@"server"]isEqual:@"github"]&&[tool[@"tool"]isEqual:@"search"]&&!tool[@"result"]&&[tool[@"reviveOutputTruncated"]isEqual:@YES]);}
    // automation.toml as ChatGPT.app writes it: a cron run in a project, a heartbeat on a task.
    {NSString *cron=@"version = 1\nid = \"weekly-review\"\nkind = \"cron\"\nname = \"Weekly \\\"review\\\" — сводка\"\nprompt = \"Line one\\nLine two \\u00e9\"\nstatus = \"ACTIVE\"\nrrule = \"RRULE:FREQ=WEEKLY;BYHOUR=10;BYMINUTE=0;BYDAY=SA\"\nmodel = \"gpt-6.1-sol\"\nexecution_environment = \"worktree\"\ntarget = { type = \"project\", project_id = \"local-e33\" }\ncwds = [\"/Users/me/Projects/serbia\", \"relative\"]\ncreated_at = 1776347254425\n";
     NSDictionary *t=CGXCodexParseTOML(cron),*r=CGXCodexAutomationRecord(t,@"weekly-review");
     A([t[@"version"]isEqual:@1]&&[t[@"target"][@"project_id"]isEqual:@"local-e33"]&&[t[@"cwds"]count]==2);
     A([r[@"name"]isEqual:@"Weekly \"review\" — сводка"]&&[r[@"prompt"]isEqual:@"Line one\nLine two \u00e9"]&&[r[@"cwds"]isEqual:@[@"/Users/me/Projects/serbia"]]&&[r[@"execution_environment"]isEqual:@"worktree"]&&[r[@"target_type"]isEqual:@"project"]&&[r[@"created_at"]isEqual:@1776347254425LL]);
     NSDictionary *heart=CGXCodexAutomationRecord(CGXCodexParseTOML(@"id = 'nudge'\nkind = \"heartbeat\"\nname = \"\"\"Nudge\nthe task\"\"\"\nprompt = '''raw \\n text'''\nstatus = \"DISABLED\" # old\nrrule = \"FREQ=YEARLY;BYMONTH=11;BYMONTHDAY=14;BYHOUR=11;BYMINUTE=0;COUNT=1\"\ntarget_thread_id = \"01a1d52d\"\n"),@"nudge");
     A([heart[@"status"]isEqual:@"PAUSED"]&&[heart[@"name"]isEqual:@"Nudge\nthe task"]&&[heart[@"prompt"]isEqual:@"raw \\n text"]&&[heart[@"target_thread_id"]isEqual:@"01a1d52d"]);
     A(!CGXCodexParseTOML(@"name = \"unterminated\n")&&!CGXCodexAutomationRecord(CGXCodexParseTOML(@"id = \"x\"\n"),@"x"));
     NSDictionary *rr=CGXCodexParseRRule(@"RRULE:FREQ=WEEKLY;BYHOUR=10;BYMINUTE=0;BYDAY=SA,su;INTERVAL=2");
     A([rr[@"FREQ"]isEqual:@"WEEKLY"]&&[rr[@"BYDAY"]isEqual:@[@"SA",@"SU"]]&&[rr[@"BYHOUR"]isEqual:@[@10]]&&[rr[@"INTERVAL"]isEqual:@2]&&!CGXCodexParseRRule(@"BYHOUR=1"));}
    CheckCloudReads();
    [NSFileManager.defaultManager removeItemAtPath:base error:NULL];
    printf("CODEX_SESSION_OK assertions=%lu\n",(unsigned long)checks);[pool drain];return 0;
}
