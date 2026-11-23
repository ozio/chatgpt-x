#import "CGXAccountFeatureComposition.h"
#import "CGXAccountFeatureAdmission.h"
#import "../conversation-access/CGXConversationAccessProvider.h"
#import "../conversation-access/CGXConversationAccessClient.h"
#import "../workspace-integrations/CGXWorkspaceIntegrationProvider.h"
#import "../workspace-integrations/CGXWorkspaceIntegrationClient.h"
#import "../workspace-collections/CGXWorkspaceCollectionProvider.h"
#import "../workspace-collections/CGXWorkspaceCollectionClient.h"
#import "../account-controls/CGXAccountControlsProvider.h"
#import "../account-controls/CGXAccountControlsClient.h"
#import "../account-sessions/CGXAccountSessionsProvider.h"
#import "../account-sessions/CGXAccountSessionsClient.h"
#import "../conversation-configuration/CGXConversationConfigurationProvider.h"
#import "../conversation-configuration/CGXConversationConfigurationClient.h"
#import "../../chat/CGXInstalledState.h"
#import <dispatch/dispatch.h>
#import "../generation/CGXNativeGenerationHost.h"
#include <sys/stat.h>
#include <unistd.h>
#include <errno.h>
static BOOL PrivateDirectory(NSString *path){
 if(!path.isAbsolutePath)return NO;
 if(mkdir(path.fileSystemRepresentation,0700)&&errno!=EEXIST)return NO;
 struct stat st;return !lstat(path.fileSystemRepresentation,&st)&&S_ISDIR(st.st_mode)&&st.st_uid==geteuid()&&!(st.st_mode&0077);
}
@interface CGXAccountFeatureComposition(){NSDictionary *_registry,*_providers,*_networks;}
@end
@implementation CGXAccountFeatureComposition
@synthesize registry=_registry;
- (id<CGXAPIProvider>)provider{return _providers[@"conversation-configuration"];}
- (id<CGXAPIProvider>)providerForModule:(NSString*)module{return[module isKindOfClass:NSString.class]?_providers[module]:nil;}
- (id<CGXSessionRequestTransport>)networkForModule:(NSString*)module{return[module isKindOfClass:NSString.class]?_networks[module]:nil;}
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)x adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault inboxDirectory:(NSString*)inbox platform:(id<CGXLocalMediaPlatform>)platform directory:(NSString*)directory capabilities:(NSDictionary*)capabilities transport:(id<CGXSessionRequestTransport>)transport error:(NSError**)error{
 if(!(self=[super init]))return nil;
 NSDictionary *registry=CGXAccountFeatureRegistry(base,x,error);
 if(!registry||!next||!generation||!vault||!inbox.isAbsolutePath||(!transport&&(!adapter||!roots.length))||(capabilities&&![capabilities isKindOfClass:NSDictionary.class])||!PrivateDirectory(directory)){
  if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;
 }
 for(NSString *key in capabilities)if(![CGXAccountFeatureModuleIDs()containsObject:key]||![capabilities[key]isKindOfClass:NSSet.class]){if(error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 NSMutableDictionary *dirs=[NSMutableDictionary dictionary],*caps=[NSMutableDictionary dictionary];
 for(NSString *key in CGXAccountFeatureModuleIDs()){
  NSString *name=CGXJournalDirectoryForAccountFeature(key);
  NSString *path=[directory stringByAppendingPathComponent:name];
  if(!PrivateDirectory(path)){if(error)*error=CGXAPIError(@"storage_failure",@"none");[self release];return nil;}
  dirs[key]=path;caps[key]=capabilities[key]?:[NSSet set];
 }
 NSMutableDictionary *networks=[NSMutableDictionary dictionary];
 NSDictionary *clients=@{
  @"conversation-access": CGXConversationAccessClient.class,
  @"workspace-integrations": CGXWorkspaceIntegrationClient.class,
  @"workspace-collections": CGXWorkspaceCollectionClient.class,
  @"account-controls": CGXAccountControlsClient.class,
  @"account-sessions": CGXAccountSessionsClient.class,
  @"conversation-configuration": CGXConversationConfigurationClient.class
 };
 for (NSString *key in CGXAccountFeatureModuleIDs()) {
  Class client = clients[key];
  id network = transport ?: [[[client alloc] initWithAdapter:adapter roots:roots] autorelease];
  if (!network) {
   if (error) *error = CGXAPIError(@"invalid_request", @"none");
   [self release];
   return nil;
  }
  networks[key] = network;
 }
 _networks=[networks copy];
 CGXConversationAccessProvider *a=[[[CGXConversationAccessProvider alloc]initWithNext:next HTTP:_networks[@"conversation-access"]extension:x[@"conversation-access"]journalDirectory:dirs[@"conversation-access"]capabilities:caps[@"conversation-access"]error:error]autorelease];
 CGXWorkspaceIntegrationProvider *b=a?[[[CGXWorkspaceIntegrationProvider alloc]initWithNext:a HTTP:_networks[@"workspace-integrations"]generation:generation extension:x[@"workspace-integrations"]journalDirectory:dirs[@"workspace-integrations"]capabilities:caps[@"workspace-integrations"]error:error]autorelease]:nil;
 CGXWorkspaceCollectionProvider *c=b?[[[CGXWorkspaceCollectionProvider alloc]initWithNext:b HTTP:_networks[@"workspace-collections"]extension:x[@"workspace-collections"]journalDirectory:dirs[@"workspace-collections"]capabilities:caps[@"workspace-collections"]error:error]autorelease]:nil;
 CGXAccountControlsProvider *d=c?[[[CGXAccountControlsProvider alloc]initWithNext:c HTTP:_networks[@"account-controls"]extension:x[@"account-controls"]journalDirectory:dirs[@"account-controls"]capabilities:caps[@"account-controls"]error:error]autorelease]:nil;
 CGXAccountSessionsProvider *e=d?[[[CGXAccountSessionsProvider alloc]initWithNext:d HTTP:_networks[@"account-sessions"]extension:x[@"account-sessions"]journalDirectory:dirs[@"account-sessions"]capabilities:caps[@"account-sessions"]error:error]autorelease]:nil;
 CGXConversationConfigurationProvider *f=e?[[[CGXConversationConfigurationProvider alloc]initWithNext:e HTTP:_networks[@"conversation-configuration"]generation:generation extension:x[@"conversation-configuration"]journalDirectory:dirs[@"conversation-configuration"]vault:vault inboxDirectory:inbox platform:platform capabilities:caps[@"conversation-configuration"]error:error]autorelease]:nil;
 if(!f){[e deactivate];[d deactivate];[c deactivate];[b deactivate];[a deactivate];if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 _providers=[@{@"conversation-access":a,@"workspace-integrations":b,@"workspace-collections":c,@"account-controls":d,@"account-sessions":e,@"conversation-configuration":f}copy];_registry=[registry copy];return self;
}
- (void)deactivate{
 // The queued work owns the providers, not this composition. This is also safe
 // when dealloc is reached on a worker while a leaf has an active callback.
 NSDictionary *providers=[[_providers copy]autorelease];
 void(^cancel)(void)=^{for(NSString *key in [CGXAccountFeatureModuleIDs()reverseObjectEnumerator]){id p=providers[key];if([p respondsToSelector:@selector(deactivate)])[p deactivate];}};
 if(NSThread.isMainThread)cancel();else dispatch_async(dispatch_get_main_queue(),cancel);
}
- (NSDictionary*)diagnostics{return @{@"modules":@(_providers.count),@"operations":@([_registry[@"operations"]count]),@"automaticAdmission":@NO,@"automaticIdentityBinding":@NO};}
- (void)dealloc{[self deactivate];[_providers release];[_registry release];[_networks release];[super dealloc];}
@end
