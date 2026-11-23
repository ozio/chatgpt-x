#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../../ios/api/account-privacy/CGXAccountPrivacyProvider.h"
#import "../../ios/api/account-privacy/CGXAccountPrivacyPolicy.h"
#import "../../ios/api/account-privacy/CGXAccountPrivacyCore.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../../ios/api/personalization/CGXPersonalizationPolicy.h"
#import "../../ios/api/CGXAPILocalProvider.h"
#import "../../ios/api/CGXAPIOperations.h"
static NSUInteger checks;
#define Check(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"account privacy fixture line %d\n",__LINE__);exit(1);}}while(0)
static NSString*ID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}
@interface ETask:NSObject<CGXAPITask>{@public BOOL cancelled;}@end
@implementation ETask
- (void)cancel{cancelled=YES;}
@end
@interface ENext:NSObject<CGXAPIProvider>{@public NSUInteger forwarded,validated,released;}@end
@implementation ENext
- (id<CGXAPITask>)execute:(NSString*)o parameters:(NSDictionary*)p context:(NSDictionary*)c event:(CGXAPIEvent)e completion:(CGXAPIReply)r{(void)o;(void)p;(void)c;(void)e;forwarded++;r(@{@"ok":@YES},nil);return[[[ETask alloc]init]autorelease];}
- (void)didValidate:(NSString*)o result:(NSDictionary*)r context:(NSDictionary*)c{(void)o;(void)r;(void)c;validated++;}
- (void)releaseCompletedDraft:(NSString*)d context:(NSDictionary*)c{(void)d;(void)c;released++;}
@end
static NSDictionary*Raw(void){return @{@"training_allowed":@YES,@"voice_training_allowed":@NO,@"video_training_allowed":@NO,@"3VyEPC5dTP_model_instructions_enabled":@YES,@"amphora_locks":@{},@"private_canary":@"SECRET_NOT_PUBLIC"};}
@interface EHTTP:NSObject<CGXSessionRequestTransport>{
@public NSMutableDictionary*settings;NSMutableArray*requests;BOOL hold,malformed,advanced,applyWrites;NSUInteger reads,writes,failAt,status;CGXAPIReply pending;NSDictionary*pendingResult;ETask*task;CGXAPIOperations*journal;NSString*operationID,*scope;
}
- (void)resolve;
@end
@implementation EHTTP
- (id)init{if((self=[super init])){settings=[Raw()mutableCopy];requests=[NSMutableArray new];applyWrites=YES;status=200;}return self;}
- (id<CGXAPITask>)request:(NSURLRequest*)r context:(NSDictionary*)ctx completion:(CGXAPIReply)reply{
 Check(CGXAllowsAccountPrivacyRequest(r));Check(![r valueForHTTPHeaderField:@"Authorization"]&&! [r valueForHTTPHeaderField:@"Cookie"]);Check([ctx[@"key"]length]);[requests addObject:r];BOOL write=[r.HTTPMethod isEqual:@"PATCH"];if(write)writes++;else reads++;[task release];task=[ETask new];
 if(write&&operationID)Check([[[journal record:operationID scope:scope error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);
 if(write&&failAt&&writes==failAt){reply(nil,CGXAPIError(@"network_unavailable",@"possible"));return task;}
 id json=nil;if([r.URL.path isEqual:@"/backend-api/settings/user"])json=@{@"settings":settings};
 else if([r.URL.path isEqual:@"/backend-api/settings/is_adult"])json=@{@"age_status":@"under_18",@"has_verified_age_or_dob":@NO,@"show_age_verification_setting":@YES,@"private_canary":@"SECRET_NOT_PUBLIC"};
 else if([r.URL.path isEqual:@"/backend-api/accounts/mfa_info"])json=@{@"mfa_enabled_v2":@YES,@"factors":@{@"secret":@"SECRET_NOT_PUBLIC"}};
 else if([r.URL.path isEqual:@"/backend-api/accounts/security_settings/info"])json=@{@"advanced_protection_mode_enabled":@(advanced),@"recovery_keys":@"SECRET_NOT_PUBLIC"};
 else if([r.URL.path hasPrefix:@"/backend-api/checkout_pricing_config/configs/"])json=@{@"currency_config":@{@"symbol_code":@"JPY",@"minor_unit_exponent":@0,@"free":@{@"month":@{@"amount":@0}},@"plus":@{@"month":@{@"amount":@3000},@"year":@{@"amount":@30000}},@"business":@{@"month":@{@"amount":@4500}},@"private_canary":@"SECRET_NOT_PUBLIC"}};
 else if(write){NSArray*a=[r.URL.query componentsSeparatedByString:@"&"];NSString*k=[a[0]substringFromIndex:8];BOOL value=[[a[1]substringFromIndex:6]isEqual:@"true"];if(applyWrites)settings[k]=@(value);json=@{@"success":@YES};}
 if(malformed)json=@[@"wrong"];NSDictionary*v=CGXAPIJSONSnapshot(@{@"status":@(status),@"json":json?:NSNull.null},4*1024*1024);
 if(hold){[pending release];pending=[reply copy];[pendingResult release];pendingResult=[v retain];}else reply(v,nil);return task;
}
- (void)resolve{CGXAPIReply cb=[[pending copy]autorelease];NSDictionary*v=[[pendingResult retain]autorelease];[pending release];pending=nil;[pendingResult release];pendingResult=nil;if(cb){cb(v,nil);cb(v,nil);}}
- (void)dealloc{[settings release];[requests release];[pending release];[pendingResult release];[task release];[super dealloc];}
@end
static NSDictionary*Invoke(CGXAPICore*c,NSString*op,NSDictionary*p,NSString*code){__block NSDictionary*answer=nil;__block NSUInteger n=0;[c perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){n++;Check(NSThread.isMainThread);if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"op %s expected %s got %s\n",op.UTF8String,code.UTF8String,[e.userInfo[@"code"]UTF8String]);Check([e.userInfo[@"code"]isEqual:code]);}else{if(e)fprintf(stderr,"op %s unexpected %s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String]);Check(!e);}answer=[r retain];}];Check(n==1);return[answer autorelease];}
static NSDictionary*Context(CGXAPICore*c,NSString*key){return@{@"key":key,@"generation":[c diagnostics][@"generation"]};}
static void Bind(CGXAccountPrivacyProvider*p,CGXAPICore*c,NSString*key){Check([p bindPrivacyPolicy:@{@"trainingPermitted":@YES}context:Context(c,key)]);}
int main(int argc,char**argv){@autoreleasepool{
 Check(argc==6);NSMutableArray*regs=[NSMutableArray array];for(int i=1;i<5;i++)[regs addObject:[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[i])]options:0 error:NULL]];NSString*dir=@(argv[5]);NSError*error=nil;
 NSDictionary*ext=regs[3];NSDictionary*registry=CGXAccountPrivacyRegistry(CGXPersonalizationRegistry(CGXConversationCatalogRegistry(regs[0],regs[1],&error),regs[2],&error),ext,&error);Check(registry&&!error);Check(!CGXAccountPrivacyRegistry(registry,ext,NULL));
 ENext*next=[[[ENext alloc]init]autorelease];CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:next]autorelease];EHTTP*http=[[[EHTTP alloc]init]autorelease];NSMutableSet*caps=[NSMutableSet set];for(NSDictionary*o in ext[@"operations"])[caps addObject:o[@"id"]];NSString*jd=[dir stringByAppendingPathComponent:@"privacy"];
 CGXAccountPrivacyProvider*provider=[[[CGXAccountPrivacyProvider alloc]initWithNext:local HTTP:http extension:ext journalDirectory:jd capabilities:caps error:&error]autorelease];Check(provider&&!error);CGXAccountPrivacyCore*core=[[[CGXAccountPrivacyCore alloc]initWithRegistry:registry provider:provider journalDirectory:[dir stringByAppendingPathComponent:@"core"]error:&error]autorelease];Check(core&&!error);NSString*owner=@"fixture-owner/workspace";[core setContextKey:owner];
 CGXAPIOperations*journal=[[[CGXAPIOperations alloc]initWithDirectory:jd error:&error]autorelease];Check(journal&&!error);http->journal=journal;http->scope=owner;
 NSDictionary*r=Invoke(core,@"privacy.get",@{},nil);Check([r[@"trainingText"]isEqual:@YES]&&[r[@"trainingAudio"]isEqual:@NO]);Check([[r description]rangeOfString:@"SECRET_NOT_PUBLIC"].location==NSNotFound);NSString*firstRevision=r[@"revision"];Check(firstRevision.length==64);
 r=Invoke(core,@"privacy.center",@{},nil);Check([r[@"settings"][@"trainingText"]isEqual:@YES]&&[r[@"resources"]count]==3);
 r=Invoke(core,@"safety.ageStatus",@{},nil);Check([r[@"ageGroup"]isEqual:@"teen"]&&[r[@"canVerifyAge"]isEqual:@YES]);
 for(NSString*s in @[@"under_18",@"over_18",@"future-value"]){NSDictionary*a=CGXReadAgeStatus(@{@"age_status":s,@"has_verified_age_or_dob":@YES},NULL);Check(a);Check([a[@"ageGroup"]isEqual:[s isEqual:@"under_18"]?@"teen":[s isEqual:@"over_18"]?@"adult":@"unsure"]);}
 Check(!CGXReadAgeStatus(@{@"age_status":@"under_18",@"has_verified_age_or_dob":@1},NULL));Check(!CGXReadAgeStatus(@{},NULL));
 r=Invoke(core,@"security.policy",@{},nil);Check([r[@"mfaManagementAllowed"]isEqual:@YES]&&[[r description]rangeOfString:@"SECRET_NOT_PUBLIC"].location==NSNotFound);http->advanced=YES;r=Invoke(core,@"security.policy",@{},nil);Check([r[@"mfaManagementAllowed"]isEqual:@NO]);http->advanced=NO;
 r=Invoke(core,@"subscription.plans",@{@"countryCode":@"JP"},nil);Check([r[@"currencyCode"]isEqual:@"JPY"]&&[r[@"items"]count]==3&&[r[@"eligibilityVerified"]isEqual:@NO]);Check([[r description]rangeOfString:@"SECRET_NOT_PUBLIC"].location==NSNotFound);Check(r[@"items"][0][@"yearlyAmount"]==NSNull.null);Invoke(core,@"subscription.plans",@{@"countryCode":@"jp"},@"invalid_request");Check(!CGXSubscriptionPlansRequest(@"J/"));Check(!CGXReadSubscriptionPlans(@{@"currency_config":@{@"symbol_code":@"JPY",@"plus":@{@"month":@{@"amount":@YES}}}},@"JP",NULL));
 NSUInteger before=http->requests.count;
 for(NSDictionary*o in ext[@"operations"])if([o[@"wire"][@"method"]isEqual:@"BROWSER_HANDOFF"]){r=Invoke(core,o[@"id"],@{},nil);Check([r[@"completed"]isEqual:@NO]&&[r[@"action"]isEqual:@"open_browser"]);NSURL*u=[NSURL URLWithString:r[@"url"]];Check([u.scheme isEqual:@"https"]&&[@[@"chatgpt.com",@"privacy.openai.com"]containsObject:u.host]&&!u.user&&!u.password);Invoke(core,o[@"id"],@{@"password":@"DO_NOT_SEND"},@"invalid_request");}
 Check(http->requests.count==before);
 NSDictionary*p=@{@"operationId":ID(),@"expectedRevision":firstRevision,@"enabled":@NO};Invoke(core,@"privacy.training.setText",p,@"capability_unavailable");Check(http->writes==0);Bind(provider,core,owner);
 NSArray*ops=@[@"privacy.training.setMedia",@"safety.sensitiveContent.set",@"privacy.training.setText"];
 for(NSString*op in ops){NSDictionary*snapshot=Invoke(core,@"privacy.get",@{},nil);NSMutableDictionary*params=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"]}];if([op isEqual:@"privacy.training.setMedia"]){params[@"audio"]=@YES;params[@"video"]=@YES;}else params[@"enabled"]=@NO;http->operationID=params[@"operationId"];before=http->writes;r=Invoke(core,op,params,nil);Check([r[@"serverAcknowledged"]isEqual:@YES]&&[r[@"verified"]isEqual:@NO]&&http->writes>before);NSUInteger reads=http->reads;Invoke(core,op,params,@"duplicate_operation");Check(http->reads==reads);r=Invoke(core,@"privacy.reconcile",@{@"operationId":params[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]);}
 http->operationID=nil;Check([http->settings[@"voice_training_allowed"]isEqual:@YES]&&[http->settings[@"video_training_allowed"]isEqual:@YES]&&[http->settings[@"training_allowed"]isEqual:@NO]);
 NSDictionary*snapshot=Invoke(core,@"privacy.get",@{},nil);before=http->writes;Invoke(core,@"privacy.training.setText",@{@"operationId":ID(),@"expectedRevision":firstRevision,@"enabled":@YES},@"conflict");Check(http->writes==before);
 Invoke(core,@"privacy.training.setMedia",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"audio":@YES,@"video":@YES},@"capability_unavailable");
 http->settings[@"amphora_locks"]=@{@"training_allowed":@YES};snapshot=Invoke(core,@"privacy.get",@{},nil);Invoke(core,@"privacy.training.setText",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"enabled":@YES},@"access_denied");Check(http->writes==before);
 [http->settings setDictionary:Raw()];[http->settings removeObjectForKey:@"video_training_allowed"];snapshot=Invoke(core,@"privacy.get",@{},nil);Check(snapshot[@"trainingVideo"]==NSNull.null);Invoke(core,@"privacy.training.setMedia",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"audio":@YES,@"video":@NO},@"capability_unavailable");Check(http->writes==before);
 // Uncertain second media write: journal persists across provider reconstruction; reconcile cannot replay.
 [http->settings setDictionary:Raw()];snapshot=Invoke(core,@"privacy.get",@{},nil);p=@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"audio":@YES,@"video":@YES};http->operationID=p[@"operationId"];http->failAt=http->writes+2;Invoke(core,@"privacy.training.setMedia",p,@"network_unavailable");Check([[[journal record:p[@"operationId"]scope:owner error:NULL]objectForKey:@"state"]isEqual:@"uncertain"]);http->failAt=0;before=http->writes;Invoke(core,@"privacy.reconcile",@{@"operationId":p[@"operationId"]},@"uncertain_outcome");Check(http->writes==before);http->settings[@"video_training_allowed"]=@YES;r=Invoke(core,@"privacy.reconcile",@{@"operationId":p[@"operationId"]},nil);Check([r[@"verified"]isEqual:@YES]&&[r[@"serverAcknowledged"]isEqual:@NO]);http->operationID=nil;
 CGXAccountPrivacyProvider*again=[[[CGXAccountPrivacyProvider alloc]initWithNext:local HTTP:http extension:ext journalDirectory:jd capabilities:caps error:&error]autorelease];Check(again);__block NSUInteger replies=0;[again execute:@"privacy.training.setMedia"parameters:p context:Context(core,owner)event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check([e.userInfo[@"code"]isEqual:@"duplicate_operation"]);replies++;}];Check(replies==1&&http->writes==before);
 // Known unsent no-op has zero writes and a verified receipt.
 snapshot=Invoke(core,@"privacy.get",@{},nil);r=Invoke(core,@"privacy.training.setText",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"enabled":@YES},nil);Check([r[@"verified"]isEqual:@YES]&&[r[@"completedSteps"]isEqual:@0]&&http->writes==before);
 // Cancellation after preflight but while first write is pending stays uncertain and cannot continue.
 [http->settings setDictionary:Raw()];snapshot=Invoke(core,@"privacy.get",@{},nil);p=@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"audio":@YES,@"video":@YES};http->operationID=p[@"operationId"];http->hold=YES;replies=0;id<CGXAPITask>task=[core perform:@"privacy.training.setMedia"parameters:p event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check([e.userInfo[@"code"]isEqual:@"cancelled"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);replies++;}];[http resolve];Check(http->writes==before+1);[task cancel];[http resolve];Check(replies==1&&http->writes==before+1);http->hold=NO;http->operationID=nil;
 // A revoked trusted workspace policy cancels in-flight requests and never writes later steps.
 [http->settings setDictionary:Raw()];snapshot=Invoke(core,@"privacy.get",@{},nil);p=@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"audio":@YES,@"video":@YES};http->hold=YES;replies=0;[core perform:@"privacy.training.setMedia"parameters:p event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check(e!=nil);replies++;}];Check([provider bindPrivacyPolicy:@{@"trainingPermitted":@NO}context:Context(core,owner)]);[http resolve];Check(replies==1);http->hold=NO;before=http->writes;[core setContextKey:@"other-owner"];snapshot=Invoke(core,@"privacy.get",@{},nil);Invoke(core,@"privacy.training.setText",@{@"operationId":ID(),@"expectedRevision":snapshot[@"revision"],@"enabled":@NO},@"capability_unavailable");Invoke(core,@"privacy.reconcile",@{@"operationId":p[@"operationId"]},@"invalid_operation_state");Check(http->writes==before);
 http->malformed=YES;Invoke(core,@"privacy.get",@{},@"unknown_wire_shape");Invoke(core,@"safety.ageStatus",@{},@"unknown_wire_shape");Invoke(core,@"security.policy",@{},@"unknown_wire_shape");http->malformed=NO;
 // The eight-call bound and deactivation suppress late duplicate completions.
 http->hold=YES;replies=0;for(NSUInteger i=0;i<8;i++)[core perform:@"privacy.get"parameters:@{}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check(e!=nil);replies++;}];Check([provider diagnostics][@"activeCount"]&&[[provider diagnostics][@"activeCount"]isEqual:@8]);Invoke(core,@"privacy.get",@{},@"unavailable");[provider deactivate];Check(replies==8);[http resolve];Check(replies==8&&[[provider diagnostics][@"activeCount"]isEqual:@0]);http->hold=NO;
 // A generation change cancels a read and rejects a late old-account result.
 http->hold=YES;replies=0;[core perform:@"privacy.get"parameters:@{}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check([e.userInfo[@"code"]isEqual:@"stale_context"]);replies++;}];[core setContextKey:@"third-owner"];[http resolve];Check(replies==1);http->hold=NO;
 // Default capabilities reject every operation before network dispatch.
 CGXAccountPrivacyProvider*closed=[[[CGXAccountPrivacyProvider alloc]initWithNext:next HTTP:http extension:ext journalDirectory:[dir stringByAppendingPathComponent:@"closed"]capabilities:[NSSet set]error:&error]autorelease];replies=0;[closed execute:@"privacy.get"parameters:@{}context:@{@"key":owner,@"generation":@1}event:nil completion:^(NSDictionary*v,NSError*e){(void)v;Check([e.userInfo[@"code"]isEqual:@"capability_unverified"]);replies++;}];Check(replies==1);
 [closed execute:@"unowned.test"parameters:@{}context:Context(core,@"other-owner")event:nil completion:^(NSDictionary*v,NSError*e){Check(v&&!e);}];[closed didValidate:@"x"result:@{}context:@{}];[closed releaseCompletedDraft:@"x"context:@{}];Check(next->forwarded==1&&next->validated>0&&next->released==1);
 NSMutableURLRequest*bad=[[CGXAccountPrivacyReadRequest(@"privacy.get")mutableCopy]autorelease];bad.URL=[NSURL URLWithString:@"https://chatgpt.com.evil.invalid/backend-api/settings/user"];Check(!CGXAllowsAccountPrivacyRequest(bad));bad.URL=[NSURL URLWithString:@"https://chatgpt.com/backend-api/settings/user?anything=1"];Check(!CGXAllowsAccountPrivacyRequest(bad));Check(!CGXAccountPrivacyWriteRequest(@{@"feature":@"unproven",@"value":@YES}));bad.URL=CGXAccountPrivacyReadRequest(@"privacy.get").URL;[bad setValue:@"secret"forHTTPHeaderField:@"Authorization"];Check(!CGXAllowsAccountPrivacyRequest(bad));Check([provider diagnostics][@"activeCount"]&&[[provider diagnostics][@"activeCount"]isEqual:@0]);
 printf("ACCOUNT_PRIVACY_REPLAY_OK checks=%lu\n",(unsigned long)checks);return 0;
}}
