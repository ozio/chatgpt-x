#import "CGXAccountSettings.h"
#import "../common/CGXOperationAccess.h"
#import "../../localization/CGXLocalization.h"
#import "CGXGlyph.h"
#import "../personalization/CGXPersonalizationSettings.h"
#import "../personalization/CGXMemorySettings.h"
#import "../account-privacy/CGXPrivacySettings.h"
#import "../account-privacy/CGXSecuritySettings.h"
#import "CGXSubscriptionPlans.h"
#import "../settings/CGXClientPreferences.h"

NSArray *CGXAccountSettingsEntries(CGXAPICore *core) {
    NSMutableArray *e = [NSMutableArray array];
    void (^add)(NSString *, NSString *, NSString *, CGXTileColor, NSArray *) = ^(NSString *k, NSString *t, NSString *g, CGXTileColor c, NSArray *ops) {
        for (NSString *op in ops) if (CGXCanPerformOperation(core, op)) { [e addObject:@{@"key": k, @"title": t, @"glyph": g, @"tile": @(c)}]; return; }
    };
    add(@"personalization", CGXL(@"Personalization"), @"person", CGXTilePurple, @[@"personalization.get", @"preferences.advanced.get"]);
    add(@"memory", CGXL(@"Memory"), @"brain", CGXTilePink, @[@"memory.get"]);
    add(@"privacy", CGXL(@"Privacy"), @"shield", CGXTileBlue, @[@"privacy.center", @"privacy.get", @"safety.ageStatus"]);
    add(@"security", CGXL(@"Security"), @"lock", CGXTileGraphite, @[@"security.policy", @"security.reauthenticate", @"security.passwordChange", @"account.sessions.list"]);
    add(@"plans", CGXL(@"Plans"), @"star", CGXTileOrange, @[@"subscription.plans", @"subscription.openPlans"]);
    add(@"appearance", CGXL(@"Appearance"), @"sun", CGXTileOrange, @[@"clientPreferences.theme"]);
    add(@"language", CGXL(@"App language"), @"globe", CGXTileTeal, @[@"clientPreferences.language"]);
    add(@"storage", CGXL(@"Storage"), @"folder", CGXTileGray, @[@"cache.status"]);
    return e;
}
UIViewController *CGXCreateAccountSettingsScreen(CGXAPICore *core, NSString *k) {
    if ([k isEqual:@"personalization"]) return CGXCreatePersonalizationSettings(core);
    if ([k isEqual:@"memory"]) return CGXCreateMemorySettings(core);
    if ([k isEqual:@"privacy"]) return CGXCreatePrivacySettings(core);
    if ([k isEqual:@"security"]) return CGXCreateSecuritySettings(core);
    if ([k isEqual:@"plans"]) return CGXCreateSubscriptionPlans(core);
    if ([@[@"appearance", @"language", @"storage"] containsObject:k ?: @""]) return CGXCreateClientPreferences(core, k);
    return nil;
}
