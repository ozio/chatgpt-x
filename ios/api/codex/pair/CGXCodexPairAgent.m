#import "CGXCodexPairAgent.h"
#import "CGXCodexPairCrypto.h"
#import "CGXCodexPairDebug.h"
#include <spawn.h>
#include <signal.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>
#include <fcntl.h>
#include <arpa/inet.h>
#include <string.h>

NSString *const CGXCodexPairAgentProtectionClass=@"os_protected_nonextractable";
NSString *const CGXCodexPairAgentCydiaURL=@"cydia://package/openssh";

enum {RequestIdentities=11,IdentitiesAnswer=12,SignRequest=13,SignResponse=14,RemoveIdentity=18};
static const unsigned char SPKIPrefix[26]={0x30,0x59,0x30,0x13,0x06,0x07,0x2a,0x86,0x48,0xce,0x3d,0x02,0x01,0x06,0x08,0x2a,0x86,0x48,0xce,0x3d,0x03,0x01,0x07,0x03,0x42,0x00};
static NSString *ToolDirectory,*StateDirectory;

void CGXCodexPairAgentConfigure(NSString *tools,NSString *state){
    @synchronized(NSObject.class){[ToolDirectory release];ToolDirectory=[tools copy];[StateDirectory release];StateDirectory=[state copy];}
}
static NSString *Tool(NSString *name){NSString *d;@synchronized(NSObject.class){d=[[ToolDirectory?:@"/usr/bin" retain]autorelease];}return [d stringByAppendingPathComponent:name];}
static NSString *State(void){
    NSString *d;@synchronized(NSObject.class){d=[[StateDirectory retain]autorelease];}
    return d?:[[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)lastObject]stringByAppendingPathComponent:@"CodexDeviceKey"];
}
static NSString *Socket(void){return [State() stringByAppendingPathComponent:@"agent.sock"];}
static void Log(NSString *line){CGXCodexPairDebugLog([@"device key: " stringByAppendingString:line]);}

BOOL CGXCodexPairAgentInstalled(void){
    for(NSString *t in @[@"ssh-agent",@"ssh-add",@"ssh-keygen"])if(access(Tool(t).fileSystemRepresentation,X_OK)!=0)return NO;
    return YES;
}

#pragma mark Processes

// Runs a tool with stdio on /dev/null and waits up to 15 s. Returns its exit status, or -1.
static int Run(NSArray *arguments,NSString *socket){
    NSUInteger n=arguments.count;const char **argv=calloc(n+1,sizeof(char*));
    for(NSUInteger i=0;i<n;i++)argv[i]=[arguments[i]UTF8String]; // "-N \"\"" is an empty argument
    NSString *home=NSHomeDirectory()?:@"/var/mobile";
    NSArray *environment=@[[@"HOME=" stringByAppendingString:home],@"PATH=/usr/bin:/bin:/usr/sbin:/sbin",socket?[@"SSH_AUTH_SOCK=" stringByAppendingString:socket]:@"SSH_AUTH_SOCK="];
    const char *envp[4]={[environment[0]UTF8String],[environment[1]UTF8String],[environment[2]UTF8String],NULL};
    posix_spawn_file_actions_t actions;posix_spawn_file_actions_init(&actions);
    for(int fd=0;fd<3;fd++)posix_spawn_file_actions_addopen(&actions,fd,"/dev/null",fd?O_WRONLY:O_RDONLY,0);
    // ssh-agent outlives the app: it must inherit only stdio, never the app's
    // open files (a store lock held by the agent would hide Codex after a relaunch).
    posix_spawnattr_t attributes;posix_spawnattr_init(&attributes);posix_spawnattr_setflags(&attributes,POSIX_SPAWN_CLOEXEC_DEFAULT);
    pid_t pid=0;int rc=posix_spawn(&pid,argv[0],&actions,&attributes,(char*const*)argv,(char*const*)envp);
    posix_spawnattr_destroy(&attributes);posix_spawn_file_actions_destroy(&actions);free(argv);
    if(rc){Log([NSString stringWithFormat:@"cannot start %@: %s",[arguments[0]lastPathComponent],strerror(rc)]);return -1;}
    int status=0;for(int i=0;i<1500;i++){pid_t w=waitpid(pid,&status,WNOHANG);if(w==pid)return WIFEXITED(status)?WEXITSTATUS(status):-1;if(w<0&&errno!=EINTR)return -1;usleep(10000);}
    kill(pid,SIGKILL);waitpid(pid,&status,0);Log([NSString stringWithFormat:@"%@ timed out",[arguments[0]lastPathComponent]]);return -1;
}

#pragma mark Agent protocol

