#import "../common/CGXSettingsFormController.h"
#import "../common/CGXMutationFeedback.h"
#import "CGXAccountDevicesController.h"
#import "CGXSessionPresentation.h"
#import "../common/CGXAccountFeatureForm.h"

static NSDictionary *Dict(id value) { return [value isKindOfClass:NSDictionary.class] ? value : nil; }
static NSArray *Items(NSDictionary *value) { return [value[@"items"] isKindOfClass:NSArray.class] ? value[@"items"] : @[]; }
static UIView *HUDView(UIViewController *controller) { return controller.view.window ?: controller.view; }

@interface CGXAccountDevicesController : CGXAccountFeatureForm { NSDate *_readAt; }
@end
@implementation CGXAccountDevicesController
- (void)load { [_readAt release]; _readAt = nil; [_read perform:@"account.sessions.list" parameters:@{@"includeTrustedDevices": @YES}]; [self render]; }
- (void)chatModelDidChange:(id)m {
    if (m == _read && !_read.busy && !_read.error && _read.result && !_readAt) _readAt = [NSDate new]; // the catalogue IDs expire 5 min after this read
    [super chatModelDidChange:m];
}
- (NSArray *)devices { NSMutableArray *a = [NSMutableArray array]; for (NSDictionary *d in Items(Dict(_read.result))) if ([d isKindOfClass:NSDictionary.class] && CGXText(d[@"targetId"], nil)) [a addObject:d]; return a; }
- (BOOL)canRevoke:(NSDictionary *)d { return CGXAccountFeatureAvailable(_core, @"account.sessions.revoke") && !CGXSessionRefusal(d) && CGXText(_read.result[@"catalogId"], nil); }
- (CGXFormRow *)rowFor:(NSDictionary *)d {
    NSString *name = CGXText(d[@"displayName"], CGXText(d[@"deviceModel"], CGXText(d[@"platform"], CGXL(@"Unknown device"))));
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:name]; NSMutableArray *sub = [NSMutableArray array];
    NSString *kind = CGXSessionKindText(d); if (kind) [sub addObject:kind];
    NSString *place = CGXText(d[@"location"], nil) ?: [[[NSArray arrayWithObjects:CGXText(d[@"city"], @""), CGXText(d[@"country"], @""), nil] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@", "];
    if (place.length) [sub addObject:place];
    NSString *when = CGXRelativeDate(d[@"lastSignedInAtSeconds"]); if (when) [sub addObject:when];
    r.subtitle = sub.count ? [sub componentsJoinedByString:@" · "] : nil;
    r.glyph = @"devices"; r.tile = CGXTileGray; r.identifier = @"chat.devices.row";
    if ([d[@"isTrusted"] isEqual:@YES]) r.value = CGXL(@"Trusted");
    BOOL revoke = [self canRevoke:d]; r.enabled = revoke; r.disclosure = revoke; r.userInfo = revoke ? d : nil;
    return r;
}
- (void)render {
    NSArray *devices = [self devices]; NSMutableArray *current = [NSMutableArray array], *others = [NSMutableArray array], *sections = [NSMutableArray array];
    for (NSDictionary *d in devices) [([d[@"isCurrent"] isEqual:@YES] ? current : others) addObject:[self rowFor:d]];
    if (current.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"This iPhone") rows:current]];
    NSMutableArray *rest = [NSMutableArray arrayWithArray:others];
    [self addStateOf:_read to:rest empty:CGXL(@"No other devices.") hasItems:others.count > 0 identifier:@"chat.devices"];
    CGXFormSection *o = [CGXFormSection sectionWithTitle:(others.count ? CGXL(@"Other devices") : nil) rows:rest]; [sections addObject:o];
    if (others.count) o.footer = CGXAccountFeatureAvailable(_core, @"account.sessions.revoke") ? CGXL(@"Tap a device to sign it out. Signing out ends its session there.") : CGXWriteAvailableOnWebNote();
    if (devices.count && CGXAccountFeatureAvailable(_core, @"account.sessions.revokeAll")) {
        CGXFormRow *all = [self button:CGXL(@"Sign out everywhere") info:@"all" identifier:@"chat.devices.all"]; all.destructive = YES;
        CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:@[all]]; s.footer = CGXL(@"Signs out on every device, this iPhone included. You will need to sign in again."); [sections addObject:s];
    }
    self.sections = sections;
}
- (BOOL)refreshIfStale {
    if (CGXSessionCatalogFresh(_readAt, [NSDate date])) return NO;
    [self load]; CGXSay(HUDView(self), CGXL(@"The device list was out of date and has been read again. Choose the device again."));
    return YES;
}
- (void)revoke:(NSDictionary *)d {
    NSDictionary *p = CGXSessionRevokeRequest(Dict(_read.result), d, _readAt, [NSDate date]);
    if (!p) { [self refreshIfStale]; return; }
    BOOL trust = [d[@"kind"] isEqual:@"signed_out_trusted"];
    CGXRunMutationWithFeedback(HUDView(self), _core, @"account.sessions.revoke", p, [@"account.sessions.revoke:" stringByAppendingString:d[@"targetId"]], @"account.sessions.reconcile",
                     trust ? CGXL(@"The device is no longer trusted.") : CGXL(@"Signed out on that device."), ^(NSDictionary *r) { (void)r; [self load]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"all"]) {
        CGXConfirm(HUDView(self), CGXL(@"Sign out everywhere, including this iPhone? Every session ends and you will need to sign in again here too."), CGXL(@"Sign out everywhere"), YES, ^{
            CGXRunMutationWithFeedback(HUDView(self), _core, @"account.sessions.revokeAll", CGXSessionRevokeAllRequest(), @"account.sessions.revokeAll:all", @"account.sessions.reconcile", CGXL(@"Signed out everywhere."), ^(NSDictionary *r) {
                if ([r[@"affectsCurrentSession"] isEqual:@YES]) CGXSay(HUDView(self), CGXL(@"This iPhone is signed out too. Sign in again to keep using ChatGPT."));
                else [self load];
            });
        });
        return;
    }
    if ([row.userInfo isKindOfClass:NSDictionary.class]) {
        if ([self refreshIfStale]) return;
        NSDictionary *d = row.userInfo; NSString *name = row.title; BOOL trust = [d[@"kind"] isEqual:@"signed_out_trusted"];
        NSString *title = trust ? [NSString stringWithFormat:CGXL(@"Stop trusting «%@»? It will need full verification at its next sign-in."), name]
                                : [NSString stringWithFormat:CGXL(@"Sign out on «%@»? That device will need to sign in again."), name];
        CGXConfirm(HUDView(self), title, trust ? CGXL(@"Stop trusting") : CGXL(@"Sign out on this device"), YES, ^{ [self revoke:d]; });
        return;
    }
    [super form:f didSelectRow:row];
}
- (void)dealloc { [_readAt release]; [super dealloc]; }
@end

UIViewController *CGXCreateAccountDevicesScreen(CGXAPICore *core) {
    return [[[CGXAccountDevicesController alloc] initWithCore:core navigator:nil title:CGXL(@"Devices and sessions")] autorelease];
}
