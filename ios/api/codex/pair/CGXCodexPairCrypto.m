#import "CGXCodexPairCrypto.h"
#include "mbedtls/base64.h"
#import "CGXCodexPairDebug.h"
#import "../../../auth/CGXOAuthCrypto.h"
#include <math.h>

static BOOL Text(id v, NSUInteger max) {
    return CGXCodexText(v,max,NO) && [v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}
static BOOL Integer(id v) {
    return CGXAPISchemaCheck(v,@{@"type":@"integer",@"minimum":@1,@"maximum":@9007199254740991LL},@{});
}
static NSString *JSON(id v, NSUInteger depth) {
    if(depth>16)return nil;
    if([v isKindOfClass:NSDictionary.class]) {
        if([v count]>64)return nil;
        for(id k in v)if(![k isKindOfClass:NSString.class]||[k length]>256)return nil;
        NSMutableArray *parts=[NSMutableArray array];
        for(NSString *k in [[v allKeys]sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *key=JSON(k,depth+1),*value=JSON(v[k],depth+1);
            if(!key||!value)return nil;
            [parts addObject:[NSString stringWithFormat:@"%@:%@",key,value]];
        }
        return [NSString stringWithFormat:@"{%@}",[parts componentsJoinedByString:@","]];
    }
    if([v isKindOfClass:NSArray.class]) {
        if([v count]>64)return nil;NSMutableArray *a=[NSMutableArray array];
        for(id x in v){NSString *s=JSON(x,depth+1);if(!s)return nil;[a addObject:s];}
        return [NSString stringWithFormat:@"[%@]",[a componentsJoinedByString:@","]];
    }
    if(![v isKindOfClass:NSString.class]&&!Integer(v))return nil;
    if([v isKindOfClass:NSString.class]&&[v length]>32768)return nil;
    NSData *d=[NSJSONSerialization dataWithJSONObject:@[v]options:0 error:NULL];
    NSString *s=[[[NSString alloc]initWithData:d encoding:NSUTF8StringEncoding]autorelease];
    if(s.length<2)return nil;
    return [[s substringWithRange:NSMakeRange(1,s.length-2)]stringByReplacingOccurrencesOfString:@"\\/"withString:@"/"];
}
NSData *CGXCodexPairCanonical(id value) { return [JSON(value,0)dataUsingEncoding:NSUTF8StringEncoding]; }
NSString *CGXCodexPairBase64(NSData *d) {
    if(![d isKindOfClass:NSData.class])return nil;
    if(d.length>8388608)return nil;if(!d.length)return @"";
    size_t length=0,capacity=4*((d.length+2)/3)+1;NSMutableData *out=[NSMutableData dataWithLength:capacity];
    if(mbedtls_base64_encode(out.mutableBytes,capacity,&length,d.bytes,d.length)!=0)return nil;
    return [[[NSString alloc]initWithBytes:out.bytes length:length encoding:NSASCIIStringEncoding]autorelease];
}
NSData *CGXCodexPairDecode64(NSString *s) {
    // Relay chunks carry up to 150 KB, about 200 K characters of base64.
    if(!CGXCodexText(s,262144,YES)||s.length%4)return nil;
    // Standard base64 only (the OAuth helper caps its input at 64 KB on purpose).
    NSCharacterSet *allowed=[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/="];
    if([s rangeOfCharacterFromSet:allowed.invertedSet].location!=NSNotFound)return nil;
    NSData *ascii=[s dataUsingEncoding:NSASCIIStringEncoding];NSMutableData *d=[NSMutableData dataWithLength:3*(s.length/4)+3];size_t length=0;
    if(!ascii||mbedtls_base64_decode(d.mutableBytes,d.length,&length,ascii.bytes,ascii.length)!=0)return nil;
    d.length=length;
    return [CGXCodexPairBase64(d)isEqual:s]?d:nil;
}
NSDictionary *CGXCodexPairClaims(NSString *s) {
    if(!Text(s,32768))return nil;NSArray *a=[s componentsSeparatedByString:@"."];
    if(a.count!=3)return nil;
    NSData *d=[CGXOAuthCrypto dataForBase64urlString:a[1]];
    id v=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;
    return [v isKindOfClass:NSDictionary.class]?CGXAPIJSONSnapshot(v,16384):nil;
}
NSData *CGXCodexPairSPKI(NSData *scalar) {
    NSDictionary *j=[CGXOAuthCrypto publicJWKForPrivateKey:scalar];
    NSData *x=[CGXOAuthCrypto dataForBase64urlString:j[@"x"]],*y=[CGXOAuthCrypto dataForBase64urlString:j[@"y"]];
    if(x.length!=32||y.length!=32)return nil;
    const unsigned char prefix[]={0x30,0x59,0x30,0x13,0x06,0x07,0x2a,0x86,0x48,0xce,0x3d,0x02,0x01,0x06,0x08,0x2a,0x86,0x48,0xce,0x3d,0x03,0x01,0x07,0x03,0x42,0,4};
    NSMutableData *d=[NSMutableData dataWithBytes:prefix length:sizeof(prefix)];[d appendData:x];[d appendData:y];return d;
}
NSData *CGXCodexPairDER(NSData *raw) {
    if(raw.length!=64)return nil;const unsigned char *p=raw.bytes;NSMutableData *body=[NSMutableData data];
    for(NSUInteger offset=0;offset<64;offset+=32) {
        NSUInteger start=offset;while(start<offset+31&&!p[start])start++;
        BOOL zero=p[start]&0x80;unsigned char header[]={2,(unsigned char)(offset+32-start+(zero?1:0))},z=0;
        [body appendBytes:header length:2];if(zero)[body appendBytes:&z length:1];[body appendBytes:p+start length:offset+32-start];
    }
    unsigned char header[]={0x30,(unsigned char)body.length};NSMutableData *d=[NSMutableData dataWithBytes:header length:2];[d appendData:body];return d;
}
NSDictionary *CGXCodexPairSign(NSData *scalar, NSString *keyID, NSDictionary *p) {
    if(!Text(keyID,256)||![p isKindOfClass:NSDictionary.class])return nil;
    NSData *bytes=CGXCodexPairCanonical(@{@"domain":@"codex-device-key-sign-payload/v1",@"payload":p});
    NSData *der=bytes?CGXCodexPairDER([CGXOAuthCrypto ES256SignatureForData:bytes privateKey:scalar]):nil;
    if(!der)return nil;
    return @{@"keyId":keyID,@"algorithm":@"ecdsa_p256_sha256",@"signatureDerBase64":CGXCodexPairBase64(der),@"signedPayloadBase64":CGXCodexPairBase64(bytes)};
}
NSString *CGXCodexPairIdentityHash(NSDictionary *i) {
    if(!CGXCodexKeys(i,@[@"algorithm",@"keyId",@"protectionClass",@"publicKeySpkiDerBase64"],@[]))return nil;
    if(![i[@"algorithm"]isEqual:@"ecdsa_p256_sha256"]||!Text(i[@"keyId"],256)||!Text(i[@"protectionClass"],128)||CGXCodexPairDecode64(i[@"publicKeySpkiDerBase64"]).length!=91)return nil;
    return [CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto sha256:CGXCodexPairCanonical(i)]];
}
BOOL CGXCodexPairStepUp(NSString *token,NSString *user,NSTimeInterval now) {
    NSDictionary *p=CGXCodexPairClaims(token),*a=p[@"https://api.openai.com/auth"];
    if(![a isKindOfClass:NSDictionary.class]||![(a[@"chatgpt_account_user_id"]?:a[@"account_user_id"])isEqual:user])return NO;
    NSMutableSet *scopes=[NSMutableSet set];id scope=p[@"scope"],scp=p[@"scp"];
    if(scope){if(![scope isKindOfClass:NSString.class])return NO;for(NSString *s in [scope componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet])if(s.length)[scopes addObject:s];}
    if(scp){if(![scp isKindOfClass:NSArray.class]||[scp count]>8)return NO;for(id s in scp){if(!Text(s,128))return NO;[scopes addObject:s];}}
    if(![scopes isEqual:[NSSet setWithObject:@"codex.remote_control.enroll"]]||!Integer(p[@"iat"])||!Integer(p[@"pwd_auth_time"]))return NO;
    NSTimeInterval issued=[p[@"iat"]doubleValue],password=[p[@"pwd_auth_time"]doubleValue]/1000;
    if(!isfinite(now)||issued>now+5||now-issued>300||password>now+5||now-password>300)return NO;
    return !p[@"exp"]||(Integer(p[@"exp"])&&[p[@"exp"]doubleValue]>now);
}
NSDictionary *CGXCodexPairEnrollmentPayload(NSDictionary *c,NSDictionary *identity,NSString *user,NSString *client,BOOL refresh,NSTimeInterval now) {
#define REJECT(why) do{CGXCodexPairDebugLog([NSString stringWithFormat:@"enroll challenge rejected: %@",why]);return nil;}while(0)
    if(![c isKindOfClass:NSDictionary.class])REJECT(@"not an object");
    NSString *hash=CGXCodexPairIdentityHash(identity),*path=refresh?@"/backend-api/codex/remote/control/client/refresh/finish":@"/backend-api/codex/remote/control/client/enroll/finish";
    if(!hash)REJECT(@"local identity hash");
    if(!Text(user,256)||![c[@"account_user_id"]isEqual:user])REJECT(@"account_user_id");
    if(!Text(client,256)||![c[@"client_id"]isEqual:client])REJECT(@"client_id");
    if(![c[@"purpose"]isEqual:@"remote_control_client_enrollment"])REJECT(@"purpose");
    if(![c[@"audience"]isEqual:@"remote_control_client_enrollment"])REJECT(@"audience");
    if(![c[@"target_origin"]isEqual:@"https://chatgpt.com"])REJECT(@"target_origin");
    if(![c[@"target_path"]isEqual:path])REJECT(@"target_path");
    if(!Integer(c[@"challenge_expires_at"]))REJECT(@"challenge_expires_at type");
    if([c[@"challenge_expires_at"]doubleValue]<=now||[c[@"challenge_expires_at"]doubleValue]>now+600)REJECT(([NSString stringWithFormat:@"challenge_expires_at %@ outside (now %.0f, now+600]",c[@"challenge_expires_at"],now]));
    if(!Text(c[@"challenge_id"],256))REJECT(@"challenge_id");
    if(!Text(c[@"challenge_token"],16384))REJECT(@"challenge_token");
    NSData *nonce=[CGXOAuthCrypto dataForBase64urlString:c[@"nonce"]];
    if(nonce.length<32||nonce.length>128)REJECT(([NSString stringWithFormat:@"nonce length %lu",(unsigned long)nonce.length]));
    // JSON null means "absent", as in the reference client: only a present hash must match.
    id remoteHash=c[@"device_identity_hash"];if(remoteHash==NSNull.null)remoteHash=nil;
    if(refresh&&!remoteHash)REJECT(@"device_identity_hash missing on refresh");
    if(remoteHash&&![remoteHash isEqual:hash])REJECT(@"device_identity_hash mismatch");
#undef REJECT
    return @{@"accountUserId":user,@"clientId":client,@"audience":@"remote_control_client_enrollment",@"type":@"remoteControlClientEnrollment",@"challengeExpiresAt":c[@"challenge_expires_at"],@"challengeId":c[@"challenge_id"],@"deviceIdentitySha256Base64url":hash,@"nonce":c[@"nonce"],@"targetOrigin":@"https://chatgpt.com",@"targetPath":path};
}
NSDictionary *CGXCodexPairConnectionPayload(NSDictionary *c,NSString *user,NSString *client,NSString *token,NSNumber *expiry,NSTimeInterval now) {
    // As in the reference client: the local enrollment must match (account user and
    // client); audience, scopes and formats are checked; the remaining challenge
    // values are signed exactly as the server sent them.
#define REJECT(why) do{CGXCodexPairDebugLog([NSString stringWithFormat:@"relay challenge rejected: %@",why]);return nil;}while(0)
    (void)now;
    if(![c isKindOfClass:NSDictionary.class])REJECT(@"not an object");
    if(!Text(token,16384))REJECT(@"local token");
    if(![c[@"accountUserId"]isEqual:user])REJECT(@"accountUserId");
    if(![c[@"clientId"]isEqual:client])REJECT(@"clientId");
    if(![c[@"audience"]isEqual:@"remote_control_client_websocket"])REJECT(@"audience");
    if(![c[@"scopes"]isEqual:@[@"remote_control_controller_websocket"]])REJECT(@"scopes");
    if(![c[@"targetOrigin"]isEqual:@"https://chatgpt.com"])REJECT(@"targetOrigin");
    if(!Text(c[@"targetPath"],1024)||![c[@"targetPath"]hasPrefix:@"/"])REJECT(@"targetPath");
    if(!Text(c[@"sessionId"],256))REJECT(@"sessionId");
    NSData *nonce=[CGXOAuthCrypto dataForBase64urlString:c[@"nonce"]];if(nonce.length<16||nonce.length>256)REJECT(@"nonce");
    NSData *tokenHash=[CGXOAuthCrypto dataForBase64urlString:c[@"tokenSha256Base64url"]];if(tokenHash.length!=32)REJECT(@"tokenSha256Base64url format");
    id expires=c[@"tokenExpiresAt"];if(!Integer(expires)&&!Text(expires,64))REJECT(@"tokenExpiresAt type");
    NSString *hash=[CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto sha256:[token dataUsingEncoding:NSUTF8StringEncoding]]];
    CGXCodexPairDebugLog([NSString stringWithFormat:@"relay challenge: targetPath=%@ tokenSha256 %@ local, tokenExpiresAt=%@ (local %@)",c[@"targetPath"],[c[@"tokenSha256Base64url"]isEqual:hash]?@"matches":@"differs from",expires,expiry]);
#undef REJECT
    return @{@"accountUserId":user,@"clientId":client,@"audience":@"remote_control_client_websocket",@"type":@"remoteControlClientConnection",@"nonce":c[@"nonce"],@"scopes":c[@"scopes"],@"sessionId":c[@"sessionId"],@"targetOrigin":c[@"targetOrigin"],@"targetPath":c[@"targetPath"],@"tokenExpiresAt":expires,@"tokenSha256Base64url":c[@"tokenSha256Base64url"]};
}
NSString *CGXCodexPairCode(NSString *s) {
    if(!CGXCodexText(s,4096,NO))return nil;
    s=[s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(s.length<6||s.length>2048||[s rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"]invertedSet]].location!=NSNotFound)return nil;
    return s;
}
