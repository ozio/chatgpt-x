#import "CGXCodexProvider.h"

static NSUInteger checks;

#define Check(condition) do { \
    checks++; \
    if (!(condition)) { fprintf(stderr, "Codex operation fixture line %d\n", __LINE__); exit(1); } \
} while (0)

@interface FixtureWorkspace : NSObject {
@public
    NSMutableArray *requests;
}
@end

@implementation FixtureWorkspace

- (id)init {
    if ((self = [super init])) requests = [NSMutableArray new];
    return self;
}

- (BOOL)matchesContext:(NSDictionary *)context {
    return [context isEqual:@{@"connection": @"fixture"}];
}

- (NSDictionary *)status {
    return @{@"epoch": @1, @"serverRequests": @[
        @{@"token": @"network", @"method": @"item/permissions/requestApproval",
          @"params": @{@"permissions": @{@"network": @{@"enabled": @YES}}}},
        @{@"token": @"elicitation", @"method": @"mcpServer/elicitation/request", @"params": @{}},
    ]};
}

- (NSDictionary *)transcript:(NSString *)thread {
    Check([thread isEqual:@"thread"]);
    return @{
        @"turns": @[@{@"id": @"turn", @"status": @"completed"}],
        @"items": @[
            @{@"turnId": @"turn", @"item": @{@"type": @"plan", @"text": @"Synthetic plan"}},
            @{@"turnId": @"turn", @"item": @{@"type": @"mcpToolCall"}},
            @{@"turnId": @"turn", @"item": @{@"type": @"enteredReviewMode"}},
        ],
        @"needsReadback": @NO,
    };
}

- (NSString *)codexHome { return @"/fixture/.codex"; }

- (id<CGXAPITask>)request:(NSString *)method parameters:(NSDictionary *)parameters
             operationID:(NSString *)identifier completion:(CGXAPIReply)reply {
    [requests addObject:@{@"method": method, @"parameters": parameters, @"operationID": identifier ?: NSNull.null}];
    NSDictionary *result = nil;
    if ([method isEqual:@"thread/goal/get"]) result = @{@"goal": @{@"objective": @"Fixture goal", @"threadId": @"thread"}};
    if ([method isEqual:@"model/list"] || [method isEqual:@"project/list"]) result = @{@"data": @[], @"nextCursor": NSNull.null};
    if ([method isEqual:@"fs/readDirectory"]) result = @{@"entries": @[]};
    Check(result != nil);
    reply(result, nil);
    return nil;
}

- (void)dealloc {
    [requests release];
    [super dealloc];
}

@end

static NSDictionary *Run(CGXCodexProvider *provider, NSString *operation,
                         NSDictionary *parameters, NSDictionary *context, NSString *code) {
    __block NSDictionary *result = nil;
    __block NSUInteger replies = 0;
    [provider execute:operation parameters:parameters context:context event:nil
           completion:^(NSDictionary *value, NSError *error) {
        replies++;
        if (code) {
            Check([error.userInfo[@"code"] isEqual:code]);
            Check(value == nil);
        } else {
            Check(error == nil);
            Check(value != nil);
        }
        result = value;
    }];
    Check(replies == 1);
    return result;
}

int main(void) {
    @autoreleasepool {
        FixtureWorkspace *session = [[[FixtureWorkspace alloc] init] autorelease];
        NSDictionary *context = @{@"connection": @"fixture"};
        CGXCodexProvider *provider = [[[CGXCodexProvider alloc]
            initWithSession:(id)session context:context] autorelease];
        Check(provider != nil);

        NSDictionary *thread = @{@"threadId": @"thread"};
        NSDictionary *goal = Run(provider, @"codex.goals.get", thread, context, nil);
        Check([goal[@"goal"][@"objective"] isEqual:@"Fixture goal"]);
        NSDictionary *reference = Run(provider, @"codex.files.reference",
            @{@"path": @"/fixture/example.txt", @"line": @12}, context, nil);
        Check([reference[@"text"] isEqual:@"/fixture/example.txt:12"]);
        Run(provider, @"codex.worktree.list", @{@"root": @"relative"}, context, @"invalid_request");
        Run(provider, @"codex.attachments.prepare", @{@"dataBase64": @"bad"}, context, @"invalid_request");
        Run(provider, @"codex.subagents.history", @{}, context, @"invalid_request");
        Run(provider, @"codex.models.list", @{}, context, nil);

        NSDictionary *plan = [Run(provider, @"codex.plan.snapshot", thread, context, nil)[@"data"] firstObject];
        Check([plan[@"item"][@"type"] isEqual:@"plan"]);
        Check([plan[@"planToken"] length] == 64);
        NSDictionary *review = [Run(provider, @"codex.review.snapshot", thread, context, nil)[@"data"] firstObject];
        Check([review[@"item"][@"type"] isEqual:@"enteredReviewMode"]);
        NSDictionary *tool = [Run(provider, @"codex.mcp.calls", thread, context, nil)[@"data"] firstObject];
        Check([tool[@"item"][@"type"] isEqual:@"mcpToolCall"]);
        Check([Run(provider, @"codex.mcp.requests", @{}, context, nil)[@"data"] count] == 2);
        Check([Run(provider, @"codex.network.list", @{}, context, nil)[@"data"] count] == 1);
        Run(provider, @"codex.network.respond", @{@"token": @"elicitation", @"response": @{}, @"operationID": @"fixture"},
            context, @"invalid_request");
        Check([Run(provider, @"codex.cloud.capability", @{}, context, nil)[@"available"] isEqual:@NO]);
        Run(provider, @"codex.projects.list", @{}, context, nil);
        Run(provider, @"codex.automations.list", @{}, context, nil);
        Run(provider, @"codex.projects.list", @{}, @{@"connection": @"changed"}, @"stale_context");

        NSArray *expected = @[@"thread/goal/get", @"model/list", @"project/list", @"fs/readDirectory"];
        Check([[session->requests valueForKey:@"method"] isEqual:expected]);
        Check([session->requests[1][@"parameters"][@"limit"] isEqual:@50]);
        Check([session->requests[2][@"parameters"][@"limit"] isEqual:@100]);
        Check([session->requests[3][@"parameters"][@"path"] isEqual:@"/fixture/.codex/automations"]);
        printf("CODEX_OPERATION_FAMILIES_OK assertions=%lu rpc=%lu\n",
               (unsigned long)checks, (unsigned long)session->requests.count);
    }
    return 0;
}