static void PutString(NSMutableData *d,NSData *s){uint32_t n=htonl((uint32_t)s.length);[d appendBytes:&n length:4];[d appendData:s];}
static NSData *TakeString(NSData *d,NSUInteger *at){
    if(*at+4>d.length)return nil;uint32_t n;memcpy(&n,(const char*)d.bytes+*at,4);n=ntohl(n);
    if(n>d.length-*at-4)return nil;NSData *s=[d subdataWithRange:NSMakeRange(*at+4,n)];*at+=4+n;return s;
}
static BOOL Full(int fd,void *buffer,size_t length,BOOL write_){
    char *p=buffer;while(length){ssize_t r=write_?write(fd,p,length):read(fd,p,length);if(r<0&&errno==EINTR)continue;if(r<=0)return NO;p+=r;length-=(size_t)r;}return YES;
}
// One request per connection; 5 s timeouts. Returns the reply (type byte first) or nil.
static NSData *Request(unsigned char type,NSData *body){
    NSString *path=Socket();if(strlen(path.fileSystemRepresentation)>=sizeof(((struct sockaddr_un*)0)->sun_path))return nil;
    int fd=socket(AF_UNIX,SOCK_STREAM,0);if(fd<0)return nil;
    struct timeval tv={5,0};setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof tv);setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&tv,sizeof tv);
#ifdef SO_NOSIGPIPE
    int one=1;setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof one);
#endif
    struct sockaddr_un a;memset(&a,0,sizeof a);a.sun_family=AF_UNIX;strncpy(a.sun_path,path.fileSystemRepresentation,sizeof a.sun_path-1);
    NSData *reply=nil;
    if(connect(fd,(struct sockaddr*)&a,sizeof a)==0){
        NSMutableData *m=[NSMutableData data];uint32_t n=htonl((uint32_t)body.length+1);[m appendBytes:&n length:4];[m appendBytes:&type length:1];[m appendData:body];
        uint32_t len=0;
        if(Full(fd,m.mutableBytes,m.length,YES)&&Full(fd,&len,4,NO)&&(len=ntohl(len))>0&&len<=256*1024){
            NSMutableData *r=[NSMutableData dataWithLength:len];if(Full(fd,r.mutableBytes,len,NO))reply=r;
        }
    }
    close(fd);return reply;
}
static unsigned char Type(NSData *reply){return reply.length?((const unsigned char*)reply.bytes)[0]:0;}
static BOOL Alive(void){return Type(Request(RequestIdentities,[NSData data]))==IdentitiesAnswer;}
static BOOL EnsureAgent(void){
    if(Alive())return YES;
    NSString *dir=State();[NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:NULL];
    chmod(dir.fileSystemRepresentation,0700);unlink(Socket().fileSystemRepresentation);
    // ssh-agent forks a daemon and returns; it keeps running after the app exits.
    if(Run(@[Tool(@"ssh-agent"),@"-a",Socket()],nil)!=0){Log(@"ssh-agent did not start");return NO;}
    for(int i=0;i<50;i++){if(Alive()){Log(@"agent started");return YES;}usleep(40000);}
    Log(@"agent socket not answering");return NO;
}
// ssh-agent key blob: string "ecdsa-sha2-nistp256", string "nistp256", string Q.
static NSData *Blob(NSData *spki){
    if(spki.length!=91||memcmp(spki.bytes,SPKIPrefix,26)!=0||((const unsigned char*)spki.bytes)[26]!=4)return nil;
    NSMutableData *b=[NSMutableData data];PutString(b,[@"ecdsa-sha2-nistp256" dataUsingEncoding:NSUTF8StringEncoding]);PutString(b,[@"nistp256" dataUsingEncoding:NSUTF8StringEncoding]);
    PutString(b,[spki subdataWithRange:NSMakeRange(26,65)]);return b;
}
static NSData *SPKIFromBlob(NSData *blob){
    NSUInteger at=0;NSData *type=TakeString(blob,&at),*curve=TakeString(blob,&at),*Q=TakeString(blob,&at);
    if(![type isEqual:[@"ecdsa-sha2-nistp256" dataUsingEncoding:NSUTF8StringEncoding]]||![curve isEqual:[@"nistp256" dataUsingEncoding:NSUTF8StringEncoding]]||Q.length!=65||((const unsigned char*)Q.bytes)[0]!=4||at!=blob.length)return nil;
    NSMutableData *s=[NSMutableData dataWithBytes:SPKIPrefix length:26];[s appendData:Q];return s;
}

BOOL CGXCodexPairAgentHasKey(NSData *spki){
    NSData *want=Blob(spki),*r=Request(RequestIdentities,[NSData data]);if(!want||Type(r)!=IdentitiesAnswer||r.length<5)return NO;
    uint32_t count;memcpy(&count,(const char*)r.bytes+1,4);count=ntohl(count);NSUInteger at=5;
    for(uint32_t i=0;i<count&&i<64;i++){NSData *blob=TakeString(r,&at),*comment=TakeString(r,&at);if(!blob||!comment)return NO;if([blob isEqual:want])return YES;}
    return NO;
}

