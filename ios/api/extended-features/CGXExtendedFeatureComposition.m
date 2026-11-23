#import "CGXExtendedFeatureComposition.h"
#import "../group-conversations/CGXGroupConversationProvider.h"
#import "../group-conversations/CGXGroupConversationNetwork.h"
#import "../shared-library/CGXSharedLibraryProvider.h"
#import "../shared-library/CGXSharedLibraryNetwork.h"
#import "../study-tools/CGXStudyAndLearningProvider.h"
#import "../study-tools/CGXStudyAndLearningNetwork.h"
#import "../account-governance/CGXAccountGovernanceProvider.h"
#import "../account-governance/CGXAccountGovernanceNetwork.h"
#import "../family-safety/CGXFamilySafetyProvider.h"
#import "../family-safety/CGXFamilySafetyNetwork.h"
#import "../../chat/CGXInstalledState.h"
#import <dispatch/dispatch.h>
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>
static NSArray *Modules(void){return @[@"group-conversations",@"shared-library",@"study-tools",@"account-governance",@"family-safety"];}
static BOOL PrivateDirectory(NSString *path){
 if(!path.isAbsolutePath)return NO;
 if(mkdir(path.fileSystemRepresentation,0700)&&errno!=EEXIST)return NO;
 struct stat st;return !lstat(path.fileSystemRepresentation,&st)&&S_ISDIR(st.st_mode)&&st.st_uid==geteuid()&&!(st.st_mode&0077);
}
@interface CGXExtendedFeatureComposition(){NSDictionary *_registry,*_providers;}
@end
@implementation CGXExtendedFeatureComposition
@synthesize registry=_registry;
- (id<CGXAPIProvider>)provider{return _providers[@"family-safety"];}
- (id<CGXAPIProvider>)providerForModule:(NSString*)module{return[module isKindOfClass:NSString.class]?_providers[module]:nil;}
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)x adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next directory:(NSString*)directory capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport contentHosts:(NSSet*)contentHosts error:(NSError**)error{
 return[self initWithBase:base extensions:x adapter:adapter roots:roots next:next directory:directory capabilities:capabilities transport:transport contentHosts:contentHosts workspaceTransport:nil error:error];
}
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)x adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next directory:(NSString*)directory capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport contentHosts:(NSSet*)contentHosts workspaceTransport:(id<CGXSessionRequestTransport>)workspaceTransport error:(NSError**)error{
 if(!(self=[super init]))return nil;
 NSDictionary *registry=CGXExtendedFeatureRegistry(base,x,error);
 if(!registry||!next||(!transport&&(!adapter||!roots.length))||(capabilities&&![capabilities isKindOfClass:NSDictionary.class])||(contentHosts&&![contentHosts isKindOfClass:NSSet.class])||!PrivateDirectory(directory)){
  if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;
 }
 for(NSString *key in capabilities)if(![Modules()containsObject:key]||![capabilities[key]isKindOfClass:NSSet.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 NSMutableDictionary *dirs=[NSMutableDictionary dictionary],*caps=[NSMutableDictionary dictionary];
 for(NSString *key in Modules()){
  NSString *path=[directory stringByAppendingPathComponent:CGXJournalDirectoryForExtendedFeature(key)];
  if(!PrivateDirectory(path)){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}
  dirs[key]=path;caps[key]=capabilities[key]?:[NSSet set];
 }
 CGXGroupConversationProvider *groups=[[[CGXGroupConversationProvider alloc]initWithNext:next HTTP:(transport?:[[[CGXGroupConversationNetwork alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[@"group-conversations"]journalDirectory:dirs[@"group-conversations"]capabilities:caps[@"group-conversations"]error:error]autorelease];
 CGXSharedLibraryProvider *library=groups?[[[CGXSharedLibraryProvider alloc]initWithNext:groups HTTP:(transport?:[[[CGXSharedLibraryNetwork alloc]initWithAdapter:adapter roots:roots contentHosts:(contentHosts?:[NSSet set])]autorelease])extension:x[@"shared-library"]journalDirectory:dirs[@"shared-library"]capabilities:caps[@"shared-library"]error:error]autorelease]:nil;
 CGXStudyAndLearningProvider *study=library?[[[CGXStudyAndLearningProvider alloc]initWithNext:library HTTP:(transport?:[[[CGXStudyAndLearningNetwork alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[@"study-tools"]journalDirectory:dirs[@"study-tools"]capabilities:caps[@"study-tools"]error:error]autorelease]:nil;
 CGXAccountGovernanceProvider *governance=study?[[[CGXAccountGovernanceProvider alloc]initWithNext:study HTTP:(workspaceTransport?:transport?:[[[CGXAccountGovernanceNetwork alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[@"account-governance"]journalDirectory:dirs[@"account-governance"]capabilities:caps[@"account-governance"]error:error]autorelease]:nil;
 CGXFamilySafetyProvider *family=governance?[[[CGXFamilySafetyProvider alloc]initWithNext:governance HTTP:(transport?:[[[CGXFamilySafetyNetwork alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[@"family-safety"]journalDirectory:dirs[@"family-safety"]capabilities:caps[@"family-safety"]error:error]autorelease]:nil;
 if(!family){[governance deactivate];[study deactivate];[library deactivate];[groups deactivate];if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 _providers=[@{@"group-conversations":groups,@"shared-library":library,@"study-tools":study,@"account-governance":governance,@"family-safety":family}copy];_registry=[registry copy];return self;
}
- (void)deactivate{
 NSDictionary *providers=[[_providers copy]autorelease];
 void(^cancel)(void)=^{for(NSString *key in [Modules()reverseObjectEnumerator]){id p=providers[key];if([p respondsToSelector:@selector(deactivate)])[p deactivate];}};
 if(NSThread.isMainThread)cancel();else dispatch_async(dispatch_get_main_queue(),cancel);
}
- (NSDictionary*)diagnostics{return @{@"modules":@(_providers.count),@"operations":@([_registry[@"operations"]count]),@"automaticAdmission":@NO,@"automaticIdentityBinding":@NO};}
- (void)dealloc{[self deactivate];[_providers release];[_registry release];[super dealloc];}
@end
