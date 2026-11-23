#import "CGXAccountControlsClient.h"
#import "CGXAccountControlsPolicy.h"
#import "../CGXAPIWebAdapter.h"
#import "../CGXAPIHTTP.h"
#import <dispatch/dispatch.h>

// Private concrete session boundary; never exposes WebSession or credentials.
@interface CGXAPIWebAdapter(CGXAccountControlsPrivateLogout)
- (BOOL)signOutCurrentContextForKey:(NSString*)key generation:(NSUInteger)generation user:(NSString*)user;
@end
@implementation CGXAPIWebAdapter(CGXAccountControlsPrivateLogout)
- (BOOL)signOutCurrentContextForKey:(NSString*)key generation:(NSUInteger)generation user:(NSString*)user{if(!NSThread.isMainThread||generation!=self.credentialGeneration||![key isEqual:self.contextKey]||![self chatMatchesOwner:user])return NO;return[_session signOut];}
@end
@interface CGXAccountControlsClientTask : NSObject <CGXAPITask> { BOOL _cancelled,_terminal; }
- (BOOL)cancelled;
- (BOOL)complete;
@end
@implementation CGXAccountControlsClientTask
- (void)cancel { @synchronized(self) { if(!_terminal)_cancelled=YES; } }
- (BOOL)cancelled { @synchronized(self) { return _cancelled; } }
- (BOOL)complete { @synchronized(self) { _terminal=YES;return!_cancelled; } }
@end