NSData *CGXCodexPairAgentCreateKey(NSString *comment){
    if(!CGXCodexPairAgentInstalled()){Log(@"OpenSSH tools missing");return nil;}
    if(!EnsureAgent())return nil;
    NSString *path=[State() stringByAppendingPathComponent:[@"new-" stringByAppendingString:NSProcessInfo.processInfo.globallyUniqueString]],*pub=[path stringByAppendingString:@".pub"];
    NSData *spki=nil;
    if(Run(@[Tool(@"ssh-keygen"),@"-q",@"-t",@"ecdsa",@"-b",@"256",@"-N",@"",@"-C",comment?:@"codex",@"-f",path],nil)!=0)Log(@"ssh-keygen failed");
    else if(Run(@[Tool(@"ssh-add"),path],Socket())!=0)Log(@"ssh-add failed");
    else{
        // Only the public half is read back.
        NSString *line=[NSString stringWithContentsOfFile:pub encoding:NSUTF8StringEncoding error:NULL];NSArray *parts=[line componentsSeparatedByString:@" "];
        NSData *blob=parts.count>=2&&[parts[0]isEqual:@"ecdsa-sha2-nistp256"]?CGXCodexPairDecode64([parts[1]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]):nil;
        spki=SPKIFromBlob(blob);if(!spki)Log(@"public key unreadable");
    }
    unlink(path.fileSystemRepresentation);unlink(pub.fileSystemRepresentation);
    if(spki&&!CGXCodexPairAgentHasKey(spki)){Log(@"new key not in agent");spki=nil;}
    if(spki)Log(@"key created and loaded; key file deleted");
    return spki;
}

static NSData *Fixed32(NSData *mpint){
    if(!mpint.length)return nil; // a truncated signature blob must not become zeros
    const unsigned char *p=mpint.bytes;NSUInteger n=mpint.length;while(n&&*p==0){p++;n--;}
    if(n>32)return nil;NSMutableData *d=[NSMutableData dataWithLength:32];memcpy((char*)d.mutableBytes+32-n,p,n);return d;
}
NSData *CGXCodexPairAgentSign(NSData *spki,NSData *bytes){
    NSData *blob=Blob(spki);if(!blob||!bytes.length)return nil;
    NSMutableData *body=[NSMutableData data];PutString(body,blob);PutString(body,bytes);uint32_t flags=0;[body appendBytes:&flags length:4];
    NSData *r=Request(SignRequest,body);if(Type(r)!=SignResponse){Log(r?@"agent refused to sign (key missing?)":@"agent not reachable");return nil;}
    NSUInteger at=1;NSData *sig=TakeString(r,&at);NSUInteger i=0;NSData *type=TakeString(sig,&i),*inner=TakeString(sig,&i);
    if(![type isEqual:[@"ecdsa-sha2-nistp256" dataUsingEncoding:NSUTF8StringEncoding]])return nil;
    NSUInteger j=0;NSData *rr=Fixed32(TakeString(inner,&j)),*ss=Fixed32(TakeString(inner,&j));if(!rr||!ss)return nil;
    NSMutableData *raw=[NSMutableData dataWithData:rr];[raw appendData:ss];return CGXCodexPairDER(raw);
}
void CGXCodexPairAgentRemoveKey(NSData *spki){
    NSData *blob=Blob(spki);if(!blob)return;NSMutableData *body=[NSMutableData data];PutString(body,blob);Request(RemoveIdentity,body);
}

NSDictionary *CGXCodexPairSignProof(NSDictionary *identity,NSData *scalar,NSDictionary *payload){
    NSString *keyID=identity[@"keyId"];
    if(scalar.length==32)return CGXCodexPairSign(scalar,keyID,payload);
    if(![identity[@"protectionClass"]isEqual:CGXCodexPairAgentProtectionClass]||![keyID isKindOfClass:NSString.class]||![payload isKindOfClass:NSDictionary.class])return nil;
    NSData *bytes=CGXCodexPairCanonical(@{@"domain":@"codex-device-key-sign-payload/v1",@"payload":payload});
    NSData *der=bytes?CGXCodexPairAgentSign(CGXCodexPairDecode64(identity[@"publicKeySpkiDerBase64"]),bytes):nil;
    if(!der)return nil;
    return @{@"keyId":keyID,@"algorithm":@"ecdsa_p256_sha256",@"signatureDerBase64":CGXCodexPairBase64(der),@"signedPayloadBase64":CGXCodexPairBase64(bytes)};
}
