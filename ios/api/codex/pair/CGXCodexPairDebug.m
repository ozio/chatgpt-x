#import "CGXCodexPairDebug.h"
#ifndef CGX_PUBLIC_RELEASE
#import <dispatch/dispatch.h>
static NSSet *PlainKeys(void){return [NSSet setWithArray:@[@"grant_type",@"client_id",@"redirect_uri",@"response_type",@"scope",@"code_challenge_method",@"originator",@"reauth",@"max_age",@"codex_cli_simplified_flow",@"error",@"cursor",@"limit",@"purpose",@"audience",@"target_origin",@"target_path",@"type",@"challenge_expires_at",@"expires_at",@"protection_class",@"algorithm"]];}
static NSSet *PlainHeaders(void){return [NSSet setWithArray:@[@"accept",@"content-type",@"content-length",@"content-encoding",@"originator",@"user-agent",@"server",@"cf-ray",@"x-request-id",@"cache-control",@"location",@"www-authenticate"]];}
static NSString *Redacted(id v){return [NSString stringWithFormat:@"<redacted len=%lu>",(unsigned long)([v isKindOfClass:NSString.class]?[v length]:0)];}
static NSString *TypeName(id v){
    if([v isKindOfClass:NSString.class])return [NSString stringWithFormat:@"string(%lu)",(unsigned long)[v length]];
    if([v isKindOfClass:NSNumber.class])return CFGetTypeID((CFTypeRef)v)==CFBooleanGetTypeID()?@"bool":@"number";
    if([v isKindOfClass:NSArray.class])return [NSString stringWithFormat:@"array(%lu)",(unsigned long)[v count]];
    if([v isKindOfClass:NSDictionary.class]){NSMutableArray *a=[NSMutableArray array];
        for(NSString *k in [[v allKeys]sortedArrayUsingSelector:@selector(compare:)]){id x=v[k];
            BOOL plain=[PlainKeys()containsObject:k]&&(([x isKindOfClass:NSString.class]&&[x length]<=128)||([x isKindOfClass:NSNumber.class]));
            [a addObject:plain?[NSString stringWithFormat:@"%@=%@",k,x]:[NSString stringWithFormat:@"%@:%@",k,[x isKindOfClass:NSDictionary.class]||[x isKindOfClass:NSArray.class]?([x isKindOfClass:NSArray.class]?[NSString stringWithFormat:@"array(%lu)",(unsigned long)[x count]]:@"object"):TypeName(x)]];}
        return [NSString stringWithFormat:@"object{%@}",[a componentsJoinedByString:@", "]];}
    return v==NSNull.null?@"null":@"?";
}
static NSString *Headers(NSDictionary *h){
    NSMutableArray *a=[NSMutableArray array];
    for(NSString *k in [[h allKeys]sortedArrayUsingSelector:@selector(compare:)]){
        if(![k isKindOfClass:NSString.class])continue;
        [a addObject:[NSString stringWithFormat:@"%@: %@",k,[PlainHeaders()containsObject:k.lowercaseString]?h[k]:Redacted(h[k])]];
    }return [a componentsJoinedByString:@" | "];
}
static NSString *JSONShape(NSData *data){
    if(!data.length)return @"body=empty";
    id v=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if(![v isKindOfClass:NSDictionary.class])return [NSString stringWithFormat:@"body=%lu bytes, not a JSON object",(unsigned long)data.length];
    NSMutableArray *a=[NSMutableArray array];
    for(NSString *k in [[v allKeys]sortedArrayUsingSelector:@selector(compare:)])
        [a addObject:[PlainKeys()containsObject:k]&&[v[k]isKindOfClass:NSString.class]&&[v[k]length]<=64?[NSString stringWithFormat:@"%@=%@",k,v[k]]:[NSString stringWithFormat:@"%@:%@",k,TypeName(v[k])]];
    // Server validation errors ({"error":{"message":...}}) are shown verbatim, cut
    // to 400 characters, so a rejected request can be diagnosed.
    NSString *detail=@"";id e=v[@"error"];
    if([e isKindOfClass:NSDictionary.class]){NSMutableArray *d=[NSMutableArray array];
        for(NSString *k in @[@"type",@"code",@"param",@"message"]){id x=e[k];if(![x isKindOfClass:NSString.class])continue;
            NSString *t=[[x componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet]componentsJoinedByString:@" "];if(t.length>400)t=[[t substringToIndex:400]stringByAppendingString:@"…"];
            [d addObject:[NSString stringWithFormat:@"error.%@=\"%@\"",k,t]];}
        if(d.count)detail=[@" | " stringByAppendingString:[d componentsJoinedByString:@" "]];}
    else if([v[@"error_description"]isKindOfClass:NSString.class]&&[v[@"error_description"]length]<=400)detail=[NSString stringWithFormat:@" | error_description=\"%@\"",v[@"error_description"]];
    return [NSString stringWithFormat:@"body=%lu bytes JSON {%@}%@",(unsigned long)data.length,[a componentsJoinedByString:@", "],detail];
}
NSString *CGXCodexPairDebugQuery(NSString *query){
    NSMutableArray *a=[NSMutableArray array];
    for(NSString *item in [query componentsSeparatedByString:@"&"]){
        NSRange r=[item rangeOfString:@"="];NSString *k=r.location==NSNotFound?item:[item substringToIndex:r.location],*v=r.location==NSNotFound?@"":[item substringFromIndex:r.location+1];
        NSString *plain=[v stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding]?:v;
        [a addObject:[NSString stringWithFormat:@"%@=%@",k,[PlainKeys()containsObject:k]?plain:Redacted(plain)]];
    }return [a componentsJoinedByString:@"&"];
}
NSString *CGXCodexPairDebugRequest(NSURLRequest *r){
    NSString *path=r.URL.path?:@"";
    // Client IDs inside the path are identifiers, not needed for comparison.
    NSRegularExpression *ids=[NSRegularExpression regularExpressionWithPattern:@"/clients/[^/]+/" options:0 error:NULL];
    path=[ids stringByReplacingMatchesInString:path options:0 range:NSMakeRange(0,path.length) withTemplate:@"/clients/<id>/"];
    NSString *body=@"body=none";
    if(r.HTTPBody.length){
        if([[r valueForHTTPHeaderField:@"Content-Type"]hasPrefix:@"application/x-www-form-urlencoded"])
            body=[@"form=" stringByAppendingString:CGXCodexPairDebugQuery([[[NSString alloc]initWithData:r.HTTPBody encoding:NSUTF8StringEncoding]autorelease]?:@"")];
        else body=JSONShape(r.HTTPBody);
    }
    return [NSString stringWithFormat:@"→ %@ %@://%@%@%@ | headers: %@ | %@",r.HTTPMethod,r.URL.scheme,r.URL.host,path,r.URL.query?[@"?"stringByAppendingString:CGXCodexPairDebugQuery(r.URL.query)]:@"",Headers(r.allHTTPHeaderFields),body];
}
NSString *CGXCodexPairDebugResponse(NSDictionary *r,NSError *transport){
    if(!r)return [NSString stringWithFormat:@"← no response | transport %@ #%ld sent=%@",transport.domain?:@"-",(long)transport.code,transport.userInfo[@"requestBytesSent"]?:@"?"];
    NSDictionary *h=[r[@"headers"]isKindOfClass:NSDictionary.class]?r[@"headers"]:@{};
    return [NSString stringWithFormat:@"← HTTP %@ tls=%@ | headers: %@ | %@",r[@"status"],r[@"certificateVerified"],Headers(h),JSONShape([r[@"data"]isKindOfClass:NSData.class]?r[@"data"]:nil)];
}
void CGXCodexPairDebugLog(NSString *line){
    if(!line.length)return;
    NSLog(@"[CodexPair] %@",line);
    static dispatch_queue_t queue;static dispatch_once_t once;dispatch_once(&once,^{queue=dispatch_queue_create("codex.pair.debug",NULL);});
    NSString *stamped=[[NSString alloc]initWithFormat:@"%@ %@\n",[NSDate date],line];
    dispatch_async(queue,^{
        NSString *dir=[NSSearchPathForDirectoriesInDomains(NSCachesDirectory,NSUserDomainMask,YES)lastObject];if(!dir){[stamped release];return;}
        NSString *path=[dir stringByAppendingPathComponent:@"codex-pair-debug.log"];
        NSData *add=[stamped dataUsingEncoding:NSUTF8StringEncoding];[stamped release];
        NSMutableData *all=[NSMutableData dataWithContentsOfFile:path]?:[NSMutableData data];[all appendData:add];
        if(all.length>65536)[all replaceBytesInRange:NSMakeRange(0,all.length-49152)withBytes:NULL length:0];
        [all writeToFile:path options:NSDataWritingAtomic error:NULL];
    });
}
#endif
