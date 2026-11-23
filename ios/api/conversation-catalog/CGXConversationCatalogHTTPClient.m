#import "CGXConversationCatalogHTTPClient.h"
#import "CGXConversationCatalogPolicy.h"
#import "../CGXAPIWebAdapter.h"
#import "../CGXAPIHTTP.h"
#import <dispatch/dispatch.h>

@interface CGXConversationCatalogHTTPTask : NSObject <CGXAPITask> { BOOL _cancelled; }
- (BOOL)cancelled;
@end
@implementation CGXConversationCatalogHTTPTask
- (void)cancel { @synchronized(self) { _cancelled=YES; } }
- (BOOL)cancelled { @synchronized(self) { return _cancelled; } }
@end

@implementation CGXConversationCatalogHTTPClient
- (id)initWithAdapter:(CGXAPIWebAdapter *)adapter roots:(NSString *)roots {
    if ((self=[super init])) {
        if (!adapter || !roots.length) { [self release]; return nil; }
        _adapter=[adapter retain]; _roots=[roots copy];
    }
    return self;
}
- (id<CGXAPITask>)request:(NSURLRequest *)request context:(NSDictionary *)ctx completion:(CGXAPIReply)reply {
    CGXConversationCatalogHTTPTask *task=[[[CGXConversationCatalogHTTPTask alloc] init] autorelease];
    if (!NSThread.isMainThread || !CGXAllowsConversationCatalogRequest(request)) { reply(nil,CGXAPIError(@"invalid_request",@"none")); return task; }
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
            @{@"connectTimeout":@15,@"idleTimeout":@25,@"overallTimeout":@45,@"collectBody":@YES,@"maxRequestBytes":@32768,@"maxDecodedBytes":@(4*1024*1024)},
            ^BOOL { return task.cancelled; },nil,nil,&network);
        id bytes=response[@"requestBytesSent"]?:network.userInfo[@"requestBytesSent"];
        NSString *sent=[bytes isKindOfClass:NSNumber.class] && ![bytes unsignedLongLongValue]?@"none":@"possible";
        NSInteger status=[response[@"status"] integerValue]; NSError *error=nil; id json=nil;
        if (!response) error=CGXAPIError(task.cancelled?@"cancelled":@"network_unavailable",sent);
        else if (![response[@"certificateVerified"] boolValue]) error=CGXAPIError(@"tls",sent);
        else if ((status<200 || status>299) && status!=404) error=CGXAPIError(status==401?@"not_authenticated":status==403?@"service_challenge":status==429?@"rate_limited":@"upstream_error",sent);
        else {
            NSData *data=response[@"data"];
            // These allowlisted DELETE endpoints have no response payload contract.
            // Accept empty or JSON null only for successful DELETE; reads stay strict.
            NSString *body=data.length?[[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]autorelease]:nil;
            BOOL emptyDelete=[authorized.HTTPMethod isEqual:@"DELETE"] && status>=200 && status<=299 &&
                (!data.length || [[body stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]isEqual:@"null"]);
            if (!emptyDelete && data.length) json=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            if (!emptyDelete && data.length && ![json isKindOfClass:NSDictionary.class] && ![json isKindOfClass:NSArray.class]) error=CGXAPIError(@"unknown_wire_shape",sent);
            if (!emptyDelete && !data.length && status!=204) error=CGXAPIError(@"unknown_wire_shape",sent);
        }
        NSDictionary *result=@{@"status":@(status), @"json":json?:(id)NSNull.null};
        dispatch_async(dispatch_get_main_queue(), ^{
            if (task.cancelled) { reply(nil,CGXAPIError(@"cancelled",sent)); return; }
            if (generation!=_adapter.credentialGeneration || ![ctx[@"key"] isEqual:_adapter.contextKey]) { reply(nil,CGXAPIError(@"stale_context",sent)); return; }
            if (!error && ![_adapter acceptChatCookies:response[@"setCookies"]?:@[] expectedKey:ctx[@"key"] generation:generation]) { reply(nil,CGXAPIError(@"storage_failure",sent)); return; }
            reply(error?nil:result,error);
        });
        [pool drain];
    });
    return task;
}
- (void)dealloc { [_adapter release]; [_roots release]; [super dealloc]; }
@end
