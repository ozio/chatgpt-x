#import "CGXAPIOperations.h"
#import "CGXAPISchema.h"
#import <CommonCrypto/CommonDigest.h>
#include <sys/stat.h>
#include <sys/file.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <time.h>
#import <dispatch/dispatch.h>
static NSString*Hash(NSString*s){NSData*d=[s dataUsingEncoding:NSUTF8StringEncoding];unsigned char h[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,h);NSMutableString*r=[NSMutableString string];for(NSUInteger i=0;i<sizeof(h);i++)[r appendFormat:@"%02x",h[i]];return r;}
static BOOL Text(id s){return[s isKindOfClass:NSString.class]&&[s length]>0&&[s length]<=256;}
static BOOL Fail(NSError**e,NSString*c){if(e)*e=CGXAPIError(c,@"none");return NO;}
// The size limits (8192 entries, 32 MB of records) used to be checked by listing and stat'ing the
// whole directory on every write, on the main thread, two or three times per send. The totals
// are now kept per directory, shared by every instance that opens it in this process and changed
// only under its flock. They are rebuilt from disk when a journal is opened, after a failed write,
// and whenever the directory's mtime differs from the one left by the last write here.
// Completed records older than kRetention are pruned in the background once the directory grows
// past kPruneAbove entries (or hits a limit): the oldest first, down to kPruneTo. Records in any
// other state (dispatching, uncertain, rejected, cancelled) are never pruned, nor are recent ones,
// so duplicate rejection, retry, reconcile and recovery keep what they read back.
static const NSUInteger kMaxEntries=8192,kPruneAbove=2048,kPruneTo=1536,kPruneReads=1024;
static const unsigned long long kMaxBytes=32*1024*1024,kPruneBytesTo=24*1024*1024;
static const time_t kRetention=30*24*60*60;
@interface CGXAPIOperationsLedger:NSObject{@public BOOL valid,pruning;NSUInteger entries,pruneAbove;unsigned long long bytes;struct timespec mtime;time_t prunedAt;}
@end
@implementation CGXAPIOperationsLedger
@end
static CGXAPIOperationsLedger*Ledger(const struct stat*directory){
 static NSMutableDictionary*all;NSString*key=[NSString stringWithFormat:@"%lld:%llu",(long long)directory->st_dev,(unsigned long long)directory->st_ino];
 @synchronized(CGXAPIOperationsLedger.class){if(!all)all=[NSMutableDictionary new];CGXAPIOperationsLedger*l=all[key];if(!l){l=[[CGXAPIOperationsLedger new]autorelease];l->pruneAbove=kPruneAbove;all[key]=l;}return[[l retain]autorelease];}
}
static BOOL SameTime(struct timespec a,struct timespec b){return a.tv_sec==b.tv_sec&&a.tv_nsec==b.tv_nsec;}
@implementation CGXAPIOperations
- (id)initWithDirectory:(NSString*)dir error:(NSError**)error{
 if(!(self=[super init]))return nil;_lockfd=-1;
 if(!Text(dir)||![dir isAbsolutePath]){Fail(error,@"storage_failure");[self release];return nil;}
 _directory=[dir copy];NSFileManager*m=NSFileManager.defaultManager;struct stat st;
 if(lstat(dir.fileSystemRepresentation,&st)!=0){if(errno!=ENOENT||![m createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]){Fail(error,@"storage_failure");[self release];return nil;}}
 if(lstat(dir.fileSystemRepresentation,&st)!=0||!S_ISDIR(st.st_mode)||(st.st_mode&0077)){Fail(error,@"storage_failure");[self release];return nil;}
 _ledger=[Ledger(&st)retain];
 _lockfd=open([dir stringByAppendingPathComponent:@".lock"].fileSystemRepresentation,O_RDWR|O_CREAT|O_NOFOLLOW,0600);
 if(_lockfd<0||fstat(_lockfd,&st)||!S_ISREG(st.st_mode)||st.st_nlink!=1){Fail(error,@"storage_failure");[self release];return nil;}
 BOOL locked=flock(_lockfd,LOCK_EX)==0;((CGXAPIOperationsLedger*)_ledger)->valid=NO;if(locked)flock(_lockfd,LOCK_UN);
 return self;
}
- (NSString*)path:(NSString*)identifier scope:(NSString*)scope{return[_directory stringByAppendingPathComponent:[Hash([NSString stringWithFormat:@"%@\n%@",scope,identifier])stringByAppendingString:@".json"]];}
- (NSDictionary*)record:(NSString*)identifier scope:(NSString*)scope error:(NSError**)error{
 if(!Text(identifier)||!Text(scope)){Fail(error,@"invalid_request");return nil;}
 NSString*p=[self path:identifier scope:scope];int fd=open(p.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
 if(fd<0){if(errno!=ENOENT)Fail(error,@"storage_failure");return nil;}struct stat st;NSMutableData*d=[NSMutableData data];BOOL ok=fstat(fd,&st)==0&&S_ISREG(st.st_mode)&&st.st_nlink==1&&st.st_size>0&&st.st_size<=1024*1024;
 while(ok){char b[8192];ssize_t n=read(fd,b,sizeof(b));if(n<0&&errno==EINTR)continue;if(n<0||(n>0&&d.length+(NSUInteger)n>1024*1024)){ok=NO;break;}if(n==0)break;[d appendBytes:b length:(NSUInteger)n];}close(fd);
 if(!ok||d.length!=(NSUInteger)st.st_size){Fail(error,@"storage_failure");return nil;}
 id r=[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
 if(![r isKindOfClass:NSDictionary.class]||![r[@"schema"]isEqual:@1]||![r[@"operationId"]isEqual:identifier]||![r[@"scopeHash"]isEqual:Hash(scope)]||![@[@"dispatching",@"completed",@"rejected",@"cancelled",@"uncertain"]containsObject:r[@"state"]]){Fail(error,@"storage_failure");return nil;}
 return r;
}
// Caller holds @synchronized(self) and the flock.
- (BOOL)census{
 CGXAPIOperationsLedger*l=_ledger;l->valid=NO;struct stat dir;if(lstat(_directory.fileSystemRepresentation,&dir)||!S_ISDIR(dir.st_mode))return NO;
 NSArray*files=[NSFileManager.defaultManager contentsOfDirectoryAtPath:_directory error:NULL];if(!files)return NO;
 unsigned long long total=0;for(NSString*f in files)if([f hasSuffix:@".json"]){struct stat st;if(lstat([_directory stringByAppendingPathComponent:f].fileSystemRepresentation,&st)||!S_ISREG(st.st_mode)||st.st_size<0)return NO;total+=(unsigned long long)st.st_size;}
 l->entries=files.count;l->bytes=total;l->mtime=dir.st_mtimespec;l->valid=YES;return YES;
}
- (BOOL)write:(NSDictionary*)r path:(NSString*)path error:(NSError**)error{
 NSData*d=[NSJSONSerialization dataWithJSONObject:r options:0 error:NULL];if(!d||d.length>1024*1024)return Fail(error,@"storage_failure");
 CGXAPIOperationsLedger*l=_ledger;struct stat dir;
 if((!l->valid||lstat(_directory.fileSystemRepresentation,&dir)||!SameTime(dir.st_mtimespec,l->mtime))&&![self census])return Fail(error,@"storage_failure");
 if(l->entries>kMaxEntries||l->bytes>kMaxBytes){[self pruneLater];return Fail(error,@"storage_failure");}
 struct stat previous;BOOL replacing=lstat(path.fileSystemRepresentation,&previous)==0;
 if(replacing&&(!S_ISREG(previous.st_mode)||previous.st_size<0||(unsigned long long)previous.st_size>l->bytes)){l->valid=NO;return Fail(error,@"storage_failure");}
 NSString*tmp=[_directory stringByAppendingPathComponent:[@".write-"stringByAppendingString:NSProcessInfo.processInfo.globallyUniqueString]];int fd=open(tmp.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);if(fd<0){l->valid=NO;return Fail(error,@"storage_failure");}
 const char*b=d.bytes;NSUInteger n=0;BOOL ok=YES;while(n<d.length){ssize_t k=write(fd,b+n,d.length-n);if(k<0&&errno==EINTR)continue;if(k<=0){ok=NO;break;}n+=(NSUInteger)k;}if(ok&&fsync(fd))ok=NO;if(close(fd))ok=NO;
 if(ok&&rename(tmp.fileSystemRepresentation,path.fileSystemRepresentation))ok=NO;if(!ok){unlink(tmp.fileSystemRepresentation);l->valid=NO;return Fail(error,@"storage_failure");}
 int directory=open(_directory.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW);if(directory<0){l->valid=NO;return Fail(error,@"storage_failure");}ok=fsync(directory)==0;close(directory);if(!ok){l->valid=NO;return Fail(error,@"storage_failure");}
 if(replacing)l->bytes-=(unsigned long long)previous.st_size;else l->entries++;l->bytes+=d.length;
 if(lstat(_directory.fileSystemRepresentation,&dir))l->valid=NO;else l->mtime=dir.st_mtimespec;
 [self pruneLater];
 return YES;
}
// Caller holds @synchronized(self) and the flock. The block retains self until the pass ends.
// A pass that finds too little to remove waits for 256 more entries or a day.
- (void)pruneLater{
 CGXAPIOperationsLedger*l=_ledger;if(l->pruning||!l->valid||(l->entries<=kPruneAbove&&l->bytes<=kPruneBytesTo))return;
 if(l->entries<=l->pruneAbove&&l->bytes<=kPruneBytesTo+(kMaxBytes-kPruneBytesTo)/2&&time(NULL)-l->prunedAt<86400)return;
 l->pruning=YES;
 dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND,0),^{NSAutoreleasePool*pool=[NSAutoreleasePool new];[self prune];[pool drain];});
}
// Removes one record if it is still an old completed one. Caller holds @synchronized(self) and the flock.
- (void)pruneRecord:(NSString*)path before:(time_t)cutoff{
 CGXAPIOperationsLedger*l=_ledger;int fd=open(path.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);if(fd<0)return;
 struct stat st;NSMutableData*d=nil;BOOL ok=fstat(fd,&st)==0&&S_ISREG(st.st_mode)&&st.st_nlink==1&&st.st_size>0&&st.st_size<=1024*1024&&st.st_mtime<cutoff;
 if(ok){d=[NSMutableData dataWithLength:(NSUInteger)st.st_size];NSUInteger at=0;while(at<d.length){ssize_t n=read(fd,(char*)d.mutableBytes+at,d.length-at);if(n<0&&errno==EINTR)continue;if(n<=0){ok=NO;break;}at+=(NSUInteger)n;}}
 close(fd);if(!ok)return;
 id r=[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];
 if(![r isKindOfClass:NSDictionary.class]||![r[@"schema"]isEqual:@1]||![r[@"state"]isEqual:@"completed"])return;
 if(unlink(path.fileSystemRepresentation))return;
 if(l->valid&&l->entries>0&&l->bytes>=(unsigned long long)st.st_size){l->entries--;l->bytes-=(unsigned long long)st.st_size;struct stat dir;if(lstat(_directory.fileSystemRepresentation,&dir))l->valid=NO;else l->mtime=dir.st_mtimespec;}else l->valid=NO;
}
- (void)prune{
 CGXAPIOperationsLedger*l=_ledger;time_t cutoff=time(NULL)-kRetention;NSMutableArray*old=[NSMutableArray array];
 for(NSString*f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:_directory error:NULL]){
  if(f.length!=CC_SHA256_DIGEST_LENGTH*2+5||![f hasSuffix:@".json"])continue;struct stat st;
  if(lstat([_directory stringByAppendingPathComponent:f].fileSystemRepresentation,&st)==0&&S_ISREG(st.st_mode)&&st.st_mtime<cutoff)[old addObject:@[@((long long)st.st_mtime),f]];
 }
 [old sortUsingComparator:^NSComparisonResult(NSArray*a,NSArray*b){return[a[0]compare:b[0]];}];
 NSUInteger examined=0;
 for(NSArray*candidate in old){
  if(++examined>kPruneReads)break;BOOL done=NO;
  @synchronized(self){if(flock(_lockfd,LOCK_EX))break;@try{
   if(!l->valid)[self census];
   done=!l->valid||(l->entries<=kPruneTo&&l->bytes<=kPruneBytesTo);
   if(!done)[self pruneRecord:[_directory stringByAppendingPathComponent:candidate[1]]before:cutoff];
  }@finally{flock(_lockfd,LOCK_UN);}}
  if(done)break;
 }
 @synchronized(self){BOOL locked=flock(_lockfd,LOCK_EX)==0;l->pruning=NO;l->prunedAt=time(NULL);l->pruneAbove=MAX(kPruneAbove,l->entries+256);if(locked)flock(_lockfd,LOCK_UN);}
}
- (BOOL)reserve:(NSString*)identifier command:(NSString*)cmd request:(NSDictionary*)req scope:(NSString*)scope error:(NSError**)error{
 @synchronized(self){if(flock(_lockfd,LOCK_EX))return Fail(error,@"storage_failure");@try{if(!Text(identifier)||!Text(cmd)||!Text(scope)||!CGXAPIJSONSnapshot(req,512*1024))return Fail(error,@"invalid_request");NSError*e=nil;NSDictionary*old=[self record:identifier scope:scope error:&e];if(e){if(error)*error=e;return NO;}if(old)return Fail(error,@"duplicate_operation");
 NSDictionary*r=@{@"schema":@1,@"operationId":identifier,@"scopeHash":Hash(scope),@"command":cmd,@"request":req,@"state":@"dispatching",@"metadata":@{}};return[self write:r path:[self path:identifier scope:scope]error:error];}@finally{flock(_lockfd,LOCK_UN);}}
}
- (BOOL)finish:(NSString*)identifier scope:(NSString*)scope state:(NSString*)state metadata:(NSDictionary*)metadata error:(NSError**)error{
 @synchronized(self){if(flock(_lockfd,LOCK_EX))return Fail(error,@"storage_failure");@try{if(![@[@"completed",@"rejected",@"cancelled",@"uncertain"]containsObject:state])return Fail(error,@"invalid_operation_state");NSDictionary*r=[self record:identifier scope:scope error:error];if(!r)return Fail(error,@"storage_failure");if(![r[@"state"]isEqual:@"dispatching"]&&![r[@"state"]isEqual:@"uncertain"])return Fail(error,@"invalid_operation_state");
 NSMutableDictionary*next=[[r mutableCopy]autorelease];next[@"state"]=state;NSMutableDictionary*safe=[NSMutableDictionary dictionary];for(NSString*k in @[@"conversationId",@"userMessageId",@"assistantMessageId",@"persisted"]){id v=metadata[k];if(v)safe[k]=v;}next[@"metadata"]=safe;
 if([state isEqual:@"completed"]){id result=CGXAPIJSONSnapshot(metadata,512*1024);if(!result)return Fail(error,@"storage_failure");next[@"result"]=result;}
 // Completed metadata is enough for duplicate rejection/reconciliation; no
 // credentials ever enter request, and successful text drafts needn't persist.
 if([state isEqual:@"completed"])[next removeObjectForKey:@"request"];
 return[self write:next path:[self path:identifier scope:scope]error:error];}@finally{flock(_lockfd,LOCK_UN);}}
}
- (void)dealloc{if(_lockfd>=0)close(_lockfd);[_directory release];[_ledger release];[super dealloc];}
@end