@implementation CGXAccountControlsClient
- (void)observePolicy:(id)raw path:(NSString *)path context:(NSDictionary *)ctx generation:(NSUInteger)generation {
    if (![raw isKindOfClass:NSDictionary.class]) return;
    NSMutableDictionary *policy=[NSMutableDictionary dictionary];
    if ([path isEqual:@"/backend-api/user_system_messages"]) {
        id tools=raw[@"disabled_tools"]; BOOL valid=[tools isKindOfClass:NSArray.class] && [tools count]<=64;
        if (valid) for (id value in tools) if (![value isKindOfClass:NSString.class] || ![value length] || [value length]>128) valid=NO;
        if (valid) policy[@"webSearch"]=@YES;
    } else if ([path isEqual:@"/backend-api/settings/user"]) {
        id s=raw[@"settings"]; if (![s isKindOfClass:NSDictionary.class]) return;
        id locks=s[@"amphora_locks"]; if (locks && locks!=NSNull.null && ![locks isKindOfClass:NSDictionary.class]) return;
        NSDictionary *map=@{@"image_gen_enabled":@"imageCreation",@"precise_location_allowed":@"location",@"golden_hour":@"automaticMemoryManagement"};
        for (NSString *key in map) {
            id value=s[key], locked=[locks isKindOfClass:NSDictionary.class]?locks[key]:nil;
            BOOL known=CGXAPISchemaCheck(value,@{@"type":@"boolean"},@{}) && (!locked || CGXAPISchemaCheck(locked,@{@"type":@"boolean"},@{}));
            if (known) policy[map[key]]=@(![locked isEqual:@YES]);
        }
        id restricted=s[@"precise_location_restricted_reason"];
        if (restricted && restricted!=NSNull.null && (![restricted isKindOfClass:NSString.class] || [restricted length])) policy[@"location"]=@NO;
    }
    if (!policy.count) return;
    if (![_policyContext isEqual:ctx] || _policyCredentialGeneration!=generation) {
        [_observedPolicy release]; _observedPolicy=[NSMutableDictionary new];
        [_policyContext release]; _policyContext=[CGXAPIJSONSnapshot(ctx,4096) retain];
    }
    _policyCredentialGeneration=generation; _policyAt=NSProcessInfo.processInfo.systemUptime;
    for (NSString *key in policy) _observedPolicy[key]=@{@"allowed":policy[key],@"at":@(_policyAt)};
}
- (NSDictionary *)trustedPreferencesPolicyForContext:(NSDictionary *)ctx {
    NSTimeInterval age=NSProcessInfo.processInfo.systemUptime-_policyAt;
    if (!NSThread.isMainThread || ![_policyContext isEqual:ctx] || _policyCredentialGeneration!=_adapter.credentialGeneration || ![ctx[@"key"]isEqual:_adapter.contextKey] || age<0 || age>300) return nil;
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    for (NSString *key in _observedPolicy) { NSDictionary *observation=_observedPolicy[key]; NSTimeInterval fieldAge=NSProcessInfo.processInfo.systemUptime-[observation[@"at"]doubleValue]; if (fieldAge>=0 && fieldAge<=300) out[key]=observation[@"allowed"]; }
    return CGXAPIJSONSnapshot(out,4096);
}
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots {
    if ((self=[super init])) {
        if (!adapter || !roots.length) { [self release]; return nil; }
        _adapter=[adapter retain]; _roots=[roots copy];
    }
    return self;
}
- (id<CGXAPITask>)request:(NSURLRequest *)request context:(NSDictionary *)ctx completion:(CGXAPIReply)reply {
    CGXAccountControlsClientTask *task=[[[CGXAccountControlsClientTask alloc] init] autorelease];
    if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return task;}ctx=CGXAPIJSONSnapshot(ctx,4096);
    BOOL account=[@[@"/backend-api/accounts/data_export",@"/backend-api/accounts/deactivate"]containsObject:request.URL.path],logout=[request.URL.path isEqual:@"/backend-api/accounts/deactivate"],ownerBound=account||[request.URL.path hasPrefix:@"/backend-api/conversation/"];
    if (!CGXAccountControlsAllowedRequest(request) || ![ctx[@"key"]isKindOfClass:NSString.class] || ![ctx[@"key"]length] || [ctx[@"key"]length]>256 || !CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{})) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return task; }
    if(ownerBound&&(![ctx[@"userId"]isKindOfClass:NSString.class]||![_adapter chatMatchesOwner:ctx[@"userId"]])){reply(nil,CGXAPIError(@"owner_mismatch",@"none"));return task;}
    NSMutableURLRequest *r=[[request mutableCopy] autorelease];
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [r setValue:@"https://chatgpt.com" forHTTPHeaderField:@"Origin"];
    [r setValue:@"https://chatgpt.com/" forHTTPHeaderField:@"Referer"];
    NSUInteger generation=_adapter.credentialGeneration;
    NSURLRequest *authorized=[_adapter authorizeChatRequest:r expectedKey:ctx[@"key"]];
    if (!authorized) { reply(nil,CGXAPIError(@"not_authenticated",@"none")); return task; }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), ^{
        NSAutoreleasePool *pool=[NSAutoreleasePool new]; NSError *network=nil;
        NSDictionary *response=CGXAPIHTTPPerform(authorized,_roots,[NSSet setWithObject:@"chatgpt.com"],
            @{@"connectTimeout":@15,@"idleTimeout":@25,@"overallTimeout":@45,@"collectBody":@YES,@"maxRequestBytes":@(128*1024),@"maxDecodedBytes":@(4*1024*1024)},
            ^BOOL { return task.cancelled; },nil,nil,&network);
        id bytes=response[@"requestBytesSent"]?:network.userInfo[@"requestBytesSent"];
        NSString *sent=[bytes isKindOfClass:NSNumber.class] && ![bytes unsignedLongLongValue]?@"none":@"possible";
        NSInteger status=[response[@"status"] integerValue]; NSError *error=nil; id json=nil;
        if (!response) error=CGXAPIError(task.cancelled?@"cancelled":@"network_unavailable",sent);
        else if (![response[@"certificateVerified"] boolValue]) error=CGXAPIError(@"tls",sent);
        else if ((status<200 || status>299) && status!=404&&status!=410&&!(account&&(status==400||status==401||status==403||status==409))) error=CGXAPIError(status==401?@"not_authenticated":status==403?@"service_challenge":status==429?@"rate_limited":@"upstream_error",sent);
        else {
            NSData *data=response[@"data"];
            if (data.length) json=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if (data.length && ![json isKindOfClass:NSDictionary.class] && ![json isKindOfClass:NSArray.class]) error=CGXAPIError(@"unknown_wire_shape",sent);
            if (!data.length && [r.HTTPMethod isEqual:@"GET"] && status!=404&&status!=410) error=CGXAPIError(@"unknown_wire_shape",sent);
        }
        NSDictionary *result=@{@"status":@(status), @"json":json?:(id)NSNull.null};
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![task complete]) { reply(nil,CGXAPIError(@"cancelled",sent)); return; }
            if (generation!=_adapter.credentialGeneration || ![ctx[@"key"] isEqual:_adapter.contextKey]||(ownerBound&&![_adapter chatMatchesOwner:ctx[@"userId"]])) { reply(nil,CGXAPIError(@"stale_context",sent)); return; }
            if (!error && ![_adapter acceptChatCookies:response[@"setCookies"]?:@[] expectedKey:ctx[@"key"] generation:generation]) { reply(nil,CGXAPIError(@"storage_failure",sent)); return; }
            if (!error && status>=200 && status<=299) [self observePolicy:json path:r.URL.path context:ctx generation:generation];
            reply(error?nil:result,error);
            // Any public/peer completion may install a replacement login. Recheck
            // the captured concrete credential generation, key and owner here.
            BOOL acknowledged=status>=200&&status<=299&&(json==nil||([json isKindOfClass:NSDictionary.class]&&!json[@"error"]&&!json[@"error_code"]&&![json[@"success"]isEqual:@NO]));
            if(!error&&logout&&acknowledged&&!task.cancelled)[_adapter signOutCurrentContextForKey:ctx[@"key"]generation:generation user:ctx[@"userId"]];
        });
        [pool drain];
    });
    return task;
}
- (void)dealloc { [_adapter release]; [_roots release]; [_policyContext release]; [_observedPolicy release]; [super dealloc]; }
@end
