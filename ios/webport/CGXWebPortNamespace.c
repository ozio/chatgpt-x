#include "CGXWebPortNamespace.h"
#include <string.h>
#include <limits.h>
#include <stdint.h>
#if defined(__arm__)
#include <dlfcn.h>
#include <stdlib.h>
#include <objc/runtime.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <mach/vm_prot.h>
#endif
static char Loader[PATH_MAX],Engine[PATH_MAX];static size_t EngineLength;static unsigned Patches;static int Installed;
#if defined(__arm__)
static void *(*OrigNXMapInsert)(void *,const void *,const void *);
static void **RealizedClassesPtr;
typedef struct {
    void *handle;
    const char *path;
    const struct mach_header *header;
    const uint8_t *exportStart;
    uint32_t exportSize;
    int reexports[8];
    unsigned reexportCount;
    int dylibMap[64];
    unsigned dylibCount;
} CGXWPImage;
static CGXWPImage WPImages[16];
static volatile unsigned WPImageCount;
static uint64_t ReadULEB128(const uint8_t **p,const uint8_t *end){
    uint64_t val=0;unsigned shift=0;
    while(*p<end){
        uint8_t byte=*(*p)++;
        if(shift<64)val|=(uint64_t)(byte&0x7Fu)<<shift;
        if((byte&0x80u)==0)break;
        shift+=7;
    }
    return val;
}
static int MatchWPImageByLoadName(const char *loadName){
    if(!loadName)return -1;
    const char *rel=loadName;
    if(strncmp(rel,"./WebKit/",9)==0)rel+=9;
    size_t rlen=strlen(rel);
    unsigned n=WPImageCount;
    for(unsigned i=0;i<n;i++){
        const char *p=WPImages[i].path;
        if(!p)continue;
        size_t plen=strlen(p);
        if(plen>=rlen&&strcmp(p+plen-rlen,rel)==0&&(plen==rlen||p[plen-rlen-1]=='/'))return (int)i;
    }
    return -1;
}
static void *LookupWPExport(int idx,const char *symbol,int depth){
    if(idx<0||(unsigned)idx>=WPImageCount||!symbol||!*symbol||depth>4)return NULL;
    const CGXWPImage *img=&WPImages[idx];
    if(img->exportStart&&img->exportSize){
        char buf[512];
        size_t slen=strlen(symbol);
        if(slen+2<=sizeof(buf)){
            buf[0]='_';memcpy(buf+1,symbol,slen+1);
            const uint8_t *node=img->exportStart,*end=img->exportStart+img->exportSize;
            const char *s=buf;
            while(node<end){
                uint64_t termSize=ReadULEB128(&node,end);
                if(*s=='\0'){
                    if(termSize==0)break;
                    const uint8_t *termEnd=node+termSize;
                    if(termEnd>end)break;
                    uint64_t flags=ReadULEB128(&node,termEnd);
                    if(flags&0x08u){
                        /* EXPORT_SYMBOL_FLAGS_REEXPORT */
                        uint64_t ord=ReadULEB128(&node,termEnd);
                        const char *imp=(const char *)node;
                        const char *nextSym=(node<termEnd&&*imp)?(imp[0]=='_'?imp+1:imp):symbol;
                        if(ord>=1&&ord<=img->dylibCount&&img->dylibMap[ord-1]>=0)
                            return LookupWPExport(img->dylibMap[ord-1],nextSym,depth+1);
                        return NULL;
                    }
                    uint64_t off=ReadULEB128(&node,termEnd);
                    if(flags&0x10u){
                        /* EXPORT_SYMBOL_FLAGS_STUB_AND_RESOLVER */
                        uint64_t resolverOff=ReadULEB128(&node,termEnd);
                        void *(*resolver)(void)=(void *(*)(void))((uintptr_t)img->header+(uintptr_t)resolverOff);
                        return resolver();
                    }
                    if((flags&0x03u)==0x02u)return (void *)(uintptr_t)off;
                    return (void *)((uintptr_t)img->header+(uintptr_t)off);
                }
                if(termSize>(uint64_t)(end-node))break;
                node+=termSize;
                if(node>=end)break;
                uint8_t childCount=*node++;
                int matched=0;
                for(uint8_t i=0;i<childCount&&node<end;i++){
                    const char *edge=(const char *)node;
                    while(node<end&&*node!='\0')node++;
                    if(node>=end)break;
                    node++;
                    uint64_t childOff=ReadULEB128(&node,end);
                    size_t elen=strlen(edge);
                    if(strncmp(s,edge,elen)==0){
                        s+=elen;
                        if(childOff>=img->exportSize)return NULL;
                        node=img->exportStart+childOff;
                        matched=1;
                        break;
                    }
                }
                if(!matched)break;
            }
        }
    }
    for(unsigned i=0;i<img->reexportCount;i++){
        void *found=LookupWPExport(img->reexports[i],symbol,depth+1);
        if(found)return found;
    }
    return NULL;
}
static void RegisterWPImages(void){
    unsigned n=0;
    uint32_t count=_dyld_image_count();
    for(uint32_t i=0;i<count&&n<16;i++){
        const char *name=_dyld_get_image_name(i);
        if(!name||strncmp(name,Engine,EngineLength)!=0)continue;
        const struct mach_header *hdr=_dyld_get_image_header(i);
        if(!hdr||hdr->magic!=MH_MAGIC)continue;
        void *h=dlopen(name,RTLD_LAZY|RTLD_GLOBAL|RTLD_NOLOAD);
        if(!h)continue;
        intptr_t slide=_dyld_get_image_vmaddr_slide(i);
        uintptr_t linkedit=0;uint32_t expOff=0,expSize=0;
        const struct load_command *cmd=(const struct load_command *)(hdr+1);
        for(uint32_t j=0;j<hdr->ncmds;j++){
            if(cmd->cmd==LC_SEGMENT){
                const struct segment_command *s=(const struct segment_command *)cmd;
                if(!strcmp(s->segname,SEG_LINKEDIT))linkedit=(uintptr_t)slide+s->vmaddr-s->fileoff;
            }else if(cmd->cmd==LC_DYLD_INFO||cmd->cmd==LC_DYLD_INFO_ONLY){
                const struct dyld_info_command *di=(const struct dyld_info_command *)cmd;
                expOff=di->export_off;expSize=di->export_size;
            }
            cmd=(const struct load_command *)((const char *)cmd+cmd->cmdsize);
        }
        CGXWPImage *img=&WPImages[n];
        memset(img,0,sizeof(*img));
        img->handle=h;img->path=name;img->header=hdr;
        if(linkedit&&expOff&&expSize){img->exportStart=(const uint8_t *)(linkedit+expOff);img->exportSize=expSize;}
        n++;
    }
    WPImageCount=n;
    for(unsigned i=0;i<n;i++){
        CGXWPImage *img=&WPImages[i];
        const struct load_command *cmd=(const struct load_command *)(img->header+1);
        for(uint32_t j=0;j<img->header->ncmds;j++){
            uint32_t c=cmd->cmd;
            if(c==LC_LOAD_DYLIB||c==LC_LOAD_WEAK_DYLIB||c==LC_REEXPORT_DYLIB||c==LC_LAZY_LOAD_DYLIB||c==0x80000023u){
                const struct dylib_command *dc=(const struct dylib_command *)cmd;
                const char *dep=(const char *)cmd+dc->dylib.name.offset;
                int target=MatchWPImageByLoadName(dep);
                if(img->dylibCount<64)img->dylibMap[img->dylibCount++]=target;
                if(c==LC_REEXPORT_DYLIB&&target>=0&&img->reexportCount<8)img->reexports[img->reexportCount++]=target;
            }
            cmd=(const struct load_command *)((const char *)cmd+cmd->cmdsize);
        }
    }
    __sync_synchronize();
}
static void *SafeNXMapInsert(void *table,const void *key,const void *value){
    if(RealizedClassesPtr&&table==*RealizedClassesPtr&&key&&value){
        // On iOS 8+, skip inserting brand-new unmapped helper classes (libobjc registers them)
        // and realize displaced classes before replacing them in gdb_objc_realized_classes.
        if(!objc_getClass((const char *)key))return NULL;
        unsigned int count=0;Method *methods=class_copyMethodList((Class)value,&count);
        if(methods)free(methods);
    }
    return OrigNXMapInsert?OrigNXMapInsert(table,key,value):NULL;
}
static void *AdaptedDlsym(void *handle,const char *symbol){
    if(handle&&symbol){
        // On iOS 8+, skip WK26's iOS 6 font-mmap blocker (>4MB system fonts such as
        // Keycaps.ttc fail CoreText loading with ENOMEM) and iOS 6 sbix emoji hook.
        if(strcmp(symbol,"mmap")==0||strcmp(symbol,"CGFontCopyTableForTag")==0)return NULL;
        // On iOS 10+, calling libdyld's dlsym() on non-cache images inside a dyld
        // add_image callback self-deadlocks on dyld's non-recursive sAllImagesLock.
        // Resolve cached WebPort engine handles lock-free via their Mach-O export trie.
        unsigned n=WPImageCount;
        uintptr_t hkey=(uintptr_t)handle&~3u;
        for(unsigned i=0;i<n;i++){
            if(((uintptr_t)WPImages[i].handle&~3u)==hkey)return LookupWPExport((int)i,symbol,0);
        }
    }
    void *result=dlsym(handle,symbol);
    if(symbol&&result){
        if(strcmp(symbol,"NXMapInsert")==0){
            OrigNXMapInsert=(void *(*)(void *,const void *,const void *))result;
            return (void *)&SafeNXMapInsert;
        }
        if(strcmp(symbol,"gdb_objc_realized_classes")==0)RealizedClassesPtr=(void **)result;
    }
    return result;
}
static int AdaptedStrcmp(const char *left,const char *right){
    if(left&&right){
        size_t ll=strlen(left),rl=strlen(right);
        if(rl>24&&ll>36&&rl-24==ll-36&&memcmp(left,right,rl-24)==0&&
           strcmp(right+rl-24,"/WebKit.framework/WebKit")==0&&
           strcmp(left+ll-36,"/WebKitLegacy.framework/WebKitLegacy")==0)return 0;
    }
    return strcmp(left,right);
}
#endif
int CGXWebPortNamespaceCompare(const char *left,const char *right,size_t count){
    // Keep every ordinary strncmp call intact. The author's four loader checks
    // use exactly this nine-byte namespace literal after path relocation.
    if(count==9&&EngineLength&&memcmp(right,"./WebKit/",9)==0&&strncmp(left,Engine,EngineLength)==0)return 0;
    return strncmp(left,right,count);
}
unsigned CGXWebPortNamespacePatchCount(void){return Patches;}
#if defined(__arm__)
static void Loaded(const struct mach_header *header,intptr_t slide){
    const char *path=NULL;
    for(uint32_t i=0;i<_dyld_image_count();i++)if(_dyld_get_image_header(i)==header){path=_dyld_get_image_name(i);break;}
    if(!path||strcmp(path,Loader)||header->magic!=MH_MAGIC||header->ncmds>128)return;
    const struct symtab_command *symbols=NULL;const struct dysymtab_command *indirect=NULL;uintptr_t linkedit=0;
    const struct load_command *command=(const struct load_command *)(header+1);const char *end=(const char *)(header+1)+header->sizeofcmds;
    for(uint32_t i=0;i<header->ncmds;i++){
        if(command->cmdsize<8||(const char *)command+command->cmdsize>end)return;
        if(command->cmd==LC_SYMTAB)symbols=(const struct symtab_command *)command;
        else if(command->cmd==LC_DYSYMTAB)indirect=(const struct dysymtab_command *)command;
        else if(command->cmd==LC_SEGMENT){const struct segment_command *s=(const struct segment_command *)command;if(!strcmp(s->segname,SEG_LINKEDIT))linkedit=(uintptr_t)slide+s->vmaddr-s->fileoff;}
        command=(const struct load_command *)((const char *)command+command->cmdsize);
    }
    if(!symbols||!indirect||!linkedit)return;
    const struct nlist *table=(const struct nlist *)(linkedit+symbols->symoff);const char *strings=(const char *)(linkedit+symbols->stroff);const uint32_t *indices=(const uint32_t *)(linkedit+indirect->indirectsymoff);
    command=(const struct load_command *)(header+1);
    for(uint32_t i=0;i<header->ncmds;i++){
        if(command->cmd==LC_SEGMENT){
            const struct segment_command *segment=(const struct segment_command *)command;
            // These original SDK6.1 loader pointer tables are writable __DATA.
            // Refuse other layouts rather than changing global page permissions.
            if(segment->initprot&VM_PROT_WRITE){
                const struct section *sections=(const struct section *)(segment+1);
                for(uint32_t j=0;j<segment->nsects;j++){
                    const struct section *s=&sections[j];uint32_t type=s->flags&SECTION_TYPE;
                    if(type!=S_LAZY_SYMBOL_POINTERS&&type!=S_NON_LAZY_SYMBOL_POINTERS)continue;
                    uint32_t count=s->size/sizeof(uintptr_t);if(s->reserved1>indirect->nindirectsyms||count>indirect->nindirectsyms-s->reserved1)return;
                    uintptr_t *slots=(uintptr_t *)((uintptr_t)slide+s->addr);
                    for(uint32_t k=0;k<count;k++){
                        uint32_t index=indices[s->reserved1+k];if(index&(INDIRECT_SYMBOL_LOCAL|INDIRECT_SYMBOL_ABS))continue;
                        if(index>=symbols->nsyms||table[index].n_un.n_strx>=symbols->strsize)continue;
                        const char *name=strings+table[index].n_un.n_strx;
                        uintptr_t replacement=0;
                        if(strcmp(name,"_strncmp")==0)replacement=(uintptr_t)&CGXWebPortNamespaceCompare;
                        else if(objc_getClass("UITraitCollection")){
                            if(strcmp(name,"_dlsym")==0)replacement=(uintptr_t)&AdaptedDlsym;
                            else if(strcmp(name,"_strcmp")==0)replacement=(uintptr_t)&AdaptedStrcmp;
                        }
                        if(!replacement)continue;
                        if(slots[k]!=replacement){slots[k]=replacement;__sync_synchronize();if(strcmp(name,"_strncmp")==0)Patches++;}
                    }
                }
            }
        }
        command=(const struct load_command *)((const char *)command+command->cmdsize);
    }
}
#endif
#if defined(__arm__)
static int HasSuffix(const char *str,const char *suffix){
    if(!str||!suffix)return 0;
    size_t sl=strlen(str),fl=strlen(suffix);
    return sl>=fl&&strcmp(str+sl-fl,suffix)==0;
}
static int AlreadyThumbHooked(const void *fn){
    uintptr_t a=(uintptr_t)fn;
    if(!(a&1u))return 0;
    const uint16_t *p=(const uint16_t *)(a&~1u);
    if(p[0]==0x4770u)return 1;
    if(p[0]==0xF8DFu&&p[1]==0xF000u)return 1;
    if(p[0]==0xBF00u&&p[1]==0xF8DFu&&p[2]==0xF000u)return 1;
    return 0;
}
static void TryBridgeSymbol(void (*hookFn)(void *,void *,void **),
                            void *sysHandle,const char *sysPath,
                            void *wpHandle,const char *wpPath,
                            const char *sym,void **seen,unsigned *seenCount,unsigned maxSeen){
    if(!sysHandle||!wpHandle||!sysPath||!wpPath||!sym||!*sym||*seenCount>=maxSeen)return;
    void *sysFn=dlsym(sysHandle,sym),*wpFn=dlsym(wpHandle,sym);
    if(!sysFn||!wpFn||sysFn==wpFn||AlreadyThumbHooked(sysFn))return;
    Dl_info sdi,wdi;
    if(!dladdr(sysFn,&sdi)||!sdi.dli_fname||strcmp(sdi.dli_fname,sysPath)!=0)return;
    if(!dladdr(wpFn,&wdi)||!wdi.dli_fname||strcmp(wdi.dli_fname,wpPath)!=0)return;
    for(unsigned i=0;i<*seenCount;i++)if(seen[i]==sysFn)return;
    seen[(*seenCount)++]=sysFn;
    hookFn(sysFn,wpFn,NULL);
}
#endif
unsigned CGXWebPortBridgeModernWebCore(void *msHookFn){
#if defined(__arm__)
    if(!msHookFn||!EngineLength||!objc_getClass("UITraitCollection"))return 0;
    RegisterWPImages();
    void (*hookFn)(void *,void *,void **)=(void (*)(void *,void *,void **))msHookFn;
    const char *sysCorePath=NULL,*wpCorePath=NULL,*sysKitPath=NULL,*wpKitPath=NULL;
    const struct mach_header *uikitHdr=NULL;intptr_t uikitSlide=0;
    uint32_t count=_dyld_image_count();
    for(uint32_t i=0;i<count;i++){
        const char *name=_dyld_get_image_name(i);if(!name)continue;
        int isWP=strncmp(name,Engine,EngineLength)==0;
        if(HasSuffix(name,"/WebCore.framework/WebCore")){
            if(isWP)wpCorePath=name;else sysCorePath=name;
        }else if(HasSuffix(name,"/WebKitLegacy.framework/WebKitLegacy")){
            if(isWP)wpKitPath=name;else sysKitPath=name;
        }else if(HasSuffix(name,"/UIKit.framework/UIKit")){
            uikitHdr=_dyld_get_image_header(i);uikitSlide=_dyld_get_image_vmaddr_slide(i);
        }
    }
    void *sysCore=sysCorePath?dlopen(sysCorePath,RTLD_LAZY|RTLD_NOLOAD):NULL;
    void *wpCore=wpCorePath?dlopen(wpCorePath,RTLD_LAZY|RTLD_NOLOAD):NULL;
    void *sysKit=sysKitPath?dlopen(sysKitPath,RTLD_LAZY|RTLD_NOLOAD):NULL;
    void *wpKit=wpKitPath?dlopen(wpKitPath,RTLD_LAZY|RTLD_NOLOAD):NULL;
    void *seen[64];unsigned bridged=0;
    // On iOS 8+, dyld shared cache rewrites intra-cache symbol stubs (e.g. UIKit -> WebCore)
    // into direct PC-relative jumps that bypass __la_symbol_ptr. Inline-hook each lazy-imported
    // WebCore/WebKitLegacy C function so UIKit shares WebPort's WebThread & graphics state.
    if(uikitHdr&&uikitHdr->magic==MH_MAGIC){
        const struct symtab_command *symbols=NULL;const struct dysymtab_command *indirect=NULL;uintptr_t linkedit=0;
        const struct load_command *cmd=(const struct load_command *)(uikitHdr+1);
        for(uint32_t i=0;i<uikitHdr->ncmds;i++){
            if(cmd->cmd==LC_SYMTAB)symbols=(const struct symtab_command *)cmd;
            else if(cmd->cmd==LC_DYSYMTAB)indirect=(const struct dysymtab_command *)cmd;
            else if(cmd->cmd==LC_SEGMENT){
                const struct segment_command *s=(const struct segment_command *)cmd;
                if(!strcmp(s->segname,SEG_LINKEDIT))linkedit=(uintptr_t)uikitSlide+s->vmaddr-s->fileoff;
            }
            cmd=(const struct load_command *)((const char *)cmd+cmd->cmdsize);
        }
        if(symbols&&indirect&&linkedit){
            const struct nlist *table=(const struct nlist *)(linkedit+symbols->symoff);
            const char *strings=(const char *)(linkedit+symbols->stroff);
            const uint32_t *indices=(const uint32_t *)(linkedit+indirect->indirectsymoff);
            cmd=(const struct load_command *)(uikitHdr+1);
            for(uint32_t i=0;i<uikitHdr->ncmds;i++){
                if(cmd->cmd==LC_SEGMENT){
                    const struct segment_command *seg=(const struct segment_command *)cmd;
                    const struct section *secs=(const struct section *)(seg+1);
                    for(uint32_t j=0;j<seg->nsects;j++){
                        if((secs[j].flags&SECTION_TYPE)!=S_LAZY_SYMBOL_POINTERS)continue;
                        uint32_t n=secs[j].size/sizeof(uintptr_t);
                        if(secs[j].reserved1>indirect->nindirectsyms||n>indirect->nindirectsyms-secs[j].reserved1)continue;
                        for(uint32_t k=0;k<n;k++){
                            uint32_t idx=indices[secs[j].reserved1+k];
                            if(idx&(INDIRECT_SYMBOL_LOCAL|INDIRECT_SYMBOL_ABS))continue;
                            if(idx>=symbols->nsyms||table[idx].n_un.n_strx>=symbols->strsize)continue;
                            const char *sname=strings+table[idx].n_un.n_strx;
                            if(sname[0]!='_')continue;
                            TryBridgeSymbol(hookFn,sysCore,sysCorePath,wpCore,wpCorePath,sname+1,seen,&bridged,64);
                            TryBridgeSymbol(hookFn,sysKit,sysKitPath,wpKit,wpKitPath,sname+1,seen,&bridged,64);
                        }
                    }
                }
                cmd=(const struct load_command *)((const char *)cmd+cmd->cmdsize);
            }
        }
    }
    static const char *const extraCore[]={
        "WebThreadEnable","WebThreadLockPushModal","WebThreadLockPopModal",
        "WebThreadIsLockedOrDisabled","WebThreadRunLoop","WebThreadNSRunLoop",
        "WebThreadLockFromAnyThreadNoLog","WebThreadTryLock","WebThreadPostNotification",
        "WebThreadAdoptAndRelease","WebCoreObjCDeallocOnWebThread",NULL
    };
    for(unsigned i=0;extraCore[i];i++)TryBridgeSymbol(hookFn,sysCore,sysCorePath,wpCore,wpCorePath,extraCore[i],seen,&bridged,64);
    static const char *const extraKit[]={
        "WebKitInitialize","WebKitSetInvalidWebBackgroundTaskIdentifier",
        "WebKitSetStartBackgroundTaskBlock","WebKitSetEndBackgroundTaskBlock",NULL
    };
    for(unsigned i=0;extraKit[i];i++)TryBridgeSymbol(hookFn,sysKit,sysKitPath,wpKit,wpKitPath,extraKit[i],seen,&bridged,64);
    return bridged;
#else
    (void)msHookFn;return 0;
#endif
}
int CGXWebPortInstallNamespaceAdapter(const char *loaderPath,const char *engineRoot){
    if(Installed||!loaderPath||!engineRoot||loaderPath[0]!='/'||engineRoot[0]!='/')return 0;
    size_t a=strlen(loaderPath),b=strlen(engineRoot);if(!a||!b||a>=sizeof(Loader)||b+1>=sizeof(Engine))return 0;
    memcpy(Loader,loaderPath,a+1);memcpy(Engine,engineRoot,b);if(engineRoot[b-1]!='/')Engine[b++]='/';Engine[b]=0;EngineLength=b;Installed=1;
#if defined(__arm__)
    _dyld_register_func_for_add_image(Loaded);
#endif
    return 1;
}
