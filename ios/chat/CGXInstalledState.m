#import "CGXInstalledState.h"

NSString *const CGXChatTextSizePreferenceKey = @"RCTextSize";
NSString *const CGXChatAppearancePreferenceKey = @"RCAppearance";
NSString *const CGXActiveRecordingPreferenceKey = @"ChatGPTXUI9RecordingID";
NSString *const CGXDrawerVisibilityPreferenceKey = @"OR6ChatDrawerVisibility";

NSString *CGXDrawerEntryPreferenceKey(NSString *destination) {
    if ([destination isEqualToString:@"images"]) return @"images20";
    if ([destination isEqualToString:@"codex"]) return @"codex20";
    return destination;
}

NSString *const CGXChatRecoveryDirectory = @"ChatGPTXRecovery-v1";
NSString *const CGXChatOperationsDirectory = @"ChatGPTXOperations-v1";
NSString *const CGXDictationDirectory = @"ChatGPTXDictation-v1";
NSString *const CGXMessageControlsDirectory = @"ChatGPTXControls-v1";
NSString *const CGXMediaJournalDirectory = @"ChatGPTXAPI8Media-v1";
NSString *const CGXWorkspaceHostDirectory = @"ChatGPTXAPI5Host-v1";
NSString *const CGXGroupAndFamilyDirectory = @"ChatGPTXAPI5-v1";
NSString *const CGXChatFeatureJournalDirectory = @"ChatGPTXSelected20-v1";
NSString *const CGXConversationContentJournalDirectory = @"ChatGPTXAPI67-v1";
NSString *const CGXContentActionsDirectory = @"ChatGPTXStudyAndLearningontent-v1";
NSString *const CGXSystemPreferencesDirectory = @"ChatGPTXAPI5System-v1";
NSString *const CGXLocalInteractionsDirectory = @"ChatGPTXAPI5Local-v1";
NSString *const CGXConversationFeaturesDirectory = @"ChatGPTXAPI7-v1";
NSString *const CGXConversationCatalogJournalDirectory = @"Mutations-7";
NSString *const CGXAccountPrivacyJournalDirectory = @"Mutations-7E";
NSString *const CGXLocalConversationStateDirectory = @"Interaction-7G";
NSString *const CGXConversationToolsJournalDirectory = @"Mutations-7F";
NSString *const CGXPersonalizationJournalDirectory = @"Mutations-7B";
NSString *const CGXProjectConversationJournalDirectory = @"Mutations-7D";
NSString *const CGXAccountFeaturesDirectory = @"ChatGPTXAPI6-v1";
NSString *CGXJournalDirectoryForAccountFeature(NSString *feature) {
    if ([feature isEqualToString:@"conversation-access"]) return @"6a";
    if ([feature isEqualToString:@"workspace-integrations"]) return @"6b";
    if ([feature isEqualToString:@"account-sessions"]) return @"6e";
    if ([feature isEqualToString:@"workspace-collections"]) return @"6c";
    if ([feature isEqualToString:@"account-controls"]) return @"6d";
    if ([feature isEqualToString:@"conversation-configuration"]) return @"6f";
    return feature;
}
NSString *const CGXCodexStateDirectory = @"ChatGPTXCodex-v1";
NSString *const CGXLocalNotificationPreferencesPrefix = @"Rev67LocalNotifications.";
NSString *const CGXLocalNotificationScopeKey = @"rev67Scope";
NSString *const CGXLocalNotificationIdentifierKey = @"rev67Key";

NSString *CGXJournalDirectoryForExtendedFeature(NSString *feature) {
    if ([feature isEqualToString:@"group-conversations"]) return @"5a";
    if ([feature isEqualToString:@"shared-library"]) return @"5b";
    if ([feature isEqualToString:@"study-tools"]) return @"5c";
    if ([feature isEqualToString:@"account-governance"]) return @"5d";
    if ([feature isEqualToString:@"family-safety"]) return @"5e";
    return feature;
}
NSString *const CGXDeviceConsentPreferenceFormat = @"Rev5.DeviceConsent.%@.%@.%@";
NSString *const CGXCodexLastConnectionPreferenceKey = @"OR6ChatCodexLastConnection";
NSString *const CGXCodexLastProjectPreferenceKey = @"OR6ChatCodexLastProject";
