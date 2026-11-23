// CGXSharePreparation offline behaviour (no network, no UIKit): the production model over
// the real API8 Core (schema-validated history.get) with a held provider, and over a fake Core
// that can deliver duplicate and late callbacks. Every check counts actual dispatches.
//
// Standalone harness (from projects/chatgpt-ios6; T = .artifacts/native-api-20261109/transport/build.json):
//   $T.clang $T.hostFlags -fno-objc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations
//     -Wno-unused-parameter $T.includeFlags -Iios/auth -Iios -Iios/ui -Iios/api -Iprototype-login
//     [-fsanitize=address,undefined -fno-omit-frame-pointer -g -O1]
//     <the `api` + `models` lists of tests/chat-ui7/verify.py> tests/chat-ui7/share-preparation.m
//     $T.hostArchive.path -framework Foundation -framework CoreFoundation -framework CFNetwork
//     -framework Security -framework ImageIO -framework CoreGraphics -framework AudioToolbox
//     -framework AVFoundation -lobjc -lz -o share-preparation
//   sandbox-exec -p '(version 1)(allow default)(deny network*)' ./share-preparation "$PWD" <tmpdir>
// Prints "SHARE_PREPARATION_REPLAY_OK checks=N" on success.
#import "../../ios/api/CGXAPISchema.h"
#import "../../ios/ui/conversation-sharing/CGXSharePreparation.h"
#import <Foundation/Foundation.h>
#import "../../ios/api/generation/CGXGenerationOperationCore.h"
#import "../../ios/api/attachments/CGXAttachmentPolicy.h"

static NSUInteger checks;
#define CHECK(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"share preparation check failed line %d\n",__LINE__);exit(1);}}while(0)
static int gStage=7;
NSString*const CGXStageDidChangeNotification=@"CGXStageDidChangeNotification";
void CGXStageRegisterDefault(int s){(void)s;} int CGXStageCurrent(void){return gStage;} void CGXStageSet(int s){gStage=s;} BOOL CGXStageOn(int u){return u>=gStage;} NSString*CGXStageTitle(int s){return[NSString stringWithFormat:@"%d",s];}

@interface STask:NSObject<CGXAPITask>{@public BOOL cancelled;}
@end
@implementation STask
- (void)cancel{cancelled=YES;}
@end
@interface SHold:NSObject<CGXAPIProvider>{@public NSMutableArray*calls;}
@end
@implementation SHold
- (id)init{if((self=[super init]))calls=[NSMutableArray new];return self;}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)c event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)c;(void)e;STask*t=[[STask new]autorelease];[calls addObject:@{@"op":op,@"p":p,@"reply":[[r copy]autorelease],@"task":t}];return t;}
- (void)reply:(NSUInteger)i result:(NSDictionary*)r error:(NSError*)e{CGXAPIReply b=calls[i][@"reply"];b(r,e);}
- (NSUInteger)count:(NSString*)op{NSUInteger n=0;for(NSDictionary*c in calls)if([c[@"op"]isEqual:op])n++;return n;}
- (void)dealloc{[calls release];[super dealloc];}
@end
// A fake Core: keeps every completion so the test can deliver it twice, late, or never.
@interface SFakeCore:CGXAPICore{@public NSMutableArray*replies;NSUInteger gen;}
@end
@implementation SFakeCore
- (id<CGXAPITask>)perform:(NSString*)op parameters:(NSDictionary*)p event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)e;STask*t=[[STask new]autorelease];[replies addObject:@{@"op":op,@"p":p,@"reply":[[r copy]autorelease],@"task":t}];return t;}
- (NSDictionary*)diagnostics{return @{@"generation":@(gen)};}
- (void)dealloc{[replies release];[super dealloc];}
@end
@interface SObserver:NSObject<CGXChatModelDelegate>{@public NSUInteger changes;}
@end
@implementation SObserver
- (void)chatModelDidChange:(id)m{(void)m;changes++;}
@end

