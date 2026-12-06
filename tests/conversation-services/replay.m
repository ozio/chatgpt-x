#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "../../ios/api/conversation-services/CGXConversationServicesCore.h"
#import "../../ios/api/conversation-services/CGXConversationServiceAdmission.h"
#import "../../ios/api/conversation-catalog/CGXConversationCatalogProvider.h"
#import "../../ios/api/personalization/CGXPersonalizationProvider.h"
#import "../../ios/api/library/CGXRemoteLibraryProvider.h"
#import "../../ios/api/projects/CGXProjectConversationProvider.h"
#import "../../ios/api/account-privacy/CGXAccountPrivacyProvider.h"
#import "../../ios/api/conversation-tools/CGXConversationToolsProvider.h"
#import "../../ios/api/local-conversation/CGXLocalConversationProvider.h"
#import "../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "../../ios/api/attachments/CGXAttachmentProvider.h"
#import "../../ios/api/generation/CGXChatOperationControls.h"
#import "../../ios/api/CGXAPILocalProvider.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/api/generation/CGXNativeGenerationHost.h"
static NSUInteger checks;
#define CHECK(...) do{checks++;if(!(__VA_ARGS__)){fprintf(stderr,"All fixture line %d\n",__LINE__);exit(1);}}while(0)
@interface ATask:NSObject<CGXAPITask>{@public BOOL cancelled;}
@end
@implementation ATask
- (void)cancel{cancelled=YES;}
@end
@interface AIO:NSObject<CGXSessionRequestTransport,CGXNativeGenerationHost,CGXAPIProvider>{@public NSUInteger network,generation;}
@end
@implementation AIO
- (id<CGXAPITask>)request:(NSURLRequest*)request context:(NSDictionary*)context completion:(CGXAPIReply)completion{(void)request;(void)context;(void)completion;network++;CHECK(NO);return nil;}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)plan context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion{(void)plan;(void)context;(void)event;(void)completion;generation++;CHECK(NO);return nil;}
- (id<CGXAPITask>)execute:(NSString*)operation parameters:(NSDictionary*)parameters context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion{(void)parameters;(void)context;(void)event;if([operation isEqual:@"models.list"])completion(@{@"items":@[@{@"id":@"auto",@"title":@"Auto",@"capabilities":@[]}],@"selectedModelId":@"auto"},nil);else completion(nil,CGXAPIError(@"capability_unverified",@"none"));return[[[ATask alloc]init]autorelease];}
@end
@interface AHold:NSObject<CGXAPIProvider>{@public CGXAPIReply pending;}
@end
@implementation AHold
- (id<CGXAPITask>)execute:(NSString*)operation parameters:(NSDictionary*)parameters context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion{(void)operation;(void)parameters;(void)context;(void)event;[pending release];pending=[completion copy];return[[[ATask alloc]init]autorelease];}
- (void)dealloc{[pending release];[super dealloc];}
@end
static NSString*ID(void){CFUUIDRef v=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,v)autorelease];CFRelease(v);return s.lowercaseString;}
static NSDictionary*Load(NSString*path){return[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path]options:0 error:NULL];}
static NSDictionary*Invoke(CGXAPICore*core,NSString*op,NSDictionary*p,NSString*code){__block NSUInteger n=0;__block NSDictionary*result=nil;[core perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){n++;if(code){if(![e.userInfo[@"code"]isEqual:code])fprintf(stderr,"%s code=%s\n",op.UTF8String,[e.userInfo[@"code"]UTF8String]);CHECK([e.userInfo[@"code"]isEqual:code]);}else CHECK(!e);result=[r retain];}];CHECK(n==1);return[result autorelease];}
static id Sample(NSDictionary*s,NSString*key,NSDictionary*types){if(s[@"$ref"])return Sample(types[[s[@"$ref"]substringFromIndex:8]],key,types);if(s[@"enum"])return[s[@"enum"]objectAtIndex:0];id t=s[@"type"];if([t isKindOfClass:NSArray.class]){if([t containsObject:@"null"])return NSNull.null;t=[t objectAtIndex:0];}if([t isEqual:@"object"]){NSMutableDictionary*r=[NSMutableDictionary dictionary];for(NSString*k in s[@"required"])r[k]=Sample(s[@"properties"][k],k,types);return r;}if([t isEqual:@"array"]){NSMutableArray*r=[NSMutableArray array];for(NSUInteger i=0;i<[s[@"minItems"]unsignedIntegerValue];i++)[r addObject:Sample(s[@"items"],key,types)];return r;}if([t isEqual:@"boolean"])return@NO;if([t isEqual:@"integer"]||[t isEqual:@"number"])return s[@"minimum"]?:@0;if([key isEqual:@"projectId"])return@"g-p-fixture";if([key hasSuffix:@"Id"]||[key isEqual:@"id"])return ID();if([key isEqual:@"countryCode"])return@"US";NSUInteger min=MAX(1,[s[@"minLength"]unsignedIntegerValue]);return[@"fixture"stringByPaddingToLength:MAX(min,(NSUInteger)7)withString:@"a"startingAtIndex:0];}
static void CheckAdmission(NSString *repo, NSDictionary *extensions) {
 NSDictionary *manifest = Load([repo stringByAppendingPathComponent:@"contracts/conversation-services/admission.json"]);
 NSError *error = nil;
 NSDictionary *admission = CGXConversationServiceAdmission(manifest, extensions, &error);
 CHECK(admission && !error);
 CHECK([admission[@"operations"][@"library.attach"] isEqual:CGXConversationAdmissionUserAction]);
 CHECK([admission[@"granted"][@"remote-library"] containsObject:@"library.attach"]);
 CHECK([admission[@"operations"][@"content.copyCode"] isEqual:CGXConversationAdmissionLocal]);
 CHECK(![admission[@"streaming"] boolValue]);

 NSMutableDictionary *bad = [[manifest mutableCopy] autorelease];
 NSMutableDictionary *operations = [[manifest[@"operations"] mutableCopy] autorelease];
 NSMutableDictionary *write = [[operations[@"library.attach"] mutableCopy] autorelease];
 write[@"tier"] = CGXConversationAdmissionRead;
 operations[@"library.attach"] = write;
 bad[@"operations"] = operations;
 CHECK(!CGXConversationServiceAdmission(bad, extensions, &error) && error);
 write[@"tier"] = CGXConversationAdmissionUserAction;
 write[@"source"] = @"contracts/personalization/contracts.json";
 CHECK(!CGXConversationServiceAdmission(bad, extensions, &error));
 NSMutableDictionary *missing = [[extensions mutableCopy] autorelease];
 [missing removeObjectForKey:@"remote-library"];
 CHECK(!CGXConversationServiceAdmission(manifest, missing, &error));
}
int main(int argc,char**argv){@autoreleasepool{
 CHECK(argc==3);NSString*basePath=@(argv[1]),*root=@(argv[2]);NSString*repo=basePath.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent;NSError*error=nil;NSDictionary*base=Load(basePath);NSMutableDictionary*x=[NSMutableDictionary dictionary];for(NSString*k in CGXConversationServiceModuleIDs())x[k]=Load([repo stringByAppendingPathComponent:CGXConversationServiceContractSource(k)]);CheckAdmission(repo,x);NSDictionary*registry=CGXConversationServicesRegistry(base,x,&error);CHECK(registry&&!error);NSMutableDictionary*ops=[NSMutableDictionary dictionary];for(NSDictionary*o in registry[@"operations"])ops[o[@"id"]]=o;
 AIO*io=[[[AIO alloc]init]autorelease];NSString*docs=[root stringByAppendingPathComponent:@"Documents"],*inbox=[docs stringByAppendingPathComponent:@"Inbox"],*interaction=[root stringByAppendingPathComponent:@"Interaction"];CHECK([NSFileManager.defaultManager createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);CHECK([NSFileManager.defaultManager createDirectoryAtPath:interaction withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]);CGXFiles*vault=[[[CGXFiles alloc]initWithDirectory:[docs stringByAppendingPathComponent:@"MediaFiles-v1"]inbox:inbox error:&error]autorelease];CHECK(vault&&!error);
 CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:io]autorelease];CGXAttachmentProvider*media=[[[CGXAttachmentProvider alloc]initWithNext:local vault:vault inbox:inbox HTTP:nil picker:nil journal:[root stringByAppendingPathComponent:@"media"]capabilities:[NSSet set]error:&error]autorelease];CHECK(media&&!error);CGXNativeGenerationProvider*eight=[[[CGXNativeGenerationProvider alloc]initWithNext:media generation:io media:media capabilities:[NSSet set]]autorelease];CHECK(eight);CGXChatOperationControls*nine=[[[CGXChatOperationControls alloc]initWithNext:eight HTTP:nil recorder:nil coreJournalDirectory:[root stringByAppendingPathComponent:@"core"]controlJournalDirectory:[root stringByAppendingPathComponent:@"controls"]capabilities:[NSSet set]error:&error]autorelease];CHECK(nine&&!error);
 CGXConversationCatalogProvider*seven=[[[CGXConversationCatalogProvider alloc]initWithNext:nine HTTP:io extension:x[@"conversation-catalog"]journalDirectory:[root stringByAppendingPathComponent:@"seven"]capabilities:[NSSet set]error:&error]autorelease];CHECK(seven&&!error);CGXPersonalizationProvider*b=[[[CGXPersonalizationProvider alloc]initWithNext:seven HTTP:io extension:x[@"personalization"]journalDirectory:[root stringByAppendingPathComponent:@"b"]capabilities:[NSSet set]error:&error]autorelease];CHECK(b&&!error);CGXRemoteLibraryProvider*c=[[[CGXRemoteLibraryProvider alloc]initWithNext:b HTTP:io media:media extension:x[@"remote-library"]capabilities:[NSSet set]clock:nil error:&error]autorelease];CHECK(c&&!error);CGXConversationToolsProvider*f=[[[CGXConversationToolsProvider alloc]initWithNext:c HTTP:io generation:io extension:x[@"conversation-tools"]journalDirectory:[root stringByAppendingPathComponent:@"f"]capabilities:[NSSet set]error:&error]autorelease];CHECK(f&&!error);CGXProjectConversationProvider*d=[[[CGXProjectConversationProvider alloc]initWithNext:f HTTP:io extension:x[@"project-conversations"]journalDirectory:[root stringByAppendingPathComponent:@"d"]capabilities:[NSSet set]error:&error]autorelease];CHECK(d&&!error);CGXAccountPrivacyProvider*e=[[[CGXAccountPrivacyProvider alloc]initWithNext:d HTTP:io extension:x[@"account-privacy"]journalDirectory:[root stringByAppendingPathComponent:@"e"]capabilities:[NSSet set]error:&error]autorelease];CHECK(e&&!error);CGXLocalConversationProvider*g=[[[CGXLocalConversationProvider alloc]initWithNext:e extension:x[@"local-conversation"]directory:interaction vault:vault platform:nil streaming:nil error:&error]autorelease];CHECK(g&&!error);CGXConversationServicesCore*core=[[[CGXConversationServicesCore alloc]initWithRegistry:registry provider:g journalDirectory:[root stringByAppendingPathComponent:@"core"]error:&error]autorelease];CHECK(core&&!error);[core setContextKey:@"owner/workspace"];
 Invoke(core,@"clientPreferences.get",@{},nil);Invoke(core,@"assets.limits",@{},nil);Invoke(core,@"models.list",@{},nil);NSDictionary*draft=Invoke(core,@"messages.newDraft",@{@"draftId":ID(),@"modelId":@"web-current",@"parentMessageId":ID(),@"temporary":@NO},nil);CHECK([draft[@"attachments"]count]==0);
 for(NSString*op in @[@"library.list",@"projects.get",@"privacy.get",@"tools.study",@"personalization.get",@"archives.list"]){NSDictionary*p=Sample(ops[op][@"requestSchema"],@"",registry[@"types"]);Invoke(core,op,p,@"capability_unverified");}CHECK(io->network==0&&io->generation==0);
 // Unified Core preserves uncertainty even when its invalidation finishes
 // before the per-module provider sees child cancellation.
 AHold*hold=[[[AHold alloc]init]autorelease];CGXConversationServicesCore*cancel=[[[CGXConversationServicesCore alloc]initWithRegistry:registry provider:hold journalDirectory:[root stringByAppendingPathComponent:@"cancel"]error:&error]autorelease];CHECK(cancel&&!error);[cancel setContextKey:@"owner"];
 for(NSString*op in @[@"projects.moveConversation",@"privacy.training.setText",@"tools.study",@"images.export",@"projects.get",@"privacy.get",@"tools.dataAnalysis.result"]){NSMutableDictionary*p=[[Sample(ops[op][@"requestSchema"],@"",registry[@"types"])mutableCopy]autorelease];if([op isEqual:@"images.export"])p[@"destination"]=@"photos";__block NSUInteger n=0;BOOL mutation=[@[@"projects.moveConversation",@"privacy.training.setText",@"tools.study",@"images.export"]containsObject:op];id<CGXAPITask>t=[cancel perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){(void)r;n++;CHECK([e.userInfo[@"code"]isEqual:@"cancelled"]);CHECK([e.userInfo[@"dispatch"]isEqual:mutation?@"possible":@"none"]);}];CHECK(t);[t cancel];CHECK(n==1);if(hold->pending)hold->pending(@{},nil);CHECK(n==1);}
 [core cancelAll];[g deactivate];[e deactivate];[d deactivate];[f deactivate];[c deactivate];[b deactivate];[seven deactivate];[nine deactivate];[eight deactivate];[media deactivate];CHECK(io->network==0&&io->generation==0);CHECK([core.diagnostics[@"activeCount"]integerValue]==0);
 printf("CONVERSATION_SERVICES_REPLAY_OK checks=%lu operations=%lu\n",(unsigned long)checks,(unsigned long)[registry[@"operations"]count]);
}return 0;}
