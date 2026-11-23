#import <Foundation/Foundation.h>

// Names used by the installed app. Keep values stable across source renames.
extern NSString *const CGXChatTextSizePreferenceKey;
extern NSString *const CGXChatAppearancePreferenceKey;
extern NSString *const CGXActiveRecordingPreferenceKey;
extern NSString *const CGXDrawerVisibilityPreferenceKey;

// Preserve the choices recorded by older builds when a destination changes name.
NSString *CGXDrawerEntryPreferenceKey(NSString *destination);

extern NSString *const CGXChatRecoveryDirectory;
extern NSString *const CGXChatOperationsDirectory;
extern NSString *const CGXDictationDirectory;
extern NSString *const CGXMessageControlsDirectory;
extern NSString *const CGXMediaJournalDirectory;
extern NSString *const CGXWorkspaceHostDirectory;
extern NSString *const CGXGroupAndFamilyDirectory;
extern NSString *const CGXChatFeatureJournalDirectory;
extern NSString *const CGXConversationContentJournalDirectory;
extern NSString *const CGXContentActionsDirectory;
extern NSString *const CGXSystemPreferencesDirectory;
extern NSString *const CGXLocalInteractionsDirectory;
extern NSString *const CGXConversationFeaturesDirectory;
extern NSString *const CGXConversationCatalogJournalDirectory;
extern NSString *const CGXPersonalizationJournalDirectory;
extern NSString *const CGXAccountPrivacyJournalDirectory;
extern NSString *const CGXConversationToolsJournalDirectory;
extern NSString *const CGXLocalConversationStateDirectory;
extern NSString *const CGXProjectConversationJournalDirectory;
extern NSString *const CGXAccountFeaturesDirectory;
NSString *CGXJournalDirectoryForAccountFeature(NSString *feature);
extern NSString *const CGXCodexStateDirectory;
extern NSString *const CGXLocalNotificationPreferencesPrefix;
extern NSString *const CGXLocalNotificationScopeKey;
extern NSString *const CGXLocalNotificationIdentifierKey;
NSString *CGXJournalDirectoryForExtendedFeature(NSString *feature);
extern NSString *const CGXDeviceConsentPreferenceFormat;
extern NSString *const CGXCodexLastConnectionPreferenceKey;
extern NSString *const CGXCodexLastProjectPreferenceKey;
