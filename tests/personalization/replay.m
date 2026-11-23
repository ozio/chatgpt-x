#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../../ios/api/personalization/CGXPersonalizationCore.h"
#import "../../ios/api/personalization/CGXPersonalizationProvider.h"
#import "../../ios/api/personalization/CGXPersonalizationPolicy.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogProvider.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../../ios/api/CGXAPILocalProvider.h"
#import "../../ios/api/CGXAPIOperations.h"
#import "../../ios/api/CGXAPISchema.h"
static NSUInteger checks;
#define Check(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"personalization fixture line %d\n",__LINE__);exit(1);}}while(0)
static NSString *ID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}
@interface TaskB:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation TaskB
- (void)cancel{cancelled=YES;}
@end
@interface NextB:NSObject<CGXAPIProvider>@end
@implementation NextB
- (id<CGXAPITask>)execute:(NSString*)o parameters:(NSDictionary*)p context:(NSDictionary*)c event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)o;(void)p;(void)c;(void)e;r(nil,CGXAPIError(@"capability_unverified",@"none"));return[[[TaskB alloc]init]autorelease];}
@end
static NSDictionary *RawPersonal(void){return @{@"enabled":@YES,@"traits_model_message":@"Original instructions",@"name_user_message":@"Fixture",@"role_user_message":@"Engineer",@"other_user_message":@"Private fixture",@"personality_type_selection":@"friendly",@"personality_traits":@{@"warmth":@"default",@"future_trait":@"less"},@"credential_canary":@"MUST_NOT_LEAK"};}
static NSDictionary *RawMemory(BOOL unified){return unified?@{@"m3m":@YES,@"sunshine":@YES,@"moonshine":@YES,@"memory_in_search":@YES,@"amphora_locks":@{}}:@{@"sunshine":@YES,@"moonshine":@YES,@"memory_in_search":@YES,@"amphora_locks":@{}};}
@interface HTTPB:NSObject<CGXSessionRequestTransport>{
@public NSMutableDictionary *personal,*settings;NSMutableArray*requests;NSUInteger reads,writes,failAt;BOOL hold,malformed,applyWrites;CGXAPIReply pending;NSDictionary*pendingResult;TaskB*task;
}
- (void)resetMemory:(BOOL)unified;
- (void)resolve;
@end
@implementation HTTPB
- (id)init{if((self=[super init])){personal=[RawPersonal()mutableCopy];settings=[RawMemory(NO)mutableCopy];requests=[NSMutableArray new];applyWrites=YES;}return self;}
- (void)resetMemory:(BOOL)unified{[settings release];settings=[RawMemory(unified)mutableCopy];}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 (void)ctx;Check(CGXAllowsPersonalizationRequest(r)||CGXAllowsConversationCatalogRequest(r));Check(![r valueForHTTPHeaderField:@"Authorization"]);Check(![r valueForHTTPHeaderField:@"Cookie"]);[requests addObject:r];BOOL write=[r.HTTPMethod isEqual:@"PATCH"];if(write)writes++;else reads++;
 [task release];task=[TaskB new];
 if(write&&failAt&&writes==failAt){reply(nil,CGXAPIError(@"network_unavailable",@"none"));return task;}
 id json=nil;
 if([r.URL.path isEqual:@"/backend-api/user_system_messages"]){if(write&&applyWrites){NSDictionary*body=[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL];[personal addEntriesFromDictionary:body];}json=personal;}
 else if([r.URL.path isEqual:@"/backend-api/settings/user"])json=@{@"settings":settings};
 else if([r.URL.path isEqual:@"/backend-api/settings/account_user_setting"]){NSArray*a=[r.URL.query componentsSeparatedByString:@"&"];NSString*k=[a[0]substringFromIndex:8];BOOL value=[[a[1]substringFromIndex:6]isEqual:@"true"];if(applyWrites)settings[k]=@(value);json=@{@"success":@YES};}
 else if([r.URL.path isEqual:@"/backend-api/personality_types"])json=@[@{@"key":@"friendly",@"label":@"Friendly",@"description":@"Fixture"},@{@"key":@"precise",@"label":@"Precise"}];
 else if([r.URL.path isEqual:@"/backend-api/personality_trait_types"])json=@{@"trait_types":@[@{@"key":@"warmth",@"label":@"Warmth",@"levels":@[@{@"key":@"less",@"option_label":@"Less"},@{@"key":@"default",@"option_label":@"Default"},@{@"key":@"more",@"option_label":@"More"}]},@{@"key":@"retired",@"deprecated":@YES}]};
 else if([r.URL.path hasPrefix:@"/backend-api/conversation/"])json=@{@"success":@YES};
 if(malformed)json=@[@"wrong"];
 NSDictionary*v=CGXAPIJSONSnapshot(@{@"status":@200,@"json":json?:NSNull.null},4*1024*1024);
 if(hold){[pending release];pending=[reply copy];[pendingResult release];pendingResult=[v retain];}else reply(v,nil);return task;
}
- (void)resolve{CGXAPIReply cb=[[pending copy]autorelease];NSDictionary*v=[[pendingResult retain]autorelease];[pending release];pending=nil;[pendingResult release];pendingResult=nil;if(cb){cb(v,nil);cb(v,nil);}}
- (void)dealloc{[personal release];[settings release];[requests release];[pending release];[pendingResult release];[task release];[super dealloc];}
@end
static NSDictionary*Invoke(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*code){__block NSDictionary*answer=nil;__block NSUInteger n=0;[c perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){n++;if(code)Check([e.userInfo[@"code"]isEqual:code]);else Check(!e);answer=[r retain];}];Check(n==1);return[answer autorelease];}
static NSDictionary*Context(CGXAPICore*c,NSString*key){return@{@"key":key,@"generation":[c diagnostics][@"generation"]};}
static void Bind(CGXPersonalizationProvider*p,CGXAPICore*c,NSString*key){Check([p bindMemoryPolicy:@{@"eligible":@YES,@"historyEligible":@YES}context:Context(c,key)]);}
int main(int argc,char**argv){@autoreleasepool{
 Check(argc==5);NSDictionary*base=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])]options:0 error:NULL],*ext7=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[2])]options:0 error:NULL],*ext=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[3])]options:0 error:NULL];NSString*dir=@(argv[4]);NSError*error=nil;
 NSDictionary*registry=CGXPersonalizationRegistry(CGXConversationCatalogRegistry(base,ext7,&error),ext,&error);Check(registry&&!error);
 // Real first-party read shape: an unset personality is the empty string,
 // already permitted by the DTO. Accepting a read does not relax PATCH keys.
 NSMutableDictionary*unset=[[RawPersonal()mutableCopy]autorelease];unset[@"personality_type_selection"]=@"";
 NSDictionary*emptySelection=CGXReadPersonalization(unset,NULL);Check([emptySelection[@"personality"]isEqual:@""]);
 Check(CGXAPISchemaCheck(emptySelection,ext[@"types"][@"PersonalizationSettings"],ext[@"types"]));
 Check(!CGXPersonalizationWriteRequest(@"personalization",@{@"personality_type_selection":@""}));
 unset[@"personality_type_selection"]=@"not a catalogue key";Check(!CGXReadPersonalization(unset,NULL));
 unset[@"personality_type_selection"]=NSNull.null;Check(CGXReadPersonalization(unset,NULL)[@"personality"]==NSNull.null);
 NextB*next=[[[NextB alloc]init]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:next]autorelease];HTTPB*http=[[[HTTPB alloc]init]autorelease];NSMutableSet*caps=[NSMutableSet set];for(NSDictionary*o in ext[@"operations"])[caps addObject:o[@"id"]];NSMutableSet*caps7=[NSMutableSet set];for(NSDictionary*o in ext7[@"operations"])[caps7 addObject:o[@"id"]];
 CGXConversationCatalogProvider*previous=[[[CGXConversationCatalogProvider alloc]initWithNext:local HTTP:http extension:ext7 journalDirectory:[dir stringByAppendingPathComponent:@"previous"]capabilities:caps7 error:&error]autorelease];NSString*journalDir=[dir stringByAppendingPathComponent:@"settings"];
 CGXPersonalizationProvider*provider=[[[CGXPersonalizationProvider alloc]initWithNext:previous HTTP:http extension:ext journalDirectory:journalDir capabilities:caps error:&error]autorelease];Check(provider&&!error);
 CGXPersonalizationCore*core=[[[CGXPersonalizationCore alloc]initWithRegistry:registry provider:provider journalDirectory:[dir stringByAppendingPathComponent:@"core"]error:&error]autorelease];Check(core&&!error);NSString*owner=@"fixture-owner/workspace";[core setContextKey:owner];
 CGXAPIOperations*journal=[[[CGXAPIOperations alloc]initWithDirectory:journalDir error:&error]autorelease];Check(journal&&!error);
 NSDictionary*r=Invoke(core,@"personalization.get",@{},nil);NSString*encoded=[[r description]lowercaseString];Check([encoded rangeOfString:@"must_not_leak"].location==NSNotFound);Check([r[@"nickname"]isEqual:@"Fixture"]);
 NSString*revision=r[@"revision"];Check([revision length]==64);Check([CGXJSONDigest(@{@"a":@1,@"b":@2})isEqual:CGXJSONDigest(@{@"b":@2,@"a":@1})]);Check(![CGXJSONDigest(@{@"a":@1})isEqual:CGXJSONDigest(@{@"a":@2})]);
 NSArray*operations=@[@"instructions.update",@"profile.update",@"personality.update",@"traits.update"];
 for(NSString*op in operations){NSDictionary*snapshot=Invoke(core,@"personalization.get",@{},nil);NSMutableDictionary*p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"]}];
  if([op isEqual:@"instructions.update"])p[@"changes"]=@{@"text":@"Новые инструкции 🐾\nsecond line",@"enabled":@YES};
  else if([op isEqual:@"profile.update"])p[@"changes"]=@{@"nickname":@"",@"occupation":@"Developer"};
  else if([op isEqual:@"personality.update"])p[@"key"]=@"precise";
  else p[@"changes"]=@[@{@"key":@"warmth",@"level":@"more"}];
  NSUInteger before=http->writes;r=Invoke(core,op,p,nil);Check([r[@"serverAcknowledged"]isEqual:@YES]&&[r[@"verified"]isEqual:@NO]&&http->writes==before+1);
  NSUInteger reads=http->reads;Invoke(core,op,p,@"duplicate_operation");Check(http->reads==reads);
  r=Invoke(core,@"settings.reconcile",@{@"operationId":p[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]);
  if([op isEqual:@"profile.update"]){Check([http->personal[@"name_user_message"]isEqual:@""]);Check([http->personal[@"other_user_message"]isEqual:@"Private fixture"]);Check([http->personal[@"traits_model_message"]hasPrefix:@"Новые"]);}
  if([op isEqual:@"traits.update"]){Check([http->personal[@"personality_traits"][@"warmth"]isEqual:@"more"]);Check([http->personal[@"personality_traits"][@"future_trait"]isEqual:@"less"]);}
 }
 r=Invoke(core,@"traits.list",@{},nil);Check([r[@"items"]count]==1);r=Invoke(core,@"personalities.list",@{},nil);Check([r[@"items"]count]==2);
 NSDictionary*snapshot=Invoke(core,@"personalization.get",@{},nil);NSUInteger before=http->writes;
 Invoke(core,@"instructions.update",@{@"operationId":ID(),@"expectedRevision":revision,@"changes":@{@"text":@"stale"}},@"conflict");Check(http->writes==before);
 Invoke(core,@"profile.update",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"changes":@{}},@"invalid_request");
 Invoke(core,@"personality.update",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"key":@"invented-model"},@"invalid_request");
 Invoke(core,@"traits.update",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"changes":@[@{@"key":@"warmth",@"level":@"less"},@{@"key":@"warmth",@"level":@"default"}]},@"invalid_request");Check(http->writes==before);
 NSDictionary*memory=Invoke(core,@"memory.get",@{},nil);Check([memory[@"mode"]isEqual:@"legacy"]);
 NSMutableDictionary*p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES}];
 Invoke(core,@"memory.setEnabled",p,@"capability_unavailable");Check(http->writes==before);Bind(provider,core,owner);
 p[@"allowRelatedChanges"]=@NO;Invoke(core,@"memory.setEnabled",p,@"conflict");Check(http->writes==before);p[@"allowRelatedChanges"]=@YES;
 r=Invoke(core,@"memory.setEnabled",p,nil);Check([r[@"completedSteps"]isEqual:@3]);Check([http->settings[@"sunshine"]isEqual:@NO]&&[http->settings[@"moonshine"]isEqual:@NO]&&[http->settings[@"memory_in_search"]isEqual:@NO]);
 r=Invoke(core,@"settings.reconcile",@{@"operationId":p[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]);
 [http resetMemory:NO];memory=Invoke(core,@"memory.get",@{},nil);r=Invoke(core,@"memory.setHistory",@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO},nil);Check([r[@"completedSteps"]isEqual:@1]);Check([http->settings[@"sunshine"]isEqual:@YES]);
 [http resetMemory:YES];memory=Invoke(core,@"memory.get",@{},nil);Check([memory[@"mode"]isEqual:@"unified"]&&memory[@"history"]==NSNull.null);
 Invoke(core,@"memory.setHistory",@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO},@"capability_unavailable");
 r=Invoke(core,@"memory.setEnabled",@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES},nil);Check([r[@"completedSteps"]isEqual:@2]);Check([http->settings[@"m3m"]isEqual:@NO]&&[http->settings[@"moonshine"]isEqual:@YES]);
 [http resetMemory:NO];http->settings[@"amphora_locks"]=@{@"sunshine":@YES};memory=Invoke(core,@"memory.get",@{},nil);before=http->writes;Invoke(core,@"memory.setEnabled",@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES},@"access_denied");Check(http->writes==before);
 // Partial dependency failure: preserve uncertainty and never resume writes.
 [http resetMemory:NO];memory=Invoke(core,@"memory.get",@{},nil);p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES}];http->failAt=http->writes+2;__block NSUInteger failed=0;
 [core perform:@"memory.setEnabled"parameters:p event:nil completion:^(NSDictionary*v,NSError*e){(void)v;failed++;Check([e.userInfo[@"code"]isEqual:@"network_unavailable"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);}];Check(failed==1);http->failAt=0;before=http->writes;
 Check([[journal record:p[@"operationId"]scope:owner error:NULL][@"state"]isEqual:@"uncertain"]);Invoke(core,@"memory.setEnabled",p,@"duplicate_operation");Invoke(core,@"settings.reconcile",@{@"operationId":p[@"operationId"]},@"uncertain_outcome");Check(http->writes==before);
 http->settings[@"moonshine"]=@NO;http->settings[@"memory_in_search"]=@NO;r=Invoke(core,@"settings.reconcile",@{@"operationId":p[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]&&[r[@"serverAcknowledged"]isEqual:@NO]);Check(http->writes==before);
 // Policy revocation / new owner cannot continue an old account plan.
 [http resetMemory:NO];memory=Invoke(core,@"memory.get",@{},nil);p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES}];
 http->hold=YES;__block NSUInteger cancelled=0;id<CGXAPITask>task=[core perform:@"memory.setEnabled"parameters:p event:nil completion:^(NSDictionary*v,NSError*e){(void)v;cancelled++;Check(e!=nil);}];[task cancel];[http resolve];Check(cancelled==1);Check(http->writes==before);
 // Resolve only preflight; first PATCH is now pending. Revoking history policy
 // must stop the whole chain even when the primary write may have arrived.
 p[@"operationId"]=ID();__block NSUInteger revoked=0;
 [core perform:@"memory.setEnabled"parameters:p event:nil completion:^(NSDictionary*v,NSError*e){(void)v;revoked++;Check([e.userInfo[@"code"]isEqual:@"cancelled"]);Check([e.userInfo[@"dispatch"]isEqual:@"possible"]);}];
 [http resolve];Check(http->writes==before+1);
 Check([provider bindMemoryPolicy:@{@"eligible":@YES,@"historyEligible":@NO}context:Context(core,owner)]);
 [http resolve];Check(revoked==1&&http->writes==before+1);
 Check([[journal record:p[@"operationId"]scope:owner error:NULL][@"state"]isEqual:@"uncertain"]);
 http->hold=NO;[core setContextKey:@"another-owner"];memory=Invoke(core,@"memory.get",@{},nil);Invoke(core,@"memory.setEnabled",@{@"operationId":ID(),@"expectedRevision":memory[@"revision"],@"enabled":@NO,@"allowRelatedChanges":@YES},@"capability_unavailable");Invoke(core,@"settings.reconcile",@{@"operationId":p[@"operationId"]},@"invalid_operation_state");
 // Malformed upstream data never dispatches a setting write.
 http->malformed=YES;before=http->writes;Invoke(core,@"personalization.get",@{},@"unknown_wire_shape");Check(http->writes==before);http->malformed=NO;
 r=Invoke(core,@"content.copy",@{@"messageId":@"fixture",@"text":@"existing local API"},nil);Check([r[@"text"]isEqual:@"existing local API"]);
 r=Invoke(core,@"conversations.pin",@{@"operationId":ID(),@"conversationId":@"11111111-1111-4111-8111-111111111111",@"pinned":@YES},nil);Check([r[@"serverAcknowledged"]isEqual:@YES]);
 CGXPersonalizationProvider*closed=[[[CGXPersonalizationProvider alloc]initWithNext:previous HTTP:http extension:ext journalDirectory:journalDir capabilities:[NSSet set]error:&error]autorelease];
 CGXPersonalizationCore*closedCore=[[[CGXPersonalizationCore alloc]initWithRegistry:registry provider:closed journalDirectory:[dir stringByAppendingPathComponent:@"closed"]error:&error]autorelease];[closedCore setContextKey:owner];NSUInteger readsBefore=http->reads;Invoke(closedCore,@"memory.get",@{},@"capability_unverified");Check(http->reads==readsBefore);
 CGXPersonalizationProvider*reopened=[[[CGXPersonalizationProvider alloc]initWithNext:previous HTTP:http extension:ext journalDirectory:journalDir capabilities:caps error:&error]autorelease];
 CGXPersonalizationCore*reopenedCore=[[[CGXPersonalizationCore alloc]initWithRegistry:registry provider:reopened journalDirectory:[dir stringByAppendingPathComponent:@"restart"]error:&error]autorelease];[reopenedCore setContextKey:owner];readsBefore=http->reads;before=http->writes;Invoke(reopenedCore,@"memory.setEnabled",p,@"duplicate_operation");Check(http->reads==readsBefore&&http->writes==before);
 // Explicit URL/body allowlist with positive and negative controls.
 NSMutableURLRequest*q=[[CGXPersonalizationReadRequest(@"memory.get")mutableCopy]autorelease];Check(CGXAllowsPersonalizationRequest(q));
 for(NSString*url in @[@"https://other.invalid/backend-api/settings/user",@"https://chatgpt.com/backend-api/settings/user?token=x",@"https://chatgpt.com/backend-api/settings/account_user_setting?feature=training_allowed&value=true",@"https://chatgpt.com/backend-api/settings/user#fragment"]){q.URL=[NSURL URLWithString:url];Check(!CGXAllowsPersonalizationRequest(q));}
 Check(CGXAllowsPersonalizationRequest(CGXPersonalizationWriteRequest(@"memory",@{@"feature":@"m3m",@"value":@YES})));Check(!CGXPersonalizationWriteRequest(@"memory",@{@"feature":@"training_allowed",@"value":@YES}));
 Check(!CGXPersonalizationWriteRequest(@"personalization",@{@"token":@"secret"}));Check(!CGXPersonalizationWriteRequest(@"personalization",@{@"enabled":@1}));Check(!CGXReadMemorySettings(@{@"settings":@{@"sunshine":@1}},NULL));
 Check(!CGXReadPersonalization(@{@"success":@YES},NULL));
 Check(!CGXReadPersonalizationCatalog(@[@{@"key":@"x",@"label":@"X"},@{@"key":@"x",@"label":@"Duplicate"}],NO,NULL));
 printf("PERSONALIZATION_REPLAY_OK checks=%lu\n",(unsigned long)checks);
}return 0;}
