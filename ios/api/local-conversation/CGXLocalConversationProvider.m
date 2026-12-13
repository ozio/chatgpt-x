#import "CGXLocalConversationProvider.h"
#import "../personalization/CGXPersonalizationPolicy.h"
#import "../../core/CGXFiles.h"
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#import "../CGXAPISchema.h"
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <math.h>
#include <TargetConditionals.h>
@class CGXLocalConversationTask;
@interface CGXLocalConversationProvider(TaskLifecycle)
- (void)cancelTask:(CGXLocalConversationTask*)task;
@end
@interface CGXLocalConversationTask:NSObject<CGXAPITask>{@public BOOL terminal,stream,sideEffect;CGXLocalConversationProvider*owner;id<CGXAPITask>child;CGXAPIReply reply;}
@end
@implementation CGXLocalConversationTask
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(!terminal)[owner cancelTask:self];}
- (void)dealloc{[child release];[reply release];[super dealloc];}
@end

NSString *const CGXLocalConversationModuleID = @"local-conversation";

static BOOL Str(id s,NSUInteger max){return[s isKindOfClass:NSString.class]&&[s length]<=max&&[s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
static NSString*NewID(void){CFUUIDRef v=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,v)autorelease];CFRelease(v);return s.lowercaseString;}
static NSString*Encode(NSString*s){NSData*d=[s dataUsingEncoding:NSUTF8StringEncoding];const unsigned char*p=d.bytes;NSMutableString*r=[NSMutableString string];for(NSUInteger i=0;i<d.length;i++){unsigned char c=p[i];if((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='-'||c=='.'||c=='_'||c=='~')[r appendFormat:@"%c",c];else[r appendFormat:@"%%%02X",c];}return r;}
static BOOL Address(NSString*s){if(!Str(s,254)||!s.length)return NO;return[[NSRegularExpression regularExpressionWithPattern:@"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$"options:0 error:NULL]numberOfMatchesInString:s options:0 range:NSMakeRange(0,s.length)]==1;}
NSDictionary*CGXLocalConversationRegistry(NSDictionary*base,NSDictionary*ext,NSError**error){
 if(![base[@"schemaVersion"]isEqual:@1]||![ext[@"schemaVersion"]isEqual:@1]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}NSMutableDictionary*r=[[base mutableCopy]autorelease],*types=[[base[@"types"]mutableCopy]autorelease];NSMutableArray*ops=[[base[@"operations"]mutableCopy]autorelease],*fs=[[base[@"featureMap"]mutableCopy]autorelease];NSMutableSet*ids=[NSMutableSet set];for(NSDictionary*o in ops)[ids addObject:o[@"id"]];for(NSString*k in ext[@"types"]){if(types[k]){if(error)*error=CGXAPIError(@"conflict",@"none");return nil;}types[k]=ext[@"types"][k];}for(NSDictionary*o in ext[@"operations"]){if([ids containsObject:o[@"id"]]){if(error)*error=CGXAPIError(@"conflict",@"none");return nil;}[ids addObject:o[@"id"]];[ops addObject:o];}[fs addObjectsFromArray:ext[@"featureMap"]];r[@"types"]=types;r[@"operations"]=ops;r[@"featureMap"]=fs;return CGXAPIJSONSnapshot(r,4*1024*1024);
}
@interface CGXLocalConversationProvider(){id<CGXAPIProvider>_next;id<CGXLocalMediaPlatform>_platform;id<CGXDictationStream>_streaming;CGXFiles*_vault;NSDictionary*_ext,*_ops,*_context,*_translation,*_transcript;NSString*_directory,*_cache,*_statePath;NSMutableDictionary*_editors,*_emails,*_prefs,*_exports,*_assetBindings;NSMutableSet*_calls;id<CGXAPITask>_streamTask;CGXLocalConversationTask*_streamCall;BOOL _streamEnding,_deactivating;unsigned long long _directoryDevice,_directoryInode,_cacheDevice,_cacheInode;NSUInteger _streamSerial;CGXAPIEvent _streamEvent;}
@end
@implementation CGXLocalConversationProvider
- (id)initWithNext:(id<CGXAPIProvider>)next extension:(NSDictionary*)ext directory:(NSString*)directory vault:(CGXFiles*)vault platform:(id<CGXLocalMediaPlatform>)platform streaming:(id<CGXDictationStream>)streaming error:(NSError**)error{
 if(!(self=[super init]))return nil;struct stat st;if(!next||!vault||![ext[@"operations"]isKindOfClass:NSArray.class]||!directory.isAbsolutePath||lstat(directory.fileSystemRepresentation,&st)||!S_ISDIR(st.st_mode)||st.st_uid!=geteuid()||(st.st_mode&0077)){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 _directoryDevice=st.st_dev;_directoryInode=st.st_ino;_next=[next retain];_vault=[vault retain];_platform=[platform retain];_streaming=[streaming retain];_ext=[CGXAPIJSONSnapshot(ext,1024*1024)retain];_directory=[directory copy];_cache=[[directory stringByAppendingPathComponent:@"Cache-v1"]copy];_statePath=[[directory stringByAppendingPathComponent:@"preferences.json"]copy];
 if(mkdir(_cache.fileSystemRepresentation,0700)&&errno!=EEXIST){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}if(lstat(_cache.fileSystemRepresentation,&st)||!S_ISDIR(st.st_mode)||st.st_uid!=geteuid()||(st.st_mode&0077)){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}
 _cacheDevice=st.st_dev;_cacheInode=st.st_ino;_assetBindings=[NSMutableDictionary new];NSMutableDictionary*ops=[NSMutableDictionary dictionary];for(NSDictionary*o in _ext[@"operations"])ops[o[@"id"]]=o;_ops=[ops copy];_editors=[NSMutableDictionary new];_emails=[NSMutableDictionary new];_exports=[NSMutableDictionary new];_calls=[NSMutableSet new];_prefs=[@{@"theme":@"system",@"language":@"system"}mutableCopy];
 if(!lstat(_statePath.fileSystemRepresentation,&st)){if(!S_ISREG(st.st_mode)||st.st_nlink!=1||st.st_uid!=geteuid()||st.st_size>4096||(st.st_mode&0077)){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}int fd=open(_statePath.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW);unsigned char b[4097];ssize_t n=fd<0?-1:read(fd,b,sizeof(b));if(fd>=0)close(fd);id p=n>0?[NSJSONSerialization JSONObjectWithData:[NSData dataWithBytes:b length:(NSUInteger)n]options:0 error:NULL]:nil;if(![p isKindOfClass:NSDictionary.class]||[p count]!=2||![@[@"light",@"dark",@"system"]containsObject:p[@"theme"]]||![@[@"en",@"ru",@"system"]containsObject:p[@"language"]]){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}[_prefs addEntriesFromDictionary:p];}else if(errno!=ENOENT){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}return self;
}
- (NSDictionary*)preferences{NSString*lang=_prefs[@"language"];if([lang isEqual:@"system"]){NSString*p=[NSLocale.preferredLanguages count]?NSLocale.preferredLanguages[0]:@"en";lang=[p hasPrefix:@"ru"]?@"ru":@"en";}return@{@"theme":_prefs[@"theme"],@"language":_prefs[@"language"],@"effectiveTheme":[_prefs[@"theme"]isEqual:@"dark"]?@"dark":@"light",@"effectiveLanguage":lang,@"systemThemeAvailable":@NO};}
- (BOOL)ownedDirectory{struct stat st;return!lstat(_directory.fileSystemRepresentation,&st)&&S_ISDIR(st.st_mode)&&st.st_uid==geteuid()&&!(st.st_mode&0077)&&(unsigned long long)st.st_dev==_directoryDevice&&(unsigned long long)st.st_ino==_directoryInode;}
- (BOOL)savePreferences:(NSDictionary*)p{if(![self ownedDirectory])return NO;NSData*d=[NSJSONSerialization dataWithJSONObject:p options:0 error:NULL];NSString*t=[_directory stringByAppendingPathComponent:[NewID()stringByAppendingString:@".tmp"]];int fd=open(t.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);BOOL ok=fd>=0&&write(fd,d.bytes,d.length)==(ssize_t)d.length&&fsync(fd)==0;if(fd>=0)close(fd);if(ok)ok=rename(t.fileSystemRepresentation,_statePath.fileSystemRepresentation)==0;if(!ok)unlink(t.fileSystemRepresentation);return ok;}
- (NSString *)previewRoot {
#if TARGET_OS_IPHONE
    return [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES) lastObject];
#else
    return nil; // Offline hosts must never clean the Mac's cache directory.
#endif
}

// Scan only files created by the preview and favicon writers. Never walk the
// media vault, which can contain user imports, recordings and downloads.
- (NSDictionary*)cache:(BOOL)clear error:(NSError**)error {
    struct stat root;
    if (![self ownedDirectory] || lstat(_cache.fileSystemRepresentation, &root) ||
        !S_ISDIR(root.st_mode) || root.st_uid != geteuid() || (root.st_mode & 0077) ||
        (unsigned long long)root.st_dev != _cacheDevice || (unsigned long long)root.st_ino != _cacheInode) {
        if (error) *error = CGXAPIError(@"storage_failure", @"none");
        return nil;
    }
    NSString *previews = [self previewRoot];
    NSMutableArray *dirs = [NSMutableArray arrayWithObject:_cache];
    if (previews.length) {
        [dirs addObject:[previews stringByAppendingPathComponent:@"ImageLibraryThumbnails-v1"]];
        [dirs addObject:[previews stringByAppendingPathComponent:@"SourceFavicons-v1"]];
    }
    unsigned long long bytes = 0;
    NSMutableArray *files = [NSMutableArray array];
    for (NSString *dir in dirs) {
        BOOL legacy = [dir isEqual:_cache];
        BOOL icons = [dir.lastPathComponent isEqual:@"SourceFavicons-v1"];
        if (lstat(dir.fileSystemRepresentation, &root)) {
            if (!legacy && errno == ENOENT) continue;
            goto failure;
        }
        if (!S_ISDIR(root.st_mode) || root.st_uid != geteuid()) goto failure;
        NSArray *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:dir error:NULL];
        if (!names) goto failure;
        NSString *pattern = icons ? @"^[A-Za-z0-9.-]+[.]png$" : @"^[A-Za-z0-9_-]{1,128}[.](jpg|svg)$";
        NSRegularExpression *valid = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:NULL];
        for (NSString *name in names) {
            if (legacy) {
                if (![name.pathExtension isEqual:@"cache"] || !CGXIsUUIDString(name.stringByDeletingPathExtension)) continue;
            } else {
                if ([valid rangeOfFirstMatchInString:name options:0 range:NSMakeRange(0, name.length)].length != name.length) continue;
            }
            NSString *path = [dir stringByAppendingPathComponent:name];
            struct stat st;
            if (lstat(path.fileSystemRepresentation, &st)) {
                if (!legacy && errno == ENOENT) continue;
                goto failure;
            }
            if (!S_ISREG(st.st_mode) || st.st_nlink != 1 || st.st_uid != geteuid() ||
                st.st_size < 0 || st.st_size > 8*1024*1024) goto failure;
            [files addObject:path];
            bytes += st.st_size;
        }
    }
    if (clear) {
        for (NSString *path in files) {
            if (unlink(path.fileSystemRepresentation) && errno != ENOENT) goto failure;
        }
        NSMutableDictionary *remaining = [[[self cache:NO error:error] mutableCopy] autorelease];
        remaining[@"cleared"] = @YES;
        return remaining;
    }
    return @{@"bytes":@(bytes), @"files":@(files.count), @"cleared":@NO};
