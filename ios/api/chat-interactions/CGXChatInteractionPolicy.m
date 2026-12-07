#import "CGXChatInteractionPolicy.h"
#import "../CGXAPISchema.h"
static id Fail(NSError**e,NSString*c){if(e)*e=CGXAPIError(c,@"none");return nil;}
static BOOL Text(id v,NSUInteger max,BOOL empty){return[v isKindOfClass:NSString.class]&&([v length]||empty)&&[v length]<=max;}
NSDictionary *CGXChatInteractionRegistry(NSDictionary *base,NSDictionary *ext,NSError **error) {
    if (![base[@"schemaVersion"] isEqual:@1] || ![ext[@"schemaVersion"] isEqual:@1] || ![base[@"types"] isKindOfClass:NSDictionary.class] || ![ext[@"types"] isKindOfClass:NSDictionary.class] || ![base[@"operations"] isKindOfClass:NSArray.class] || ![ext[@"operations"] isKindOfClass:NSArray.class] || ![base[@"featureMap"] isKindOfClass:NSArray.class] || ![ext[@"featureMap"] isKindOfClass:NSArray.class]) return Fail(error,@"invalid_request");
    NSMutableDictionary *r=[[base mutableCopy] autorelease],*types=[[base[@"types"] mutableCopy] autorelease]; NSMutableArray *ops=[[base[@"operations"] mutableCopy] autorelease],*features=[[base[@"featureMap"] mutableCopy] autorelease]; NSMutableSet *ids=[NSMutableSet set];
    for (NSDictionary *op in ops) [ids addObject:op[@"id"]];
    for (NSString *k in ext[@"types"]) { if (types[k]) return Fail(error,@"conflict"); types[k]=ext[@"types"][k]; }
    for (NSDictionary *op in ext[@"operations"]) { if (!CGXChatInteractionCommand(op[@"id"]) || [ids containsObject:op[@"id"]]) return Fail(error,@"conflict"); [ids addObject:op[@"id"]]; [ops addObject:op]; }
    [features addObjectsFromArray:ext[@"featureMap"]]; r[@"operations"]=ops;r[@"types"]=types;r[@"featureMap"]=features; return CGXAPIJSONSnapshot(r,4*1024*1024);
}

