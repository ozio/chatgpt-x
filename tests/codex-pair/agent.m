// Offline checks for the ssh-agent device key (OR6CodexPairAgent) against the
// host's OpenSSH: create, list, sign + verify, payload proof, remove, agent loss.
#import "../../ios/api/codex/pair/OR6CodexPairAgent.h"
#import "../../ios/api/codex/pair/OR6CodexPairCrypto.h"
#import <Security/Security.h>
#include <signal.h>
#include <sys/file.h>
#include <fcntl.h>
static NSUInteger checks;
#define A(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"AGENT_ASSERT %d %s\n",__LINE__,#__VA_ARGS__);exit(5);}}while(0)
static BOOL Verify(NSData *spki,NSData *bytes,NSData *der){
    NSData *Q=[spki subdataWithRange:NSMakeRange(26,65)];
    NSDictionary *attrs=@{(id)kSecAttrKeyType:(id)kSecAttrKeyTypeECSECPrimeRandom,(id)kSecAttrKeyClass:(id)kSecAttrKeyClassPublic,(id)kSecAttrKeySizeInBits:@256};
    SecKeyRef key=SecKeyCreateWithData((CFDataRef)Q,(CFDictionaryRef)attrs,NULL);if(!key)return NO;
    BOOL ok=SecKeyVerifySignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(CFDataRef)bytes,(CFDataRef)der,NULL);CFRelease(key);return ok;
}
int main(int argc,char **argv){NSAutoreleasePool *pool=[NSAutoreleasePool new];
    char tmpl[]="/tmp/cxagent.XXXXXX";A(mkdtemp(tmpl));NSString *dir=[NSString stringWithUTF8String:tmpl];
    OR6CodexPairAgentConfigure(argc>1?[NSString stringWithUTF8String:argv[1]]:@"/usr/bin",[dir stringByAppendingPathComponent:@"state"]);
    A(OR6CodexPairAgentInstalled());
    // An app file open (and locked) while the agent starts must not be inherited:
    // the agent outlives the app and would keep a store lock held forever.
    NSString *lockPath=[dir stringByAppendingPathComponent:@"store.lock"];int held=open(lockPath.fileSystemRepresentation,O_RDWR|O_CREAT,0600);A(held>=0&&!flock(held,LOCK_EX|LOCK_NB));
    NSData *spki=OR6CodexPairAgentCreateKey(@"fixture");A(spki.length==91);A(OR6CodexPairAgentHasKey(spki));
    close(held);int relock=open(lockPath.fileSystemRepresentation,O_RDWR);A(relock>=0&&!flock(relock,LOCK_EX|LOCK_NB));close(relock);
    // No key file is left behind; only the agent socket remains.
    NSArray *left=[NSFileManager.defaultManager contentsOfDirectoryAtPath:[dir stringByAppendingPathComponent:@"state"] error:NULL];A([left isEqual:@[@"agent.sock"]]);
    NSData *bytes=[@"{\"domain\":\"codex-device-key-sign-payload/v1\",\"payload\":{}}" dataUsingEncoding:NSUTF8StringEncoding];
    for(int i=0;i<8;i++){NSData *der=OR6CodexPairAgentSign(spki,bytes);A(der.length>=8&&der.length<=72);A(Verify(spki,bytes,der));}
    NSDictionary *identity=@{@"algorithm":@"ecdsa_p256_sha256",@"keyId":@"fixture-key",@"protectionClass":OR6CodexPairAgentProtectionClass,@"publicKeySpkiDerBase64":OR6CodexPairBase64(spki)};
    NSDictionary *payload=@{@"type":@"remoteControlClientEnrollment",@"nonce":@"n",@"targetPath":@"/backend-api/codex/remote/control/client/enroll/finish"};
    NSDictionary *proof=OR6CodexPairSignProof(identity,nil,payload);A(proof);
    NSData *signedBytes=OR6CodexPairDecode64(proof[@"signedPayloadBase64"]);
    A([signedBytes isEqual:OR6CodexPairCanonical(@{@"domain":@"codex-device-key-sign-payload/v1",@"payload":payload})]);
    A(Verify(spki,signedBytes,OR6CodexPairDecode64(proof[@"signatureDerBase64"])));
    A([proof[@"keyId"]isEqual:@"fixture-key"]&&[proof[@"algorithm"]isEqual:@"ecdsa_p256_sha256"]);
    // A software identity without a scalar, or a foreign key, gives no proof.
    NSMutableDictionary *soft=[[identity mutableCopy]autorelease];soft[@"protectionClass"]=@"software_exportable";A(!OR6CodexPairSignProof(soft,nil,payload));
    NSData *other=OR6CodexPairAgentCreateKey(@"other");A(other&&![other isEqual:spki]);
    OR6CodexPairAgentRemoveKey(other);A(!OR6CodexPairAgentHasKey(other));A(!OR6CodexPairAgentSign(other,bytes));A(OR6CodexPairAgentHasKey(spki));
    // Agent loss (restart): the key is gone and signing fails cleanly; a new agent starts on demand.
    system([[NSString stringWithFormat:@"SSH_AUTH_SOCK=%@/state/agent.sock ssh-add -D >/dev/null 2>&1",dir]UTF8String]);
    A(!OR6CodexPairAgentHasKey(spki));A(!OR6CodexPairSignProof(identity,nil,payload));
    NSData *again=OR6CodexPairAgentCreateKey(@"again");A(again&&OR6CodexPairAgentHasKey(again));
    // Stop the agent this test started.
    system([[NSString stringWithFormat:@"SSH_AUTH_SOCK=%@/state/agent.sock ssh-agent -k >/dev/null 2>&1; pkill -f 'ssh-agent -a %@/state/agent.sock'",dir,dir]UTF8String]);
    [NSFileManager.defaultManager removeItemAtPath:dir error:NULL];
    printf("CODEX_AGENT_OK assertions=%lu\n",(unsigned long)checks);[pool drain];return 0;
}
