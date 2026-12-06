#import "CGXGroupConversationNetwork.h"
#import "CGXGroupConversationPolicy.h"
#import "../CGXAPIWebAdapter.h"
#import "../CGXAPIHTTP.h"
#import <dispatch/dispatch.h>
#import "../../core/CGXContent.h"

@interface CGXGroupConversationNetworkTask : NSObject <CGXAPITask> { BOOL _cancelled; }
- (BOOL)cancelled;
@end
@implementation CGXGroupConversationNetworkTask
- (void)cancel { @synchronized(self) { _cancelled=YES; } }
- (BOOL)cancelled { @synchronized(self) { return _cancelled; } }
@end

@implementation CGXGroupConversationNetwork
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots {
    if ((self=[super init])) {
        if (!adapter || !roots.length) { [self release]; return nil; }
        _adapter=[adapter retain]; _roots=[roots copy];
    }
    return self;
}
- (id<CGXAPITask>)request:(NSURLRequest *)request context:(NSDictionary *)ctx completion:(CGXAPIReply)reply {
    CGXGroupConversationNetworkTask *task=[[[CGXGroupConversationNetworkTask alloc] init] autorelease];
    if(!NSThread.isMainThread){if(reply)dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(@"invalid_request",@"none"));});return task;}
    [[self retain]autorelease];ctx=CGXAPIJSONSnapshot(ctx,4096);
    if (!NSThread.isMainThread || !CGXGroupConversationAllowedRequest(request) || ![ctx[@"key"]isKindOfClass:NSString.class] || ![ctx[@"key"]length] || [ctx[@"key"]length]>256 || !CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{})) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return task; }
    NSMutableURLRequest *r=[[request mutableCopy] autorelease];
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [r setValue:@"https://chatgpt.com" forHTTPHeaderField:@"Origin"];
    [r setValue:@"https://chatgpt.com/" forHTTPHeaderField:@"Referer"];
    if(r.HTTPBody.length)[r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSUInteger generation=_adapter.credentialGeneration;
    NSURLRequest *authorized=[_adapter authorizeChatRequest:r expectedKey:ctx[@"key"]];
    if (!authorized) { reply(nil,CGXAPIError(@"not_authenticated",@"none")); return task; }
    if(generation!=_adapter.credentialGeneration||![ctx[@"key"]isEqual:_adapter.contextKey]){reply(nil,CGXAPIError(@"stale_context",@"none"));return task;}
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0), ^{
        NSAutoreleasePool *pool=[NSAutoreleasePool new]; NSError *network=nil;
        __block BOOL permitted=NO;dispatch_sync(dispatch_get_main_queue(),^{permitted=!task.cancelled&&generation==_adapter.credentialGeneration&&[ctx[@"key"]isEqual:_adapter.contextKey];});
        if(!permitted){dispatch_async(dispatch_get_main_queue(),^{reply(nil,CGXAPIError(task.cancelled?@"cancelled":@"stale_context",@"none"));});[pool drain];return;}
        NSDictionary *response=CGXAPIHTTPPerform(authorized,_roots,[NSSet setWithObject:@"chatgpt.com"],
            @{@"connectTimeout":@15,@"idleTimeout":@25,@"overallTimeout":@45,@"collectBody":@YES,@"maxRequestBytes":@(128*1024),@"maxDecodedBytes":@(4*1024*1024)},
            ^BOOL { return task.cancelled; },nil,nil,&network);
        NSData*responseData=[response[@"data"]isKindOfClass:NSData.class]?[[response[@"data"]copy]autorelease]:nil;
        NSArray*responseCookies=CGXAPIJSONSnapshot(response[@"setCookies"]?:@[],65536);
        id bytes=response[@"requestBytesSent"]?:network.userInfo[@"requestBytesSent"];
        NSString *sent=[bytes isKindOfClass:NSNumber.class] && ![bytes unsignedLongLongValue]?@"none":@"possible";
        NSInteger status=[response[@"status"] integerValue]; NSError *error=nil; id json=nil;
        if (!response) error=CGXAPIError(task.cancelled?@"cancelled":@"network_unavailable",sent);
        else if (![response[@"certificateVerified"] boolValue]) error=CGXAPIError(@"tls",sent);
        else if ((status<200 || status>299) && ![@[@400,@403,@404,@409,@423,@429] containsObject:@(status)]) error=CGXAPIError(status==401?@"not_authenticated":status==403?@"service_challenge":status==429?@"rate_limited":@"upstream_error",sent);
        else if(![responseCookies isKindOfClass:NSArray.class])error=CGXAPIError(@"unknown_wire_shape",sent);
        else {
            NSData *data=responseData;
            if (data.length) json=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if (data.length && ![json isKindOfClass:NSDictionary.class] && ![json isKindOfClass:NSArray.class]) error=CGXAPIError(@"unknown_wire_shape",sent);
            if (!data.length && status!=204 && status!=200) error=CGXAPIError(@"unknown_wire_shape",sent);
        }
        if(error&&status==403)error=CGXAPIError(@"service_challenge",sent);if(error&&status==429)error=CGXAPIError(@"rate_limited",sent);
        NSDictionary *result=@{@"status":@(status), @"json":json?:(id)NSNull.null};
        dispatch_async(dispatch_get_main_queue(), ^{
            if (task.cancelled) { reply(nil,CGXAPIError(@"cancelled",sent)); return; }
            if (generation!=_adapter.credentialGeneration || ![ctx[@"key"] isEqual:_adapter.contextKey]) { reply(nil,CGXAPIError(@"stale_context",sent)); return; }
            if (!error && ![_adapter acceptChatCookies:responseCookies expectedKey:ctx[@"key"] generation:generation]) { reply(nil,CGXAPIError(@"storage_failure",sent)); return; }
            // Cookie installation can synchronously cancel or replace the session.
            if (task.cancelled) { reply(nil,CGXAPIError(@"cancelled",sent)); return; }
            if (generation!=_adapter.credentialGeneration || ![ctx[@"key"] isEqual:_adapter.contextKey]) { reply(nil,CGXAPIError(@"stale_context",sent)); return; }
            reply(error?nil:result,error);
        });
        [pool drain];
    });
    return task;
}
- (void)dealloc { [_adapter release]; [_roots release]; [super dealloc]; }
@end
