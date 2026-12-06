#import "CGXChatRecoveryStore.h"
#import "CGXChatNativePolicy.h"
#import <TargetConditionals.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <math.h>
static BOOL Bool(id n){return[n isKindOfClass:NSNumber.class]&&(CFGetTypeID((CFTypeRef)n)==CFBooleanGetTypeID());}
static BOOL UUIDOrNull(id n){return n==NSNull.null||CGXNativeUUIDIsValid(n);}
static NSDictionary*Safe(id s){
 if(![s isKindOfClass:NSDictionary.class]||![s[@"schema"]isEqual:@1]||![s[@"scope"]isKindOfClass:NSString.class]||![s[@"scope"]length]||[s[@"scope"]length]>128||!CGXNativeUUIDIsValid(s[@"operationId"])||!UUIDOrNull(s[@"conversationId"])||!CGXNativeUUIDIsValid(s[@"userMessageId"])||!UUIDOrNull(s[@"assistantMessageId"])||![s[@"text"]isKindOfClass:NSString.class]||[s[@"text"]length]>262144||!Bool(s[@"finished"])||!Bool(s[@"completed"])||!Bool(s[@"autoResume"])||![s[@"updatedAt"]isKindOfClass:NSNumber.class]||!isfinite([s[@"updatedAt"]doubleValue])||[s[@"updatedAt"]doubleValue]<=0)return nil;
 NSDictionary*p=s[@"request"];if(![p isKindOfClass:NSDictionary.class]||![p[@"operationId"]isEqual:s[@"operationId"]]||!CGXNativeUUIDIsValid(p[@"draftId"])||!CGXNativeUUIDIsValid(p[@"parentMessageId"])||![p[@"modelId"]isEqual:@"web-current"]||![p[@"text"]isKindOfClass:NSString.class]||![p[@"text"]length]||[p[@"text"]length]>16000||![p[@"temporary"]isEqual:@NO]||![p[@"attachments"]isKindOfClass:NSArray.class]||[p[@"attachments"]count]||(p[@"conversationId"]&&!CGXNativeUUIDIsValid(p[@"conversationId"])))return nil;
 if(p[@"conversationId"]&&!CGXCNSameUUID(p[@"conversationId"],s[@"conversationId"]))return nil;
 if([s[@"completed"]boolValue]&&(![s[@"finished"]boolValue]||!CGXNativeUUIDIsValid(s[@"conversationId"])||!CGXNativeUUIDIsValid(s[@"assistantMessageId"])))return nil;
 // Rebuild from known fields, so extra values (including credentials) cannot persist.
 NSMutableDictionary*q=[NSMutableDictionary dictionary];for(NSString*k in @[@"operationId",@"draftId",@"parentMessageId",@"modelId",@"text",@"temporary",@"attachments",@"conversationId"])if(p[k])q[k]=p[k];
 NSMutableDictionary*r=[NSMutableDictionary dictionary];for(NSString*k in @[@"schema",@"scope",@"operationId",@"conversationId",@"userMessageId",@"assistantMessageId",@"text",@"finished",@"completed",@"autoResume",@"updatedAt"])r[k]=s[k];r[@"request"]=q;return r;
}
@implementation CGXChatRecoveryStore
- (BOOL)directoryOK{struct stat st;return lstat(_directory.fileSystemRepresentation,&st)==0&&S_ISDIR(st.st_mode)&&!(st.st_mode&0077);}
- (id)initWithDirectory:(NSString*)dir{
 if((self=[super init])){_directory=[dir copy];NSDictionary*attrs=@{NSFilePosixPermissions:@0700};
  if(!dir.length||(![NSFileManager.defaultManager fileExistsAtPath:dir]&&![NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:attrs error:NULL])||![self directoryOK]){[self release];return nil;}
  _queue=dispatch_queue_create("chatgptx.recovery",DISPATCH_QUEUE_SERIAL);}
 return self;
}
- (NSString*)path:(NSString*)operation scope:(NSString*)scope{return[_directory stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.json",CGXCNHash(scope),operation.lowercaseString]];}
- (NSDictionary*)read:(NSString*)path{
 if(![self directoryOK])return nil;int fd=open(path.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW);if(fd<0)return nil;struct stat st;BOOL ok=fstat(fd,&st)==0&&S_ISREG(st.st_mode)&&st.st_nlink==1&&!(st.st_mode&0077)&&st.st_size>0&&st.st_size<=2*1024*1024;NSMutableData*d=ok?[NSMutableData dataWithLength:(NSUInteger)st.st_size]:nil;NSUInteger at=0;while(ok&&at<d.length){ssize_t n=read(fd,(char*)d.mutableBytes+at,d.length-at);if(n<=0)ok=NO;else at+=(NSUInteger)n;}close(fd);return ok?Safe([NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]):nil;
}
- (BOOL)save:(NSDictionary*)snapshot{__block BOOL ok=NO;dispatch_sync(_queue,^{@autoreleasepool{ok=[self write:snapshot];}});return ok;}
- (void)saveLater:(NSDictionary*)snapshot{NSDictionary*s=[[snapshot copy]autorelease];[self retain];[s retain];dispatch_async(_queue,^{@autoreleasepool{if(![self write:s])__sync_bool_compare_and_swap(&_laterFailed,0,1);}[s release];[self release];});}
- (BOOL)takeLaterFailure{return __sync_bool_compare_and_swap(&_laterFailed,1,0);}
// A growing answer rewrites the file of its own exchange: that needs neither the census of the
// directory (the 32-pending limit and the pruning are about new or completed exchanges) nor a
// directory fsync (a rename over an existing entry that is lost in a crash leaves the previous,
// complete snapshot). The file itself is still fsync'd before the rename.
- (BOOL)write:(NSDictionary*)snapshot{
 NSDictionary*s=Safe(snapshot);if(!s||![self directoryOK])return NO;NSData*d=[NSJSONSerialization dataWithJSONObject:s options:0 error:NULL];if(!d||d.length>2*1024*1024)return NO;
 NSString*path=[self path:s[@"operationId"]scope:s[@"scope"]];struct stat existing;BOOL rewrite=![s[@"completed"]boolValue]&&lstat(path.fileSystemRepresentation,&existing)==0&&S_ISREG(existing.st_mode)&&existing.st_nlink==1; // this exchange's own file (its name is the scope hash and operation)
 NSString*prefix=[CGXCNHash(s[@"scope"])stringByAppendingString:@"-"];NSMutableArray*completed=[NSMutableArray array];NSUInteger pending=0;
 if(!rewrite)for(NSString*f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:_directory error:NULL]){if(![f hasPrefix:prefix]||![f hasSuffix:@".json"])continue;NSDictionary*old=[self read:[_directory stringByAppendingPathComponent:f]];if(!old)continue;if([old[@"completed"]boolValue])[completed addObject:old];else pending++;}
 if(!rewrite&&pending>=32&&![self readSnapshot:s[@"operationId"]scope:s[@"scope"]])return NO;
 NSString*tmp=[path stringByAppendingFormat:@".%@.tmp",NSProcessInfo.processInfo.globallyUniqueString];int fd=open(tmp.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);if(fd<0)return NO;
 BOOL ok=YES;NSUInteger at=0;while(ok&&at<d.length){ssize_t n=write(fd,(const char*)d.bytes+at,d.length-at);if(n<=0)ok=NO;else at+=(NSUInteger)n;}
#if TARGET_OS_IPHONE
 if(ok)ok=[NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionCompleteUntilFirstUserAuthentication}ofItemAtPath:tmp error:NULL];
#endif
 if(ok)ok=fsync(fd)==0;if(close(fd)!=0)ok=NO;if(ok)ok=rename(tmp.fileSystemRepresentation,path.fileSystemRepresentation)==0;if(!ok)unlink(tmp.fileSystemRepresentation);
 if(ok&&!rewrite){int dirfd=open(_directory.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW);if(dirfd>=0){ok=fsync(dirfd)==0;close(dirfd);}}
 if(ok&&[s[@"completed"]boolValue]){[completed sortUsingComparator:^NSComparisonResult(NSDictionary*a,NSDictionary*b){return[b[@"updatedAt"]compare:a[@"updatedAt"]];}];NSUInteger keep=0;for(NSDictionary*old in completed){if(CGXCNSameUUID(old[@"operationId"],s[@"operationId"]))continue;if(++keep>=10)unlink([self path:old[@"operationId"]scope:s[@"scope"]].fileSystemRepresentation);}}
 return ok;
}
- (NSDictionary*)snapshotForOperation:(NSString*)operation scope:(NSString*)scope{__block NSDictionary*r=nil;dispatch_sync(_queue,^{r=[[self readSnapshot:operation scope:scope]retain];});return[r autorelease];}
- (NSDictionary*)readSnapshot:(NSString*)operation scope:(NSString*)scope{
 if(!CGXNativeUUIDIsValid(operation)||!scope.length)return nil;NSDictionary*s=[self read:[self path:operation scope:scope]];return[s[@"scope"]isEqual:scope]&&CGXCNSameUUID(s[@"operationId"],operation)?s:nil;
}
- (NSDictionary*)latestForScope:(NSString*)scope conversation:(NSString*)identifier{__block NSDictionary*r=nil;dispatch_sync(_queue,^{@autoreleasepool{r=[[self readLatest:scope conversation:identifier]retain];}});return[r autorelease];}
- (NSDictionary*)readLatest:(NSString*)scope conversation:(NSString*)identifier{
 if(!scope.length||(identifier&&!CGXNativeUUIDIsValid(identifier))||![self directoryOK])return nil;NSString*prefix=[CGXCNHash(scope)stringByAppendingString:@"-"];NSDictionary*latest=nil;
 for(NSString*f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:_directory error:NULL]){if(![f hasPrefix:prefix]||![f hasSuffix:@".json"]||f.length!=prefix.length+41)continue;NSDictionary*s=[self read:[_directory stringByAppendingPathComponent:f]];if(![s[@"scope"]isEqual:scope]||(identifier&&!CGXCNSameUUID(s[@"conversationId"],identifier)))continue;if(!latest||[s[@"updatedAt"]doubleValue]>[latest[@"updatedAt"]doubleValue])latest=s;}
 return latest;
}
- (BOOL)clearScope:(NSString*)scope{__block BOOL ok=NO;dispatch_sync(_queue,^{@autoreleasepool{ok=[self removeScope:scope];}});return ok;}
- (BOOL)removeScope:(NSString*)scope{
 if(!scope.length||![self directoryOK])return NO;BOOL ok=YES;NSString*prefix=[CGXCNHash(scope)stringByAppendingString:@"-"];for(NSString*f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:_directory error:NULL])if([f hasPrefix:prefix]&&[f hasSuffix:@".json"])if(unlink([_directory stringByAppendingPathComponent:f].fileSystemRepresentation)!=0)ok=NO;return ok;
}
- (void)dealloc{if(_queue)dispatch_release(_queue);[_directory release];[super dealloc];}
@end
