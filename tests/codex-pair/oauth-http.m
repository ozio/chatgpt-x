#import "../../ios/api/codex/pair/CGXCodexPairOAuth.h"
#import "../../ios/api/CGXAPIHTTP.h"
#import <CoreFoundation/CoreFoundation.h>
NSString *const CGXAPIHTTPErrorDomain=@"CGXAPIHTTP";
static NSUInteger checks,requests;
static NSDictionary *response;
static NSError *failure;
#define A(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"OAUTH_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *r,NSString *ca,NSSet *hosts,NSDictionary *options,BOOL(^stop)(void),CGXAPIHTTPHeaders h,CGXAPIHTTPBytes b,NSError **e){
    (void)ca;(void)options;(void)stop;(void)h;(void)b;requests++;
    A([r.URL.absoluteString isEqual:@"https://auth.openai.com/oauth/token"]&&[r.HTTPMethod isEqual:@"POST"]);
    A([hosts isEqual:[NSSet setWithObject:@"auth.openai.com"]]);
    A(![r valueForHTTPHeaderField:@"Authorization"]&&![r valueForHTTPHeaderField:@"ChatGPT-Account-Id"]);
    A([[r valueForHTTPHeaderField:@"Content-Type"]isEqual:@"application/x-www-form-urlencoded"]);
    NSString *body=[[[NSString alloc]initWithData:r.HTTPBody encoding:NSUTF8StringEncoding]autorelease];
    A([body rangeOfString:@"code=a%2Bb%26c"].location!=NSNotFound&&[body rangeOfString:@"code_verifier=verifier"].location!=NSNotFound);
    if(e)*e=failure;return response;
}
// The real CGXAPIHTTPPerform returns canonical header names ("Content-Type"),
// so the fixture does too. A lowercase-only fixture hid a pairing bug once.
static NSString *HeaderName=@"Content-Type";
static NSDictionary *Reply(NSInteger status,NSString *type,id json){return @{@"status":@(status),@"certificateVerified":@YES,@"headers":@{HeaderName:type},@"data":[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL]};}
static NSError *Request(void){
    CGXCodexPairHTTP *http=[[CGXCodexPairHTTP alloc]initWithRoots:@"/fixture/roots.pem"];
    __block BOOL done=NO;__block NSError *error=nil;
    NSUInteger before=requests;
    [http request:@"oauth"parameters:@{@"grant_type":@"authorization_code",@"client_id":@"fixture-client",@"redirect_uri":@"http://localhost:1455/auth/callback",@"code":@"a+b&c",@"code_verifier":@"verifier"}headers:@{@"Authorization":@"Bearer DO_NOT_RETAIN",@"ChatGPT-Account-Id":@"DO_NOT_RETAIN"}completion:^(NSDictionary *v,NSError *e){(void)v;error=[e retain];done=YES;}];
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:5];while(!done&&deadline.timeIntervalSinceNow>0)CFRunLoopRunInMode(kCFRunLoopDefaultMode,.01,YES);
    A(done&&requests==before+1);[http release];return [error autorelease];
}
int main(void){NSAutoreleasePool *pool=[NSAutoreleasePool new];
    for(NSInteger code=1;code<=12;code++){
        response=nil;failure=[NSError errorWithDomain:CGXAPIHTTPErrorDomain code:code userInfo:@{@"requestBytesSent":@0,NSLocalizedDescriptionKey:@"DO_NOT_RETAIN",@"url":@"https://secret.invalid?code=DO_NOT_RETAIN"}];
        NSError *e=Request();NSDictionary *d=e.userInfo[@"oauthFailure"];
        A([d[@"stage"]isEqual:@"token_exchange"]&&[d[@"transportCode"]isEqual:@(code)]&&[e.userInfo[@"dispatch"]isEqual:@"none"]);
        A(CGXCodexPairOAuthSafeDiagnostic(d)&&[[d description]rangeOfString:@"DO_NOT_RETAIN"].location==NSNotFound);
        if(code==CGXAPIHTTPTLSFailure||code==CGXAPIHTTPCertificateFailure)A([d[@"code"]isEqual:@"tls"]);
    }
    failure=[NSError errorWithDomain:CGXAPIHTTPErrorDomain code:CGXAPIHTTPIOFailure userInfo:@{@"requestBytesSent":@100}];
    A([Request().userInfo[@"dispatch"]isEqual:@"possible"]);
    failure=nil;response=Reply(400,@"application/json; charset=utf-8",@{@"error":@"invalid_grant",@"error_description":@"DO_NOT_RETAIN",@"access_token":@"DO_NOT_RETAIN"});
    NSError *e=Request();NSDictionary *d=e.userInfo[@"oauthFailure"];
    A([d[@"httpStatus"]isEqual:@400]&&[d[@"oauthCode"]isEqual:@"invalid_grant"]&&[d[@"responseType"]isEqual:@"json"]);
    A([e.userInfo[@"dispatch"]isEqual:@"none"]&&[[d description]rangeOfString:@"DO_NOT_RETAIN"].location==NSNotFound);
    response=Reply(429,@"application/json",@{@"error":@{@"message":@"DO_NOT_RETAIN",@"code":@"DO_NOT_RETAIN"}});d=Request().userInfo[@"oauthFailure"];
    A([d[@"code"]isEqual:@"rate_limited"]&&[d[@"httpStatus"]isEqual:@429]&&[d[@"oauthCode"]isEqual:@"other"]);
    response=Reply(503,@"text/html",@{});e=Request();d=e.userInfo[@"oauthFailure"];
    A([d[@"code"]isEqual:@"upstream_error"]&&[d[@"responseType"]isEqual:@"html"]&&[e.userInfo[@"dispatch"]isEqual:@"possible"]);
    response=Reply(403,@"text/html",@{});d=Request().userInfo[@"oauthFailure"];
    A([d[@"code"]isEqual:@"service_challenge"]&&[d[@"httpStatus"]isEqual:@403]);
    response=Reply(200,@"text/html",@{});d=Request().userInfo[@"oauthFailure"];
    A([d[@"code"]isEqual:@"invalid_response"]&&[d[@"httpStatus"]isEqual:@200]);
    for(NSString *name in @[@"Content-Type",@"content-type",@"CONTENT-TYPE"]){HeaderName=name;
        response=Reply(200,@"application/json",@{@"access_token":@"fixture-token"});A(!Request());
        response=Reply(200,@"application/json; charset=utf-8",@{@"access_token":@"fixture-token",@"expires_in":@3600,@"scope":@"codex.remote_control.enroll",@"token_type":@"Bearer"});A(!Request());
        response=Reply(200,@"text/plain",@{});d=Request().userInfo[@"oauthFailure"];A([d[@"code"]isEqual:@"invalid_response"]&&[d[@"responseType"]isEqual:@"other"]);}
    HeaderName=@"Content-Type";
    NSDictionary *unsafe=@{@"stage":@"token_exchange",@"code":@"tls",@"at":@1,@"access_token":@"DO_NOT_RETAIN"};A(!CGXCodexPairOAuthSafeDiagnostic(unsafe));
    d=CGXCodexPairOAuthFailure(@"DO_NOT_RETAIN",YES,@"DO_NOT_RETAIN",@{@"oauthCode":@"DO_NOT_RETAIN",@"reason":@"DO_NOT_RETAIN"}).userInfo[@"oauthFailure"];
    A(CGXCodexPairOAuthSafeDiagnostic(d)&&[[d description]rangeOfString:@"DO_NOT_RETAIN"].location==NSNotFound);
    printf("CODEX_OAUTH_HTTP_OK assertions=%lu requests=%lu accountRequests=0\n",(unsigned long)checks,(unsigned long)requests);[pool drain];return 0;
}
