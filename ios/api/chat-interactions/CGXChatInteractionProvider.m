#import "CGXChatInteractionProvider.h"
#import "CGXChatInteractionPolicy.h"
#import "../CGXAPIOperations.h"
#import <dispatch/dispatch.h>
#import <CommonCrypto/CommonDigest.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../CGXAPISchema.h"
static BOOL Context(id c){return[c isKindOfClass:NSDictionary.class]&&[c count]==2&&[c[@"key"]isKindOfClass:NSString.class]&&[c[@"key"]length]&&[c[@"key"]length]<=256&&CGXAPISchemaCheck(c[@"generation"],@{@"type":@"integer",@"minimum":@1},@{});}
static NSError*ErrorSnapshot(NSError*e){if(!e)return nil;if(![e isKindOfClass:NSError.class])return CGXAPIError(@"invalid_response",@"possible");id c=e.userInfo[@"code"],d=e.userInfo[@"dispatch"];return CGXAPIError([c isKindOfClass:NSString.class]?[[c copy]autorelease]:@"invalid_response",[d isKindOfClass:NSString.class]?[[d copy]autorelease]:@"possible");}
static NSString*Canonical(id v){if([v isKindOfClass:NSDictionary.class]){NSMutableArray*a=[NSMutableArray array];for(NSString*k in[[v allKeys]sortedArrayUsingSelector:@selector(compare:)])[a addObject:[NSString stringWithFormat:@"%@:%@",Canonical(k),Canonical(v[k])]];return[NSString stringWithFormat:@"{%@}",[a componentsJoinedByString:@","]];}if([v isKindOfClass:NSArray.class]){NSMutableArray*a=[NSMutableArray array];for(id x in v)[a addObject:Canonical(x)];return[NSString stringWithFormat:@"[%@]",[a componentsJoinedByString:@","]];}NSData*d=[NSJSONSerialization dataWithJSONObject:@[v]options:0 error:NULL];NSString*s=[[[NSString alloc]initWithData:d encoding:NSUTF8StringEncoding]autorelease];return[s substringWithRange:NSMakeRange(1,s.length-2)];}
static NSString*Digest(id p){NSData*d=[Canonical(p)dataUsingEncoding:NSUTF8StringEncoding];unsigned char bytes[32];CC_SHA256(d.bytes,(CC_LONG)d.length,bytes);NSMutableString*s=[NSMutableString string];for(NSUInteger i=0;i<32;i++)[s appendFormat:@"%02x",bytes[i]];return s;}
static NSString*NewID(void){CFUUIDRef u=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,u)autorelease];CFRelease(u);return s.lowercaseString;}
@class CGXChatInteractionCall;
@interface CGXChatInteractionProvider(){id<CGXAPIProvider>_next;id<CGXSessionRequestTransport>_HTTP;CGXAPIOperations*_journal;NSDictionary*_extension,*_ops,*_identity,*_identityContext,*_catalog;NSString*_catalogId;NSSet*_caps;NSMutableSet*_calls;NSString*_scope;NSUInteger _epoch,_requests,_writes,_lifecycle;BOOL _teardown,_mutating;}
- (void)cancel:(CGXChatInteractionCall*)call;
@end
@interface CGXChatInteractionCall:NSObject<CGXAPITask>{@public CGXChatInteractionProvider*owner;NSString*op;NSDictionary*p,*ctx,*plan;CGXAPIReply reply;CGXAPIEvent event;id<CGXAPITask>child;NSUInteger serial;BOOL terminal,mutation,reserved,possible,forwarded,responded;}
@end
@implementation CGXChatInteractionCall
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(!terminal)[owner cancel:self];}
- (void)dealloc{[owner release];[op release];[p release];[ctx release];[plan release];[reply release];[event release];[child release];[super dealloc];}
@end
@implementation CGXChatInteractionProvider
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP extension:(NSDictionary*)ext journalDirectory:(NSString*)dir capabilities:(NSSet*)caps error:(NSError**)error{
 if(!(self=[super init]))return nil;_extension=[CGXAPIJSONSnapshot(ext,1024*1024)retain];if(!next||!HTTP||(caps&&![caps isKindOfClass:NSSet.class])||![_extension[@"operations"]isKindOfClass:NSArray.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}NSMutableDictionary*ops=[NSMutableDictionary dictionary];for(NSDictionary*o in _extension[@"operations"]){if(!CGXChatInteractionCommand(o[@"id"])||ops[o[@"id"]]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}ops[o[@"id"]]=o;}if(caps&&![caps isSubsetOfSet:[NSSet setWithArray:ops.allKeys]]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}_ops=[ops copy];_next=[next retain];_HTTP=[HTTP retain];_caps=[(caps?:[NSSet set])copy];_calls=[NSMutableSet new];_journal=[[CGXAPIOperations alloc]initWithDirectory:dir error:error];if(!_journal){[self release];return nil;}return self;
}
- (BOOL)identityCurrent:(NSDictionary*)ctx{return[_identityContext isEqual:ctx]&&_identity.count==2;}
- (void)observeContext:(NSDictionary*)ctx{
 if(_teardown||!NSThread.isMainThread||!Context(ctx)||([_scope isEqual:ctx[@"key"]]&&_epoch==[ctx[@"generation"]unsignedIntegerValue]))return;
 [_scope release];_scope=[ctx[@"key"]copy];_epoch=[ctx[@"generation"]unsignedIntegerValue];BOOL keep=[_identityContext isEqual:ctx];_teardown=YES;if(!keep){[_identity release];_identity=nil;[_identityContext release];_identityContext=nil;[_catalog release];_catalog=nil;[_catalogId release];_catalogId=nil;}for(CGXChatInteractionCall*c in [[_calls.allObjects copy]autorelease])[self cancel:c];_teardown=NO;
}
- (BOOL)bindIdentity:(NSDictionary*)identity context:(NSDictionary*)ctx{
 [[self retain]autorelease];NSDictionary*s=@{@"type":@"object",@"properties":@{@"accountId":@{@"type":@"string",@"minLength":@1,@"maxLength":@128},@"userId":@{@"type":@"string",@"minLength":@1,@"maxLength":@256}},@"required":@[@"accountId",@"userId"],@"additionalProperties":@NO};NSDictionary*i=CGXAPIJSONSnapshot(identity,4096),*c=CGXAPIJSONSnapshot(ctx,4096);if(_teardown||!NSThread.isMainThread||!Context(c)||!CGXAPISchemaCheck(i,s,@{}))return NO;for(NSString*k in i)if([i[k]rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;
 if(![_identity isEqual:i]||![_identityContext isEqual:c]){NSUInteger expected=_lifecycle+1;[self deactivate];if(_lifecycle!=expected)return NO;}if(_teardown)return NO;[_identity release];_identity=[i retain];[_identityContext release];_identityContext=[c retain];return YES;
}
- (BOOL)current:(CGXChatInteractionCall*)c{return!_teardown&&!c->terminal&&[_scope isEqual:c->ctx[@"key"]]&&_epoch==[c->ctx[@"generation"]unsignedIntegerValue]&&(c->forwarded||[self identityCurrent:c->ctx]);}
- (void)finish:(CGXChatInteractionCall*)c result:(NSDictionary*)r error:(NSError*)e{
 if(c->terminal)return;if(c->responded&&e&&[e.userInfo[@"dispatch"]isEqual:@"none"])e=CGXAPIError(e.userInfo[@"code"],@"possible");[c retain];c->terminal=YES;if(c->reserved){NSString*state=e?(c->possible?@"uncertain":@"rejected"):@"completed";if(![_journal finish:c->p[@"operationId"]scope:c->ctx[@"key"]state:state metadata:r?@{@"receipt":r,@"plan":c->plan}:@{}error:NULL]){r=nil;e=CGXAPIError(@"storage_failure",c->possible?@"possible":@"none");}}
 if(c->mutation)_mutating=NO;CGXAPIReply cb=[[c->reply copy]autorelease];[c->reply release];c->reply=nil;[c->event release];c->event=nil;id<CGXAPITask>task=[[c->child retain]autorelease];[c->child release];c->child=nil;[_calls removeObject:c];CGXChatInteractionProvider*held=c->owner;c->owner=nil;@try{if(e){@try{[task cancel];}@catch(NSException*ignored){(void)ignored;}}if(cb)cb(r,e);}@finally{[held release];[c release];}
}
- (void)cancel:(CGXChatInteractionCall*)c{[self finish:c result:nil error:CGXAPIError(@"cancelled",c->possible?@"possible":@"none")];}
- (void)clearState{++_lifecycle;BOOL nested=_teardown;_teardown=YES;[_identity release];_identity=nil;[_identityContext release];_identityContext=nil;[_catalog release];_catalog=nil;[_catalogId release];_catalogId=nil;for(CGXChatInteractionCall*c in [[_calls.allObjects copy]autorelease])[self cancel:c];_teardown=nested;}
- (void)deactivate{if(!NSThread.isMainThread)return;[[self retain]autorelease];[self clearState];}
- (void)request:(NSURLRequest*)r write:(BOOL)write call:(CGXChatInteractionCall*)c completion:(CGXAPIReply)completion{
 [[self retain]autorelease];if(![self current:c])return;if(!r||!CGXChatInteractionAllowedRequest(r)){[self finish:c result:nil error:CGXAPIError(@"invalid_request",@"none")];return;}NSUInteger serial=++c->serial;_requests++;if(write){_writes++;c->possible=YES;}__block BOOL queued=NO;
 id<CGXAPITask>task=nil;@try{task=[_HTTP request:r context:c->ctx completion:^(NSDictionary*v,NSError*e){@synchronized(c){if(queued)return;queued=YES;}NSAutoreleasePool*pool=[NSAutoreleasePool new];NSDictionary*snapshot=CGXAPIJSONSnapshot(v,2*1024*1024);NSError*failure=ErrorSnapshot(e);void(^consume)(void)=^{if(![self current:c]||serial!=c->serial)return;if(failure){[self finish:c result:nil error:CGXAPIError(failure.userInfo[@"code"],write?failure.userInfo[@"dispatch"]:@"none")];return;}if(!CGXAPISchemaCheck(snapshot[@"status"],@{@"type":@"integer",@"minimum":@100,@"maximum":@599},@{})){[self finish:c result:nil error:CGXAPIError(@"unknown_wire_shape",write?@"possible":@"none")];return;}if(write)c->responded=YES;completion(snapshot,nil);};if(NSThread.isMainThread)consume();else dispatch_async(dispatch_get_main_queue(),consume);[pool drain];}];}@catch(NSException*exception){(void)exception;[self finish:c result:nil error:CGXAPIError(@"invalid_response",write?@"possible":@"none")];return;}
 if(![self current:c]||serial!=c->serial)[task cancel];else if(task){[c->child release];c->child=[task retain];}else[self finish:c result:nil error:CGXAPIError(@"unavailable",write?@"possible":@"none")];
}
- (void)dispatchRemote:(CGXChatInteractionCall*)c{
 if(![self current:c])return;NSURLRequest*q=CGXChatInteractionRequest(c->op,c->p);if(!q){[self finish:c result:nil error:CGXAPIError(@"invalid_request",@"none")];return;}
 if(c->mutation){NSError*e=nil;if(![_journal reserve:c->p[@"operationId"]command:c->op request:@{@"plan":c->plan}scope:c->ctx[@"key"]error:&e]){[self finish:c result:nil error:e];return;}c->reserved=YES;if(![_journal finish:c->p[@"operationId"]scope:c->ctx[@"key"]state:@"uncertain"metadata:@{}error:&e]){[self finish:c result:nil error:e];return;}}
 [self request:q write:c->mutation call:c completion:^(NSDictionary*v,NSError*unused){(void)unused;NSInteger status=[v[@"status"]integerValue];if(status<200||status>299){NSString*code=status==401?@"not_authenticated":status==403?@"service_challenge":status==429?@"rate_limited":status==404?@"not_found":status==409?@"conflict":@"upstream_error";[self finish:c result:nil error:CGXAPIError(code,c->mutation?@"possible":@"none")];return;}
  NSError*e=nil;id raw=v[@"json"];NSDictionary*r=CGXChatInteractionDecode(c->op,raw,c->p,&e);
  if(!r){[self finish:c result:nil error:CGXAPIError(e.userInfo[@"code"]?:@"unknown_wire_shape",c->mutation?@"possible":@"none")];return;}
  if([c->op isEqual:@"compose.suggestions"]){NSMutableDictionary*items=[NSMutableDictionary dictionary];for(NSDictionary*item in r[@"items"])items[item[@"id"]]=item;[_catalog release];_catalog=[items copy];[_catalogId release];_catalogId=[NewID()copy];NSMutableDictionary*result=[[r mutableCopy]autorelease];result[@"catalogId"]=_catalogId;[self finish:c result:result error:nil];return;}
  [self finish:c result:r error:nil];
 }];
}
- (id<CGXAPITask>)forward:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(!Context(ctx)||!p||_calls.count>=8){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 CGXChatInteractionCall*c=[[[CGXChatInteractionCall alloc]init]autorelease];c->owner=[self retain];c->op=[op copy];c->p=[p retain];c->ctx=[ctx retain];c->reply=[reply copy];c->event=[event copy];c->forwarded=YES;[_calls addObject:c];__block BOOL queued=NO;id<CGXAPITask>task=nil;
 @try{task=[_next execute:op parameters:p context:ctx event:^(NSDictionary*v){NSAutoreleasePool*pool=[NSAutoreleasePool new];NSDictionary*snapshot=CGXAPIJSONSnapshot(v,1024*1024);void(^consume)(void)=^{if(![self current:c])return;if(!snapshot){[self finish:c result:nil error:CGXAPIError(@"invalid_response",@"possible")];return;}CGXAPIEvent cb=[[c->event copy]autorelease];if(cb)cb(snapshot);};if(NSThread.isMainThread)consume();else dispatch_async(dispatch_get_main_queue(),consume);[pool drain];}completion:^(NSDictionary*v,NSError*e){@synchronized(c){if(queued)return;queued=YES;}NSAutoreleasePool*pool=[NSAutoreleasePool new];NSDictionary*snapshot=CGXAPIJSONSnapshot(v,8*1024*1024);NSError*error=ErrorSnapshot(e);void(^consume)(void)=^{if(![self current:c])return;[self finish:c result:snapshot error:error?:snapshot?nil:CGXAPIError(@"invalid_response",@"possible")];};if(NSThread.isMainThread)consume();else dispatch_async(dispatch_get_main_queue(),consume);[pool drain];}];}
 @catch(NSException*exception){(void)exception;[self finish:c result:nil error:CGXAPIError(@"invalid_response",@"possible")];}
 if(![self current:c])[task cancel];else if(task)c->child=[task retain];else[self finish:c result:nil error:CGXAPIError(@"unavailable",@"none")];return c;
}
- (id<CGXAPITask>)execute:(NSString*)operation parameters:(NSDictionary*)parameters context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion{
 NSString*op=[[operation copy]autorelease];NSDictionary*p=CGXAPIJSONSnapshot(parameters,512*1024),*ctx=CGXAPIJSONSnapshot(context,4096);
 if(!NSThread.isMainThread){if(completion)dispatch_async(dispatch_get_main_queue(),^{completion(nil,CGXAPIError(@"invalid_request",@"none"));});return nil;}
 [[self retain]autorelease];
 [self observeContext:ctx];
 if(_teardown){if(completion)completion(nil,CGXAPIError(@"stale_context",@"none"));return nil;}
 if(!CGXChatInteractionCommand(op)){if([op isEqual:@"auth.logout"])[self deactivate];return[self forward:op parameters:p context:ctx event:event completion:completion];}
 if(!Context(ctx)||!p||!CGXAPISchemaCheck(p,_ops[op][@"requestSchema"],_extension[@"types"])||(p[@"operationId"]&&(!CGXIsUUIDString(p[@"operationId"])||![p[@"operationId"]isEqual:[p[@"operationId"]lowercaseString]]))){if(completion)completion(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 if(![_caps containsObject:op]){if(completion)completion(nil,CGXAPIError(@"capability_unverified",@"none"));return nil;}if(![self identityCurrent:ctx]){if(completion)completion(nil,CGXAPIError(@"owner_mismatch",@"none"));return nil;}
 if([op isEqual:@"compose.suggestions.select"]&&(![_catalogId isEqual:p[@"catalogId"]]||!_catalog[p[@"suggestionId"]])){if(completion)completion(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 BOOL mutation=CGXChatInteractionMutation(op);if(_calls.count>=8||(mutation&&_mutating)){if(completion)completion(nil,CGXAPIError(@"conflict",@"none"));return nil;}if(mutation){NSError*e=nil;if([_journal record:p[@"operationId"]scope:ctx[@"key"]error:&e]||e){if(completion)completion(nil,e?:CGXAPIError(@"duplicate_operation",@"none"));return nil;}}
 CGXChatInteractionCall*c=[[[CGXChatInteractionCall alloc]init]autorelease];c->owner=[self retain];c->op=[op copy];c->p=[p retain];c->ctx=[ctx retain];c->reply=[completion copy];c->mutation=mutation;NSDictionary*base=@{@"command":op,@"scope":ctx[@"key"],@"parameters":p};NSMutableDictionary*plan=[[base mutableCopy]autorelease];plan[@"digest"]=Digest(base);c->plan=[plan copy];[_calls addObject:c];if(mutation)_mutating=YES;
 if([op isEqual:@"chat.copyMarkdown"])[self finish:c result:@{@"markdown":p[@"markdown"]}error:nil];else if([op isEqual:@"compose.suggestions.select"]){NSDictionary*item=_catalog[p[@"suggestionId"]];[self finish:c result:@{@"suggestionId":item[@"id"],@"prompt":item[@"prompt"],@"destination":item[@"destination"],@"requiresUserAction":@YES,@"sent":@NO}error:nil];}else[self dispatchRemote:c];return c;
}
- (void)didValidate:(NSString*)op result:(NSDictionary*)result context:(NSDictionary*)context{if(!NSThread.isMainThread)return;[[self retain]autorelease];[self observeContext:CGXAPIJSONSnapshot(context,4096)];if(!_teardown&&[_next respondsToSelector:_cmd])[_next didValidate:[[op copy]autorelease]result:CGXAPIJSONSnapshot(result,8*1024*1024)context:CGXAPIJSONSnapshot(context,4096)];}
- (void)releaseCompletedDraft:(NSString*)draft context:(NSDictionary*)context{if(!NSThread.isMainThread)return;[[self retain]autorelease];[self observeContext:CGXAPIJSONSnapshot(context,4096)];if(!_teardown&&[_next respondsToSelector:_cmd])[_next releaseCompletedDraft:[[draft copy]autorelease]context:CGXAPIJSONSnapshot(context,4096)];}
- (NSDictionary*)diagnostics{return@{@"activeCount":@(_calls.count),@"requests":@(_requests),@"writeAttempts":@(_writes),@"automaticReplay":@NO,@"credentialsExposed":@NO};}
- (void)dealloc{[self clearState];[_next release];[_HTTP release];[_journal release];[_extension release];[_ops release];[_caps release];[_calls release];[_scope release];[_identity release];[_identityContext release];[_catalog release];[_catalogId release];[super dealloc];}
@end