static NSString*const CID=@"6a1f0c2e-1b2c-4d3e-8f40-0123456789ab",*NODE=@"b0b0b0b0-1111-4222-8333-444455556666";
static NSDictionary*Conv(id cid,id node,NSArray*nodeIds){NSMutableArray*n=[NSMutableArray array];for(NSString*i in nodeIds)[n addObject:@{@"id":i,@"parent":NSNull.null,@"children":@[],@"messageId":NSNull.null}];
 return @{@"id":cid,@"title":@"Chat",@"archived":@NO,@"currentNode":node,@"nodes":n,@"messages":@[]};}

int main(int argc,char**argv){@autoreleasepool{
 CHECK(argc==3);NSString*repo=@(argv[1]),*root=@(argv[2]);NSError*error=nil;
 NSData*contracts=[NSData dataWithContentsOfFile:repo];CHECK(contracts);
 NSDictionary*registry=CGXAttachmentRegistry([NSJSONSerialization JSONObjectWithData:contracts options:0 error:NULL]);CHECK(registry);
 SHold*hold=[[SHold new]autorelease];
 CGXGenerationOperationCore*core=[[[CGXGenerationOperationCore alloc]initWithRegistry:registry provider:hold journalDirectory:[root stringByAppendingPathComponent:@"core"]error:&error]autorelease];CHECK(core&&!error);[core setContextKey:@"owner-a"];
 SObserver*obs=[[SObserver new]autorelease];

 // 0. Exact UUID policy.
 CHECK(CGXIsUUIDString(CID)&&CGXIsUUIDString(NODE)&&!CGXIsUUIDString(nil)&&!CGXIsUUIDString(@1)&&!CGXIsUUIDString(@"abc"));
 CHECK(!CGXIsUUIDString(@"6a1f0c2e-1b2c-4d3e-8f40-0123456789aZ")&&!CGXIsUUIDString(@"6a1f0c2e11b2c-4d3e-8f40-0123456789ab")&&!CGXIsUUIDString(@" 6a1f0c2e-1b2c-4d3e-8f40-0123456789a"));

 // 1. Invalid conversation IDs: nothing dispatched.
 CGXSharePreparation*p=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];p.delegate=obs;
 CHECK(![p prepareConversation:nil]&&![p prepareConversation:(id)@42]&&![p prepareConversation:@"not-a-uuid"]&&hold->calls.count==0&&[p.phase isEqual:@"idle"]&&![p createParametersForConversation:CID]);

 // 2. Happy path from a summary WITHOUT a node: only the CID is needed; one read; Create params only when ready.
 CHECK([p prepareConversation:CID]&&hold->calls.count==1&&[hold->calls[0][@"op"]isEqual:@"history.get"]&&[hold->calls[0][@"p"]isEqual:@{@"conversationId":CID}]);
 CHECK([p.phase isEqual:@"preparing"]&&![p createParametersForConversation:CID]);
 CHECK(![p prepareConversation:CID]&&hold->calls.count==1); // overlapping begin refused
 [hold reply:0 result:Conv(CID,NODE,@[@"aaaaaaaa-1111-4222-8333-444455556666",NODE])error:nil];
 CHECK([p.phase isEqual:@"ready"]&&[p.currentNode isEqual:NODE]&&[p.conversationId isEqual:CID]);
 NSDictionary*params=[p createParametersForConversation:CID];CHECK([params isEqual:(@{@"conversationId":CID,@"currentNode":NODE,@"publish":@YES})]);
 CHECK(![p createParametersForConversation:@"7a1f0c2e-1b2c-4d3e-8f40-0123456789ab"]&&![p createParametersForConversation:nil]); // bound to the prepared conversation
 CHECK(![p prepareConversation:@"7a1f0c2e-1b2c-4d3e-8f40-0123456789ab"]&&hold->calls.count==1); // one sheet, one conversation
 CHECK([hold count:@"shares.create"]==0); // nothing is published automatically, ever

 // 2b. UUID case: an uppercase CID is the same conversation as the lowercase history ID; another UUID is not.
 NSString*UP=CID.uppercaseString;CGXSharePreparation*u=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];NSUInteger b0=hold->calls.count;
 CHECK([u prepareConversation:UP]&&[hold->calls[b0][@"p"]isEqual:@{@"conversationId":CID}]&&[u.conversationId isEqual:CID]); // canonical lowercase request
 [hold reply:b0 result:Conv(CID,NODE,@[NODE])error:nil];CHECK([u.phase isEqual:@"ready"]);
 CHECK([[u createParametersForConversation:UP]isEqual:(@{@"conversationId":CID,@"currentNode":NODE,@"publish":@YES})]&&[[u createParametersForConversation:CID][@"conversationId"]isEqual:CID]);
 CHECK(![u createParametersForConversation:@"7A1F0C2E-1B2C-4D3E-8F40-0123456789AB"]&&![u prepareConversation:@"7A1F0C2E-1B2C-4D3E-8F40-0123456789AB"]);
 CGXSharePreparation*u2=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];b0=hold->calls.count; // service echoes uppercase IDs
 CHECK([u2 prepareConversation:CID]);[hold reply:b0 result:Conv(UP,NODE.uppercaseString,@[NODE])error:nil];CHECK([u2.phase isEqual:@"ready"]&&[u2.currentNode isEqual:NODE.uppercaseString]);
 CGXSharePreparation*u3=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];b0=hold->calls.count; // a different real UUID is refused in any case
 CHECK([u3 prepareConversation:UP]);[hold reply:b0 result:Conv(@"7A1F0C2E-1B2C-4D3E-8F40-0123456789AB",NODE,@[NODE])error:nil];CHECK([u3.phase isEqual:@"failed"]&&![u3 createParametersForConversation:UP]);

 // 3. Wrong conversation in the reply, non-UUID node, node not in the tree, wrong types: fail closed; retry is a read.
 NSArray*bad=@[Conv(@"7a1f0c2e-1b2c-4d3e-8f40-0123456789ab",NODE,@[NODE]),Conv(CID,@"client-created-root",@[@"client-created-root"]),Conv(CID,NODE,@[@"aaaaaaaa-1111-4222-8333-444455556666"]),Conv(CID,@7,@[NODE]),Conv(@[],NODE,@[NODE])];
 for(NSDictionary*b in bad){
  CGXSharePreparation*q=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];NSUInteger before=hold->calls.count;
  CHECK([q prepareConversation:CID]&&hold->calls.count==before+1);[hold reply:before result:b error:nil];
  CHECK([q.phase isEqual:@"failed"]&&!q.currentNode&&![q createParametersForConversation:CID]&&q.retryAvailable);
  CHECK([q retry]&&hold->calls.count==before+2&&[[hold->calls.lastObject objectForKey:@"op"]isEqual:@"history.get"]);
  [hold reply:before+1 result:Conv(CID,NODE,@[NODE])error:nil];CHECK([q.phase isEqual:@"ready"]&&[q createParametersForConversation:CID]);
 }
 CHECK([hold count:@"shares.create"]==0);

 // 4. Network error: honest failure, a retry is one new read, then ready.
 CGXSharePreparation*n=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];NSUInteger before=hold->calls.count;
 CHECK([n prepareConversation:CID]);[hold reply:before result:nil error:CGXAPIError(@"network_unavailable",@"none")];
 CHECK([n.phase isEqual:@"failed"]&&n.retryAvailable&&[n.error.userInfo[@"code"]isEqual:@"network_unavailable"]);
 CHECK([n retry]&&hold->calls.count==before+2&&![n retry]); // no overlapping retry
 [hold reply:before+1 result:Conv(CID,NODE,@[NODE])error:nil];CHECK([n.phase isEqual:@"ready"]&&!n.retryAvailable&&![n retry]);
 // A service stop signal: no retry offered.
 CGXSharePreparation*stop=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];before=hold->calls.count;
 CHECK([stop prepareConversation:CID]);[hold reply:before result:nil error:CGXAPIError(@"rate_limited",@"none")];
 CHECK([stop.phase isEqual:@"failed"]&&!stop.retryAvailable&&![stop retry]&&hold->calls.count==before+1);

 // 5. Context/account rollover: during the read, and between the read and the Create tap.
 CGXSharePreparation*r=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];before=hold->calls.count;
 CHECK([r prepareConversation:CID]);[core setContextKey:@"owner-b"];[hold reply:before result:Conv(CID,NODE,@[NODE])error:nil];
 CHECK([r.phase isEqual:@"failed"]&&!r.currentNode&&!r.retryAvailable&&![r createParametersForConversation:CID]);
 CHECK([n createParametersForConversation:CID]==nil&&[n.phase isEqual:@"failed"]&&[n.error.userInfo[@"code"]isEqual:@"stale_context"]&&!n.retryAvailable); // prepared under owner-a, tapped under owner-b

 // 6. Dismissal cancels: the task is cancelled, the late reply changes nothing, no new begin.
 CGXSharePreparation*c=[[[CGXSharePreparation alloc]initWithCore:core]autorelease];c.delegate=obs;before=hold->calls.count;
 CHECK([c prepareConversation:CID]);NSUInteger changes=obs->changes;[c cancel];
 CHECK(((STask*)hold->calls[before][@"task"])->cancelled&&[c.phase isEqual:@"cancelled"]);
 [hold reply:before result:Conv(CID,NODE,@[NODE])error:nil];
 CHECK(obs->changes==changes&&[c.phase isEqual:@"cancelled"]&&!c.currentNode&&![c createParametersForConversation:CID]&&![c prepareConversation:CID]&&![c retry]&&hold->calls.count==before+1);

 // 7. Duplicate and late callbacks (fake Core delivering them).
 SFakeCore*fake=[[[SFakeCore alloc]initWithRegistry:registry provider:hold journalDirectory:[root stringByAppendingPathComponent:@"fake"]error:&error]autorelease];CHECK(fake);fake->replies=[NSMutableArray new];fake->gen=5;
 CGXSharePreparation*d=[[[CGXSharePreparation alloc]initWithCore:fake]autorelease];SObserver*o2=[[SObserver new]autorelease];d.delegate=o2;
 CHECK([d prepareConversation:CID]&&fake->replies.count==1);CGXAPIReply first=fake->replies[0][@"reply"];
 first(nil,CGXAPIError(@"timeout",@"none"));CHECK([d.phase isEqual:@"failed"]&&d.retryAvailable);
 NSUInteger c2=o2->changes;first(Conv(CID,NODE,@[NODE]),nil); // a duplicate success of the failed request
 CHECK([d.phase isEqual:@"failed"]&&!d.currentNode&&o2->changes==c2&&[d.diagnostics[@"droppedReplies"]isEqual:@1]);
 CHECK([d retry]&&fake->replies.count==2);first(Conv(CID,NODE,@[NODE]),nil); // the old request arrives late during the retry
 CHECK([d.phase isEqual:@"preparing"]&&[d.diagnostics[@"droppedReplies"]isEqual:@2]);
 CGXAPIReply second=fake->replies[1][@"reply"];second(Conv(CID,NODE,@[NODE]),nil);second(Conv(CID,@"cccccccc-1111-4222-8333-444455556666",@[@"cccccccc-1111-4222-8333-444455556666"]),nil);
 CHECK([d.phase isEqual:@"ready"]&&[d.currentNode isEqual:NODE]&&[d.diagnostics[@"droppedReplies"]isEqual:@3]&&[d.diagnostics[@"reads"]isEqual:@2]);
 fake->gen=6;CHECK(![d createParametersForConversation:CID]&&!d.retryAvailable); // rollover seen at the tap
 for(NSDictionary*x in fake->replies)CHECK([x[@"op"]isEqual:@"history.get"]);
 for(id v in d.diagnostics.allValues)CHECK([v isKindOfClass:NSNumber.class]||[v isKindOfClass:NSString.class]);CHECK(![[d.diagnostics description]containsString:CID]);

 printf("SHARE_PREPARATION_REPLAY_OK checks=%lu dispatches=%lu\n",(unsigned long)checks,(unsigned long)hold->calls.count);
}return 0;}
