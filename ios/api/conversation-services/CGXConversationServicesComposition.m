#import "CGXConversationServicesComposition.h"
#import "CGXConversationServiceAdmission.h"
#import "../../chat/CGXInstalledState.h"
#import "../CGXAPIWebAdapter.h"
#import "../conversation-catalog/CGXConversationCatalogPolicy.h"
#import "../conversation-catalog/CGXConversationCatalogHTTPClient.h"
#import "../conversation-catalog/CGXConversationCatalogProvider.h"
#import "../personalization/CGXPersonalizationProvider.h"
#import "../library/CGXRemoteLibraryProvider.h"
#import "../library/CGXRemoteLibraryPolicy.h"
#import "../projects/CGXProjectConversationPolicy.h"
#import "../projects/CGXProjectConversationProvider.h"
#import "../account-privacy/CGXAccountPrivacyPolicy.h"
#import "../account-privacy/CGXAccountPrivacyProvider.h"
#import "../conversation-tools/CGXConversationToolsPolicy.h"
#import "../conversation-tools/CGXConversationToolsProvider.h"
#import "../conversation-tools/CGXConversationToolsHTTPClient.h"
#import "../personalization/CGXPersonalizationPolicy.h"
#import "../library/CGXRemoteLibraryHTTPClient.h"
#import "../projects/CGXProjectConversationHTTPClient.h"
#import "../account-privacy/CGXAccountPrivacyHTTPClient.h"
#import "../dictation/CGXStreamingDictationProvider.h"
#import "../local-conversation/CGXLocalConversationProvider.h"
#import "../generation/CGXNativeGenerationHost.h"
#include <sys/stat.h>
#include <errno.h>
#include <unistd.h>

static BOOL PrivateDirectory(NSString*path){
 if(mkdir(path.fileSystemRepresentation,0700)&&errno!=EEXIST)return NO;struct stat st;
 return !lstat(path.fileSystemRepresentation,&st)&&S_ISDIR(st.st_mode)&&st.st_uid==geteuid()&&!(st.st_mode&0077);
}

// Top of the chain: keeps the streaming adapter bound to the exact Core context
// and deactivates the conversation services on logout before the session provider sees it.
// The outer personal-policy wrapper is the only production B/E policy issuer.
@interface CGXConversationServicesObserver:NSObject<CGXAPIProvider>{@public id<CGXAPIProvider>_next;CGXStreamingDictationProvider*_streaming;NSDictionary*_context;CGXConversationServicesComposition*_owner;/* weak: the composition owns the observer */NSUInteger _rebinds;}
@end
@interface CGXConversationServicesComposition(){NSDictionary*_registry,*_tiers;CGXConversationServicesObserver*_observer;CGXConversationCatalogProvider*_catalog;CGXPersonalizationProvider*_personalization;CGXRemoteLibraryProvider*_remoteLibrary;CGXProjectConversationProvider*_projectConversations;CGXAccountPrivacyProvider*_accountPrivacy;CGXConversationToolsProvider*_conversationTools;CGXLocalConversationProvider*_localConversation;CGXStreamingDictationProvider*_streamingDictation;NSUInteger _deactivations;NSString*_preferencesPath;BOOL _memoryPolicyBound,_trainingPolicyBound;}
@end
@implementation CGXConversationServicesObserver
- (id<CGXAPITask>)execute:(NSString*)op parameters:(NSDictionary*)p context:(NSDictionary*)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply{
 if(![_context isEqual:ctx]){[_context release];_context=[ctx copy];_rebinds++;[_streaming bindContext:ctx];}
 if([op isEqual:@"auth.logout"])[_owner deactivate];
 return[_next execute:op parameters:p context:ctx event:event completion:reply];
}
- (void)didValidate:(NSString*)op result:(NSDictionary*)r context:(NSDictionary*)ctx{if([_next respondsToSelector:_cmd])[_next didValidate:op result:r context:ctx];}
- (void)releaseCompletedDraft:(NSString*)d context:(NSDictionary*)ctx{if([_next respondsToSelector:_cmd])[_next releaseCompletedDraft:d context:ctx];}
- (void)dealloc{[_next release];[_streaming release];[_context release];[super dealloc];}
@end