failure:
    if (error) *error = CGXAPIError(@"storage_failure", @"none");
    return nil;
}
- (BOOL)language:(NSString*)s autoAllowed:(BOOL)autoAllowed{return(autoAllowed&&[s isEqual:@"auto"])||[NSLocale.ISOLanguageCodes containsObject:s];}
- (NSDictionary*)route:(NSString*)s error:(NSError**)error{
 NSURL*u=[NSURL URLWithString:s];NSString*scheme=u.scheme.lowercaseString;NSArray*allowed=@[@"chatgpt",@"openai",@"com.openai.chat",@"codex"];if(!u||![allowed containsObject:scheme]||u.user||u.password||u.port||u.fragment){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}NSMutableArray*parts=[NSMutableArray array];if(u.host.length)[parts addObject:u.host];for(NSString*p in [u.path componentsSeparatedByString:@"/"])if(p.length)[parts addObject:p];NSString*dest=@"home";id cid=NSNull.null,pid=NSNull.null;NSString*text=@"";
 if(!parts.count&&!u.query){}else if(parts.count==2&&[@[@"c",@"conversation"]containsObject:parts[0]]&&CGXIsUUIDString(parts[1])&&!u.query){dest=@"conversation";cid=[parts[1]lowercaseString];}else if(parts.count==2&&[parts[0]isEqual:@"project"]&&Str(parts[1],128)&&[parts[1]hasPrefix:@"g-p-"]&&!u.query){dest=@"project";pid=parts[1];}else if(parts.count==1&&[parts[0]isEqual:@"compose"]&&[u.query hasPrefix:@"text="]){text=[[u.query substringFromIndex:5]stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];if(!Str(text,16000)||[u.query rangeOfString:@"&"].location!=NSNotFound){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}dest=@"compose";}else{if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}if([scheme isEqual:@"codex"]&&![dest isEqual:@"home"]){if(error)*error=CGXAPIError(@"invalid_request",@"none");return nil;}return@{@"destination":dest,@"conversationId":cid,@"projectId":pid,@"text":text};
}
- (void)finish:(CGXLocalConversationTask*)t result:(NSDictionary*)r error:(NSError*)e{if(t->terminal)return;[t retain];t->terminal=YES;id<CGXAPITask>child=[[t->child retain]autorelease];[t->child release];t->child=nil;CGXAPIReply cb=[[t->reply copy]autorelease];[t->reply release];t->reply=nil;[_calls removeObject:t];if(e)[child cancel];if(cb)cb(r,e);[t release];}
- (void)cancelTask:(CGXLocalConversationTask*)t{if(t->terminal)return;if(t->stream&&_streamCall==t){_streamSerial++;_streamCall=nil;_streamEnding=NO;if(_transcript){NSMutableDictionary*n=[[_transcript mutableCopy]autorelease];n[@"state"]=@"cancelled";n[@"final"]=@NO;[_transcript release];_transcript=[n copy];}[_streamEvent release];_streamEvent=nil;[_streamTask release];_streamTask=nil;[_streaming cancel];}[self finish:t result:nil error:CGXAPIError(@"cancelled",t->sideEffect?@"possible":@"none")];}

