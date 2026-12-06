#import "CGXFeatureSettingsMenu.h"
#import "../workspace-integrations/CGXConnectorSettings.h"
#import "../voice-settings/CGXVoiceSettings.h"
#import "../models/CGXModelControlsSettings.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXAccountFeatureForm.h"
#import "CGXFeatureSettingsPresentation.h"
#import "CGXHUD.h"

NSArray *CGXSettingsRows(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    if (CGXAccountFeatureAvailable(core, @"connectors.catalog") || CGXAccountFeatureAvailable(core, @"connectors.installed")) [e addObject:@{@"key": @"apps", @"title": CGXL(@"Apps"), @"glyph": @"apps", @"tile": @(CGXTilePurple)}];
    if (CGXAccountFeatureAvailable(core, @"voice.settings.get")) [e addObject:@{@"key": @"voice", @"title": CGXL(@"Voice"), @"glyph": @"voice", @"tile": @(CGXTileOrange)}];
    if (CGXAccountFeatureAvailable(core, @"modelControls.autoPreference.get") || CGXAccountFeatureAvailable(core, @"modelControls.catalog")) [e addObject:@{@"key": @"models", @"title": CGXL(@"Models"), @"glyph": @"brain", @"tile": @(CGXTileBlue)}];
    return e;
}
NSArray *CGXSettingsPrivacyEntries(CGXAPICore *core) {
    if (!CGXAccountFeatureAvailable(core, @"connectors.permissions.default.get")) return @[];
    return @[@{@"key": @"apps_permissions", @"title": CGXL(@"App permissions"), @"identifier": @"chat.privacy.apps_permissions"}];
}
UIViewController *CGXCreateSettings(CGXAPICore *core, NSString *key) {
    if ([key isEqual:@"apps"] && (CGXAccountFeatureAvailable(core, @"connectors.catalog") || CGXAccountFeatureAvailable(core, @"connectors.installed")))
        return CGXCreateAppsSettings(core);
    if ([key isEqual:@"voice"] && CGXAccountFeatureAvailable(core, @"voice.settings.get")) return CGXCreateVoicePreferences(core);
    if ([key isEqual:@"models"] && (CGXAccountFeatureAvailable(core, @"modelControls.autoPreference.get") || CGXAccountFeatureAvailable(core, @"modelControls.catalog")))
        return CGXCreateModelControlsSettings(core);
    if ([key isEqual:@"apps_permissions"] && CGXAccountFeatureAvailable(core, @"connectors.permissions.default.get"))
        return CGXCreateAppPermissionsSettings(core);
    return nil;
}