@implementation CGXConversationServicesComposition
#if defined(CGX_CHAT_ACCEPTANCE)
- (id<CGXAPIProvider>)catalogForFixture { return _catalog; }
- (id<CGXAPIProvider>)conversationToolsForFixture { return _conversationTools; }
#endif
@synthesize registry=_registry,tiers=_tiers,preferencesPath=_preferencesPath;
- (id<CGXAPIProvider>)provider{return _observer;}
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)x admission:(NSDictionary*)manifest adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next media:(CGXAttachmentProvider*)media generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault directory:(NSString*)directory platform:(id<CGXLocalMediaPlatform>)platform capture:(id<CGXDictationPCMSource>)capture error:(NSError**)error{
 return[self initWithBase:base extensions:x admission:manifest adapter:adapter roots:roots next:next media:media generation:generation vault:vault directory:directory platform:platform capture:capture transport:nil error:error];
}
- (id)initWithBase:(NSDictionary*)base extensions:(NSDictionary*)x admission:(NSDictionary*)manifest adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots next:(id<CGXAPIProvider>)next media:(CGXAttachmentProvider*)media generation:(id<CGXNativeGenerationHost>)generation vault:(CGXFiles*)vault directory:(NSString*)directory platform:(id<CGXLocalMediaPlatform>)platform capture:(id<CGXDictationPCMSource>)capture transport:(id<CGXSessionRequestTransport>)transport error:(NSError**)error{
 if(!(self=[super init]))return nil;
 NSDictionary*admission=CGXConversationServiceAdmission(manifest,x,error);
 NSDictionary*registry=admission?CGXConversationServicesRegistry(base,x,error):nil;
 BOOL dirs=directory.isAbsolutePath&&PrivateDirectory(directory);NSString*(^dir)(NSString*)=^NSString*(NSString*n){NSString*p=[directory stringByAppendingPathComponent:n];return PrivateDirectory(p)?p:nil;};
 NSString*catalogJournal=dirs?dir(CGXConversationCatalogJournalDirectory):nil,*personalizationJournal=dirs?dir(CGXPersonalizationJournalDirectory):nil,*projectJournal=dirs?dir(CGXProjectConversationJournalDirectory):nil,*privacyJournal=dirs?dir(CGXAccountPrivacyJournalDirectory):nil,*toolsJournal=dirs?dir(CGXConversationToolsJournalDirectory):nil,*localState=dirs?dir(CGXLocalConversationStateDirectory):nil;
 if(!registry||!adapter||!roots||!next||!media||!generation||!vault||!catalogJournal||!personalizationJournal||!projectJournal||!privacyJournal||!toolsJournal||!localState){if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 NSDictionary*g=admission[@"granted"];
 _catalog=[[CGXConversationCatalogProvider alloc]initWithNext:next HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXConversationCatalogHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[CGXConversationCatalogModuleID]journalDirectory:catalogJournal capabilities:g[CGXConversationCatalogModuleID]error:error];
 _personalization=_catalog?[[CGXPersonalizationProvider alloc]initWithNext:_catalog HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXPersonalizationHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[CGXPersonalizationModuleID]journalDirectory:personalizationJournal capabilities:g[CGXPersonalizationModuleID]error:error]:nil;
 // Library resolver on the exact attachment provider used by generation.
 _remoteLibrary=_personalization?[[CGXRemoteLibraryProvider alloc]initWithNext:_personalization HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXRemoteLibraryHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])media:media extension:x[CGXRemoteLibraryModuleID]capabilities:g[CGXRemoteLibraryModuleID]clock:nil error:error]:nil;
 _conversationTools=_remoteLibrary?[[CGXConversationToolsProvider alloc]initWithNext:_remoteLibrary HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXConversationToolsHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])generation:generation extension:x[CGXConversationToolsModuleID]journalDirectory:toolsJournal capabilities:g[CGXConversationToolsModuleID]error:error]:nil;
 _projectConversations=_conversationTools?[[CGXProjectConversationProvider alloc]initWithNext:_conversationTools HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXProjectConversationHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[CGXProjectConversationsModuleID]journalDirectory:projectJournal capabilities:g[CGXProjectConversationsModuleID]error:error]:nil;
 if(_projectConversations&&![_projectConversations bindGeneration:generation]){[_projectConversations release];_projectConversations=nil;}
 _accountPrivacy=_projectConversations?[[CGXAccountPrivacyProvider alloc]initWithNext:_projectConversations HTTP:(transport?:(id<CGXSessionRequestTransport>)[[[CGXAccountPrivacyHTTPClient alloc]initWithAdapter:adapter roots:roots]autorelease])extension:x[CGXAccountPrivacyModuleID]journalDirectory:privacyJournal capabilities:g[CGXAccountPrivacyModuleID]error:error]:nil;
 // Streaming dictation: closed unless dictation.streaming is live_verified; the adapter
 // also requires bindContext: before any microphone or network use.
 _streamingDictation=_accountPrivacy?[[CGXStreamingDictationProvider alloc]initWithAdapter:adapter roots:roots capture:capture capabilities:[admission[@"streaming"]boolValue]?[NSSet setWithObject:@"dictation.streaming"]:[NSSet set]error:error]:nil;
 _localConversation=_streamingDictation?[[CGXLocalConversationProvider alloc]initWithNext:_accountPrivacy extension:x[CGXLocalConversationModuleID]directory:localState vault:vault platform:platform streaming:_streamingDictation error:error]:nil;
 if(!_localConversation){if(error&&!*error)*error=CGXAPIError(@"invalid_request",@"none");[self release];return nil;}
 _observer=[[CGXConversationServicesObserver alloc]init];_observer->_next=[_localConversation retain];_observer->_streaming=[_streamingDictation retain];_observer->_owner=self;
 _registry=[registry copy];_tiers=[admission[@"operations"]copy];_preferencesPath=[[localState stringByAppendingPathComponent:@"preferences.json"]copy];
 return self;
}
- (NSArray*)exportURLsForToken:(NSString*)token{return _observer->_context?[_localConversation takeExportURLs:token context:_observer->_context]:nil;}
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString*)assetId{return _observer->_context?[_localConversation imagePreviewReaderForAsset:assetId context:_observer->_context]:nil;}
- (BOOL)bindMemoryPolicy:(NSDictionary*)policy context:(NSDictionary*)context{BOOL ok=[_personalization bindMemoryPolicy:policy context:context];if(ok)_memoryPolicyBound=[policy[@"eligible"]isEqual:@YES];return ok;}
- (BOOL)bindPrivacyPolicy:(NSDictionary*)policy context:(NSDictionary*)context{BOOL ok=[_accountPrivacy bindPrivacyPolicy:policy context:context];if(ok)_trainingPolicyBound=[policy[@"trainingPermitted"]isEqual:@YES];return ok;}
- (BOOL)bindProjectUploadedFiles:(NSArray*)files context:(NSDictionary*)context{return[_projectConversations bindUploadedFiles:files context:context];}
- (BOOL)bindProjectIdentity:(NSDictionary*)identity context:(NSDictionary*)context{return[_projectConversations bindIdentity:identity context:context];}
- (void)deactivate{_deactivations++;_memoryPolicyBound=NO;_trainingPolicyBound=NO;[_localConversation deactivate];[_accountPrivacy deactivate];[_projectConversations deactivate];[_conversationTools deactivate];[_remoteLibrary deactivate];[_personalization deactivate];[_catalog deactivate];[_streamingDictation cancel];}
- (NSDictionary*)diagnostics{
 NSUInteger granted=0;for(NSString*t in _tiers.allValues)if(![t isEqual:CGXConversationAdmissionDenied])granted++;
 return @{@"operations":@(_tiers.count),@"granted":@(granted),@"verified":@([[_tiers allKeysForObject:CGXConversationAdmissionVerified]count]),@"denied":@([[_tiers allKeysForObject:CGXConversationAdmissionDenied]count]),@"streaming":_tiers[@"dictation.streaming"]?:@"",@"deactivations":@(_deactivations),@"contextRebinds":@(_observer?_observer->_rebinds:0),
  @"memoryPolicyBound":@(_memoryPolicyBound),@"trainingPolicyBound":@(_trainingPolicyBound),@"projectIdentityBound":[_projectConversations diagnostics][@"identityBound"]?:@NO,@"g":_localConversation.diagnostics?:@{},@"f":_conversationTools.diagnostics?:@{}};
}
- (void)dealloc{if(_observer)_observer->_owner=nil;[self deactivate];[_observer release];[_localConversation release];[_streamingDictation release];[_accountPrivacy release];[_projectConversations release];[_conversationTools release];[_remoteLibrary release];[_personalization release];[_catalog release];[_registry release];[_tiers release];[_preferencesPath release];[super dealloc];}
@end
