#import <UIKit/UIKit.h>
#import "CGXChatRootController.h"
#import "../api/CGXAPISessionProvider.h"
#import "../auth/CGXWebLoginController.h"
@class CGXRealtimeVoiceProvider;
@class CGXChatFeatureProvider,CGXChatCodexRuntime,CGXDeviceConversationMediaProvider,CGXConversationContentProvider,CGXAccountSubscriptionProvider,CGXPersonalPreferencesPolicy;
@class CGXOfflineTranscriptionProvider,CGXDeviceIntegrationProvider,CGXDeviceIntegrationDevice,CGXContentToolsProvider,CGXPasskeyManagementProvider;
@class CGXWorkspaceLifecycleObserver,CGXWorkspaceGovernanceClient;
@class CGXExtendedFeatureComposition,CGXWorkspaceContextHost,CGXFamilyAccessPolicy,CGXWorkspaceAwareWebAdapter;
@class CGXConversationServicesComposition,CGXAccountFeatureComposition,CGXAPIWebAdapter,CGXChatNativeProvider,CGXChatOperationControls,CGXNativeGenerationProvider,CGXAttachmentProvider,CGXSessionContextBinding;
@interface CGXChatCoordinator:NSObject<CGXChatUIHost,CGXAPISessionObserver,CGXWebLoginControllerDelegate>{
 CGXRealtimeVoiceProvider *_realtimeVoice;
 CGXChatCodexRuntime *_codex;
 CGXOfflineTranscriptionProvider *_offlineTranscription;CGXDeviceIntegrationProvider *_deviceIntegrations;CGXDeviceIntegrationDevice *_integrationDevice;CGXContentToolsProvider *_contentTools;CGXPasskeyManagementProvider *_passkeyManagement;
 CGXExtendedFeatureComposition *_extendedFeatures;NSDictionary *_extendedFeatureTiers;CGXWorkspaceContextHost *_workspaceContext;CGXFamilyAccessPolicy *_familyAccessPolicy;CGXWorkspaceAwareWebAdapter *_workspaceAwareAdapter;CGXWorkspaceLifecycleObserver *_workspaceLifecycle;CGXWorkspaceGovernanceClient *_workspaceGovernance;
 CGXDeviceConversationMediaProvider *_deviceConversationMedia;CGXConversationContentProvider *_conversationContent;CGXAccountSubscriptionProvider *_accountSubscription;CGXPersonalPreferencesPolicy *_personalPreferencesPolicy;
 CGXWebSession *_session;CGXAPICore *_core;CGXAPISessionProvider *_auth;
 CGXAPIWebAdapter *_reads;CGXChatNativeProvider *_web;CGXChatRootController *_root;
 CGXWebLoginController *_login;UIView *_webHost;id _authHost;
 void(^_loginCompletion)(NSString*);NSTimer *_renewTimer,*_receiptTimer;NSDictionary *_receiptSnapshot;NSString *_interactionId;
 BOOL _started,_active,_closing,_recoveryChecked,_syncPending,_receiptPending;NSUInteger _restores,_renews,_changes;NSString*_pendingConversation;
 CGXChatOperationControls *_operationControls;
 CGXNativeGenerationProvider *_generationProvider;CGXAttachmentProvider *_attachments;CGXSessionContextBinding *_sessionBinding;
 CGXConversationServicesComposition *_conversationServices;NSString *_conversationServicesIssue;
 CGXChatFeatureProvider *_chatFeatureExtensions;id _playbackDevice;
 CGXAccountFeatureComposition *_accountFeatures;NSString *_accountFeatureIssue;NSDictionary *_accountFeatureTiers;
}
@property(nonatomic,readonly)CGXChatRootController *root;
#if defined(CGX_CHAT_ACCEPTANCE)
- (CGXConversationServicesComposition *)conversationServicesForFixture;
#endif
- (id)initWithWindow:(UIWindow*)window error:(NSError**)error;
- (void)start;
- (void)activate;
- (void)deactivate;
- (void)writeReceipt;
- (void)chatSignInWithProvider:(NSString*)provider;
- (BOOL)openConversationIdentifier:(NSString*)identifier;
- (BOOL)openRouteURL:(NSURL*)url; // App routes (routes.resolve), never sends
@end