- (id<CGXAPITask>)startStreaming:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event reply:(CGXAPIReply)reply{
 if(!_streaming||!CGXIsUUIDString(p[@"recordingId"])||(p[@"language"]!=NSNull.null&&![self language:p[@"language"]autoAllowed:NO])){reply(nil,CGXAPIError(@"capability_unavailable",@"none"));return nil;}
 if(_streamEnding||_deactivating||_calls.count>=8||(_transcript&&[@[@"connecting",@"recording",@"finishing"]containsObject:_transcript[@"state"]])){reply(nil,CGXAPIError(@"conflict",@"none"));return nil;}
 CGXLocalConversationTask*t=[[[CGXLocalConversationTask alloc]init]autorelease];t->owner=self;t->stream=YES;t->reply=[reply copy];[_calls addObject:t];_streamCall=t;[_streamTask release];_streamTask=nil;[_transcript release];_transcript=[@{@"recordingId":p[@"recordingId"],@"state":@"connecting",@"text":@"",@"visible":p[@"visible"],@"sequence":@0,@"final":@NO}retain];[_streamEvent release];_streamEvent=[event copy];NSUInteger serial=++_streamSerial;
 id<CGXAPITask>task=[_streaming start:p context:ctx event:^(NSDictionary*v){
  if(serial!=_streamSerial||t->terminal||![_context isEqual:ctx])return;
  if(!CGXAPISchemaCheck(v,_ext[@"types"][@"StreamingDictationTranscript"],_ext[@"types"])||![v[@"recordingId"]isEqual:p[@"recordingId"]]||[v[@"sequence"]unsignedLongLongValue]<[_transcript[@"sequence"]unsignedLongLongValue]){[self cancelTask:t];return;}
  NSMutableDictionary*n=[[v mutableCopy]autorelease];n[@"visible"]=_transcript[@"visible"];[_transcript release];_transcript=[n copy];CGXAPIEvent callback=[[_streamEvent copy]autorelease];if(callback)callback(@{@"name":@"transcript",@"payload":_transcript});
 }completion:^(NSDictionary*v,NSError*error){
  (void)v;if(serial!=_streamSerial||t->terminal||![_context isEqual:ctx])return;
  NSMutableDictionary*n=[[_transcript mutableCopy]autorelease];n[@"state"]=error?@"failed":@"completed";n[@"final"]=(error?@NO:@YES);NSDictionary*final=[[n copy]autorelease];[_transcript release];_transcript=[final retain];CGXAPIEvent callback=[[_streamEvent copy]autorelease];[_streamEvent release];_streamEvent=nil;[_streamTask release];_streamTask=nil;_streamEnding=YES;
  if(callback)callback(@{@"name":@"transcript",@"payload":final});
  if(serial!=_streamSerial||t->terminal)return;_streamEnding=NO;_streamCall=nil;
  [self finish:t result:error?nil:final error:error];

 }];if(t->terminal)[task cancel];else if(task){t->child=[task retain];_streamTask=[task retain];}else[self finish:t result:nil error:CGXAPIError(@"unavailable",@"none")];return t;
}

