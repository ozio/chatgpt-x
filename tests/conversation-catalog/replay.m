#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../../ios/api/conversation-catalog/CGXConversationCatalogCore.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogProvider.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../../ios/api/CGXAPIOperations.h"
#import "../../ios/api/CGXAPILocalProvider.h"

static NSUInteger checks;
#define Check(...) do { checks++; if (!(__VA_ARGS__)) { fprintf(stderr,"conversation catalog fixture line %d\n",__LINE__); exit(1); } } while(0)
static NSString *const CID=@"11111111-1111-4111-8111-111111111111", *const NODE=@"22222222-2222-4222-8222-222222222222", *const SID=@"33333333-3333-4333-8333-333333333333";
static NSString *NewID(void) { CFUUIDRef u=CFUUIDCreate(NULL); NSString *s=[(NSString *)CFUUIDCreateString(NULL,u) autorelease]; CFRelease(u); return s.lowercaseString; }
static NSDictionary *Graph(void) { return @{@"conversation_id":CID,@"share_id":SID,@"title":@"Shared",@"is_archived":@NO,@"current_node":NODE,@"mapping":@{NODE:@{@"id":NODE,@"parent":NSNull.null,@"children":@[],@"message":NSNull.null}}}; }
@interface Task7 : NSObject <CGXAPITask> { @public BOOL cancelled; } @end
@implementation Task7
- (void)cancel { cancelled=YES; }
@end
@interface Next7 : NSObject <CGXAPIProvider> { @public NSUInteger calls; } @end
@implementation Next7
- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    (void)op;(void)p;(void)ctx;(void)event; calls++; reply(nil,CGXAPIError(@"capability_unverified",@"none")); return [[[Task7 alloc] init] autorelease];
}
@end
@interface HTTP7 : NSObject <CGXSessionRequestTransport> {
@public NSUInteger calls; NSURLRequest *last; NSDictionary *response; NSError *failure; BOOL hold; CGXAPIReply pending; Task7 *task;
}
- (void)resolve;
@end
@implementation HTTP7
- (id<CGXAPITask>)request:(NSURLRequest *)r context:(NSDictionary *)ctx completion:(CGXAPIReply)completion {
    (void)ctx; calls++; Check(CGXAllowsConversationCatalogRequest(r)); Check(![r valueForHTTPHeaderField:@"Authorization"]); Check(![r valueForHTTPHeaderField:@"Cookie"]);
    [last release]; last=[r copy]; [task release]; task=[[Task7 alloc] init];
    if (hold) { [pending release]; pending=[completion copy]; } else completion(response,failure);
    return task;
}
- (void)resolve { CGXAPIReply cb=[[pending copy] autorelease]; [pending release]; pending=nil; if (cb) { cb(response,failure); cb(response,failure); } }
- (void)dealloc { [last release]; [pending release]; [task release]; [super dealloc]; }
@end
static NSDictionary *Invoke(CGXAPICore *core,NSString *op,NSDictionary *p,NSString *code) {
    __block NSDictionary *answer=nil; __block NSUInteger n=0;
    [core perform:op parameters:p event:nil completion:^(NSDictionary *r,NSError *e) { n++; if (code) Check([e.userInfo[@"code"] isEqual:code]); else Check(!e); answer=[r retain]; }];
    Check(n==1); return [answer autorelease];
}
int main(int argc,char **argv) {
    @autoreleasepool {
        Check(argc==4); NSDictionary *base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])] options:0 error:NULL];
        NSDictionary *ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[2])] options:0 error:NULL];
        NSString *dir=@(argv[3]); NSError *error=nil; NSDictionary *registry=CGXConversationCatalogRegistry(base,ext,&error); Check(registry&&!error);
        Next7 *next=[[[Next7 alloc] init] autorelease]; CGXAPILocalProvider *local=[[[CGXAPILocalProvider alloc] initWithNext:next] autorelease];
        HTTP7 *http=[[[HTTP7 alloc] init] autorelease]; NSMutableSet *caps=[NSMutableSet set]; for (NSDictionary *op in ext[@"operations"]) [caps addObject:op[@"id"]];
        NSString *journalDir=[dir stringByAppendingPathComponent:@"mutations"];
        CGXConversationCatalogProvider *provider=[[[CGXConversationCatalogProvider alloc] initWithNext:local HTTP:http extension:ext journalDirectory:journalDir capabilities:caps error:&error] autorelease]; Check(provider&&!error);
        CGXConversationCatalogCore *core=[[[CGXConversationCatalogCore alloc] initWithRegistry:registry provider:provider journalDirectory:[dir stringByAppendingPathComponent:@"core"] error:&error] autorelease]; Check(core&&!error); [core setContextKey:@"fixture-owner/workspace"];
        CGXAPIOperations *journal=[[[CGXAPIOperations alloc] initWithDirectory:journalDir error:&error] autorelease]; Check(journal&&!error);
        for (NSString *action in @[@"rename",@"archive",@"unarchive",@"delete",@"pin"]) {
            NSString *op=[@"conversations." stringByAppendingString:action], *identifier=NewID();
            NSMutableDictionary *p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":identifier,@"conversationId":CID}];
            if ([action isEqual:@"rename"]) p[@"title"]=@"Новое имя 🐾"; if ([action isEqual:@"pin"]) p[@"pinned"]=@YES;
            http->response=@{@"status":@200,@"json":@{@"success":@YES,@"private_unknown":@"DROP_CANARY"}};
            NSDictionary *r=Invoke(core,op,p,nil); Check([r[@"serverAcknowledged"] isEqual:@YES]&&[r[@"verified"] isEqual:@NO]);
            Check([[journal record:identifier scope:@"fixture-owner/workspace" error:NULL][@"state"] isEqual:@"completed"]);
            NSUInteger before=http->calls; Invoke(core,op,p,@"duplicate_operation"); Check(http->calls==before);
            if ([action isEqual:@"rename"]) { Check([http->last.HTTPMethod isEqual:@"POST"]); Check([http->last.URL.path hasSuffix:@"/rename"]); }
            if ([action isEqual:@"delete"]) { Check([http->last.HTTPMethod isEqual:@"DELETE"]); Check(!http->last.URL.query); Check(!http->last.HTTPBody); }
            http->response=[action isEqual:@"delete"]?@{@"status":@404,@"json":@{@"error_code":@"conversation_deleted"}}:
                @{@"status":@200,@"json":@{@"conversation_id":CID,@"title":p[@"title"]?:@"old",@"is_archived":@([action isEqual:@"archive"]),@"is_starred":@YES}};
            r=Invoke(core,@"conversations.reconcile",@{@"operationId":identifier},nil); Check([r[@"verified"] isEqual:@YES]); Check([http->last.HTTPMethod isEqual:@"GET"]);
            http->response=@{@"status":@200,@"json":@{@"conversation_id":NODE,@"title":@"wrong"}};
            Invoke(core,@"conversations.reconcile",@{@"operationId":identifier},@"uncertain_outcome");
        }
        for(NSNumber *status in @[@200,@204]){
            http->response=@{@"status":status,@"json":NSNull.null};
            Check([Invoke(core,@"conversations.delete",@{@"operationId":NewID(),@"conversationId":CID},nil)[@"serverAcknowledged"]isEqual:@YES]);
            Invoke(core,@"conversations.rename",@{@"operationId":NewID(),@"conversationId":CID,@"title":@"Fixture"},[status isEqual:@200]?@"unknown_wire_shape":nil);
        }
        NSString *shareOp=NewID(); NSDictionary *shareParams=@{@"operationId":shareOp,@"conversationId":CID,@"currentNode":NODE,@"publish":@YES};
        http->response=@{@"status":@200,@"json":@{@"share_id":SID,@"current_node_id":NODE,@"share_url":[@"https://chatgpt.com/share/" stringByAppendingString:SID]}};
        NSDictionary *r=Invoke(core,@"shares.create",shareParams,nil); Check([r[@"share"][@"id"] isEqual:SID]);
        NSUInteger before=http->calls; NSMutableDictionary *bad=[[shareParams mutableCopy] autorelease]; bad[@"operationId"]=NewID(); bad[@"publish"]=@NO;
        Invoke(core,@"shares.create",bad,@"invalid_request"); Check(http->calls==before);
        http->response=@{@"status":@200,@"json":Graph()}; r=Invoke(core,@"shares.get",@{@"shareId":SID},nil); Check([r[@"readOnly"] isEqual:@YES]); Check([r[@"conversation"][@"nodes"] count]==1);
        // Real public snapshot omits the root's parent key; owned graphs keep it explicit.
        NSMutableDictionary *publicGraph=[[Graph()mutableCopy]autorelease],*publicRoot=[[publicGraph[@"mapping"][NODE]mutableCopy]autorelease];[publicRoot removeObjectForKey:@"parent"];publicGraph[@"mapping"]=@{NODE:publicRoot};
        http->response=@{@"status":@200,@"json":publicGraph};r=Invoke(core,@"shares.get",@{@"shareId":SID},nil);Check([r[@"readOnly"]isEqual:@YES]&&[r[@"conversation"][@"nodes"]count]==1);
        r=Invoke(core,@"conversations.reconcile",@{@"operationId":shareOp},nil); Check([r[@"verified"] isEqual:@YES]);
        // An ambiguous publish cannot be retried or reconciled by posting again.
        NSMutableDictionary *uncertainShare=[[shareParams mutableCopy] autorelease]; uncertainShare[@"operationId"]=NewID();
        http->failure=CGXAPIError(@"network_unavailable",@"possible");
        Invoke(core,@"shares.create",uncertainShare,@"network_unavailable"); http->failure=nil;
        NSUInteger shareCalls=http->calls;
        Invoke(core,@"conversations.reconcile",@{@"operationId":uncertainShare[@"operationId"]},@"uncertain_outcome");
        Invoke(core,@"shares.create",uncertainShare,@"duplicate_operation"); Check(shareCalls==http->calls);
        // Public-root repair must not hide an orphan, second root, foreign share, cycle or message root.
        Check(CGXReadSharedConversation(publicGraph,SID,NULL)!=nil);
        NSMutableDictionary*badPublic=[[publicGraph mutableCopy]autorelease];badPublic[@"share_id"]=NewID();Check(!CGXReadSharedConversation(badPublic,SID,NULL));
        badPublic=[[publicGraph mutableCopy]autorelease];NSString*extra=NewID();badPublic[@"mapping"]=@{NODE:publicRoot,extra:@{@"id":extra,@"parent":NSNull.null,@"children":@[]}};Check(!CGXReadSharedConversation(badPublic,SID,NULL));
        badPublic=[[publicGraph mutableCopy]autorelease];NSMutableDictionary*badRoot=[[publicRoot mutableCopy]autorelease];badRoot[@"children"]=@[NODE];badPublic[@"mapping"]=@{NODE:badRoot};Check(!CGXReadSharedConversation(badPublic,SID,NULL));
        badPublic=[[publicGraph mutableCopy]autorelease];badRoot=[[publicRoot mutableCopy]autorelease];badRoot[@"message"]=@{};badPublic[@"mapping"]=@{NODE:badRoot};Check(!CGXReadSharedConversation(badPublic,SID,NULL));
        // Explicit unpin uses the same field with false, not a gizmo endpoint.
        http->response=@{@"status":@204,@"json":NSNull.null};
        r=Invoke(core,@"conversations.pin",@{@"operationId":NewID(),@"conversationId":CID,@"pinned":@NO},nil);
        Check([r[@"pinned"] isEqual:@NO]);
        Check([[NSJSONSerialization JSONObjectWithData:http->last.HTTPBody options:0 error:NULL][@"is_starred"] isEqual:@NO]);
        NSDictionary *item=@{@"id":CID,@"title":@"Archive",@"is_archived":@YES,@"is_starred":@NO};
        http->response=@{@"status":@200,@"json":@{@"items":@[item],@"offset":@0,@"limit":@1,@"total":@2}};
        r=Invoke(core,@"archives.list",@{@"offset":@0,@"limit":@1},nil); Check([r[@"nextOffset"] isEqual:@1]);
        http->response=@{@"status":@200,@"json":@{@"items":@[item,item],@"offset":@0,@"limit":@2,@"total":@2}};
        Invoke(core,@"archives.list",@{@"offset":@0,@"limit":@2},@"unknown_wire_shape");
        http->response=@{@"status":@200,@"json":@[@{@"item_type":@"conversation",@"item":item}]};
        r=Invoke(core,@"pins.list",@{},nil); Check([r[@"items"][0][@"pinned"] isEqual:@YES]);
        http->response=@{@"status":@200,@"json":@[@{@"item_type":@"gizmo",@"item":item}]}; Invoke(core,@"pins.list",@{},@"unknown_wire_shape");
        // Real renderer: long code is split into rows but copied as one block;
        // two identical adjacent fences must remain two distinct blocks.
        NSString *longCode=[@"🌎x" stringByPaddingToLength:5000 withString:@"abc\n" startingAtIndex:0];
        NSString *markdown=[NSString stringWithFormat:@"```c\n%@\n```\n```c\n%@\n```\n~~~js\nthree\n~~~",longCode,longCode];
        r=Invoke(core,@"content.copyCode",@{@"messageId":@"fixture",@"markdown":markdown,@"codeBlockIndex":@1},nil); Check([r[@"text"] isEqual:longCode]);
        r=Invoke(core,@"content.copyCode",@{@"messageId":@"fixture",@"markdown":markdown,@"codeBlockIndex":@2},nil); Check([r[@"text"] isEqual:@"three"]);
        Invoke(core,@"content.copyCode",@{@"messageId":@"fixture",@"markdown":markdown,@"codeBlockIndex":@3},@"not_found");
        r=Invoke(core,@"content.copy",@{@"messageId":@"fixture",@"text":@"existing"},nil); Check([r[@"text"] isEqual:@"existing"]); Check(next->calls==0);
        // Request/response adversaries and scope-bound durable no replay.
        bad=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":NewID(),@"conversationId":CID,@"title":@"bad\nname"}];
        Invoke(core,@"conversations.rename",bad,@"invalid_request"); bad[@"title"]=@"good"; bad[@"token"]=@"CREDENTIAL_CANARY";
        before=http->calls; Invoke(core,@"conversations.rename",bad,@"invalid_request"); Check(before==http->calls); [bad removeObjectForKey:@"token"];
        http->response=nil; http->failure=CGXAPIError(@"network_unavailable",@"possible");
        Invoke(core,@"conversations.rename",bad,@"network_unavailable"); NSString *uncertain=bad[@"operationId"];
        Check([[journal record:uncertain scope:@"fixture-owner/workspace" error:NULL][@"state"] isEqual:@"uncertain"]);
        Invoke(core,@"conversations.rename",bad,@"duplicate_operation");
        http->failure=nil; http->response=@{@"status":@200,@"json":@{@"conversation_id":CID,@"title":@"good"}};
        r=Invoke(core,@"conversations.reconcile",@{@"operationId":uncertain},nil); Check([r[@"verified"] isEqual:@YES]&&[r[@"serverAcknowledged"] isEqual:@NO]);
        [core setContextKey:@"other-owner"]; Invoke(core,@"conversations.reconcile",@{@"operationId":uncertain},@"invalid_operation_state"); [core setContextKey:@"fixture-owner/workspace"];
        http->hold=YES; http->response=@{@"status":@200,@"json":@{@"success":@YES}};
        bad[@"operationId"]=NewID(); __block NSUInteger cancelled=0;
        id<CGXAPITask> task=[core perform:@"conversations.rename" parameters:bad event:nil completion:^(NSDictionary *v,NSError *e) { (void)v; cancelled++; Check([e.userInfo[@"code"] isEqual:@"cancelled"]); Check([e.userInfo[@"dispatch"] isEqual:@"possible"]); }];
        [task cancel]; [http resolve]; Check(cancelled==1); Check([[journal record:bad[@"operationId"] scope:@"fixture-owner/workspace" error:NULL][@"state"] isEqual:@"uncertain"]);
        bad[@"operationId"]=NewID(); __block NSUInteger stale=0;
        [core perform:@"conversations.rename" parameters:bad event:nil completion:^(NSDictionary *v,NSError *e) { (void)v; stale++; Check(e!=nil); }]; [core setContextKey:@"new-owner"]; [http resolve]; Check(stale==1); Check([[provider diagnostics][@"activeCount"] integerValue]==0); http->hold=NO;
        CGXConversationCatalogProvider *closed=[[[CGXConversationCatalogProvider alloc] initWithNext:local HTTP:http extension:ext journalDirectory:journalDir capabilities:[NSSet set] error:&error] autorelease];
        CGXConversationCatalogCore *closedCore=[[[CGXConversationCatalogCore alloc] initWithRegistry:registry provider:closed journalDirectory:[dir stringByAppendingPathComponent:@"closed"] error:&error] autorelease]; [closedCore setContextKey:@"fixture-owner/workspace"];
        before=http->calls; Invoke(closedCore,@"pins.list",@{},@"capability_unverified"); Check(before==http->calls);
        // Reopening the provider cannot resend a completed or uncertain identity.
        CGXConversationCatalogProvider *reopened=[[[CGXConversationCatalogProvider alloc] initWithNext:local HTTP:http extension:ext journalDirectory:journalDir capabilities:caps error:&error] autorelease];
        CGXConversationCatalogCore *reopenedCore=[[[CGXConversationCatalogCore alloc] initWithRegistry:registry provider:reopened journalDirectory:[dir stringByAppendingPathComponent:@"restart"] error:&error] autorelease]; [reopenedCore setContextKey:@"fixture-owner/workspace"];
        before=http->calls; Invoke(reopenedCore,@"conversations.rename",bad,@"duplicate_operation"); Check(http->calls==before);
        NSMutableURLRequest *request=[[CGXConversationCatalogRequest(@"pins.list",@{},NULL) mutableCopy] autorelease];
        for (NSString *url in @[@"https://chatgpt.com/",@"https://chatgpt.com/backend-api/pins?item_type=gizmo",@"https://other.invalid/backend-api/pins?item_type=conversation",@"http://chatgpt.com/backend-api/pins?item_type=conversation",@"https://chatgpt.com/backend-api/pins?item_type=conversation#fragment",[@"https://chatgpt.com/wrong/share/" stringByAppendingString:SID]]) { request.URL=[NSURL URLWithString:url]; Check(!CGXAllowsConversationCatalogRequest(request)); }
        request=[[CGXConversationCatalogRequest(@"conversations.pin",@{@"operationId":NewID(),@"conversationId":CID,@"pinned":@YES},NULL) mutableCopy] autorelease];
        request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"is_starred":@1} options:0 error:NULL]; Check(!CGXAllowsConversationCatalogRequest(request));
        request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"is_starred":@YES,@"unexpected":@YES} options:0 error:NULL]; Check(!CGXAllowsConversationCatalogRequest(request));
        Check(!CGXReadShareLink(@{@"share_id":SID,@"current_node_id":NODE,@"share_url":@"https://other.invalid/"},nil,NULL));
        Check(!CGXReadShareLink(@{@"share_id":SID,@"current_node_id":NODE,@"share_url":[@"https://chatgpt.com/share/" stringByAppendingString:SID],@"moderation_state":@{@"has_been_blocked":NSNull.null}},nil,NULL));
        printf("CONVERSATION_CATALOG_REPLAY_OK checks=%lu\n",(unsigned long)checks);
    } return 0;
}
