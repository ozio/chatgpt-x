// Offline checks for the ssh-agent device key (CGXCodexPairAgent) against the
// host's OpenSSH: create, list, sign + verify, payload proof, remove, agent loss.
#import "../../ios/api/codex/pair/CGXCodexPairAgent.h"
#import "../../ios/api/codex/pair/CGXCodexPairCrypto.h"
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
    CGXCodexPairAgentConfigure(argc>1?[NSString stringWithUTF8String:argv[1]]:@"/usr/bin",[dir stringByAppendingPathComponent:@"state"]);
    A(CGXCodexPairAgentInstalled());
    // An app file open (and locked) while the agent starts must not be inherited:
    // the agent outlives the app and would keep a store lock held forever.
    NSString *lockPath=[dir stringByAppendingPathComponent:@"store.lock"];int held=open(lockPath.fileSystemRepresentation,O_RDWR|O_CREAT,0600);A(held>=0&&!flock(held,LOCK_EX|LOCK_NB));
    NSData *spki=CGXCodexPairAgentCreateKey(@"fixture");A(spki.length==91);A(CGXCodexPairAgentHasKey(spki));
    close(held);int relock=open(lockPath.fileSystemRepresentation,O_RDWR);A(relock>=0&&!flock(relock,LOCK_EX|LOCK_NB));close(relock);
    // No key file is left behind; only the agent socket remains.
    NSArray *left=[NSFileManager.defaultManager contentsOfDirectoryAtPath:[dir stringByAppendingPathComponent:@"state"] error:NULL];A([left isEqual:@[@"agent.sock"]]);
    NSData *bytes=[@"{\"domain\":\"codex-device-key-sign-payload/v1\",\"payload\":{}}" dataUsingEncoding:NSUTF8StringEncoding];
    for(int i=0;i<8;i++){NSData *der=CGXCodexPairAgentSign(spki,bytes);A(der.length>=8&&der.length<=72);A(Verify(spki,bytes,der));}
    NSDictionary *identity=@{@"algorithm":@"ecdsa_p256_sha256",@"keyId":@"fixture-key",@"protectionClass":CGXCodexPairAgentProtectionClass,@"publicKeySpkiDerBase64":CGXCodexPairBase64(spki)};
    NSDictionary *payload=@{@"type":@"remoteControlClientEnrollment",@"nonce":@"n",@"targetPath":@"/backend-api/codex/remote/control/client/enroll/finish"};
    NSDictionary *proof=CGXCodexPairSignProof(identity,nil,payload);A(proof);
    NSData *signedBytes=CGXCodexPairDecode64(proof[@"signedPayloadBase64"]);
    A([signedBytes isEqual:CGXCodexPairCanonical(@{@"domain":@"codex-device-key-sign-payload/v1",@"payload":payload})]);
    A(Verify(spki,signedBytes,CGXCodexPairDecode64(proof[@"signatureDerBase64"])));
    A([proof[@"keyId"]isEqual:@"fixture-key"]&&[proof[@"algorithm"]isEqual:@"ecdsa_p256_sha256"]);
    // A software identity without a scalar, or a foreign key, gives no proof.
    NSMutableDictionary *soft=[[identity mutableCopy]autorelease];soft[@"protectionClass"]=@"software_exportable";A(!CGXCodexPairSignProof(soft,nil,payload));
    NSData *other=CGXCodexPairAgentCreateKey(@"other");A(other&&![other isEqual:spki]);
    CGXCodexPairAgentRemoveKey(other);A(!CGXCodexPairAgentHasKey(other));A(!CGXCodexPairAgentSign(other,bytes));A(CGXCodexPairAgentHasKey(spki));
    // Agent loss (restart): the key is gone and signing fails cleanly; a new agent starts on demand.
    system([[NSString stringWithFormat:@"SSH_AUTH_SOCK=%@/state/agent.sock ssh-add -D >/dev/null 2>&1",dir]UTF8String]);
    A(!CGXCodexPairAgentHasKey(spki));A(!CGXCodexPairSignProof(identity,nil,payload));
    NSData *again=CGXCodexPairAgentCreateKey(@"again");A(again&&CGXCodexPairAgentHasKey(again));
    // Stop the agent this test started.
    system([[NSString stringWithFormat:@"SSH_AUTH_SOCK=%@/state/agent.sock ssh-agent -k >/dev/null 2>&1; pkill -f 'ssh-agent -a %@/state/agent.sock'",dir,dir]UTF8String]);
    [NSFileManager.defaultManager removeItemAtPath:dir error:NULL];
    printf("CODEX_AGENT_OK assertions=%lu\n",(unsigned long)checks);[pool drain];return 0;
}