- (void)deactivate{_deactivating=YES;for(CGXLocalConversationTask*t in [[_calls.allObjects copy]autorelease])[t cancel];[_calls removeAllObjects];[_platform suspend];[_streaming cancel];[_streamTask release];_streamTask=nil;[_streamEvent release];_streamEvent=nil;_streamSerial++;[_editors removeAllObjects];[_emails removeAllObjects];[_exports removeAllObjects];[_assetBindings removeAllObjects];_streamCall=nil;_streamEnding=NO;[_translation release];_translation=nil;[_transcript release];_transcript=nil;_deactivating=NO;}
- (BOOL)bindAssets:(NSArray*)assets context:(NSDictionary*)ctx{
 if(!NSThread.isMainThread||_deactivating||![assets isKindOfClass:NSArray.class]||assets.count>32||![ctx[@"key"]isKindOfClass:NSString.class]||!CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{}))return NO;
 NSMutableDictionary*bindings=[NSMutableDictionary dictionary];for(NSDictionary*a in assets){if(![a isKindOfClass:NSDictionary.class]||!CGXIsUUIDString(a[@"id"])||bindings[a[@"id"]]||![a isEqual:[_vault assetForID:a[@"id"]error:NULL]])return NO;bindings[a[@"id"]]=a;}
 if(![_context isEqual:ctx]){[self deactivate];[_context release];_context=[ctx copy];}
 NSMutableDictionary*n=[[_assetBindings mutableCopy]autorelease];[n addEntriesFromDictionary:bindings];if(n.count>32)return NO;[_assetBindings addEntriesFromDictionary:bindings];return YES;
}
- (NSDictionary*)boundAsset:(NSString*)identifier context:(NSDictionary*)ctx error:(NSError**)error{
 NSDictionary*a=[_context isEqual:ctx]?_assetBindings[identifier]:nil;if(!a){if(error)*error=CGXAPIError(@"not_found",@"none");return nil;}NSDictionary*actual=[_vault assetForID:identifier error:error];if(![actual isEqual:a]){if(error&&!*error)*error=CGXAPIError(@"conflict",@"none");return nil;}return actual;
}
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString*)identifier context:(NSDictionary*)ctx{
 if(!NSThread.isMainThread||!CGXIsUUIDString(identifier)||![_context isEqual:ctx])return nil;
 NSDictionary*a=_assetBindings[identifier];
 if(!a||![@[@"image/png",@"image/jpeg"]containsObject:a[@"mediaType"]]||[a[@"bytes"]unsignedLongLongValue]>8*1024*1024)return nil;
 return [_vault verifiedDataReaderForAsset:identifier matching:a];
}
- (NSArray*)takeExportURLs:(NSString*)token context:(NSDictionary*)ctx{if(!NSThread.isMainThread||![_context isEqual:ctx])return nil;NSDictionary*r=[[_exports[token]retain]autorelease];[_exports removeObjectForKey:token];NSTimeInterval age=NSProcessInfo.processInfo.systemUptime-[r[@"time"]doubleValue];if(!r||age<0||age>300)return nil;NSMutableArray*URLs=[NSMutableArray array];for(NSString*identifier in r[@"assetIds"]){if(![self boundAsset:identifier context:ctx error:NULL])return nil;NSURL*u=[_vault URLForAssetID:identifier error:NULL];if(!u)return nil;[URLs addObject:u];}return URLs;}
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(_deactivating||!NSThread.isMainThread||![ctx[@"key"]isKindOfClass:NSString.class]||!CGXAPISchemaCheck(ctx[@"generation"],@{@"type":@"integer",@"minimum":@1},@{})){reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}if(![_context isEqual:ctx]){[self deactivate];[_context release];_context=[ctx copy];}
 if(!_ops[op]){if([op isEqual:@"auth.logout"])[self deactivate];return[_next execute:op parameters:p context:ctx event:event completion:reply];}NSError*e=nil;NSDictionary*r=nil;if(!CGXAPISchemaCheck(p,_ops[op][@"requestSchema"],_ext[@"types"])||!CGXAPIJSONSnapshot(p,512*1024)){reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}p=CGXAPIJSONSnapshot(p,512*1024);
 if([op isEqual:@"composer.editor.set"]){NSString*s=p[@"text"];NSUInteger start=[p[@"selectionStart"]unsignedIntegerValue],length=[p[@"selectionLength"]unsignedIntegerValue];BOOL valid=start<=s.length&&length<=s.length-start;if(valid&&length)valid=NSEqualRanges(NSMakeRange(start,length),[s rangeOfComposedCharacterSequencesForRange:NSMakeRange(start,length)]);if(valid&&start>0&&start<s.length&&CFStringIsSurrogateLowCharacter([s characterAtIndex:start]))valid=NO;if(!valid)e=CGXAPIError(@"invalid_request",@"none");else if(_editors.count>=32&&!_editors[p[@"draftId"]])e=CGXAPIError(@"size_limit",@"none");else r=_editors[p[@"draftId"]]=p;
 }else if([op isEqual:@"composer.editor.get"]){r=_editors[p[@"draftId"]];if(!r)e=CGXAPIError(@"not_found",@"none");}
 else if([op isEqual:@"emailDraft.set"]){BOOL valid=CGXIsUUIDString(p[@"id"])&&(![p[@"sender"]length]||Address(p[@"sender"]));for(NSString*k in @[@"to",@"cc",@"bcc"]){NSMutableSet*seen=[NSMutableSet set];for(NSString*a in p[k]){if(!Address(a)||[seen containsObject:a.lowercaseString])valid=NO;[seen addObject:a.lowercaseString];}}if(!valid)e=CGXAPIError(@"invalid_request",@"none");else if(_emails.count>=32&&!_emails[p[@"id"]])e=CGXAPIError(@"size_limit",@"none");else r=_emails[p[@"id"]]=p;}
 else if([op hasPrefix:@"emailDraft."]){NSDictionary*d=_emails[p[@"id"]];if(!d)e=CGXAPIError(@"not_found",@"none");else if([op isEqual:@"emailDraft.get"])r=d;else{NSMutableArray*q=[NSMutableArray array];for(NSString*k in @[@"cc",@"bcc",@"subject",@"body"]){id v=d[k];NSString*s=[v isKindOfClass:NSArray.class]?[v componentsJoinedByString:@","]:v;[q addObject:[NSString stringWithFormat:@"%@=%@",k,Encode(s)]];}if([d[@"sender"]length])[q addObject:[@"from="stringByAppendingString:Encode(d[@"sender"])]];r=@{@"id":p[@"id"],@"url":[NSString stringWithFormat:@"mailto:%@?%@",Encode([d[@"to"]componentsJoinedByString:@","]),[q componentsJoinedByString:@"&"]],@"sent":@NO};}}
 else if([op isEqual:@"translation.languages"]){NSMutableArray*a=[NSMutableArray array];NSLocale*locale=[[[NSLocale alloc]initWithLocaleIdentifier:[self preferences][@"effectiveLanguage"]]autorelease];for(NSString*k in [NSLocale.ISOLanguageCodes sortedArrayUsingSelector:@selector(compare:)])[a addObject:@{@"code":k,@"name":[locale displayNameForKey:NSLocaleLanguageCode value:k]?:k}];r=@{@"items":a};}
 else if([op isEqual:@"translation.configure"]){if(![self language:p[@"sourceLanguage"]autoAllowed:YES]||![self language:p[@"targetLanguage"]autoAllowed:NO])e=CGXAPIError(@"invalid_request",@"none");else{[_translation release];_translation=[p copy];r=_translation;}}
 else if([op isEqual:@"translation.swapLanguages"]){if(!_translation||[_translation[@"sourceLanguage"]isEqual:@"auto"])e=CGXAPIError(@"invalid_operation_state",@"none");else{NSDictionary*n=@{@"sourceLanguage":_translation[@"targetLanguage"],@"targetLanguage":_translation[@"sourceLanguage"]};[_translation release];_translation=[n copy];r=_translation;}}
 else if([@[@"translation.copy",@"translation.share"]containsObject:op])r=@{@"text":p[@"text"],@"mediaType":@"text/plain"};
 else if([op hasPrefix:@"clientPreferences."]){if(![op isEqual:@"clientPreferences.get"]){NSMutableDictionary*n=[[_prefs mutableCopy]autorelease];NSString*k=[op hasSuffix:@"theme"]?@"theme":@"language";n[k]=p[k];if(![self savePreferences:n])e=CGXAPIError(@"storage_failure",@"none");else[_prefs addEntriesFromDictionary:n];}if(!e)r=[self preferences];}
 else if([op hasPrefix:@"cache."])r=[self cache:[op isEqual:@"cache.clear"]error:&e];
 else if([op isEqual:@"routes.resolve"])r=[self route:p[@"url"]error:&e];
 else if([op hasPrefix:@"playback."]){NSString*action=[op substringFromIndex:9];NSURL*u=nil;if([action isEqual:@"start"]){NSDictionary*a=[self boundAsset:p[@"assetId"]context:ctx error:&e];if(a&&[a[@"mediaType"]isEqual:@"audio/wav"])u=[_vault URLForAssetID:p[@"assetId"]error:&e];else if(a)e=CGXAPIError(@"unsupported_media",@"none");}if(!e){if(!_platform)e=CGXAPIError(@"capability_unavailable",@"none");else r=[_platform playback:action assetURL:u assetId:p[@"assetId"]rate:p[@"rate"]error:&e];}}
 else if([op isEqual:@"images.export"]){NSMutableArray*urls=[NSMutableArray array],*items=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];for(NSString*i in p[@"assetIds"]){NSDictionary*a=[self boundAsset:i context:ctx error:&e];if(!a)break;if([seen containsObject:i]||![@[@"image/png",@"image/jpeg"]containsObject:a[@"mediaType"]]){e=CGXAPIError(@"unsupported_media",@"none");break;}NSURL*u=[_vault URLForAssetID:i error:&e];if(!u)break;[seen addObject:i];[items addObject:@{@"assetId":a[@"id"],@"name":a[@"name"],@"mediaType":a[@"mediaType"],@"bytes":a[@"bytes"],@"sha256":a[@"sha256"],@"state":@"local",@"remoteId":NSNull.null}];[urls addObject:u];}if(!e){if([p[@"destination"]isEqual:@"share"]){if(_exports.count>=16)e=CGXAPIError(@"size_limit",@"none");else{NSString*token=NewID();_exports[token]=@{@"assetIds":p[@"assetIds"],@"time":@(NSProcessInfo.processInfo.systemUptime)};r=@{@"token":token,@"items":items,@"saved":@0,@"completed":@NO};}}else if(!_platform)e=CGXAPIError(@"capability_unavailable",@"none");else{CGXLocalConversationTask*t=[[[CGXLocalConversationTask alloc]init]autorelease];t->owner=self;t->sideEffect=YES;t->reply=[reply copy];[_calls addObject:t];id<CGXAPITask>child=[_platform saveImages:urls completion:^(NSDictionary*v,NSError*error){if(![_context isEqual:ctx]||t->terminal)return;[self finish:t result:error?nil:@{@"token":NSNull.null,@"items":items,@"saved":v[@"saved"]?:@0,@"completed":v[@"completed"]?:@NO}error:error];}];if(t->terminal)[child cancel];else if(child)t->child=[child retain];else[self finish:t result:nil error:CGXAPIError(@"unavailable",@"none")];return t;}}}
 else if([op hasPrefix:@"dictation.stream."]){
  if([op hasSuffix:@".start"])return[self startStreaming:p context:ctx event:event reply:reply];
  else if(![_transcript[@"recordingId"]isEqual:p[@"recordingId"]])e=CGXAPIError(@"not_found",@"none");else{
   NSMutableDictionary*n=[[_transcript mutableCopy]autorelease];NSUInteger serial=_streamSerial;
   if([op hasSuffix:@".cancel"]){n[@"state"]=@"cancelled";n[@"final"]=@NO;r=[[n copy]autorelease];CGXLocalConversationTask*task=_streamCall;if(task)[self cancelTask:task];}
   else if([op hasSuffix:@".stop"]){if([_streaming stop:&e]){if(serial==_streamSerial)n=[[_transcript mutableCopy]autorelease];if([@[@"recording",@"connecting"]containsObject:n[@"state"]])n[@"state"]=@"finishing";r=[[n copy]autorelease];if(serial==_streamSerial){[_transcript release];_transcript=[r retain];}}}
   else{if([op hasSuffix:@".visibility"])n[@"visible"]=p[@"visible"];[_transcript release];_transcript=[n copy];r=_transcript;}
  }

 }
 if(!r&&!e)e=CGXAPIError(@"unavailable",@"none");reply(r,e);CGXLocalConversationTask*t=[[[CGXLocalConversationTask alloc]init]autorelease];t->terminal=YES;return t;
}
- (void)didValidate:(NSString*)op result:(NSDictionary*)r context:(NSDictionary*)ctx{if([_context isEqual:ctx]&&[@[@"assets.acquire",@"assets.download",@"assets.upload",@"assets.status"]containsObject:op]){NSDictionary*a=[_vault assetForID:r[@"assetId"]error:NULL];if(a)[self bindAssets:@[a]context:ctx];}if([_next respondsToSelector:_cmd])[_next didValidate:op result:r context:ctx];}
- (void)releaseCompletedDraft:(NSString*)draft context:(NSDictionary*)ctx{if([_context isEqual:ctx])[_editors removeObjectForKey:draft];if([_next respondsToSelector:_cmd])[_next releaseCompletedDraft:draft context:ctx];}
- (NSDictionary*)diagnostics{return@{@"editors":@(_editors.count),@"emailDrafts":@(_emails.count),@"exports":@(_exports.count),@"networkRequests":@0};}
- (void)dealloc{[self deactivate];[_next release];[_platform release];[_streaming release];[_vault release];[_ext release];[_ops release];[_context release];[_translation release];[_transcript release];[_directory release];[_cache release];[_statePath release];[_editors release];[_emails release];[_prefs release];[_exports release];[_assetBindings release];[_calls release];[super dealloc];}
@end
