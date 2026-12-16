#import <Foundation/Foundation.h>
#import "CGXWebSession.h"
#import "CGXWebCookies.h"
#include <mbedtls/base64.h>
static NSUInteger checks=0;static NSTimeInterval now=1000;
static void Check(BOOL v,const char *label){checks++;if(!v){fprintf(stderr,"WEB_CHECK_FAILED %s\n",label);exit(1);}}
static id Copy(id x){return x?[NSJSONSerialization JSONObjectWithData:[NSJSONSerialization dataWithJSONObject:x options:0 error:NULL]options:0 error:NULL]:nil;}
static NSString *Token(int expiry){
    NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"exp":@(expiry),@"sub":@"PRIVATE_SUBJECT_CANARY"}options:0 error:NULL];size_t length=0;mbedtls_base64_encode(NULL,0,&length,data.bytes,data.length);NSMutableData *out=[NSMutableData dataWithLength:length];mbedtls_base64_encode(out.mutableBytes,length,&length,data.bytes,data.length);
    NSString *s=[[[NSString alloc]initWithBytes:out.bytes length:length encoding:NSASCIIStringEncoding]autorelease];s=[[[s stringByReplacingOccurrencesOfString:@"="withString:@""]stringByReplacingOccurrencesOfString:@"+"withString:@"-"]stringByReplacingOccurrencesOfString:@"/"withString:@"_"];return [NSString stringWithFormat:@"e30.%@.FAKE",s];
}
static NSArray *Cookies(NSString *value){return @[@{@"name":@"__Secure-next-auth.session-token",@"value":value,@"domain":@".chatgpt.com",@"path":@"/",@"secure":@YES,@"httpOnly":@YES,@"expiresAt":@5000}];}
static NSDictionary *Record(void){return @{@"schema":@3,@"kind":@"web",@"state":@"active",@"revision":@1,@"accessToken":Token(2000),@"expiresAt":@2000,@"owner":@"PRIVATE_OWNER_CANARY",@"cookies":Cookies(@"PRIVATE_COOKIE_CANARY")};}
@interface Store:NSObject<CGXWebStore>{@public NSDictionary *value,*old;BOOL failRead,failWrite,failClear;NSUInteger writes,legacyReads,legacyClears;}
@end
@implementation Store
- (NSDictionary *)load:(NSInteger *)s{*s=failRead?-1:0;return failRead?nil:value;}
- (NSDictionary *)legacy:(NSInteger *)s{legacyReads++;*s=0;return old;}
- (BOOL)save:(NSDictionary *)r status:(NSInteger *)s{*s=failWrite?-2:0;if(failWrite)return NO;writes++;[value release];value=[Copy(r)retain];return YES;}
- (BOOL)clearLegacy:(NSInteger *)s{legacyClears++;*s=failClear?-3:0;if(failClear)return NO;[old release];old=nil;return YES;}
- (void)dealloc{[value release];[old release];[super dealloc];}
@end
@interface Jar:NSObject<CGXWebCookieJar>{@public NSArray *value;NSUInteger installs,clears;}
@end
@implementation Jar
- (NSArray *)snapshot{return value?:@[];}
- (void)install:(NSArray *)r{installs++;[value release];value=[Copy(r)retain];}
- (void)clear{clears++;[value release];value=nil;}
- (void)dealloc{[value release];[super dealloc];}
@end
@interface Task:NSObject<CGXWebTask>{@public BOOL cancelled;}
@end
@implementation Task
- (void)cancel{cancelled=YES;}
@end
@interface Provider:NSObject<CGXWebProvider>{@public NSMutableArray *validations,*fetches;NSUInteger validateCount,fetchCount;BOOL immediate;}
- (void)replyValidate:(NSDictionary *)r;
- (void)replyFetch:(NSDictionary *)r;
@end
@implementation Provider
- (id)init{if((self=[super init])){validations=[NSMutableArray new];fetches=[NSMutableArray new];}return self;}
- (id<CGXWebTask>)validate:(NSString *)t owner:(NSString *)o completion:(CGXWebReply)c{validateCount++;Task *task=[[[Task alloc]init]autorelease];if(immediate)c(@{@"status":@200,@"issue":@"",@"owner":@"PRIVATE_OWNER_CANARY"});else[validations addObject:@{@"reply":[[c copy]autorelease],@"task":task,@"token":t,@"owner":o?:@""}];return task;}
- (id<CGXWebTask>)fetch:(NSArray *)cookies completion:(CGXWebReply)c{fetchCount++;Task *task=[[[Task alloc]init]autorelease];if(immediate)c(@{@"status":@200,@"issue":@"",@"accessToken":Token(3000),@"cookies":cookies});else[fetches addObject:@{@"reply":[[c copy]autorelease],@"task":task,@"cookies":cookies}];return task;}
- (void)replyValidate:(NSDictionary *)r{Check(validations.count>0,"validation reply queued");CGXWebReply c=[[validations[0][@"reply"]copy]autorelease];[validations removeObjectAtIndex:0];c(r);}
- (void)replyFetch:(NSDictionary *)r{Check(fetches.count>0,"fetch reply queued");CGXWebReply c=[[fetches[0][@"reply"]copy]autorelease];[fetches removeObjectAtIndex:0];c(r);}
- (void)dealloc{[validations release];[fetches release];[super dealloc];}
@end
static NSDictionary *Accepted(void){return @{@"status":@200,@"issue":@"",@"owner":@"PRIVATE_OWNER_CANARY"};}
static NSDictionary *Fetched(int expiry){return @{@"status":@200,@"issue":@"",@"accessToken":Token(expiry),@"cookies":Cookies(@"ROTATED_COOKIE_CANARY")};}
static CGXWebSession *Session(Store *s,Provider *p,Jar *j){return [[[CGXWebSession alloc]initWithStore:s provider:p jar:j clock:^{return now;}]autorelease];}
static Store *Active(void){Store *s=[[[Store alloc]init]autorelease];s->value=[Record()retain];return s;}
static void NoSecrets(CGXWebSession *s){NSString *text=[[[NSString alloc]initWithData:[NSJSONSerialization dataWithJSONObject:[s diagnostics]options:0 error:NULL]encoding:NSUTF8StringEncoding]autorelease];Check([text rangeOfString:@"CANARY"].location==NSNotFound,"diagnostics redact secrets");Check([text rangeOfString:Token(2000)].location==NSNotFound,"diagnostics redact bearer");}
static void Scenarios(void){
    Store *s=[[[Store alloc]init]autorelease];Provider *p=[[[Provider alloc]init]autorelease];Jar *j=[[[Jar alloc]init]autorelease];j->value=[Cookies(@"PRIVATE_COOKIE_CANARY")retain];CGXWebSession *a=Session(s,p,j);
    [a restore];Check([a.phase isEqual:@"signed_out"]&&p->validateCount==0&&p->fetchCount==0,"empty restore makes no requests");
    Check(![CGXWebSession validAccessToken:@"header\r\ninjection"],"token header injection refused");Check([CGXWebSession tokenExpiry:Token(2000)]==2000,"JWT expiry decoded with iOS6 library");
    NSUInteger gen=[a beginSignIn];Check(![a acceptWebCredential:@{@"accessToken":Token(2000)}generation:gen-1],"stale login refused");
    for(id invalid in @[NSNull.null, @[], @"unexpected", @1, @{@"accessToken":NSNull.null}]) {
        BOOL accepted=NO;
        @try { accepted=[a acceptWebCredential:invalid generation:gen]; }
        @catch (NSException *exception) { (void)exception; Check(NO,"malformed credential raised exception"); }
        Check(!accepted && !p->validateCount && !s->writes && [a.phase isEqual:@"signing_in"],"invalid login payload rejected before validation");
    }
    Check([a acceptWebCredential:@{@"accessToken":Token(2000),@"email":@"PROFILE_CANARY"}generation:gen],"login candidate submitted");Check(s->writes==0&&!a.authenticated,"no auth before server validation");
    [a cancelSignIn];[p replyValidate:Accepted()];Check(!a.authenticated&&s->value==nil,"late login validation after cancel ignored");
    gen=[a beginSignIn];[a acceptWebCredential:@{@"accessToken":Token(2000)}generation:gen];[p replyValidate:Accepted()];Check(a.authenticated&&s->value.count==8,"minimal verified web record stored");Check([s->value[@"kind"]isEqual:@"web"]&&[s->value[@"cookies"]count]==1,"cookie and token stored together");
    [a cancelSignIn];Check(a.authenticated,"late cancel cannot undo completed login");NoSecrets(a);
    NSDictionary *priorRecord=Copy(s->value);gen=[a beginSignIn];[a acceptWebCredential:@{@"accessToken":Token(3000)}generation:gen];[p replyValidate:@{@"status":@401,@"issue":@"invalid_session"}];Check([s->value isEqual:priorRecord],"failed replacement login preserves previous durable session");gen=[a beginSignIn];[a cancelSignIn];Check(a.authenticated&&[s->value isEqual:priorRecord],"cancel after login retry restores prior authenticated session");

    s=[[[Store alloc]init]autorelease];s->old=[@{@"accessToken":Token(2000),@"expiresAt":@2000}retain];p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];Check(p->validateCount==1&&p->fetchCount==0&&s->value==nil,"V1 migration validates before commit");[p replyValidate:Accepted()];Check(a.authenticated&&s->old!=nil&&[s->value[@"cookies"]count]>0,"migration retains V1 until explicit logout");
    s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[a restore];Check(p->validateCount==1,"restore is single flight");[p replyValidate:Accepted()];Check(a.authenticated,"cold start validated");
    [a renew];[a renew];[a restore];Check(p->fetchCount==1,"concurrent callers share one session GET");Check([s->value[@"accessToken"]isEqual:Token(2000)],"old record retained before fetch validation");
    [p replyFetch:Fetched(3000)];Check(p->validateCount==2&&[p->validations[0][@"owner"]isEqual:@"PRIVATE_OWNER_CANARY"],"renewal bound to existing owner");Check([s->value[@"accessToken"]isEqual:Token(2000)],"new bearer not stored before native validation");[p replyValidate:Accepted()];Check(a.authenticated&&[s->value[@"accessToken"]isEqual:Token(3000)]&&[s->value[@"cookies"][0][@"value"]isEqual:@"ROTATED_COOKIE_CANARY"],"validated bearer and rotated cookie committed atomically");Check([[a diagnostics][@"bearerChanged"]boolValue]&&[[a diagnostics][@"expiryAdvanced"]boolValue],"actual renewal classified");NoSecrets(a);

    for(NSString *issue in @[@"network_unavailable",@"access_denied",@"rate_limited",@"server_unavailable",@"bad_response"]){
        now=1000;s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];NSDictionary *before=Copy(s->value);[a renew];[p replyFetch:@{@"status":@403,@"issue":issue}];Check([s->value isEqual:before]&&!a.authenticated,"failed fetch preserves durable credentials");[a activate];Check(p->fetchCount==1,"failure does not automatically retry");NoSecrets(a);
    }
    // Account profile from /me: stored with the active record, kept across a renewal that carries none,
    // never in diagnostics, gone after logout; malformed profiles make the record invalid.
    now=1000;s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:@{@"status":@200,@"issue":@"",@"owner":@"PRIVATE_OWNER_CANARY",@"profile":@{@"name":@"PROFILE_NAME_CANARY",@"email":@"profile@canary.test"}}];
    Check(a.authenticated&&[a.profile[@"name"]isEqual:@"PROFILE_NAME_CANARY"]&&[s->value[@"profile"][@"email"]isEqual:@"profile@canary.test"]&&[CGXWebSession validRecord:s->value],"profile stored with the active record");NoSecrets(a);
    [a renew];[p replyFetch:Fetched(3000)];[p replyValidate:Accepted()];Check([a.profile[@"name"]isEqual:@"PROFILE_NAME_CANARY"],"profile kept across a renewal without one");
    {NSMutableDictionary *bad=[[s->value mutableCopy]autorelease];bad[@"profile"]=@{@"name":@"x",@"photo":@"y"};Check(![CGXWebSession validRecord:bad],"unknown profile key rejected");bad[@"profile"]=@{@"name":@"a\nb"};Check(![CGXWebSession validRecord:bad],"multi-line profile rejected");}
    Check([a signOut]&&a.profile==nil&&s->value[@"profile"]==nil,"logout drops the profile");
    now=1000;s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];NSDictionary *before=Copy(s->value);[a renew];[p replyFetch:Fetched(3000)];[p replyValidate:@{@"status":@200,@"issue":@"",@"owner":@"OTHER_OWNER_CANARY"}];Check([s->value isEqual:before]&&[a.issue isEqual:@"owner_changed"],"automatic owner change refused");
    s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];[a renew];[p replyFetch:Fetched(900)];Check([a.phase isEqual:@"reauthentication_required"]&&p->validateCount==1,"expired fetched bearer not authenticated");Check([s->value[@"state"]isEqual:@"reauthentication_required"],"reauth requirement persisted");
    Provider *p2=[[[Provider alloc]init]autorelease];CGXWebSession *again=Session(s,p2,j);[again restore];Check(!again.authenticated&&p2->fetchCount==0&&p2->validateCount==0,"reauth state cannot resurrect on restart");
    s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];[a renew];[p replyFetch:@{@"status":@200,@"issue":@"no_session"}];Check([a.phase isEqual:@"reauthentication_required"]&&!a.authenticated,"empty web session asks for login");

    s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:@{@"status":@401,@"issue":@"invalid_session"}];Check(p->fetchCount==1,"restored 401 gets one web-session recovery");[p replyFetch:Fetched(3000)];[p replyValidate:@{@"status":@401,@"issue":@"invalid_session"}];Check(p->fetchCount==1&&!a.authenticated&&[a.phase isEqual:@"reauthentication_required"],"fresh 401 does not loop");
    s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:@{@"status":@403,@"issue":@"access_denied"}];Check(p->fetchCount==0&&s->value!=nil,"challenge stops rather than retries");

    s=Active();s->old=[@{@"accessToken":Token(2000)}retain];p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];Task *inflight=p->validations[0][@"task"];Check([a signOut],"logout succeeds locally");Check(inflight->cancelled,"logout cancels owned operation");[p replyValidate:Accepted()];Check(!a.authenticated&&[s->value[@"state"]isEqual:@"signed_out"]&&s->old==nil&&j->value==nil,"late validation cannot undo logout");
    p2=[[[Provider alloc]init]autorelease];again=Session(s,p2,j);NSUInteger legacyReads=s->legacyReads;[again restore];Check(!again.authenticated&&p2->validateCount==0&&p2->fetchCount==0&&s->legacyReads==legacyReads,"logout tombstone stops V1 fallback");
    j->value=[Cookies(@"PRIVATE_COOKIE_CANARY")retain];s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];[a renew];[a signOut];[p replyFetch:Fetched(3000)];Check(p->validateCount==1&&!a.authenticated&&j->value==nil,"late fetched cookie cannot resurrect session");

    s=[[[Store alloc]init]autorelease];s->old=[@{@"accessToken":Token(2000)}retain];s->failWrite=YES;p=[[[Provider alloc]init]autorelease];j->value=[Cookies(@"PRIVATE_COOKIE_CANARY")retain];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];Check(!a.authenticated&&s->old!=nil&&s->value==nil&&[a.issue isEqual:@"storage_write"],"migration write failure preserves V1");Check(![a signOut]&&j->value!=nil,"failed tombstone write cannot claim successful logout");
    s->failWrite=NO;s->failClear=YES;Check(![a signOut]&&[s->value[@"state"]isEqual:@"signed_out"]&&[s->value[@"legacyCleanupPending"]boolValue]&&s->old!=nil,"cleanup failure keeps durable migration barrier");
    p2=[[[Provider alloc]init]autorelease];again=Session(s,p2,j);legacyReads=s->legacyReads;[again restore];Check(p2->validateCount==0&&s->legacyReads==legacyReads&&again.hasStoredSession,"pending logout remains retryable without reauth");s->failClear=NO;Check([again signOut]&&s->old==nil&&!again.hasStoredSession,"logout cleanup retry completes");
    s=[[[Store alloc]init]autorelease];s->failRead=YES;p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];Check([a.issue isEqual:@"storage_read"]&&s->legacyReads==0,"storage read failure never falls back");
    NSMutableDictionary *bad=[Record()mutableCopy];bad[@"kind"]=@"native";s=[[[Store alloc]init]autorelease];s->value=[bad copy];[bad release];a=Session(s,p,j);[a restore];Check([a.issue isEqual:@"storage_invalid"]&&s->legacyReads==0,"native grant never interpreted as web record");

    now=1945;s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];[a renew];[p replyFetch:@{@"status":@200,@"issue":@"",@"accessToken":Token(2000),@"cookies":Cookies(@"SAME_COOKIE_CANARY")}];[p replyValidate:Accepted()];Check(![[a diagnostics][@"bearerChanged"]boolValue]&&![[a diagnostics][@"expiryAdvanced"]boolValue],"unchanged response not claimed as renewal");Check([a secondsUntilRenewal]==55,"unchanged near-expiry result schedules actual expiry");now=1980;[a activate];Check(p->fetchCount==1,"unchanged bearer does not trigger a polling loop");now=2000;[a activate];Check(p->fetchCount==2&&!a.authenticated,"expiry triggers native web renewal");[p replyFetch:Fetched(3000)];[p replyValidate:Accepted()];Check(a.authenticated,"renewal recovers after actual expiry");
    now=1000;s=Active();p=[[[Provider alloc]init]autorelease];p->immediate=YES;a=Session(s,p,j);[a restore];Check(a.authenticated,"synchronous validation supported");[a renew];Check(a.authenticated&&[s->value[@"accessToken"]isEqual:Token(3000)],"synchronous fetch and validation supported");NoSecrets(a);
    now=1000;NSMutableDictionary *withoutCookies=[[Record()mutableCopy]autorelease];withoutCookies[@"cookies"]=@[];s=[[[Store alloc]init]autorelease];s->value=[withoutCookies copy];p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];Check(a.authenticated&&!a.renewable&&[a secondsUntilRenewal]==1000,"nonrenewable token still has expiry timer");now=2000;[a activate];Check(!a.authenticated&&[a.phase isEqual:@"reauthentication_required"]&&p->fetchCount==0,"missing renewal cookie never leaves expired authenticated UI");
    now=1980;s=Active();p=[[[Provider alloc]init]autorelease];a=Session(s,p,j);[a restore];[p replyValidate:Accepted()];[a renew];[p replyFetch:@{@"status":@200,@"issue":@"",@"accessToken":Token(2000),@"cookies":Cookies(@"SAME_COOKIE_CANARY")}];[p replyValidate:Accepted()];Check([a secondsUntilRenewal]==20,"cooldown cannot push timer past expiry");now=2000;[a activate];Check(p->fetchCount==2&&!a.authenticated,"actual expiry can recover during cooldown");[p replyFetch:Fetched(3000)];[p replyValidate:Accepted()];
}
static void CookieScenarios(void){
    now=1000;NSArray *c=Cookies(@"PRIVATE_COOKIE_CANARY");Check([CGXWebCookies validRecords:c],"cookie roundtrip accepted");Check([[CGXWebCookies header:c now:1000]rangeOfString:@"PRIVATE_COOKIE_CANARY"].location!=NSNotFound,"owned session sent only in memory");Check([[CGXWebCookies header:c now:6000]length]==0,"expired cookie not sent");
    for(NSDictionary *edit in @[@{@"domain":@"evil.invalid"},@{@"domain":@"chatgpt.com.evil.invalid"},@{@"domain":@"sub.chatgpt.com"},@{@"name":@"x\r\ninjected"},@{@"value":@"x\r\ninjected"},@{@"secure":@NO},@{@"path":@42},@{@"name":[NSNull null]},@{@"httpOnly":@2}]){
        NSMutableDictionary *r=[[c[0]mutableCopy]autorelease];[r addEntriesFromDictionary:edit];Check(![CGXWebCookies validRecords:@[r]],"invalid cookie refused");
    }
    Check(![CGXWebCookies validRecords:@[c[0],c[0]]],"duplicate cookie tuple refused");
    NSArray *next=[CGXWebCookies merging:c setCookies:@[@"__Secure-next-auth.session-token=ROTATED_COOKIE_CANARY; Path=/; Secure; HttpOnly"]now:1000];Check(next.count==1&&[next[0][@"value"]isEqual:@"ROTATED_COOKIE_CANARY"],"Set-Cookie replacement merged");
    next=[CGXWebCookies merging:c setCookies:@[@"__Secure-next-auth.session-token=; Path=/; Secure; HttpOnly; Expires=Thu, 01 Jan 1970 00:00:00 GMT"]now:1000];Check(next.count==0,"expired empty Set-Cookie deletes saved cookie");
    Check(![CGXWebCookies hasSession:next now:1000]&&![CGXWebCookies hasSession:c now:6000],"deleted or expired cookie is not renewal material");
    next=[CGXWebCookies merging:c setCookies:@[@"x=foreign; Domain=evil.invalid; Path=/; Secure"]now:1000];Check([next isEqual:c],"foreign Set-Cookie ignored");
    NSMutableDictionary *pathCookie=[[c[0]mutableCopy]autorelease];pathCookie[@"path"]=@"/api/auth/sessionevil";Check([[CGXWebCookies header:@[pathCookie]now:1000]length]==0,"cookie path boundary checked");
    NSMutableDictionary *bad=[Record()mutableCopy];bad[@"email"]=@"PROFILE_CANARY";Check(![CGXWebSession validRecord:bad],"record schema strips no arbitrary profile");[bad removeObjectForKey:@"email"];bad[@"expiresAt"]=@3000;Check(![CGXWebSession validRecord:bad],"persisted expiry bound to actual bearer");[bad release];
}
int main(void){NSAutoreleasePool *pool=[NSAutoreleasePool new];Scenarios();CookieScenarios();printf("WEB_SESSION_CORE_VERIFIED checks=%lu\n",(unsigned long)checks);[pool drain];return 0;}
