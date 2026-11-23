#import "CGXChatCodexAccount.h"
#import "../../api/codex/CGXCodexRequestPolicy.h"
@interface CGXWebSession(CodexAccount)
- (NSDictionary*)codexPrivateSnapshot;
- (NSDictionary*)codexPairPrivateSnapshot;
- (NSString*)codexAccountIssue;
@end
@implementation CGXWebSession(CodexAccount)
- (NSDictionary*)codexPrivateSnapshot{
 if(!NSThread.isMainThread||!_authenticated||_busy||!_ownerValidated||_ownerValidatedGeneration!=_generation||![_record[@"state"]isEqual:@"active"]||[_record[@"expiresAt"]doubleValue]<=_clock()+15)return nil;
 NSDictionary*identity=[self serviceAccount];if(!identity||!CGXCodexID(_record[@"owner"]))return nil;
 return@{@"context":@{@"owner":_record[@"owner"],@"workspace":identity[@"accountId"],@"connection":@"codex-cloud",@"credentialGeneration":@(MAX((NSUInteger)1,_generation))},@"userId":identity[@"userId"],@"accessToken":_record[@"accessToken"],@"expiresAt":_record[@"expiresAt"]};
}
// Which gate hides Codex, by name only (diagnostics; never a value).
- (NSString*)codexAccountIssue{
 if(!NSThread.isMainThread)return@"thread";if(!_authenticated)return@"not_authenticated";if(_busy)return@"session_busy";
 if(![_record[@"state"]isEqual:@"active"])return@"session_inactive";if([_record[@"expiresAt"]doubleValue]<=_clock()+15)return@"token_expiring";
 if(!_ownerValidated)return@"owner_unvalidated";if(_ownerValidatedGeneration!=_generation)return@"owner_stale_generation";
 if(![self serviceAccount])return@"no_service_account";if(!CGXCodexID(_record[@"owner"]))return@"owner_format";return@"";
}
- (NSDictionary*)codexPairPrivateSnapshot {
 NSDictionary *s=[self codexPrivateSnapshot];if(!s)return nil;
 NSDictionary *payload=CGXCodexPairClaims(_record[@"accessToken"]);id auth=payload[@"https://api.openai.com/auth"];
 if(![auth isKindOfClass:NSDictionary.class])return nil;
 NSString *user=auth[@"chatgpt_account_user_id"]?:auth[@"account_user_id"];
 if(!CGXCodexID(user))return nil;
 NSMutableDictionary *out=[NSMutableDictionary dictionaryWithDictionary:@{@"context":s[@"context"],@"accountUserId":user,@"accessToken":s[@"accessToken"],@"expiresAt":s[@"expiresAt"]}];
 // The paired computer must be signed in to this same ChatGPT account; only a digest of the email travels.
 NSString *email=[self profile][@"email"];if([email isKindOfClass:NSString.class]&&email.length)out[@"accountEmailDigest"]=CGXCodexDigest(email.lowercaseString);
 return out;
}
@end
@implementation CGXAPIWebAdapter(CodexAccount)
- (NSDictionary*)codexAccountContext{return[_session codexPrivateSnapshot][@"context"];}
- (NSString*)codexAccountIssue{return[_session codexAccountIssue];}
- (CGXCodexCloud*)newCodexCloudWithContracts:(NSDictionary*)c directory:(NSString*)d error:(NSError**)e{CGXWebSession*s=_session;return[[CGXCodexCloud alloc]initWithCredentials:^NSDictionary*{return[s codexPrivateSnapshot];}roots:_roots contracts:c privateDirectory:d error:e];}
- (CGXCodexPair*)newCodexPairWithContracts:(NSDictionary*)c directory:(NSString*)d error:(NSError**)e {
 CGXWebSession *session=_session;NSDictionary *s=[session codexPairPrivateSnapshot];
 if(!s){if(e)*e=CGXCodexError(@"not_authenticated",NO);return nil;}
 NSString *service=[@"io.ozio.chatgptx.chat.codex.relay."stringByAppendingString:CGXCodexDigest([NSString stringWithFormat:@"%lu:%@%lu:%@%lu:%@",(unsigned long)[s[@"context"][@"owner"]length],s[@"context"][@"owner"],(unsigned long)[s[@"context"][@"workspace"]length],s[@"context"][@"workspace"],(unsigned long)[s[@"accountUserId"]length],s[@"accountUserId"]])];
 CGXCodexPairHTTP *IO=[[[CGXCodexPairHTTP alloc]initWithRoots:_roots]autorelease];CGXCodexPairKeychain *vault=[[[CGXCodexPairKeychain alloc]initWithService:service]autorelease];
 return [[CGXCodexPair alloc]initWithCredentials:^NSDictionary *{return [session codexPairPrivateSnapshot];}IO:IO vault:vault roots:_roots contracts:c directory:d error:e];
}
@end