static BOOL ID(id v){return Text(v,128,NO)&&[v rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"]invertedSet]].location==NSNotFound;}
BOOL CGXChatInteractionMutation(NSString*op){return [@[@"chat.feedback.set",@"chat.feedback.clear"] containsObject:op];}
BOOL CGXChatInteractionCommand(NSString*op){return CGXChatInteractionMutation(op)||[@[@"chat.copyMarkdown",@"compose.suggestions",@"compose.suggestions.select"] containsObject:op];}
NSURLRequest *CGXChatInteractionRequest(NSString*op,NSDictionary*p){
 NSString*path=nil,*method=@"GET";id body=nil;
 if([@[@"chat.feedback.set",@"chat.feedback.clear"]containsObject:op]){if(!CGXIsUUIDString(p[@"conversationId"])||!CGXIsUUIDString(p[@"messageId"]))return nil;path=@"/conversation/message_feedback";method=[op isEqual:@"chat.feedback.clear"]?@"DELETE":@"POST";NSMutableDictionary*b=[NSMutableDictionary dictionaryWithDictionary:@{@"conversation_id":p[@"conversationId"],@"message_id":p[@"messageId"]}];if([op isEqual:@"chat.feedback.set"]){if(![@[@"thumbsUp",@"thumbsDown"]containsObject:p[@"rating"]]||!Text(p[@"text"],4000,YES)||![p[@"tags"]isKindOfClass:NSArray.class]||[p[@"tags"]count]>32)return nil;for(id tag in p[@"tags"])if(!Text(tag,128,NO))return nil;b[@"rating"]=p[@"rating"];b[@"text"]=p[@"text"];b[@"tags"]=p[@"tags"];}body=b;}
 else if([op isEqual:@"compose.suggestions"])path=@"/prompt_library/";
 if(!path)return nil;NSMutableURLRequest*r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:[@"https://chatgpt.com/backend-api"stringByAppendingString:path]]];r.HTTPMethod=method;if(body){r.HTTPBody=[NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];[r setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];}return r;
}
BOOL CGXChatInteractionAllowedRequest(NSURLRequest*r){
 NSURL*u=r.URL;if(![u.scheme isEqual:@"https"]||![u.host isEqual:@"chatgpt.com"]||u.user||u.password||u.port||u.fragment||r.HTTPBodyStream||r.HTTPBody.length>65536||u.absoluteString.length>8192)return NO;
 id b=r.HTTPBody?[NSJSONSerialization JSONObjectWithData:r.HTTPBody options:0 error:NULL]:nil;if(r.HTTPBody&&![b isKindOfClass:NSDictionary.class])return NO;NSString*op=nil;NSMutableDictionary*p=[NSMutableDictionary dictionary];
 if([u.path isEqual:@"/backend-api/conversation/message_feedback"]){op=[r.HTTPMethod isEqual:@"POST"]?@"chat.feedback.set":@"chat.feedback.clear";p[@"conversationId"]=b[@"conversation_id"]?:NSNull.null;p[@"messageId"]=b[@"message_id"]?:NSNull.null;if([op isEqual:@"chat.feedback.set"]){p[@"rating"]=b[@"rating"]?:NSNull.null;p[@"text"]=b[@"text"]?:NSNull.null;p[@"tags"]=b[@"tags"]?:NSNull.null;}}
 else if([u.path isEqual:@"/backend-api/prompt_library/"]||[u.path isEqual:@"/backend-api/prompt_library"])op=@"compose.suggestions";
 NSURLRequest*c=op?CGXChatInteractionRequest(op,p):nil;id cb=c.HTTPBody?[NSJSONSerialization JSONObjectWithData:c.HTTPBody options:0 error:NULL]:nil;return c&&[r.HTTPMethod isEqual:c.HTTPMethod]&&[r.URL.absoluteString isEqual:c.URL.absoluteString]&&[r.allHTTPHeaderFields isEqual:c.allHTTPHeaderFields]&&((!b&&!cb)||(b&&cb&&[b isEqual:cb]));
}
NSDictionary *CGXChatInteractionDecode(NSString*op,id raw,NSDictionary*p,NSError**error){
 if([@[@"chat.feedback.set",@"chat.feedback.clear"]containsObject:op]){if(raw!=NSNull.null&&![raw isKindOfClass:NSDictionary.class])return Fail(error,@"unknown_wire_shape");return@{@"operationId":p[@"operationId"],@"serverAcknowledged":@YES,@"verified":@NO,@"completed":@YES};}
 if([op isEqual:@"compose.suggestions"]){if(![raw isKindOfClass:NSDictionary.class]||![raw[@"items"]isKindOfClass:NSArray.class]||[raw[@"items"]count]>100)return Fail(error,@"unknown_wire_shape");NSMutableArray*items=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];for(id row in raw[@"items"]){if(![row isKindOfClass:NSDictionary.class]||!ID(row[@"id"])||[seen containsObject:row[@"id"]])return Fail(error,@"unknown_wire_shape");id title=row[@"title"]?:@"",description=row[@"description"]?:row[@"short_description"]?:@"",prompt=row[@"prompt"]?:NSNull.null,destination=row[@"destination"]?:@"",send=row[@"auto_send"]?:@NO;if(!Text(title,1024,YES)||!Text(description,4000,YES)||(prompt!=NSNull.null&&!Text(prompt,16384,YES))||!Text(destination,128,YES)||!CGXAPISchemaCheck(send,@{@"type":@"boolean"},@{}))return Fail(error,@"unknown_wire_shape");[seen addObject:row[@"id"]];[items addObject:@{@"id":row[@"id"],@"title":title,@"description":description,@"prompt":prompt,@"destination":destination,@"autoSend":send}];}id style=raw[@"ui_style"]?:NSNull.null;if(style!=NSNull.null&&!Text(style,128,NO))return Fail(error,@"unknown_wire_shape");return@{@"items":items,@"uiStyle":style};}
 return Fail(error,@"unknown_wire_shape");
}
