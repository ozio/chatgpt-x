#import "CGXWebStore.h"
#import "CGXWebCookies.h"
#import <Security/Security.h>
#import <dispatch/dispatch.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#define CGXWebStoreBackground UIApplicationDidEnterBackgroundNotification
#define CGXWebStoreTerminate UIApplicationWillTerminateNotification
#else
#define CGXWebStoreBackground @"UIApplicationDidEnterBackgroundNotification"
#define CGXWebStoreTerminate @"UIApplicationWillTerminateNotification"
#endif
/* Cloudflare re-issues its short-lived bot cookies on many responses, and each change used to
 * rewrite the whole session record in the Keychain on the main thread. A record that differs
 * from the one last written only in those cookies (and the revision) is kept in memory and
 * written within kFlushDelay, when the app enters the background or terminates, before the
 * next load, or with the next record that changes anything else. Every other change, including
 * any session, clearance or device cookie, is written at once as before. Losing a deferred
 * write (a crash) only costs a bot cookie the server issues again. */
static const int64_t kFlushDelay=30;
static NSSet *VolatileCookies(void){static NSSet *names;static dispatch_once_t once;dispatch_once(&once,^{names=[[NSSet alloc]initWithObjects:@"__cf_bm",@"_cfuvid",nil];});return names;}
static NSArray *LastingCookies(id cookies){
    if(!cookies)return @[];if(![cookies isKindOfClass:NSArray.class])return nil;NSMutableArray *out=[NSMutableArray array];
    for(id c in cookies){if(![c isKindOfClass:NSDictionary.class])return nil;if(![VolatileCookies() containsObject:c[@"name"]])[out addObject:c];}return out;
}
static BOOL VolatileChange(NSDictionary *saved,NSDictionary *next){
    if(![saved isKindOfClass:NSDictionary.class]||![next isKindOfClass:NSDictionary.class])return NO;
    NSMutableDictionary *a=[[saved mutableCopy]autorelease],*b=[[next mutableCopy]autorelease];NSArray *ignored=@[@"revision",@"cookies"];[a removeObjectsForKeys:ignored];[b removeObjectsForKeys:ignored];
    if(![a isEqual:b])return NO;NSArray *x=LastingCookies(saved[@"cookies"]),*y=LastingCookies(next[@"cookies"]);return x&&y&&[x isEqual:y];
}
@implementation CGXWebKeychain
- (id)initWithBundle:(NSString *)bundle{if((self=[super init])){_service=[[bundle stringByAppendingString:@".web-session.v3"]copy];_legacyService=[[bundle stringByAppendingString:@".account-session.v1"]copy];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(flushNotification:)name:CGXWebStoreBackground object:nil];[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(flushNotification:)name:CGXWebStoreTerminate object:nil];}return self;}
- (NSDictionary *)query:(BOOL)legacy{return @{(id)kSecClass:(id)kSecClassGenericPassword,(id)kSecAttrService:legacy?_legacyService:_service,(id)kSecAttrAccount:legacy?@"chatgpt-web-session":@"web-session-aggregate-v3"};}
- (NSDictionary *)read:(BOOL)legacy status:(NSInteger *)status {
    NSMutableDictionary *q=[[[self query:legacy]mutableCopy]autorelease];q[(id)kSecReturnData]=@YES;q[(id)kSecMatchLimit]=(id)kSecMatchLimitOne;
    CFTypeRef raw=NULL;OSStatus s=SecItemCopyMatching((CFDictionaryRef)q,&raw);if(s==errSecItemNotFound){*status=0;return nil;}
    *status=s;if(s||!raw){if(!s)*status=errSecDecode;if(raw)CFRelease(raw);return nil;}
    id value=CFGetTypeID(raw)==CFDataGetTypeID()&&[(NSData *)raw length]<=98304?[NSJSONSerialization JSONObjectWithData:(NSData *)raw options:0 error:NULL]:nil;CFRelease(raw);
    if(![value isKindOfClass:NSDictionary.class]||(!legacy&&![CGXWebSession validRecord:value])){*status=errSecDecode;return nil;}return value;
}
- (NSDictionary *)load:(NSInteger *)status{
    @synchronized(self){[self flush];[_pending release];_pending=nil;NSDictionary *value=[self read:NO status:status];
        [_durable release];_durable=nil;if(value&&!*status){NSData *data=[NSJSONSerialization dataWithJSONObject:value options:0 error:NULL];_durable=data?[[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]retain]:nil;}
        return value;}
}
- (NSDictionary *)legacy:(NSInteger *)status{return [self read:YES status:status];}
- (BOOL)save:(NSDictionary *)record status:(NSInteger *)status {
    if(![CGXWebSession validRecord:record]){*status=errSecParam;return NO;}
    NSData *data=[NSJSONSerialization dataWithJSONObject:record options:0 error:NULL];if(!data||data.length>98304){*status=errSecParam;return NO;}
    NSDictionary *written=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    @synchronized(self){
        if(_durable&&VolatileChange(_durable,written)){[_pending release];_pending=[data copy];*status=errSecSuccess;[self scheduleFlush];return YES;}
        if(![self write:data status:status])return NO;
        [_pending release];_pending=nil;[_durable release];_durable=[written retain];return YES;
    }
}
- (void)scheduleFlush{
    if(_flushScheduled)return;_flushScheduled=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,kFlushDelay*NSEC_PER_SEC),dispatch_get_main_queue(),^{@synchronized(self){_flushScheduled=NO;[self flush];}});
}
- (void)flushNotification:(NSNotification *)note{(void)note;@synchronized(self){[self flush];}}
- (void)flush{
    if(!_pending)return;NSInteger status=0;if(![self write:_pending status:&status])return; // kept for the next trigger
    NSDictionary *written=[NSJSONSerialization JSONObjectWithData:_pending options:0 error:NULL];[_durable release];_durable=[written retain];[_pending release];_pending=nil;
}
- (BOOL)write:(NSData *)data status:(NSInteger *)status {
    NSDictionary *attrs=@{(id)kSecValueData:data,(id)kSecAttrAccessible:(id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly};
    OSStatus s=SecItemUpdate((CFDictionaryRef)[self query:NO],(CFDictionaryRef)attrs);
    if(s==errSecItemNotFound){NSMutableDictionary *q=[[[self query:NO]mutableCopy]autorelease];[q addEntriesFromDictionary:attrs];s=SecItemAdd((CFDictionaryRef)q,NULL);}
    *status=s;return s==errSecSuccess;
}
- (BOOL)clearLegacy:(NSInteger *)status{OSStatus s=SecItemDelete((CFDictionaryRef)[self query:YES]);if(s==errSecItemNotFound)s=errSecSuccess;*status=s;return s==errSecSuccess;}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];[self flush];[_durable release];[_pending release];[_service release];[_legacyService release];[super dealloc];}
@end
@implementation CGXWebSystemJar
- (NSArray *)snapshot{return [CGXWebCookies snapshot:[NSHTTPCookieStorage sharedHTTPCookieStorage]now:[[NSDate date]timeIntervalSince1970]];}
- (void)install:(NSArray *)records{[CGXWebCookies install:records jar:[NSHTTPCookieStorage sharedHTTPCookieStorage]now:[[NSDate date]timeIntervalSince1970]];}
- (void)clear{[CGXWebCookies clearJar:[NSHTTPCookieStorage sharedHTTPCookieStorage]];}
@end
