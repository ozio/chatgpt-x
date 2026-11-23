// Offline checks for the enrollment challenge validation (CGXCodexPairEnrollmentPayload).
#import "../../ios/api/codex/pair/CGXCodexPairCrypto.h"
#import "../../ios/auth/CGXOAuthCrypto.h"
static NSUInteger checks;
#define A(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"ENROLL_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
int main(void){NSAutoreleasePool *pool=[NSAutoreleasePool new];
    NSData *scalar=[CGXOAuthCrypto generateP256PrivateKey];NSData *spki=CGXCodexPairSPKI(scalar);A(spki.length==91);
    NSDictionary *identity=@{@"algorithm":@"ecdsa_p256_sha256",@"keyId":@"fixture-key",@"protectionClass":@"software",@"publicKeySpkiDerBase64":CGXCodexPairBase64(spki)};
    NSString *hash=CGXCodexPairIdentityHash(identity);A(hash.length);
    NSTimeInterval now=[[NSDate date]timeIntervalSince1970];
    NSString *nonce=[CGXOAuthCrypto base64urlStringForData:[CGXOAuthCrypto randomDataOfLength:32]];
    NSDictionary *base=@{@"account_user_id":@"user-fixture",@"client_id":@"cli_fixture",@"purpose":@"remote_control_client_enrollment",@"audience":@"remote_control_client_enrollment",@"target_origin":@"https://chatgpt.com",@"target_path":@"/backend-api/codex/remote/control/client/enroll/finish",@"challenge_expires_at":@((long long)now+300),@"challenge_id":@"chal-fixture",@"challenge_token":@"token-fixture",@"nonce":nonce,@"type":@"remote_control_client_enrollment"};
    NSDictionary *(^With)(id)=^NSDictionary *(id h){NSMutableDictionary *c=[[base mutableCopy]autorelease];if(h)c[@"device_identity_hash"]=h;return c;};
    // First enrollment: the server does not know the device yet. JSON null and a missing key are both "absent".
    A(CGXCodexPairEnrollmentPayload(With(nil),identity,@"user-fixture",@"cli_fixture",NO,now));
    A(CGXCodexPairEnrollmentPayload(With(NSNull.null),identity,@"user-fixture",@"cli_fixture",NO,now));
    A([CGXCodexPairEnrollmentPayload(With(NSNull.null),identity,@"user-fixture",@"cli_fixture",NO,now)[@"deviceIdentitySha256Base64url"]isEqual:hash]);
    A(CGXCodexPairEnrollmentPayload(With(hash),identity,@"user-fixture",@"cli_fixture",NO,now));
    A(!CGXCodexPairEnrollmentPayload(With(@"other-hash"),identity,@"user-fixture",@"cli_fixture",NO,now));
    // Refresh requires a present, matching hash.
    NSMutableDictionary *r=[[With(NSNull.null)mutableCopy]autorelease];r[@"target_path"]=@"/backend-api/codex/remote/control/client/refresh/finish";
    A(!CGXCodexPairEnrollmentPayload(r,identity,@"user-fixture",@"cli_fixture",YES,now));
    r[@"device_identity_hash"]=hash;A(CGXCodexPairEnrollmentPayload(r,identity,@"user-fixture",@"cli_fixture",YES,now));
    A(!CGXCodexPairEnrollmentPayload(With(nil),identity,@"other-user",@"cli_fixture",NO,now));
    printf("CODEX_ENROLL_CHALLENGE_OK assertions=%lu\n",(unsigned long)checks);[pool drain];return 0;
}
