#import "../chat/CGXIncident.h"
#import "CGXWebPortIntegrity.h"
#import "CGXWebPortBootstrap.h"
#import "CGXWebPortPreflight.h"
#include "CGXWebPortNamespace.h"
#import <CommonCrypto/CommonDigest.h>
#import <objc/runtime.h>
#include <mach-o/dyld.h>
#include <dlfcn.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>
#include <errno.h>
#ifdef CGX_PERF_PROBE
// Development probe only (docs/performance.md): launch milestones and time per step.
#include <mach/mach_time.h>
void CGXPerfProbeMark(NSString *name);
static double PerfNow(void){static mach_timebase_info_data_t tb;if(!tb.denom)mach_timebase_info(&tb);return (double)mach_absolute_time()*tb.numer/tb.denom/1e6;}
static NSMutableDictionary *PerfTimes;
static void PerfAdd(NSString *key,double ms){if(!PerfTimes)PerfTimes=[NSMutableDictionary new];PerfTimes[key]=@([PerfTimes[key]doubleValue]+ms);}
#define PERF_MARK(name) CGXPerfProbeMark(name)
#else
#define PERF_MARK(name)
#endif

static NSMutableDictionary *State;
static BOOL Decided;
static NSArray *Dormant;
static NSString *Payload,*PrivateRoot;
static NSString *Canonical(NSString *path){char output[PATH_MAX];return path&&realpath(path.fileSystemRepresentation,output)?[NSString stringWithUTF8String:output]:nil;}
static NSString *Digest(NSString *path){
#ifdef CGX_PERF_PROBE
    double t0=PerfNow();
#endif
    FILE *f=path?fopen(path.fileSystemRepresentation,"rb"):NULL;if(!f)return nil;
    CC_SHA256_CTX c;CC_SHA256_Init(&c);unsigned char bytes[32768],digest[CC_SHA256_DIGEST_LENGTH];size_t n;
    while((n=fread(bytes,1,sizeof(bytes),f)))CC_SHA256_Update(&c,bytes,(CC_LONG)n);
    BOOL ok=!ferror(f);fclose(f);if(!ok)return nil;CC_SHA256_Final(digest,&c);NSMutableString *s=[NSMutableString string];for(unsigned i=0;i<sizeof(digest);i++)[s appendFormat:@"%02x",digest[i]];
#ifdef CGX_PERF_PROBE
    PerfAdd(@"digestMs",PerfNow()-t0);PerfAdd(@"digestFiles",1);PerfAdd([@"digest:" stringByAppendingString:path.lastPathComponent],PerfNow()-t0);
#endif
    return s;
}
static void Checkpoint(NSString *phase){
#ifdef CGX_PERF_PROBE
    double t0=PerfNow();if(PerfTimes)State[@"perf"]=PerfTimes;
#endif
    if ([phase isEqual:@"loading_tls"]) CGXIncidentSetPhase(CGXPhaseTLS);
    if ([phase isEqual:@"loading_engine"]) CGXIncidentSetPhase(CGXPhaseWebPort);
    if ([phase isEqual:@"verifying_engine"]) CGXIncidentSetPhase(CGXPhaseVerify);
    State[@"phase"]=phase;
    NSString *p=[NSHomeDirectory()stringByAppendingPathComponent:@"Library/ChatGPTXWebPortBootstrap.json"];
    NSData *data=[NSJSONSerialization dataWithJSONObject:State options:0 error:NULL];[data writeToFile:p atomically:YES];chmod(p.fileSystemRepresentation,0600);
#ifdef CGX_PERF_PROBE
    PerfAdd(@"checkpointMs",PerfNow()-t0);PerfAdd(@"checkpoints",1);
#endif
}
static BOOL Fail(NSString *issue){State[@"ready"]=@NO;State[@"issue"]=issue;Checkpoint(@"failed");return NO;}
static NSArray *Images(void){
    NSMutableArray *a=[NSMutableArray array];
    for(uint32_t i=0;i<_dyld_image_count();i++){
        const char *raw=_dyld_get_image_name(i);if(!raw)continue;NSString *p=[NSString stringWithUTF8String:raw];NSString *name=p.lastPathComponent;
        BOOL relevant=[@[@"WK26.dylib",@"STBridge.dylib",@"libssl.3.dylib",@"libcrypto.3.dylib",@"libvlc.dylib",@"libicu-wk26.dylib"]containsObject:name]||[name hasPrefix:@"libWK26"]||[p rangeOfString:@"/var/wkd/"].location!=NSNotFound||[p hasPrefix:@"./WebKit/"]||[p rangeOfString:@"/WebPort/WebKit/"].location!=NSNotFound;
        if(relevant)[a addObject:@{@"reported":p,@"resolved":Canonical(p)?:@"unresolved",@"name":name}];
    }return a;
}
static BOOL Link(NSString *name,NSString *target){
    NSString *path=[PrivateRoot stringByAppendingPathComponent:name];struct stat st;
    if(lstat(path.fileSystemRepresentation,&st)==0){
        if(!S_ISLNK(st.st_mode))return NO;
        NSString *old=[NSFileManager.defaultManager destinationOfSymbolicLinkAtPath:path error:NULL];
        if([old isEqual:target])return YES;
        // Only replace our own runtime alias, never an unknown directory tree.
        if(unlink(path.fileSystemRepresentation))return NO;
    }
    return symlink(target.fileSystemRepresentation,path.fileSystemRepresentation)==0;
}
static BOOL PrepareContext(void){
    NSString *home=Canonical(NSHomeDirectory());if(!home)return NO;
    PrivateRoot=[[home stringByAppendingPathComponent:@"Library/ChatGPTXWebPort-v1"]copy];
    NSFileManager *fm=NSFileManager.defaultManager;
    for(NSString *suffix in @[@"",@"Substr",@"Config/WK26/Overrides",@"Config/WK26/UserAgent",@"Config/CFBridge/Enabled",@"Config/CFBridge/Overrides",@"Config/CFBridge/Sessions",@"Caches"]){
        NSString *path=[PrivateRoot stringByAppendingPathComponent:suffix];
        if(![fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL])return NO;
        NSString *real=Canonical(path);if(![real hasPrefix:[home stringByAppendingString:@"/"]])return NO;
    }
    NSString *identifier=NSBundle.mainBundle.bundleIdentifier;
    if(!identifier.length||identifier.length>200||[identifier rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"]invertedSet]].location!=NSNotFound)return NO;
    for(NSString *directory in @[@"Config/WK26/Overrides",@"Config/CFBridge/Enabled"]){
        NSString *path=[[PrivateRoot stringByAppendingPathComponent:directory]stringByAppendingPathComponent:identifier];
        if(![@"owned-by=ChatGPTX-private-bootstrap\n"writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL])return NO;chmod(path.fileSystemRepresentation,0600);
    }
    for(NSString *name in @[@"WebKit",@"LibSSL",@"LibVLC"])if(!Link(name,[Payload stringByAppendingPathComponent:name]))return NO;
    if(!Link(@"UserFiles",home))return NO;
    return chdir(PrivateRoot.fileSystemRepresentation)==0;
}
// Engine integrity. A full pass SHA-256-checks every engine Mach-O against the
// manifest (bundled copies) or the expected originals (system copies). Its result
// is remembered per install in Library/ChatGPTXWebPortVerified.json (0600), keyed
// by the build number, the payload path and the stat() identity of the manifest
// and the app executable. Each file is remembered by device, inode, size, mtime,
// ctime and birth time, taken before and after hashing. A later launch skips the
// hashing only while every one of them is unchanged; any rewrite, replacement,
// reinstall or engine package update changes ctime and forces a full pass. Silent
// media corruption that leaves metadata intact is not detected until then. The
// cache sits in the app's own container, beside the equally unpinned manifest, so
// it adds no capability an attacker who can write there lacks (docs/performance.md).
static NSMutableDictionary *Cache;
static NSString *CachePath(void){return [NSHomeDirectory()stringByAppendingPathComponent:@"Library/ChatGPTXWebPortVerified.json"];}
static NSString *Fingerprint(NSString *path){
    struct stat st;if(!path||stat(path.fileSystemRepresentation,&st)||!S_ISREG(st.st_mode))return nil;
    return [NSString stringWithFormat:@"%lld:%llu:%lld:%ld.%09ld:%ld.%09ld:%ld.%09ld",(long long)st.st_dev,(unsigned long long)st.st_ino,(long long)st.st_size,(long)st.st_mtimespec.tv_sec,(long)st.st_mtimespec.tv_nsec,(long)st.st_ctimespec.tv_sec,(long)st.st_ctimespec.tv_nsec,(long)st.st_birthtimespec.tv_sec,(long)st.st_birthtimespec.tv_nsec];
}
static NSDictionary *CacheKey(BOOL requireBundled){
    NSString *build=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"],*manifest=Fingerprint([Payload stringByAppendingPathComponent:@"Manifest.json"]),*executable=Fingerprint(NSBundle.mainBundle.executablePath);
    if(![build isKindOfClass:NSString.class]||!manifest||!executable)return nil;
    return @{@"schema":@2,@"build":build,@"payload":Payload,@"manifest":manifest,@"executable":executable,@"requireBundled":@(requireBundled)};
}
static void LoadCache(BOOL requireBundled){
    NSDictionary *key=CacheKey(requireBundled);if(!key)return;
    Cache=[[NSMutableDictionary alloc]initWithObjectsAndKeys:key,@"key",[NSMutableDictionary dictionary],@"verified",[NSMutableDictionary dictionary],@"rejected",nil];
    NSData *data=[NSData dataWithContentsOfFile:CachePath()];
    NSDictionary *old=data.length&&data.length<256*1024?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
    if(![old isKindOfClass:NSDictionary.class]||![old[@"key"]isEqual:key])return;
    for(NSString *kind in @[@"verified",@"rejected"]){NSDictionary *entries=old[kind];if(![entries isKindOfClass:NSDictionary.class])continue;
        for(NSString *prefix in @[@"system",@"bundled"]){NSDictionary *files=entries[prefix];if([files isKindOfClass:NSDictionary.class]&&files.count<=5000)Cache[kind][prefix]=files;}}
}
static void SaveCache(void){
    if(!Cache)return;NSData *data=[NSJSONSerialization dataWithJSONObject:Cache options:0 error:NULL];
    if(data&&[data writeToFile:CachePath()atomically:YES])chmod(CachePath().fileSystemRepresentation,0600);
}
// YES only when every remembered file still has the identity it had when it was hashed.
static BOOL Unchanged(NSDictionary *files,NSUInteger minimum){
    if(![files isKindOfClass:NSDictionary.class]||files.count<minimum)return NO;
    for(NSString *path in files){NSString *fp=files[path];if(![path isKindOfClass:NSString.class]||![fp isKindOfClass:NSString.class])return NO;
        NSString *now=Fingerprint(path);if(now?![now isEqual:fp]:![fp isEqual:@"absent"])return NO;}
    return YES;
}
static BOOL VerifiedCache(BOOL system) {
    NSDictionary *files = Cache[@"verified"][system ? @"system" : @"bundled"];
    return CGXWebPortCacheComplete(files, Payload, system) && Unchanged(files, 1);
}
static NSDictionary *LaunchManifest;
static NSDictionary *Manifest(void){
    if(LaunchManifest)return LaunchManifest;
    NSData *data=[NSData dataWithContentsOfFile:[Payload stringByAppendingPathComponent:@"Manifest.json"]];
    NSDictionary *m=data.length&&data.length<4*1024*1024?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
    if(!CGXWebPortValidManifest(m))return nil;
    return LaunchManifest=[m retain];
}
static BOOL VerifyNative(NSString *prefix,BOOL system){
    if(VerifiedCache(system)){State[@"integrity"]=@"unchanged-since-sha256";return YES;}
    // A transient read error must not permanently reject an unchanged IPA.
    if(system && Unchanged(Cache[@"rejected"][prefix],1))return NO;
    NSDictionary *files=Manifest()[@"files"];if(![files isKindOfClass:NSDictionary.class]||files.count>5000)return NO;
    NSMutableDictionary *seen=[NSMutableDictionary dictionary];
    for(NSString *relative in CGXWebPortNativeFiles(system)){
        NSDictionary *record=files[relative];
        NSString *path=[Payload stringByAppendingPathComponent:relative],*wanted=record[@"sha256"];
        if(system&&![relative hasPrefix:@"Loaders/"]){path=record[@"systemPath"];wanted=record[@"originalSHA256"];}
        if(![path isKindOfClass:NSString.class]||![wanted isKindOfClass:NSString.class])return NO;
        NSString *before=Fingerprint(path),*actual=Digest(path),*after=Fingerprint(path);
        if(!before||![before isEqual:after]||![actual isEqual:wanted]){
            if(!system){
                State[@"integrityFile"]=relative.lastPathComponent;
                State[@"integrityFailure"]=CGXWebPortFailure(path,record[@"signatureProbe"],actual,[before isEqual:after]);
            }
            // Remember the missing or different file, so a mismatched system engine is not re-hashed
            // on every launch. A rejection only ever selects the fully checked bundled engine or fails.
            if(system&&Cache&&(before?(actual&&[before isEqual:after]):!after)){Cache[@"rejected"][prefix]=@{path:after?:@"absent"};[Cache[@"verified"]removeObjectForKey:prefix];SaveCache();}
            return NO;
        }
        seen[path]=after;
    }
    if(!CGXWebPortCacheComplete(seen,Payload,system))return NO;
    State[@"integrity"]=@"sha256";
    if(Cache){Cache[@"verified"][prefix]=seen;[Cache[@"rejected"]removeObjectForKey:prefix];SaveCache();}
    return YES;
}
static BOOL ProbeJSC(NSString *path){
    void *h=dlopen(path.fileSystemRepresentation,RTLD_NOW|RTLD_NOLOAD);if(!h)return NO;
    void *(*create)(void *)=dlsym(h,"JSGlobalContextCreate");void(*release)(void *)=dlsym(h,"JSGlobalContextRelease");
    void *(*string)(const char *)=dlsym(h,"JSStringCreateWithUTF8CString");void(*freeString)(void *)=dlsym(h,"JSStringRelease");
    void *(*evaluate)(void *,void *,void *,void *,int,void **)=dlsym(h,"JSEvaluateScript");double(*number)(void *,void *,void **)=dlsym(h,"JSValueToNumber");
    if(!create||!release||!string||!freeString||!evaluate||!number)return NO;
    void *context=create(NULL);if(!context)return NO;void *source=string("(()=>({v:7})?.v)()"),*error=NULL;void *value=evaluate(context,source,NULL,NULL,1,&error);BOOL ok=!error&&value&&number(context,value,&error)==7&&!error;freeString(source);release(context);return ok;
}
// Already-running code must match the system originals, not the relocated
// copies in the IPA. Check the actual mapped set, not an unused media plug-in.
static BOOL VerifiedFile(NSDictionary *record, BOOL original, NSString *path) {
    if (![record isKindOfClass:NSDictionary.class]) return NO;
    NSString *hash = record[original ? @"originalSHA256" : @"sha256"];
    if (![record[@"macho"] boolValue] || ![hash isKindOfClass:NSString.class] || ![path isKindOfClass:NSString.class] || !path.length) return NO;
    NSString *before = Fingerprint(path);
    return before && [Digest(path) isEqual:hash] && [before isEqual:Fingerprint(path)];
}
static BOOL VerifiedSystemImage(NSDictionary *image) {
    NSDictionary *files = Manifest()[@"files"];
    if (![files isKindOfClass:NSDictionary.class] || files.count > 5000) return NO;
    for (NSString *key in CGXWebPortNativeFiles(YES)) {
        NSDictionary *record = files[key];
        if (![key.lastPathComponent isEqual:image[@"name"]] || ![record isKindOfClass:NSDictionary.class] ||
            ![record[@"macho"] boolValue]) continue;
        NSString *path = record[@"systemPath"];
        if ([path isKindOfClass:NSString.class] && [Canonical(path) isEqual:image[@"resolved"]] &&
            VerifiedFile(record, YES, path)) return YES;
    }
    return NO;
}
static BOOL VerifiedBridgeFiles(void) {
    NSDictionary *files = Manifest()[@"files"];
    if (![files isKindOfClass:NSDictionary.class]) return NO;
    NSString *bridge = @"Loaders/system/STBridge.dylib";
    if (!VerifiedFile(files[bridge], NO, [Payload stringByAppendingPathComponent:bridge])) return NO;
    for (NSString *key in @[@"LibSSL/libssl.3.dylib", @"LibSSL/libcrypto.3.dylib"]) {
        NSDictionary *record = files[key];
        if (![record isKindOfClass:NSDictionary.class] || !VerifiedFile(record, YES, record[@"systemPath"])) return NO;
    }
    return YES;
}

static BOOL VerifyLoaded(BOOL system, BOOL systemTLS, NSArray *before, BOOL needTLS) {
    NSArray *images=Images();
    Class cls=NSClassFromString(@"WebView");const char *raw=cls?class_getImageName(cls):NULL;NSString *origin=raw?Canonical([NSString stringWithUTF8String:raw]):nil;
    State[@"images"]=images;State[@"webViewOrigin"]=origin?:@"missing";
    NSString *jsc=CGXWebPortCheckImages(CGXWebPortWithoutDormant(images,Dormant),before,system?nil:Payload,systemTLS,needTLS,origin,State);
    if(!jsc)return NO;
    BOOL js=ProbeJSC(jsc);State[@"modernSyntax"]=@(js);return js;
}
static id CGXReturnNil(id self,SEL _cmd){(void)self;(void)_cmd;return nil;}
static id CGXNoOp1(id self,SEL _cmd,id arg){(void)self;(void)_cmd;(void)arg;return nil;}
static void InstallModernUIKitPolyfills(void){
    // On iOS 8-12 UITraitCollection exists without iOS 13+ currentTraitCollection class methods.
    Class tc=objc_getClass("UITraitCollection");
    if(!tc)return;
    Class meta=object_getClass(tc);
    if(!class_getInstanceMethod(meta,sel_registerName("currentTraitCollection")))
        class_addMethod(meta,sel_registerName("currentTraitCollection"),(IMP)CGXReturnNil,"@@:");
    if(!class_getInstanceMethod(meta,sel_registerName("setCurrentTraitCollection:")))
        class_addMethod(meta,sel_registerName("setCurrentTraitCollection:"),(IMP)CGXNoOp1,"v@:@");
}
static void *PendingBridge;
static void ConnectWebCore(void *provider) {
    unsigned bridged=CGXWebPortBridgeModernWebCore(provider);
    if(bridged)State[@"modernCoreBridged"]=@(bridged);
}

void CGXWebPortFinishLaunch(void) {
    if(!PendingBridge || ![State[@"ready"] boolValue])return;
    void *provider=PendingBridge;
    PendingBridge=NULL;
    ConnectWebCore(provider);
    Checkpoint(@"ready");
}

static BOOL StartWebPort(BOOL requireBundled, BOOL deferBridge){
    PERF_MARK(@"webportStart");
    State=[@{@"schema":@1,@"ready":@NO,@"source":@"none",@"accountRequests":@0,@"requireBundled":@(requireBundled),@"initialImages":Images()}mutableCopy];
    Checkpoint(@"preflight");
    Payload=[Canonical([NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"WebPort"])copy];if(!Payload)return Fail(@"missing_payload");
    LoadCache(requireBundled);
    // The manifest is parsed only when a full pass is needed; an unchanged cache key implies an unchanged manifest.
    if(!VerifiedCache(NO)&&(requireBundled||!VerifiedCache(YES))&&!Manifest())return Fail(@"invalid_manifest");
    NSArray *initial=Images();
    State[@"initialImages"]=initial;
    BOOL (^verified)(NSDictionary *)=^BOOL(NSDictionary *image){return VerifiedSystemImage(image);};
    NSString *identifier=[NSProcessInfo.processInfo.processName isEqual:@"ChatGPTX"] ? NSBundle.mainBundle.bundleIdentifier : nil;
    Dormant=[CGXWebPortDormant(initial,identifier,verified,^BOOL(NSString *path){
        struct stat marker;
        return lstat(path.fileSystemRepresentation,&marker)<0 && errno==ENOENT;
    }) copy];
    if(Dormant.count)State[@"idleLoaders"]=CGXWebPortComponents(Dormant);
    NSArray *before=CGXWebPortWithoutDormant(initial,Dormant);
    State[@"effectiveImages"]=before;
    CGXWebPortStart plan=CGXWebPortPlan(before,requireBundled,verified);
    if(plan==CGXWebPortRequiresCleanProcess)return Fail(@"system_engine_preloaded");
    if(plan==CGXWebPortPartial)return Fail(@"partial_or_inactive_runtime_preloaded");
    if(plan==CGXWebPortIncompatible)return Fail(@"incompatible_preloaded_system_engine");
    BOOL addBridge=plan==CGXWebPortAddBridge,reuseBridge=plan==CGXWebPortReuseBridge;
    if(plan==CGXWebPortActive||addBridge){
        if(!VerifyLoaded(YES,YES,before,!addBridge))return Fail(@"incompatible_preloaded_system_engine");
        if(!addBridge){
            State[@"source"]=@"system-active";State[@"ready"]=@YES;Checkpoint(@"ready");return YES;
        }
        if(!VerifiedBridgeFiles())return Fail(@"incompatible_preloaded_system_engine");
    }
    PERF_MARK(@"webportManifest");
    // Only the bundled engine gets the modern WebCore adapter. A compatible
    // copy on disk must not bypass it. An active engine still owns its bridge.
    BOOL trySystem=CGXWebPortCanStartSystemEngine(plan,requireBundled,objc_getClass("UITraitCollection")!=Nil);
    BOOL system=addBridge||(trySystem&&VerifyNative(@"system",YES));
    PERF_MARK(@"webportSystemChecked");
    if(!system&&!VerifyNative(@"bundled",NO))return Fail(@"bundle_integrity");
    PERF_MARK(@"webportVerified");
    if(!PrepareContext())return Fail(@"private_paths");PERF_MARK(@"webportContext");
    State[@"source"]=system?@"system":@"bundled";State[@"runtimeRoot"]=PrivateRoot;Checkpoint(@"loading_tls");
    // Prefer the device's MobileSubstrate when present; otherwise use the bundled ARMv7 hooking shim.
    const char *substratePath="/usr/lib/libsubstrate.dylib";
    NSString *bundledSubstrate=Canonical([NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"CGXSubstrateShim.dylib"]);
    NSString *substrateAlias=[PrivateRoot stringByAppendingPathComponent:@"Substr/libsubstrate.dylib"];
    void *substrate=NULL;
    struct stat st;
    if(stat(substratePath,&st)==0){
        if(!Link(@"Substr/libsubstrate.dylib",[NSString stringWithUTF8String:substratePath]))return Fail(@"private_paths");
        substrate=dlopen(substratePath,RTLD_NOW|RTLD_GLOBAL);
        if(substrate&&dlsym(substrate,"MSHookFunction"))State[@"hooking"]=@"system";
        else substrate=NULL;
    }
    if(!substrate){
        if(!bundledSubstrate){
            if(stat(substratePath,&st)<0 && errno==ENOENT)return Fail(@"substrate_not_found");
            return Fail(@"substrate_load_failed");
        }
        if(!Link(@"Substr/libsubstrate.dylib",bundledSubstrate))return Fail(@"private_paths");
        substrate=dlopen(substrateAlias.fileSystemRepresentation,RTLD_NOW|RTLD_GLOBAL);
        if(!substrate){
            const char *why=dlerror();
            if(why)State[@"loaderError"]=[NSString stringWithUTF8String:why];
            return Fail(@"substrate_load_failed");
        }
        if(!dlsym(substrate,"MSHookFunction"))return Fail(@"missing_platform_hooking_api");
        State[@"hooking"]=@"bundled";
    }
    InstallModernUIKitPolyfills();
    NSString *prefix=[@"Loaders/"stringByAppendingString:system?@"system":@"bundled"];
    NSString *bridge=[[Payload stringByAppendingPathComponent:prefix]stringByAppendingPathComponent:@"STBridge.dylib"];
    if(!reuseBridge&&!dlopen(bridge.fileSystemRepresentation,RTLD_NOW|RTLD_GLOBAL)){const char *why=dlerror();if(why)State[@"loaderError"]=[NSString stringWithUTF8String:why];return Fail(@"tls_loader");}
    if(addBridge){
        if(!VerifyLoaded(YES,YES,before,YES))return Fail(@"incompatible_preloaded_system_engine");
        State[@"source"]=@"system-active";State[@"ready"]=@YES;Checkpoint(@"ready");return YES;
    }
    PERF_MARK(@"webportTLS");Checkpoint(@"loading_engine");NSString *loader=[[Payload stringByAppendingPathComponent:prefix]stringByAppendingPathComponent:@"WK26.dylib"];
    if(!system&&!CGXWebPortInstallNamespaceAdapter(loader.fileSystemRepresentation,[[Payload stringByAppendingPathComponent:@"WebKit"]UTF8String]))return Fail(@"namespace_adapter_setup");
    if(!dlopen(loader.fileSystemRepresentation,RTLD_NOW|RTLD_GLOBAL)){const char *why=dlerror();if(why)State[@"loaderError"]=[NSString stringWithUTF8String:why];return Fail(@"engine_loader");}
    PERF_MARK(@"webportEngine");State[@"namespaceAdapterPatches"]=@(CGXWebPortNamespacePatchCount());
    if(!system&&!CGXWebPortNamespacePatchCount())return Fail(@"namespace_adapter_not_applied");
    // The selected library remains loaded for the lifetime of this process.
    void *provider=system?NULL:dlsym(substrate,"MSHookFunction");
    if(provider&&!deferBridge)ConnectWebCore(provider);
    Checkpoint(@"verifying_engine");if(!VerifyLoaded(system,system||reuseBridge,before,YES))return Fail(@"engine_origin_or_syntax");
    if(deferBridge)PendingBridge=provider;
    PERF_MARK(@"webportEngineVerified");State[@"ready"]=@YES;Checkpoint(@"ready");PERF_MARK(@"webportReady");return YES;
}
BOOL CGXWebPortBootstrap(BOOL requireBundled, BOOL deferBridge){
    if(Decided)return [State[@"ready"]boolValue];
    Decided=YES;
    BOOL ready=StartWebPort(requireBundled,deferBridge);
    // The runtime retains its paths and diagnostic state. The launch verifier
    // no longer needs thousands of resource records, even on a failed start.
    [LaunchManifest release];LaunchManifest=nil;
    [Cache release];Cache=nil;
    [Dormant release];Dormant=nil;
    return ready;
}
NSDictionary *CGXWebPortDiagnostics(void){return [[State copy]autorelease]?:@{@"ready":@NO,@"issue":@"not_initialized"};}

NSDictionary *CGXWebPortResourceAudit(void){
    if(![State[@"ready"]boolValue]||!Payload)return @{@"verified":@NO,@"issue":@"runtime_unavailable"};
    NSDictionary *manifest=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[Payload stringByAppendingPathComponent:@"Manifest.json"]]options:0 error:NULL];
    NSUInteger count=0;unsigned long long bytes=0;
    for(NSString *relative in manifest[@"files"]){
        NSString *path=[Payload stringByAppendingPathComponent:relative],*real=Canonical(path);NSDictionary *record=manifest[@"files"][relative];
        if(![real hasPrefix:[Payload stringByAppendingString:@"/"]]||![Digest(path)isEqual:record[@"sha256"]])return @{@"verified":@NO,@"issue":@"resource_integrity",@"file":relative};
        count++;NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:path error:NULL];bytes+=[attrs[NSFileSize]unsignedLongLongValue];
    }
    return @{@"verified":@(count>3700),@"files":@(count),@"bytes":@(bytes)};
}
