#import "../common/CGXSettingsFormController.h"
#import "../common/CGXMutationFeedback.h"
#import "CGXAccountAppAccessController.h"
#import "../common/CGXAccountFeatureForm.h"

@interface CGXAccountAppAccessController : CGXAccountFeatureForm
@end
@implementation CGXAccountAppAccessController
- (void)load { [_read perform:@"privacy.appsAccess.list" parameters:@{}]; [self render]; }
- (void)render {
    BOOL revoke = CGXAccountFeatureAvailable(_core, @"privacy.appsAccess.revoke"); NSMutableArray *rows = [NSMutableArray array];
    id items = [_read.result isKindOfClass:NSDictionary.class] ? _read.result[@"items"] : nil;
    NSArray *grants = [items isKindOfClass:NSArray.class] ? items : @[];
    for (NSDictionary *g in grants) {
        if (![g isKindOfClass:NSDictionary.class] || !CGXText(g[@"id"], nil)) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(g[@"name"], CGXL(@"Untitled"))]; r.glyph = @"apps"; r.tile = CGXTilePurple;
        r.enabled = revoke; r.disclosure = revoke; r.userInfo = revoke ? g : nil; r.identifier = @"chat.apps_access.row"; [rows addObject:r];
    }
    BOOL has = rows.count > 0;
    [self addStateOf:_read to:rows empty:CGXL(@"No apps have access to your account.") hasItems:has identifier:@"chat.apps_access"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if (has) s.footer = revoke ? CGXL(@"Tap an app to remove its access.") : CGXWriteAvailableOnWebNote();
    self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class]) { [super form:f didSelectRow:row]; return; }
    NSString *grant = row.userInfo[@"id"];
    CGXConfirm(self.view.window ?: self.view, [NSString stringWithFormat:CGXL(@"Remove the access of «%@»? The app will no longer see your account information."), row.title], CGXL(@"Remove access"), YES, ^{
        CGXRunMutationWithFeedback(self.view.window ?: self.view, _core, @"privacy.appsAccess.revoke", @{@"grantId": grant, @"confirm": @YES}, [@"privacy.appsAccess.revoke:" stringByAppendingString:grant],
                         @"connectors.operation.reconcile", CGXL(@"Access removed."), ^(NSDictionary *r) { (void)r; [self load]; });
    });
}
@end

UIViewController *CGXCreateAccountAppAccessScreen(CGXAPICore *core) {
    return [[[CGXAccountAppAccessController alloc] initWithCore:core navigator:nil title:CGXL(@"Apps with access")] autorelease];
}
