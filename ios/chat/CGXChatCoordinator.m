#import "CGXStartupDiagnostics.h"
#import "../screens/common/CGXChatCapabilities.h"
#import "../screens/personalization/CGXMemorySettings.h"
#import "../screens/account/CGXAppearanceMigration.h"
#import "../screens/common/CGXOperationAccess.h"
#import "../api/voice-realtime/CGXRealtimeVoiceProvider.h"
#import "voice/CGXVoiceConversationController.h"
#import "../screens/attachments/CGXInboxController.h"
#import "../screens/attachments/CGXAttachmentViews.h"
#import "CGXInstalledState.h"
#import "../api/device-integrations/CGXDeviceIntegration.h"
#import "../api/device-integrations/CGXDeviceIntegrationDevice.h"
#import "../api/content-tools/CGXContentTools.h"
#import "../api/passkeys/CGXPasskeyManagement.h"
#import "../api/native-capabilities/CGXNativeCapabilities.h"
#import "../api/workspace-context/CGXWorkspaceContextHost.h"
#import "../api/chat-interactions/CGXChatInteractionProvider.h"
#import "../api/shared-library/CGXSharedLibraryProvider.h"
#import "../api/account-governance/CGXAccountGovernanceProvider.h"
#import "../api/family-safety/CGXFamilySafetyProvider.h"
#import "codex/CGXChatCodexPairPayload.h"
#import "codex/CGXChatCodexScreens.h"
#import "../api/chat-feature-extensions/CGXChatFeatureExtensions.h"
#import "../api/transport/CGXChatFeatureHTTPClient.h"
#import "../api/conversation-capabilities/CGXConversationCapabilities.h"
#import "../api/personalization/CGXPersonalPreferencesPolicy.h"
#import "../api/device-conversation-media/CGXDeviceConversationMedia.h"
#import "../api/device-conversation-media/CGXDeviceConversationMediaDevice.h"
#import "../api/conversation-content-actions/CGXConversationContent.h"
#import "../api/account-subscription/CGXAccountSubscription.h"
#import "CGXChatPreparationFactory.h"
#import "CGXChatCoordinator.h"
#import "CGXChatNativeProvider.h"
#import "../api/CGXAPIWebAdapter.h"
#import "../api/CGXAPILocalProvider.h"
#import "../api/generation/CGXGenerationOperationCore.h"
#import "../api/generation/CGXNativeGenerationProvider.h"
#import "../api/attachments/CGXAttachmentProvider.h"
#import "../api/attachments/CGXAttachmentHTTPClient.h"
#import "../screens/attachments/CGXAttachmentPicker.h"
#import "../api/session/CGXSessionContextBinding.h"
#import "../core/CGXFiles.h"
#import "../api/generation/CGXChatOperationControls.h"
#import "../api/transport/CGXChatControlHTTPClient.h"
#import "../api/dictation/CGXLocalDictationRecorder.h"
#import "../api/conversation-services/CGXConversationServicesComposition.h"
#import "../api/media/CGXLocalMediaDevice.h"
#import "../api/account-features/CGXAccountFeatureComposition.h"
#import "../api/conversation-access/CGXConversationAccessProvider.h"
#import "../api/workspace-collections/CGXWorkspaceCollectionProvider.h"
#import "../api/workspace-collections/CGXWorkspaceCollectionClient.h"
#import "../api/account-controls/CGXAccountControlsProvider.h"
#import "../api/account-controls/CGXAccountControlsClient.h"
#import "../api/account-sessions/CGXAccountSessionsProvider.h"
#import "../api/conversation-configuration/CGXConversationConfigurationProvider.h"
#import "../api/conversation-configuration/CGXConversationConfigurationClient.h"
#import "../api/conversation-configuration/CGXConversationConfigurationPolicy.h"
#import "../screens/conversation-interactions/CGXConversationInteractions.h"
#import "../screens/images/CGXImagePreview.h"
#import "../screens/images/CGXGeneratedImageLibraryController.h"
#import "../screens/conversation-interactions/CGXConversationExtensionActions.h"
#import "../screens/account/CGXAccountFeatureNavigation.h"
#import "../auth/CGXWebStore.h"
#import "../auth/CGXWebTransport.h"
#import "../auth/CGXAuthEngine.h"
#import "../localization/CGXLocalization.h"
#import "CGXTheme.h"
#import "CGXWebFrameController.h"
#import <dispatch/dispatch.h>
#import "../api/CGXAPISchema.h"
#import "../api/attachments/CGXAttachmentPolicy.h"
#import "../api/generation/CGXNativeGenerationHost.h"
#include <unistd.h>
@interface CGXChatCoordinator()<CGXWebFrameControllerDelegate,CGXAccountFeatureHost>
@end
@interface CGXChatCoordinator(Interaction)
- (id<CGXAPITask>)presentProvider:(NSString*)provider generation:(NSUInteger)generation completion:(void(^)(NSString*))completion;
- (void)closeLogin:(NSString*)state;
- (void)requestSync;
- (void)observeReceipt;
- (void)receiptTick:(NSTimer*)timer;
- (void)invalidateProviders;
- (id<CGXAPIProvider>)workspaceObserverWithNext:(id<CGXAPIProvider>)next vault:(CGXFiles*)vault;
@end
@interface CGXChatAuthHost:NSObject<CGXAPIInteractionHost>{@public CGXChatCoordinator*owner;}
@end
@implementation CGXChatAuthHost
- (id<CGXAPITask>)presentProvider:(NSString*)provider session:(CGXWebSession*)s generation:(NSUInteger)gen completion:(void(^)(NSString*))completion{(void)s;return[owner presentProvider:provider generation:gen completion:completion];}
@end
@interface CGXChatLoginTask:NSObject<CGXAPITask>{@public CGXChatCoordinator*owner;}
@end
@implementation CGXChatLoginTask
- (void)cancel{[owner closeLogin:@"cancelled"];}
@end
// The one-shot location adapter retains no precise-location cache.
// This real empty-cache adapter has no back-reference to the coordinator/Core,
// avoiding a provider → cache → host retain cycle under MRC.
@interface CGXEmptyLocationCache:NSObject<CGXAccountControlsLocationCache>{NSDictionary*_context;}
- (id)initWithContext:(NSDictionary*)context;
@end
@implementation CGXEmptyLocationCache
- (id)initWithContext:(NSDictionary*)context{if((self=[super init]))_context=[CGXAPIJSONSnapshot(context,4096)retain];return self;}
- (BOOL)clearPreciseLocationForContext:(NSDictionary*)ctx error:(NSError**)error{BOOL current=NSThread.isMainThread&&[_context isEqual:ctx];if(!current&&error)*error=CGXAPIError(@"stale_context",@"none");return current;}
- (void)dealloc{[_context release];[super dealloc];}
@end
@implementation CGXChatCoordinator
#if defined(CGX_CHAT_ACCEPTANCE)
- (CGXConversationServicesComposition *)conversationServicesForFixture {
 return _conversationServices;
}
#endif
@synthesize root=_root;
static CGXAssetDataReader PreviewReaderWithFallback(CGXAssetDataReader first, CGXAssetDataReader fallback) {
 if(!first||!fallback)return first?:fallback;
 return [[^{return first()?:fallback();} copy] autorelease];
}
- (id)initWithWindow:(UIWindow*)window withoutFiles:(BOOL)withoutFiles error:(NSError**)error{
 if(!(self=[super init]))return nil;_active=YES;
 NSString*roots=[NSBundle.mainBundle pathForResource:@"roots"ofType:@"pem"];NSString*registryPath=[NSBundle.mainBundle pathForResource:@"contracts"ofType:@"json"];NSData*data=registryPath?[NSData dataWithContentsOfFile:registryPath]:nil;NSDictionary*registry=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
 if(!roots.length||![registry isKindOfClass:NSDictionary.class]){
  if(error)*error=CGXStartupError(@"app_resources");
  [self release];return nil;
 }
 // Open the optional vault before allocating session, journal or UI services.
 // Never read or repair a suspect vault through the fallback provider.
 NSString *documents=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES)[0];
 NSString *inbox=[documents stringByAppendingPathComponent:@"Inbox"];
 NSError *storageError=nil;
 CGXFiles *vault=withoutFiles?nil:[CGXFiles chatVaultInDocuments:documents error:&storageError];
 NSMutableArray *warnings=[NSMutableArray array];
 if(!withoutFiles&&!vault){
  NSError *failure=CGXStartupStorageError(storageError);
  if(!CGXStartupCanSkipStorage(failure)){
   if(error)*error=failure;
   [self release];return nil;
  }
  [warnings addObject:[NSString stringWithFormat:CGXL(@"Attachments and some tools are unavailable. [AP05/%@]"),failure.userInfo[@"storage"]]];
  withoutFiles=YES;
 }
 NSTimeInterval(^clock)(void)=^{return[[NSDate date]timeIntervalSince1970];};CGXWebKeychain*store=[[[CGXWebKeychain alloc]initWithBundle:NSBundle.mainBundle.bundleIdentifier]autorelease];CGXWebTransport*transport=[[[CGXWebTransport alloc]initWithRoots:roots clock:clock]autorelease];CGXWebSystemJar*jar=[[[CGXWebSystemJar alloc]init]autorelease];_session=[[CGXWebSession alloc]initWithStore:store provider:transport jar:jar clock:clock];
 _reads=[[CGXAPIWebAdapter alloc]initWithSession:_session roots:roots workspace:nil permittedReads:[NSSet setWithArray:@[@"history.list",@"history.get",@"history.search",@"models.list"]]];
 if(!_session||!_reads){
  if(error)*error=CGXStartupError(@"session_setup");
  [self release];return nil;
 }
 // Keep the genuine minimal Sentinel document in a laid-out hierarchy.
 // The opaque native navigation controller covers it completely.
 _webHost=[[UIView alloc]initWithFrame:CGRectMake(0,0,320,480)];_webHost.userInteractionEnabled=NO;[window insertSubview:_webHost atIndex:0];
 _web=[[CGXChatNativeProvider alloc]initWithAdapter:_reads preparation:CGXChatCreatePreparation(_webHost,roots) roots:roots recoveryDirectory:[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0]stringByAppendingPathComponent:CGXChatRecoveryDirectory]];
 if(!_web){if(error)*error=CGXStartupError(@"chat_transport");[self release];return nil;}
 [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(transportChanged:)name:@"CGXChatTransportChanged"object:_web];
 [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(transportChanged:)name:@"CGXChatUIChanged"object:nil];
 CGXChatAuthHost*host=[[[CGXChatAuthHost alloc]init]autorelease];host->owner=self;_authHost=[host retain];_auth=[[CGXAPISessionProvider alloc]initWithSession:_session host:host next:_web];_auth.observer=self;CGXAPILocalProvider*local=[[[CGXAPILocalProvider alloc]initWithNext:_auth]autorelease];NSString*library=NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSUserDomainMask,YES)[0];NSString*journal=[library stringByAppendingPathComponent:CGXChatOperationsDirectory];
 CGXChatControlHTTPClient*network=[[[CGXChatControlHTTPClient alloc]initWithAdapter:_reads roots:roots]autorelease];CGXLocalDictationRecorder*recorder=[[[CGXLocalDictationRecorder alloc]initWithDirectory:[library stringByAppendingPathComponent:CGXDictationDirectory]error:NULL]autorelease];
 if(!_auth||!network||!local){
  if(error)*error=CGXStartupError(!_auth?@"session_setup":@"chat_transport");
  [self release];return nil;
 }
 // Do not clear a pending recording when its storage is inaccessible.
 if(!recorder)[warnings addObject:CGXL(@"Voice recording is unavailable. [AP04]")];
 else {
  NSString*pending=recorder.snapshot[@"recordingId"];if(CGXIsUUIDString(pending))[NSUserDefaults.standardUserDefaults setObject:pending forKey:CGXActiveRecordingPreferenceKey];else[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey];
 }
 // Preserve the installed session, native recovery and operation-control journals. Only the
 // provider layers grow: no second delegate/coordinator and no journal replay.
 CGXAttachmentPicker *picker=nil;
 if(!withoutFiles){
  picker=[[[CGXAttachmentPicker alloc]initWithPresenter:nil inbox:inbox screenClass:CGXInboxController.class]autorelease];
  CGXAttachmentHTTPClient *files=[[[CGXAttachmentHTTPClient alloc]initWithAdapter:_reads roots:roots storageHosts:[NSSet set]]autorelease];
  if(picker&&files)_attachments=[[CGXAttachmentProvider alloc]initWithNext:local vault:vault inbox:inbox HTTP:files picker:picker journal:[library stringByAppendingPathComponent:CGXMediaJournalDirectory]capabilities:[NSSet setWithArray:@[@"upload",@"download"]]error:NULL];
  if(!_attachments){
   [warnings addObject:CGXL(@"Attachments and some tools are unavailable. [AP06]")];
   picker=nil;
   withoutFiles=YES;
  }
 }
 _generationProvider=[[CGXNativeGenerationProvider alloc]initWithNext:(_attachments?: (id<CGXAPIProvider>)local) generation:(id<CGXNativeGenerationHost>)_web media:_attachments capabilities:CGXChatGenerationCapabilities(_attachments!=nil)];
 _operationControls=[[CGXChatOperationControls alloc]initWithNext:_generationProvider HTTP:network recorder:recorder coreJournalDirectory:journal controlJournalDirectory:[library stringByAppendingPathComponent:CGXMessageControlsDirectory]capabilities:(recorder?[NSSet setWithArray:@[@"stop",@"transcribe"]]:[NSSet setWithObject:@"stop"])error:error];
 if(!_generationProvider||!_operationControls){
  if(error)*error=CGXStartupError(@"message_controls");
  [self release];return nil;
 }
 // Conversation services build on operation controls, generation and attachments, sharing the Core journal
 // directory. Capabilities follow the bundled admission tiers (default-denied); a missing
 // or invalid manifest leaves the generation Core available.
 if(!withoutFiles)_conversationServices=[self newConversationServicesWithBase:CGXAttachmentRegistry(registry)roots:roots media:_attachments vault:vault library:library];
 _accountFeatures=_conversationServices?[self newAccountFeaturesForLibrary:library vault:vault inbox:inbox roots:roots]:nil;
 // Account features extend conversation services with their bundled admission rules.
 if(_accountFeatures){
  NSDictionary*(^extension)(NSString*)=^NSDictionary*(NSString*name){NSString*p=[NSBundle.mainBundle pathForResource:name ofType:@"json"];NSData*d=p?[NSData dataWithContentsOfFile:p]:nil;return d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;};
  NSError*extendedFeatureError=nil;NSMutableDictionary*extendedFeatureContracts=[NSMutableDictionary dictionary];for(NSString*k in @[@"chat-interactions",@"shared-library",@"study-tools",@"account-governance",@"family-safety"]){NSDictionary*x=extension([@"contracts-"stringByAppendingString:k]);if(x)extendedFeatureContracts[k]=x;}
  _workspaceContext=[[CGXWorkspaceContextHost alloc]initWithAdapter:_reads session:_session directory:[library stringByAppendingPathComponent:CGXWorkspaceHostDirectory]error:&extendedFeatureError];
  if(_workspaceContext)_workspaceAwareAdapter=[[CGXWorkspaceAwareWebAdapter alloc]initWithBase:_reads session:_session roots:roots];
  CGXWorkspaceGovernanceClient*workspace=_workspaceContext?[[[CGXWorkspaceGovernanceClient alloc]initWithAdapter:_reads roots:roots host:_workspaceContext]autorelease]:nil;
  _workspaceGovernance=[workspace retain];
  if(_workspaceAwareAdapter&&extendedFeatureContracts.count==5)_extendedFeatures=[[CGXExtendedFeatureComposition alloc]initWithBase:_accountFeatures.registry extensions:extendedFeatureContracts adapter:_workspaceAwareAdapter roots:roots next:_accountFeatures.provider directory:[library stringByAppendingPathComponent:CGXGroupAndFamilyDirectory]capabilities:CGXExtendedFeatureCapabilities(extendedFeatureContracts)transport:nil contentHosts:[NSSet set]workspaceTransport:workspace error:&extendedFeatureError];
  if(_extendedFeatures)_extendedFeatureTiers=[CGXExtendedFeatureTiers(extendedFeatureContracts)copy];
  NSDictionary*extendedFeatureBase=_extendedFeatures?_extendedFeatures.registry:_accountFeatures.registry;
  NSError*featureError=nil;NSDictionary*featureRegistry=CGXChatFeatureRegistry(extendedFeatureBase,extension(@"contracts-chat-interactions"),extension(@"contracts-skill-autocomplete"),&featureError);
  if(featureRegistry){CGXChatFeatureHTTPClient*n=[[[CGXChatFeatureHTTPClient alloc]initWithAdapter:_reads roots:roots]autorelease];id<CGXLocalMediaPlatform>d=_playbackDevice;_chatFeatureExtensions=[[CGXChatFeatureProvider alloc]initWithNext:(_extendedFeatures?_extendedFeatures.provider:_accountFeatures.provider) HTTP:n registry:featureRegistry vault:vault inboxDirectory:inbox journalDirectory:[library stringByAppendingPathComponent:CGXChatFeatureJournalDirectory] platform:d];
   if(_chatFeatureExtensions){
    NSError*capabilityError=nil;NSDictionary*capabilityRegistry=CGXConversationCapabilitiesRegistry(featureRegistry,&capabilityError);
    if(capabilityRegistry){
     CGXConversationContentNetwork*contentNetwork=[[[CGXConversationContentNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];
     _conversationContent=[[CGXConversationContentProvider alloc]initWithNext:_chatFeatureExtensions HTTP:contentNetwork registry:capabilityRegistry media:_attachments generation:(id<CGXNativeGenerationHost>)_web vault:vault inboxDirectory:inbox journalDirectory:[library stringByAppendingPathComponent:CGXConversationContentJournalDirectory]error:&capabilityError];
     CGXAccountSubscriptionNetwork*accountNetwork=[[[CGXAccountSubscriptionNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];
     if(_conversationContent)_accountSubscription=[[CGXAccountSubscriptionProvider alloc]initWithNext:_conversationContent HTTP:accountNetwork registry:capabilityRegistry];
     CGXDeviceConversationMediaDevice*localDevice=[[[CGXDeviceConversationMediaDevice alloc]init]autorelease];
     if(_accountSubscription)_deviceConversationMedia=[[CGXDeviceConversationMediaProvider alloc]initWithNext:_accountSubscription registry:capabilityRegistry vault:vault inboxDirectory:inbox recorder:recorder playback:d platform:localDevice];
     [_deviceConversationMedia setMedia:_attachments];
     CGXConversationServicesComposition*policyComposition=_conversationServices;
     CGXAccountSubscriptionNetwork*policyNetwork=[[[CGXAccountSubscriptionNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];
     if(_deviceConversationMedia)_personalPreferencesPolicy=[[CGXPersonalPreferencesPolicy alloc]initWithNext:_deviceConversationMedia HTTP:policyNetwork registry:capabilityRegistry memoryBinder:^BOOL(NSDictionary*policy,NSDictionary*ctx){return[policyComposition bindMemoryPolicy:policy context:ctx];}privacyBinder:^BOOL(NSDictionary*policy,NSDictionary*ctx){return[policyComposition bindPrivacyPolicy:policy context:ctx];}];
     CGXConversationCapabilityObserver*observer=_personalPreferencesPolicy?[[[CGXConversationCapabilityObserver alloc]initWithNext:_personalPreferencesPolicy local:_deviceConversationMedia media:_attachments vault:vault]autorelease]:nil;
     CGXConversationServicesComposition*projectComposition=_conversationServices;[observer setProjectUploadBinder:^BOOL(NSArray*files,NSDictionary*ctx){return[projectComposition bindProjectUploadedFiles:files context:ctx];}];
     id<CGXAPIProvider>enhancedConversationProvider=observer;
     if(observer&&_extendedFeatures){CGXAccountSubscriptionNetwork*familyNetwork=[[[CGXAccountSubscriptionNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];_familyAccessPolicy=[[CGXFamilyAccessPolicy alloc]initWithNext:observer HTTP:familyNetwork registry:capabilityRegistry family:(CGXFamilySafetyProvider*)[_extendedFeatures providerForModule:@"family-safety"]];
      NSDictionary*nativeCapabilityRegistry=CGXNativeCapabilityRegistry(capabilityRegistry,&capabilityError);
      if(nativeCapabilityRegistry&&_familyAccessPolicy){CGXContentToolsNetwork*contentHTTP=[[[CGXContentToolsNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];_contentTools=[[CGXContentToolsProvider alloc]initWithNext:_familyAccessPolicy HTTP:contentHTTP registry:nativeCapabilityRegistry vault:vault media:_attachments inboxDirectory:inbox playback:d journalDirectory:[library stringByAppendingPathComponent:CGXContentActionsDirectory]error:&capabilityError];
       CGXPasskeyManagementNetwork*systemHTTP=[[[CGXPasskeyManagementNetwork alloc]initWithAdapter:_reads roots:roots]autorelease];if(_contentTools)_passkeyManagement=[[CGXPasskeyManagementProvider alloc]initWithNext:_contentTools HTTP:systemHTTP registry:nativeCapabilityRegistry journalDirectory:[library stringByAppendingPathComponent:CGXSystemPreferencesDirectory]error:&capabilityError];
       _integrationDevice=[[CGXDeviceIntegrationDevice alloc]init];if(_passkeyManagement)_deviceIntegrations=[[CGXDeviceIntegrationProvider alloc]initWithNext:_passkeyManagement registry:nativeCapabilityRegistry vault:vault media:_attachments inboxDirectory:inbox platform:_integrationDevice recorder:recorder playback:d journalDirectory:[library stringByAppendingPathComponent:CGXLocalInteractionsDirectory]error:&capabilityError];
       if(_deviceIntegrations)capabilityRegistry=nativeCapabilityRegistry;}
      enhancedConversationProvider=_deviceIntegrations?[self workspaceObserverWithNext:_deviceIntegrations vault:vault]:nil;}
     if(enhancedConversationProvider){_realtimeVoice=[[CGXRealtimeVoiceProvider alloc]initWithNext:enhancedConversationProvider adapter:_reads roots:roots];_core=[[(_extendedFeatures?CGXNativeCapabilityCore.class:CGXConversationCapabilitiesCore.class)alloc]initWithRegistry:CGXRealtimeVoiceRegistry(capabilityRegistry) provider:_realtimeVoice journalDirectory:journal error:&capabilityError];_realtimeVoice.core=_core;}
    }
    if(!_core){[_integrationDevice setPresenter:nil];[_deviceIntegrations release];_deviceIntegrations=nil;[_contentTools release];_contentTools=nil;[_passkeyManagement release];_passkeyManagement=nil;[_integrationDevice release];_integrationDevice=nil;[_familyAccessPolicy release];_familyAccessPolicy=nil;[_personalPreferencesPolicy release];_personalPreferencesPolicy=nil;[_deviceConversationMedia release];_deviceConversationMedia=nil;[_accountSubscription release];_accountSubscription=nil;[_conversationContent release];_conversationContent=nil;
     _core=[[(_extendedFeatures?CGXNativeCapabilityCore.class:CGXChatFeatureCore.class)alloc]initWithRegistry:featureRegistry provider:(_extendedFeatures?[self workspaceObserverWithNext:_chatFeatureExtensions vault:vault]:(id<CGXAPIProvider>)_chatFeatureExtensions) journalDirectory:journal error:error];}
   }}
  if(!_core&&_extendedFeatures)_core=[[CGXNativeCapabilityCore alloc]initWithRegistry:_extendedFeatures.registry provider:[self workspaceObserverWithNext:_extendedFeatures.provider vault:vault] journalDirectory:journal error:error];
 if(!_core)_core=[[CGXAccountFeatureCore alloc]initWithRegistry:_accountFeatures.registry provider:_accountFeatures.provider journalDirectory:journal error:error];
 }
 if(!_core&&_conversationServices)_core=[[CGXConversationServicesCore alloc]initWithRegistry:_conversationServices.registry provider:_conversationServices.provider journalDirectory:journal error:error];
 if(!_core)_core=[[CGXGenerationOperationCore alloc]initWithRegistry:CGXAttachmentRegistry(registry)provider:_operationControls journalDirectory:journal error:error];
 // One tier table for the conversation and account screens; account feature tiers only when its Core is the one in use.
 {NSMutableDictionary*tiers=[NSMutableDictionary dictionaryWithDictionary:_conversationServices?_conversationServices.tiers:@{}];if(_accountFeatures&&[_core isKindOfClass:CGXAccountFeatureCore.class])[tiers addEntriesFromDictionary:_accountFeatureTiers];if(_extendedFeatures)[tiers addEntriesFromDictionary:_extendedFeatureTiers];if(_deviceIntegrations)[tiers addEntriesFromDictionary:CGXNativeCapabilityTiers()];if(_chatFeatureExtensions&&[_core isKindOfClass:CGXChatFeatureCore.class])[tiers addEntriesFromDictionary:CGXChatFeatureTiers()];if(_deviceConversationMedia&&[_core isKindOfClass:CGXConversationCapabilitiesCore.class])[tiers addEntriesFromDictionary:CGXConversationCapabilitiesTiers()];CGXSetOperationTiers(_conversationServices?tiers:nil);}CGXSetMemorySettingsPolicies([NSSet set]); // API-only per-action personal policy is private; no cached UI eligibility.
 // Trusted host only: the one-use share token of images.export becomes validated vault URLs for the system sheet.
 CGXConversationServicesComposition*composition=_conversationServices;CGXSetImageExportResolver(composition?^NSArray*(NSString*token){return[composition exportURLsForToken:token];}:nil);
 // Trusted host only: an asset of the exact current binding → bounded PNG/JPEG bytes for the in-app preview (never through Core JSON).
 CGXAttachmentProvider*previewMedia=_attachments;__block CGXAPICore*previewCore=_core;CGXAPIWebAdapter*previewReads=_reads;
 CGXAssetDataReader (^priorReader)(NSString*)=composition?^CGXAssetDataReader(NSString*assetId){
  CGXAssetDataReader bound=[composition imagePreviewReaderForAsset:assetId];
  NSString*key=previewReads.contextKey;
  CGXAssetDataReader media=key?[previewMedia imagePreviewReaderForAsset:assetId context:@{@"key":key,@"generation":previewCore.diagnostics[@"generation"]}]:nil;
  return PreviewReaderWithFallback(bound,media);
 }:nil;
 {CGXAttachmentProvider*files=_attachments;CGXAPIWebAdapter*fileReads=_reads;__block CGXAPICore*fileCore=_core;CGXAttachmentSetFileResolver(files?^NSData*(NSString*assetId){NSString*key=fileReads.contextKey;CGXAssetDataReader read=key?[files fileReaderForAsset:assetId context:@{@"key":key,@"generation":fileCore.diagnostics[@"generation"]}]:nil;return read?read():nil;}:nil);}
 NSData*(^priorPreview)(NSString*)=priorReader?^NSData*(NSString*assetId){CGXAssetDataReader read=priorReader(assetId);return read?read():nil;}:nil;
 [_chatFeatureExtensions setImagePreviewResolver:priorPreview];[_conversationContent setImagePreviewResolver:priorPreview];CGXChatFeatureProvider*featurePreview=_chatFeatureExtensions;
 CGXImagePreviewSetResolver(priorReader?^CGXAssetDataReader(NSString*assetId){
  return PreviewReaderWithFallback([featurePreview imagePreviewReaderForAsset:assetId],priorReader(assetId));
 }:nil);
 if([_core isKindOfClass:CGXNativeCapabilityCore.class]){CGXWorkspaceContextHost*liveHost=_workspaceContext;[(CGXNativeCapabilityCore*)_core setLiveContextSource:^NSDictionary*{return liveHost.liveContext;}];}
 if(!_core){if(error)*error=CGXStartupError(@"chat_core");[self release];return nil;}
 __block CGXChatCoordinator*owner=self;_sessionBinding=[[CGXSessionContextBinding alloc]initWithCore:_core adapter:_reads session:_session invalidate:^{[owner invalidateProviders];}changed:nil];
 if(!_sessionBinding){if(error)*error=CGXStartupError(@"session_binding");[self release];return nil;}
 [_web setReadContextSource:^NSDictionary*{NSString*k=owner->_reads.contextKey;return k?@{@"key":k,@"generation":owner->_core.diagnostics[@"generation"]}:nil;}];
 CGXSetAccountFeatureHost(_accountFeatures&&[_core isKindOfClass:CGXAccountFeatureCore.class]?self:nil);
 [self bindAccountFeatures];
 // On the first launch with saved appearance preferences, an explicit value seeds the
 // preference store once; the startup look itself is unchanged (CGXChatApplySavedLook).
 if(_conversationServices)CGXMigrateChatAppearance(_core,_conversationServices.preferencesPath,[[NSUserDefaults.standardUserDefaults persistentDomainForName:NSBundle.mainBundle.bundleIdentifier]objectForKey:CGXChatAppearancePreferenceKey]); // after the binding set the Core context
 NSString*codexPath=[NSBundle.mainBundle pathForResource:@"codex-contracts"ofType:@"json"];NSDictionary*codexContracts=codexPath?[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:codexPath]options:0 error:NULL]:nil;_codex=[[CGXChatCodexRuntime alloc]initWithAdapter:_reads contracts:codexContracts directory:[library stringByAppendingPathComponent:CGXCodexStateDirectory]];[_codex updateIdentity];
 CGXChatSetLocalServices(_core,_attachments!=nil,recorder!=nil);
 _root=[[CGXChatRootController alloc]initWithCore:_core host:self];
 if(warnings.count)_root.startupWarning=[warnings componentsJoinedByString:@"\n"];
 if(!_root){if(error)*error=CGXStartupError(@"chat_window");[self release];return nil;}
 [picker setPresenter:_root];[_conversationContent setMailPresenter:_root];[_integrationDevice setPresenter:_root];return self;
}
- (id<CGXAPIProvider>)workspaceObserverWithNext:(id<CGXAPIProvider>)next vault:(CGXFiles*)vault{
 [_workspaceLifecycle setWorkspaceChanged:nil];[_workspaceLifecycle setWorkspaceAllowed:nil];[_workspaceLifecycle release];_workspaceLifecycle=nil;
 if(!next||!_workspaceContext)return nil;
 _workspaceLifecycle=[[CGXWorkspaceLifecycleObserver alloc]initWithNext:next adapter:_reads host:_workspaceContext];
 __block CGXChatCoordinator*owner=self;[_workspaceLifecycle setWorkspaceChanged:^{[owner requestSync];}];[_workspaceGovernance setContextChanged:^{[owner requestSync];}];
 BOOL(^allowed)(void)=^BOOL{if(!owner->_root||!owner->_active)return NO;NSDictionary*u=owner->_root.diagnostics[@"conversation"];return[u isKindOfClass:NSDictionary.class]&&u[@"draftLength"]&&![u[@"draftLength"]unsignedIntegerValue]&&![u[@"attachments"]unsignedIntegerValue]&&![u[@"sending"]boolValue]&&![u[@"uncertain"]boolValue]&&![u[@"draftAttachments"][@"items"]unsignedIntegerValue]&&[owner->_core.diagnostics[@"activeCount"]unsignedIntegerValue]<=1;};
 [_workspaceLifecycle setWorkspaceAllowed:allowed];[_workspaceGovernance setWorkspaceAllowed:allowed];
 CGXDeviceIntegrationProvider*local=_deviceIntegrations;[_workspaceLifecycle setAudioWillStart:^{[local stopVideo];}];
 [_workspaceLifecycle setAssetDidValidate:^(NSString*op,NSDictionary*r,NSDictionary*ctx){NSString*identifier=[@[@"assets.acquire",@"assets.upload",@"assets.download"]containsObject:op]&&[r[@"assetId"]isKindOfClass:NSString.class]?r[@"assetId"]:[op isEqual:@"media.audioRecording.attach"]&&[r[@"asset"]isKindOfClass:NSDictionary.class]?r[@"asset"][@"id"]:nil;if(identifier){NSDictionary*asset=[vault assetForID:identifier error:NULL];if(asset){[local bindAssets:@[asset]context:ctx];}}}];
 return _workspaceLifecycle;
}
- (CGXConversationServicesComposition*)newConversationServicesWithBase:(NSDictionary*)base roots:(NSString*)roots media:(CGXAttachmentProvider*)media vault:(CGXFiles*)vault library:(NSString*)library{
 NSDictionary*(^load)(NSString*)=^NSDictionary*(NSString*name){NSString*path=[NSBundle.mainBundle pathForResource:name ofType:@"json"];NSData*d=path?[NSData dataWithContentsOfFile:path]:nil;id v=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;return[v isKindOfClass:NSDictionary.class]?v:nil;};
 NSMutableDictionary*x=[NSMutableDictionary dictionary];for(NSString*k in CGXConversationServiceModuleIDs()){NSDictionary*e=load(CGXConversationServiceContractName(k));if(!e){[_conversationServicesIssue release];_conversationServicesIssue=@"extension_missing";return nil;}x[k]=e;}
 NSDictionary*admission=load(@"conversation-services-admission");if(!admission||!base){[_conversationServicesIssue release];_conversationServicesIssue=@"admission_missing";return nil;}
 NSError*e=nil;CGXLocalMediaDevice*device=[[[CGXLocalMediaDevice alloc]init]autorelease];[_playbackDevice release];_playbackDevice=[device retain];
 CGXConversationServicesComposition*c=[[CGXConversationServicesComposition alloc]initWithBase:base extensions:x admission:admission adapter:_reads roots:roots next:_operationControls media:media generation:(id<CGXNativeGenerationHost>)_web vault:vault directory:[library stringByAppendingPathComponent:CGXConversationFeaturesDirectory]platform:device capture:nil error:&e];
 if(!c){[_conversationServicesIssue release];_conversationServicesIssue=[(e.userInfo[@"code"]?:@"composition_failed")copy];}return c;
}
- (NSDictionary*)accountFeatureContext{NSString*key=_reads.contextKey;if(!key.length)key=@"anonymous";id g=_core.diagnostics[@"generation"];return@{@"key":key,@"generation":[g isKindOfClass:NSNumber.class]?g:@1};}
- (void)bindAccountFeatures{
 if(!_accountFeatures)return;NSDictionary*ident=[_session serviceAccount];if(!ident)return;NSDictionary*ctx=[self accountFeatureContext];[_attachments bindContext:ctx];
 CGXConversationAccessProvider*a=(id)[_accountFeatures providerForModule:@"conversation-access"];CGXAccountSessionsProvider*e=(id)[_accountFeatures providerForModule:@"account-sessions"];
 CGXWorkspaceCollectionProvider*c=(id)[_accountFeatures providerForModule:@"workspace-collections"];CGXAccountControlsProvider*d=(id)[_accountFeatures providerForModule:@"account-controls"];
 [a bindIdentity:ident context:ctx];[e bindIdentity:ident context:ctx];
 [_chatFeatureExtensions bindIdentity:ident context:ctx];[_deviceConversationMedia bindIdentity:ident context:ctx];[_conversationContent bindIdentity:ident context:ctx];[_accountSubscription bindIdentity:ident context:ctx];[_personalPreferencesPolicy bindIdentity:ident context:ctx];[_familyAccessPolicy bindIdentity:ident context:ctx];[_deviceIntegrations bindIdentity:ident context:ctx];[_contentTools bindIdentity:ident context:ctx];[_passkeyManagement bindIdentity:ident context:ctx];
 [(CGXChatInteractionProvider*)[_extendedFeatures providerForModule:@"chat-interactions"]bindIdentity:ident context:ctx];[(CGXAccountGovernanceProvider*)[_extendedFeatures providerForModule:@"account-governance"]bindIdentity:ident context:ctx];
 [(CGXSharedLibraryProvider*)[_extendedFeatures providerForModule:@"shared-library"]bindIdentity:@{@"userId":ident[@"userId"],@"accountId":ident[@"accountId"],@"workspaceId":NSNull.null}context:ctx];
 NSDictionary*ws=@{@"userId":ident[@"userId"],@"workspaceId":NSNull.null};
 [_conversationServices bindProjectIdentity:ws context:ctx];[c bindIdentity:ws context:ctx];[d bindIdentity:ws context:ctx];
}
- (CGXAccountFeatureComposition*)newAccountFeaturesForLibrary:(NSString*)library vault:(CGXFiles*)vault inbox:(NSString*)inbox roots:(NSString*)roots{
 NSDictionary*(^load)(NSString*)=^NSDictionary*(NSString*name){NSString*path=[NSBundle.mainBundle pathForResource:name ofType:@"json"];NSData*d=path?[NSData dataWithContentsOfFile:path]:nil;id v=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL]:nil;return[v isKindOfClass:NSDictionary.class]?v:nil;};
 NSMutableDictionary*x=[NSMutableDictionary dictionary];for(NSString*k in CGXAccountFeatureModuleIDs()){NSDictionary*e=load([@"contracts-"stringByAppendingString:k]);if(!e){[_accountFeatureIssue release];_accountFeatureIssue=@"extension_missing";return nil;}x[k]=e;}
 // Exact coverage and tier validation; user_action is source-backed explicit UI
 // intent, never a fabricated live_verified observation.
 NSError*admissionError=nil;NSDictionary*admitted=CGXAccountFeatureAdmission(load(@"account-features-admission"),x,&admissionError);
 if(!admitted){[_accountFeatureIssue release];_accountFeatureIssue=@"admission_invalid";return nil;}
 NSDictionary*caps=admitted[@"granted"];[_accountFeatureTiers release];_accountFeatureTiers=[admitted[@"tiers"]copy];
 NSError*e=nil;CGXLocalMediaDevice*device=[[[CGXLocalMediaDevice alloc]init]autorelease];
 CGXAccountFeatureComposition*c=[[CGXAccountFeatureComposition alloc]initWithBase:_conversationServices.registry extensions:x adapter:_reads roots:roots next:_conversationServices.provider generation:(id<CGXNativeGenerationHost>)_web vault:vault inboxDirectory:inbox platform:device directory:[library stringByAppendingPathComponent:CGXAccountFeaturesDirectory]capabilities:caps transport:nil error:&e];
 if(!c){[_accountFeatureIssue release];_accountFeatureIssue=[(e.userInfo[@"code"]?:@"composition_failed")copy];}return c;
}
// Trusted host for locked chats: PIN secrets go straight to the unlock provider, bypassing Core.
- (BOOL)chatBindLockedSecrets:(NSDictionary*)secrets operationId:(NSString*)operationId error:(NSError**)error{
 CGXConversationAccessProvider*a=(id)[_accountFeatures providerForModule:@"conversation-access"];if(!a){if(error)*error=CGXAPIError(@"capability_unverified",@"none");return NO;}
 return[a bindPINSecrets:secrets operationId:operationId context:[self accountFeatureContext]error:error];
}
- (void)chatClearLockedAccess{[(CGXConversationAccessProvider*)[_accountFeatures providerForModule:@"conversation-access"]clearLockedAccess];}
- (BOOL)chatPolicyBound:(NSString*)policy {
 if(!NSThread.isMainThread||!_session.authenticated||!_accountFeatures)return NO;
 if([policy isEqual:@"autoContext"])return[(CGXWorkspaceCollectionProvider*)[_accountFeatures providerForModule:@"workspace-collections"]hasAutoContextPolicyForContext:[self accountFeatureContext]];
 NSDictionary*operations=@{@"webSearch":@"preferences.setAutoWebSearch",@"imageCreation":@"preferences.setImageCreation",@"location":@"privacy.locationControls.update",@"automaticMemoryManagement":@"memories.management.update"};NSString*op=operations[policy];
 if(!op||[[(CGXAccountControlsProvider*)[_accountFeatures providerForModule:@"account-controls"]diagnostics][@"activeCount"]unsignedIntegerValue])return NO;
 return[self chatPrepareOperation:op error:NULL];
}
- (BOOL)chatBindAccountAuthorizationForOperation:(NSString*)identifier command:(NSString*)command error:(NSError**)error {
 BOOL valid=NSThread.isMainThread&&CGXConversationConfigurationUUID(identifier)&&[@[@"privacy.exportData",@"privacy.deleteAccount"]containsObject:command];
 // The native generator only prepares send purpose. Account export/deactivate
 // require their own real purpose-bound Sentinel authorization; never reuse send
 // material or claim a recent password check from an ordinary bearer restore.
 if(error)*error=CGXAPIError(valid?@"login_required":@"invalid_request",@"none");return NO;
}
// Called only from an explicit user-confirmed settings action. Source booleans
// were observed privately by the actual authenticated networks; editable Core
// parameters can never grant policy. Providers still reread locks/revisions.
- (BOOL)chatPrepareOperation:(NSString*)operation error:(NSError**)error {
 if(!NSThread.isMainThread||!_session.authenticated||!_accountFeatures){if(error)*error=CGXAPIError(@"not_authenticated",@"none");return NO;}
 [self bindAccountFeatures]; NSDictionary*ctx=[self accountFeatureContext];
 NSDictionary*keys=@{@"preferences.setAutoWebSearch":@"webSearch",@"preferences.setImageCreation":@"imageCreation",@"privacy.locationControls.update":@"location",@"memories.management.update":@"automaticMemoryManagement"};
 NSString*key=keys[operation]; if(key){
  CGXAccountControlsClient*n=(id)[_accountFeatures networkForModule:@"account-controls"];NSDictionary*policy=[n isKindOfClass:CGXAccountControlsClient.class]?[n trustedPreferencesPolicyForContext:ctx]:nil;
  CGXAccountControlsProvider*d=(id)[_accountFeatures providerForModule:@"account-controls"];
  id<CGXAccountControlsLocationCache>cache=[[[CGXEmptyLocationCache alloc]initWithContext:ctx]autorelease];
  if(![policy[key]isEqual:@YES]||![d bindPreferencesPolicy:policy context:ctx]||([operation isEqual:@"privacy.locationControls.update"]&&![d bindLocationCache:cache context:ctx])){if(error)*error=CGXAPIError(@"capability_unverified",@"none");return NO;}
 }
 if([operation isEqual:@"library.autoContext.update"]){if(error)*error=CGXAPIError(@"capability_unverified",@"none");return NO;} // asynchronous owner/structure proof below
 return YES;
}
- (id<CGXAPITask>)chatPrepareOperation:(NSString*)operation completion:(void(^)(NSError*))completion {
 NSError*error=nil;if(![operation isEqual:@"library.autoContext.update"]){[self chatPrepareOperation:operation error:&error];if(completion)completion(error);return nil;}
 if(!NSThread.isMainThread||!_session.authenticated||!_accountFeatures){if(completion)completion(CGXAPIError(@"not_authenticated",@"none"));return nil;}
 [self bindAccountFeatures];NSDictionary*ctx=[self accountFeatureContext],*ident=[_session serviceAccount];CGXWorkspaceCollectionClient*c=(id)[_accountFeatures networkForModule:@"workspace-collections"];
 NSDictionary*policy=[c isKindOfClass:CGXWorkspaceCollectionClient.class]?[c trustedAutoContextPolicyForContext:ctx]:nil;
 if(![policy[@"regionEligible"]isEqual:@YES]||!ident){if(completion)completion(CGXAPIError(@"capability_unverified",@"none"));return nil;}
 NSURLRequest*request=CGXConversationConfigurationRequest(@"account.raw",@{},&error);if(!request){if(completion)completion(error);return nil;}
 return[[_accountFeatures networkForModule:@"conversation-configuration"]request:request context:ctx completion:^(NSDictionary*r,NSError*e){
  if(e){if(completion)completion(e);return;}
  if(![[self accountFeatureContext]isEqual:ctx]||!_session.authenticated||![[_session serviceAccount]isEqual:ident]){if(completion)completion(CGXAPIError(@"stale_context",@"none"));return;}
  NSDictionary*b=[r[@"accountBinding"]isKindOfClass:NSDictionary.class]?r[@"accountBinding"]:nil;
  // The current composition is personal-workspace only. An organization needs
  // its separately observed source permission; never infer it from absence.
  BOOL eligible=[b[@"id"]isEqual:ident[@"accountId"]]&&[b[@"personal"]isEqual:@YES];
  BOOL bound=[(CGXWorkspaceCollectionProvider*)[_accountFeatures providerForModule:@"workspace-collections"]bindAutoContextPolicy:@{@"eligible":@(eligible)}context:ctx];
  if(completion)completion(eligible&&bound?nil:CGXAPIError(@"permission_denied",@"none"));
 }];
}
- (NSArray*)chatTakeExportURLs:(NSString*)token {return[(CGXConversationConfigurationProvider*)[_accountFeatures providerForModule:@"conversation-configuration"]takeExportURLs:token context:[self accountFeatureContext]];}
- (NSDictionary*)accountFeatureRuntimeDiagnostics {
 NSMutableDictionary*d=[NSMutableDictionary dictionaryWithObject:@([_session serviceAccount]!=nil)forKey:@"identityAvailable"];
 if(_accountFeatures)for(NSString*k in CGXAccountFeatureModuleIDs()){id p=[_accountFeatures providerForModule:k];if([p respondsToSelector:@selector(diagnostics)]){NSDictionary*v=[p diagnostics];if([v isKindOfClass:NSDictionary.class])d[k]=v;}}
 return d; // provider diagnostics contain counts/flags only, no identity or credential values
}
- (NSDictionary*)summary{return[self summaryFromDiagnostics:_session.diagnostics];}
// The session's diagnostics are not cheap (cookie records are checked): a receipt pass reads them once.
- (NSDictionary*)summaryFromDiagnostics:(NSDictionary*)d{
 BOOL busy=[d[@"busy"]boolValue]||[_session.phase isEqual:@"signing_in"];NSString*state=busy?@"validating":_session.authenticated?@"authenticated":[_session.phase isEqual:@"signed_out"]?@"signed_out":[_session.phase isEqual:@"reauthentication_required"]?@"login_required":@"recovery_required";
 return @{@"state":state,@"authenticated":@(_session.authenticated),@"revision":d[@"revision"],@"renewable":@(_session.renewable),@"expiresAt":NSNull.null,@"cleanupPending":d[@"legacyCleanupPending"]};
}
- (BOOL)chatCodexAvailable{return _codex.available;}
- (UIViewController*)chatCodexController{[_codex updateIdentity];return _codex.available?CGXChatCodexHome(_codex):nil;}
- (void)invalidateProviders{if(_active){[_realtimeVoice deactivate];[NSNotificationCenter.defaultCenter postNotificationName:CGXVoiceAccountDidChangeNotification object:self];}else[_realtimeVoice pause];if(_active)[_deviceConversationMedia deactivate];else[_deviceConversationMedia suspend];[_conversationContent deactivate];[_accountSubscription deactivate];[_personalPreferencesPolicy deactivate];[_familyAccessPolicy deactivate];if(_active)[_deviceIntegrations deactivate];else[_deviceIntegrations suspend];if(_active)[_contentTools deactivate];else[_contentTools suspend];[_passkeyManagement deactivate];[_extendedFeatures deactivate];[_codex suspend];[_chatFeatureExtensions deactivate];[_root invalidateConversationFeatureContext];[_accountFeatures deactivate];[_conversationServices deactivate];[_operationControls deactivate];[_generationProvider deactivate];[_attachments deactivate];[_web deactivate];}
- (void)requestSync{
 // Binding updates context only after the current auth completion has returned.
 // Queue UI work after that update so history/recovery sees the new generation.
 if(_session.authenticated&&_workspaceContext&&![_workspaceContext synchronizeAccountScope:NULL]){[self invalidateProviders];return;}
 [_sessionBinding apiSessionDidChange];if(_syncPending)return;_syncPending=YES;
 dispatch_async(dispatch_get_main_queue(),^{_syncPending=NO;[self sync];});
}
- (void)sync{[self bindAccountFeatures];if(_active)[_codex updateIdentity];
 [_root applyAccountProfile:_session.profile];[_root applySessionSummary:[self summary]];if(_active&&_session.authenticated&&!_session.busy)[_web prepareConversation:nil];if(_pendingConversation&&_session.authenticated&&!_session.busy){NSString*identifier=[[_pendingConversation copy]autorelease];[_pendingConversation release];_pendingConversation=nil;[_root openConversationIdentifier:identifier];_recoveryChecked=YES;}if(_active&&_session.authenticated&&!_session.busy&&!_recoveryChecked){_recoveryChecked=YES;NSDictionary*s=[_web recoverySnapshotForConversation:nil];if(s)[_root restoreRecoverySnapshot:s];}[self schedule];[self writeReceipt];
 // Interaction status is a local SessionProvider read, never an account poll.
 // Apply after the session summary so cancelled/failed sign-in can offer retry.
 if(_interactionId)[_core perform:@"auth.status"parameters:@{@"interactionId":_interactionId}event:nil completion:^(NSDictionary*r,NSError*e){if(!e)[_root applySignInInteraction:r];}];
}
// Every UI change used to write the receipt at once (about 30 ms of diagnostics and JSON on an
// iPhone 5), several times a second while an answer streams. Coalesce changes into one write
// shortly after, in the default run-loop mode, so it never lands in the middle of a scroll.
- (void)transportChanged:(NSNotification*)notification{(void)notification;
#ifdef CGX_DEV_RECEIPT
 if(_receiptPending)return;_receiptPending=YES;[self performSelector:@selector(flushReceipt)withObject:nil afterDelay:.3];
#endif
}
- (void)flushReceipt{_receiptPending=NO;[self writeReceipt];}
- (BOOL)openRouteURL:(NSURL*)url{return _root?[_root openRouteURL:url]:NO;}
- (BOOL)openConversationIdentifier:(NSString*)identifier{if(![identifier isKindOfClass:NSString.class]||identifier.length!=36||[[NSRegularExpression regularExpressionWithPattern:@"^[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$"options:0 error:NULL]numberOfMatchesInString:identifier options:0 range:NSMakeRange(0,identifier.length)]!=1)return NO;if(_session.authenticated&&!_session.busy)return[_root openConversationIdentifier:identifier];[_pendingConversation release];_pendingConversation=[identifier copy];return YES;}
- (void)runAuth:(NSString*)op{
 [_core perform:op parameters:@{}event:nil completion:^(NSDictionary*r,NSError*e){(void)r;if(e)[_root showSessionError:e];[self requestSync];}];
}
- (void)start{if(_started)return;_started=YES;[self observeReceipt];_restores++;[self runAuth:@"auth.restore"];}
- (void)chatPrepareConversation:(NSString*)identifier{if(_active&&_session.authenticated&&!_session.busy)[_web prepareConversation:identifier];}
- (void)chatRestore{if(_login)return;_restores++;[self runAuth:@"auth.restore"];}
- (void)chatRenew{if(_login)return;_renews++;[self runAuth:@"auth.renew"];}
- (void)chatSignOut{if(_login)return;[_pendingConversation release];_pendingConversation=nil;[_interactionId release];_interactionId=nil;[_web clearRecoveryForCurrentAccount];_recoveryChecked=YES;CGXImageLibraryThumbnailsClear();[self runAuth:@"auth.logout"];if(!_session.authenticated)[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey];}
- (NSDictionary*)chatRecoveryForConversation:(NSString*)identifier{return _session.authenticated&&!_session.busy?[_web recoverySnapshotForConversation:identifier]:nil;}
- (void)chatSignIn{[self chatSignInWithProvider:@"google"];}
- (void)chatSignInWithProvider:(NSString*)provider{
 if(_login)return;if(![@[@"google",@"email"]containsObject:provider]||![CGXAuthEngine()[@"webPortAvailable"]boolValue]){[_root showSessionError:CGXAPIError(@"capability_unavailable",@"none")];return;}[_core perform:@"auth.begin"parameters:@{@"provider":provider}event:nil completion:^(NSDictionary*r,NSError*e){[_interactionId release];_interactionId=[r[@"interactionId"]copy];if(e)[_root showSessionError:e];[self requestSync];}];
}
- (UINavigationController*)loginNavigationController:(CGXWebLoginController*)login host:(NSString*)host{
 // The service page inside the kit's frame: jade bar with Cancel, the real host with a lock, load progress.
 CGXWebFrameController*frame=[[[CGXWebFrameController alloc]initWithContentView:login.view title:CGXL(@"ChatGPT login")]autorelease];frame.delegate=self;frame.host=host;frame.secure=[host isEqual:@"chatgpt.com"];[frame setProgress:.08 animated:NO];
 [frame addChildViewController:login];[login didMoveToParentViewController:frame];
 UINavigationController*nav=[[[UINavigationController alloc]initWithRootViewController:frame]autorelease];nav.modalPresentationStyle=UIModalPresentationFullScreen;[CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
 return nav;
}
- (id<CGXAPITask>)presentProvider:(NSString*)provider generation:(NSUInteger)generation completion:(void(^)(NSString*))completion{
 if(![@[@"google",@"email"]containsObject:provider]||_login||_root.presentedViewController)return nil;
 [_loginCompletion release];_loginCompletion=[completion copy];_login=[[CGXWebLoginController alloc]initWithSession:_session generation:generation];_login.delegate=self;
 UINavigationController*nav=[self loginNavigationController:_login host:@"chatgpt.com"];[_root presentViewController:nav animated:YES completion:nil];CGXChatLoginTask*task=[[[CGXChatLoginTask alloc]init]autorelease];task->owner=self;return task;
}
- (void)closeLogin:(NSString*)state{
 if(!_login||_closing)return;_closing=YES;CGXWebLoginController*old=[_login retain];_login.delegate=nil;[_login stop];[_login release];_login=nil;void(^completion)(NSString*)=[[_loginCompletion copy]autorelease];[_loginCompletion release];_loginCompletion=nil;
 [_root dismissViewControllerAnimated:NO completion:^{[old release];_closing=NO;[self requestSync];}];if(completion)completion(state);
}
- (void)webFrameDidCancel:(CGXWebFrameController*)frame{(void)frame;[self loginControllerCancelled:_login];}
- (void)loginController:(CGXWebLoginController*)controller didNavigateToURL:(NSURL*)url loading:(BOOL)loading{
 if(controller!=_login)return;CGXWebFrameController*frame=(id)controller.parentViewController;if(![frame isKindOfClass:CGXWebFrameController.class])return;
 if(url.host.length){frame.host=url.host.lowercaseString;frame.secure=[url.scheme.lowercaseString isEqual:@"https"];}
 if(loading)[frame setProgress:MAX(.15,MIN(.85,frame.progress+.25))animated:YES];else[frame setProgress:1 animated:YES];
}
- (void)loginControllerCancelled:(CGXWebLoginController*)controller{if(controller!=_login)return;if(_interactionId){[_core perform:@"auth.cancel"parameters:@{@"interactionId":_interactionId}event:nil completion:^(NSDictionary*r,NSError*e){(void)r;if(e)[_root showSessionError:e];[self requestSync];}];}else{[_session cancelSignIn];[self closeLogin:@"cancelled"];}}
- (void)apiSessionDidChange{_changes++;[_login sessionChanged];if(_login&&_session.authenticated&&!_session.busy)[self closeLogin:@"complete"];[self requestSync];}
- (void)schedule{[_renewTimer invalidate];[_renewTimer release];_renewTimer=nil;NSTimeInterval seconds=[_session secondsUntilRenewal];if(_active&&!_login&&seconds>=0)_renewTimer=[[NSTimer scheduledTimerWithTimeInterval:MAX(1,seconds)target:self selector:@selector(renewTimer:)userInfo:nil repeats:NO]retain];}
- (void)renewTimer:(NSTimer*)timer{(void)timer;[_session activate];[self requestSync];}
- (void)activate{[_root checkForAppUpdates];if(!_active)_recoveryChecked=NO;_active=YES;[self observeReceipt];if(_started)[_session activate];[self requestSync];}
// Resign active: a playing/paused read-aloud survives this teardown (UIBackgroundModes audio). The hold covers
// only this call; logout, session invalidation, conversation changes and dealloc still stop it.
- (void)deactivate{[_realtimeVoice pause];_active=NO;[_receiptTimer invalidate];[_receiptTimer release];_receiptTimer=nil;[_renewTimer invalidate];[_renewTimer release];_renewTimer=nil;BOOL hold=_root!=nil;[(CGXLocalMediaDevice*)_playbackDevice setHoldsPlayback:hold];CGXSetReadAloudPlaybackHold(hold);[_root prepareForBackground];[self invalidateProviders];CGXSetReadAloudPlaybackHold(NO);[(CGXLocalMediaDevice*)_playbackDevice setHoldsPlayback:NO];[self writeReceipt];}
// Auxiliary settings reads and form calls need not emit transport notifications.
// Sample only local diagnostics while foreground; no account polling. Write only
// changed snapshots, so an idle screen causes no repeated flash writes.
// The receipt (Documents/ChatUIState.json, read by the install tooling) gathers every module's
// diagnostics on the main thread. Default run-loop mode only: it waits while a finger scrolls or a list
// decelerates (UITrackingRunLoopMode) instead of costing a frame once a second in the middle of it.
// The receipt exists for the install tooling and device tests only; release builds
// (build-chat.py --release) compile it out.
- (void)observeReceipt{
#ifndef CGX_DEV_RECEIPT
 return;
#endif
 if(!_active||!_started||_receiptTimer)return;_receiptTimer=[[NSTimer timerWithTimeInterval:1 target:self selector:@selector(receiptTick:)userInfo:nil repeats:YES]retain];[[NSRunLoop mainRunLoop]addTimer:_receiptTimer forMode:NSDefaultRunLoopMode];}
- (void)receiptTick:(NSTimer*)timer{(void)timer;[self writeReceipt];}
- (void)writeReceipt{
#ifndef CGX_DEV_RECEIPT
 return;
#endif
 if(!_root)return;NSDictionary*sessionDiagnostics=_session.diagnostics;NSDictionary*r=@{@"schema":@1,@"bundleID":NSBundle.mainBundle.bundleIdentifier,@"pid":@((int)getpid()),@"session":[self summaryFromDiagnostics:sessionDiagnostics],@"sessionDiagnostics":sessionDiagnostics,@"engine":CGXAuthEngine(),@"core":_core.diagnostics,@"operationControls":_operationControls.diagnostics,@"conversationServices":_conversationServices?_conversationServices.diagnostics:@{@"issue":_conversationServicesIssue?:@"absent"},@"accountFeatures":_accountFeatures?_accountFeatures.diagnostics:@{@"issue":_accountFeatureIssue?:@"absent"},@"accountFeatureRuntime":[self accountFeatureRuntimeDiagnostics],@"extendedFeatures":_extendedFeatures.diagnostics?:@{},@"workspaceHost":_workspaceContext.diagnostics?:@{},@"familyPolicy":_familyAccessPolicy.diagnostics?:@{},@"nativeCapabilities":@{@"local":_deviceIntegrations.diagnostics?:@{},@"content":_contentTools.diagnostics?:@{},@"system":_passkeyManagement.diagnostics?:@{}},@"chatFeatureExtensions":_chatFeatureExtensions.diagnostics?:@{},@"voiceRealtime":_realtimeVoice.diagnostics?:@{},@"conversationCapabilities":@{@"local":_deviceConversationMedia.diagnostics?:@{},@"content":_conversationContent.diagnostics?:@{},@"account":_accountSubscription.diagnostics?:@{},@"personalPolicy":_personalPreferencesPolicy.diagnostics?:@{}},@"codex":_codex.diagnostics?:@{},@"codexQR":CGXChatCodexPairQRDiagnostics(),@"ui":_root.diagnostics,@"web":_web.diagnostics,@"restores":@(_restores),@"renews":@(_renews),@"changes":@(_changes),@"requiresMacBridge":@NO,@"credentialValuesExported":@NO};if([_receiptSnapshot isEqual:r])return;NSString*dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES)[0];NSData*encoded=[NSJSONSerialization dataWithJSONObject:r options:0 error:NULL];if(encoded&&[encoded writeToFile:[dir stringByAppendingPathComponent:@"ChatUIState.json"]atomically:YES]){[_receiptSnapshot release];_receiptSnapshot=[[NSJSONSerialization JSONObjectWithData:encoded options:0 error:NULL]retain];}}
- (void)dealloc{[_realtimeVoice deactivate];_realtimeVoice.core=nil;[_realtimeVoice release];_realtimeVoice=nil;[_workspaceLifecycle setWorkspaceChanged:nil];[_workspaceLifecycle setWorkspaceAllowed:nil];[_workspaceGovernance setWorkspaceAllowed:nil];[_workspaceGovernance setContextChanged:nil];[_integrationDevice setPresenter:nil];[_conversationContent setMailPresenter:nil];[_deviceConversationMedia deactivate];CGXSetAccountFeatureHost(nil);CGXSetImageExportResolver(nil);CGXImagePreviewSetResolver(nil);[NSNotificationCenter.defaultCenter removeObserver:self];if(_authHost)((CGXChatAuthHost*)_authHost)->owner=nil;_auth.observer=nil;[_sessionBinding stop];[self deactivate];[_login stop];[_login release];[_loginCompletion release];[_interactionId release];[_sessionBinding release];[_root release];[_codex release];[_core release];[_chatFeatureExtensions release];[_deviceIntegrations release];[_integrationDevice release];[_contentTools release];[_passkeyManagement release];[_extendedFeatures release];[_extendedFeatureTiers release];[_workspaceAwareAdapter release];[_workspaceLifecycle release];[_workspaceGovernance release];[_workspaceContext release];[_familyAccessPolicy release];[_deviceConversationMedia release];[_conversationContent release];[_accountSubscription release];[_personalPreferencesPolicy release];[_playbackDevice release];[_accountFeatures release];[_accountFeatureIssue release];[_accountFeatureTiers release];[_conversationServices release];[_conversationServicesIssue release];[_operationControls release];[_generationProvider release];[_attachments release];[_auth release];[_web release];[_reads release];[_session release];[_webHost removeFromSuperview];[_webHost release];[_authHost release];[_pendingConversation release];[_receiptSnapshot release];[super dealloc];}
@end
