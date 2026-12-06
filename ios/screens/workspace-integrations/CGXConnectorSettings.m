#import "CGXConnectorSettings.h"
#import "../common/CGXSettingsMutation.h"
#import "../common/CGXSettingsFormController.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../common/CGXActionSheet.h"
#import "../common/CGXChatModelDelegate.h"
#import "../common/CGXAccountFeatureForm.h"
#import "../settings/CGXFeatureSettingsPresentation.h"
#import "CGXHUD.h"

@interface CGXPermissionScreen : CGXAccountFeatureForm { NSString *_linkId; }
- (id)initWithCore:(CGXAPICore *)core linkId:(NSString *)linkId title:(NSString *)title;
@end
@implementation CGXPermissionScreen
- (id)initWithCore:(CGXAPICore *)core linkId:(NSString *)linkId title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nil title:title])) _linkId = [linkId copy];
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.permissions.table"; }
- (NSString *)readOp { return _linkId ? @"connectors.permissions.get" : @"connectors.permissions.default.get"; }
- (NSString *)writeOp { return _linkId ? @"connectors.permissions.set" : @"connectors.permissions.default.set"; }
- (void)load { [_read perform:[self readOp] parameters:(_linkId ? @{@"linkId": _linkId} : @{})]; [self render]; }
- (id)current {
    NSDictionary *s = _read.result;
    if (_linkId && [s[@"usingDefault"] isEqual:@YES]) return NSNull.null;
    return s[@"policy"] ?: NSNull.null;
}
- (NSString *)explain:(id)p {
    if (p == NSNull.null) { NSString *d = CGXPolicyLabel(_read.result[@"defaultPolicy"]); return [_read.result[@"defaultPolicy"] isKindOfClass:NSString.class] && d ? [NSString stringWithFormat:CGXL(@"Your default: %@"), d] : nil; }
    if ([p isEqual:@"always_ask"]) return CGXL(@"Apps ask you before every action.");
    if ([p isEqual:@"ask_before_writes"]) return CGXL(@"Apps ask before they change or send anything.");
    if ([p isEqual:@"review_important_actions"]) return CGXL(@"Apps ask you to review important actions.");
    if ([p isEqual:@"full_access"]) return CGXL(@"Apps act without asking. Use only with apps you trust.");
    return nil;
}
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; CGXFormSection *sec;
    if (_read.result) {
        BOOL write = CGXAccountFeatureAvailable(_core, [self writeOp]); id cur = [self current];
        NSMutableArray *policies = [NSMutableArray arrayWithArray:(_linkId ? CGXLinkPolicies() : CGXDefaultPolicies())];
        if (![policies containsObject:cur]) [policies addObject:cur]; // e.g. full access set elsewhere: shown, not offered
        for (id p in policies) {
            NSString *label = CGXPolicyLabel(p); if (!label) continue;
            CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:label]; r.subtitle = [self explain:p]; r.checked = [p isEqual:cur];
            BOOL offered = write && (_linkId ? [CGXLinkPolicies() containsObject:p] : [CGXDefaultPolicies() containsObject:p]);
            r.enabled = offered; r.userInfo = offered ? @{@"policy": p} : nil;
            r.identifier = [@"chat.permissions." stringByAppendingString:(p == NSNull.null ? @"default" : p)]; [rows addObject:r];
        }
        sec = [CGXFormSection sectionWithTitle:CGXL(@"When apps act for you") rows:rows];
        sec.footer = !write ? CGXWriteAvailableOnWebNote() : _linkId ? CGXL(@"Applies to this connection only.") : CGXL(@"Applies to apps that do not have their own setting.");
    } else { [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.permissions"]; sec = [CGXFormSection sectionWithTitle:nil rows:rows]; }
    self.sections = @[sec];
}
- (void)save:(id)policy {
    NSDictionary *p = _linkId ? CGXLinkPolicyParameters(_linkId, policy) : CGXDefaultPolicyParameters(policy);
    NSString *intent = [NSString stringWithFormat:@"%@:%@", [self writeOp], _linkId ?: @"default"];
    CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, [self writeOp], p, intent, @"connectors.operation.reconcile", CGXL(@"Saved."), ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [self load]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if (![row.userInfo isKindOfClass:NSDictionary.class] || !row.userInfo[@"policy"]) { [super form:f didSelectRow:row]; return; }
    id p = row.userInfo[@"policy"]; [self render]; // the check moves only after a confirmed change
    if ([p isEqual:[self current]]) return;
    if ([p isEqual:@"full_access"]) {
        CGXConfirm(CGXSettingsHUDView(self), CGXL(@"With full access, this app acts for you without asking, including changing and sending things. Allow full access?"), CGXL(@"Allow full access"), YES, ^{ [self save:p]; });
        return;
    }
    NSString *t = p == NSNull.null ? CGXL(@"Use your default setting for this connection?") : _linkId ? [NSString stringWithFormat:CGXL(@"Use «%@» for this connection?"), row.title]
                : [NSString stringWithFormat:CGXL(@"Use «%@» for all apps without their own setting?"), row.title];
    CGXConfirm(CGXSettingsHUDView(self), t, CGXL(@"Change"), NO, ^{ [self save:p]; });
}
- (void)dealloc { [_linkId release]; [super dealloc]; }
@end

#pragma mark - Connector connection state and links

@interface CGXConnectorScreen : CGXAccountFeatureForm { NSString *_connectorId; }
- (id)initWithCore:(CGXAPICore *)core connectorId:(NSString *)connectorId;
@end
@implementation CGXConnectorScreen
- (id)initWithCore:(CGXAPICore *)core connectorId:(NSString *)cid {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Connection")])) _connectorId = [cid copy];
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.connector.table"; }
- (void)load { [_read perform:@"connectors.settings.get" parameters:@{@"connectorId": _connectorId}]; [self render]; }
- (void)render {
    NSDictionary *c = [_read.result isKindOfClass:NSDictionary.class] ? _read.result : nil; NSMutableArray *sections = [NSMutableArray array], *rows = [NSMutableArray array];
    if (!c) { [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.connector"]; self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; return; }
    if (CGXText(c[@"name"], nil)) self.title = c[@"name"];
    NSArray *facts = @[@[CGXL(@"Status"), c[@"status"] ?: NSNull.null, @"status"], @[CGXL(@"Sign-in"), c[@"authStatus"] ?: NSNull.null, @"auth"], @[CGXL(@"Sync"), c[@"syncStatus"] ?: NSNull.null, @"sync"]];
    for (NSArray *f in facts) { NSString *v = CGXServiceLabel(f[1]); if (v) [rows addObject:[self value:f[0] value:v info:nil identifier:[@"chat.connector." stringByAppendingString:f[2]]]]; }
    if ([c[@"privacyControl"] isKindOfClass:NSString.class] && CGXPolicyLabel(c[@"privacyControl"])) [rows addObject:[self value:CGXL(@"Permissions") value:CGXPolicyLabel(c[@"privacyControl"]) info:nil identifier:@"chat.connector.policy"]];
    if ([c[@"adminDisabled"] isEqual:@YES]) [rows addObject:[self note:CGXL(@"Your admin turned this app off.")]];
    if (rows.count) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    NSMutableArray *links = [NSMutableArray array]; NSUInteger n = 0;
    BOOL perm = CGXAccountFeatureAvailable(_core, @"connectors.permissions.get"), disc = CGXAccountFeatureAvailable(_core, @"connectors.disconnect");
    for (NSDictionary *l in c[@"links"]) {
        if (![l isKindOfClass:NSDictionary.class] || !CGXText(l[@"id"], nil)) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:[NSString stringWithFormat:CGXL(@"Connection %lu"), (unsigned long)++n]];
        r.subtitle = CGXServiceLabel(l[@"authStatus"]); r.value = CGXPolicyLabel(l[@"privacyControl"]); r.glyph = @"link"; r.tile = CGXTileBlue;
        BOOL act = perm || disc; r.enabled = act; r.disclosure = act; r.userInfo = act ? @{@"link": l} : nil; r.identifier = @"chat.connector.link"; [links addObject:r];
    }
    if (links.count) { CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Connected accounts") rows:links]; if (!perm && !disc) s.footer = CGXWriteAvailableOnWebNote(); [sections addObject:s]; }
    else [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Connected accounts") rows:@[[self note:CGXL(@"No accounts are connected.")]]]];
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSDictionary *l = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"link"] : nil;
    if (!l) { [super form:f didSelectRow:row]; return; }
    NSMutableArray *buttons = [NSMutableArray array];
    BOOL perm = CGXAccountFeatureAvailable(_core, @"connectors.permissions.get"), disc = CGXAccountFeatureAvailable(_core, @"connectors.disconnect");
    if (perm) [buttons addObject:CGXL(@"Permissions")];
    NSString *name = CGXText(_read.result[@"name"], CGXL(@"this app")), *title = row.title;
    CGXShowActionSheet(CGXSettingsHUDView(self), title, buttons, disc ? CGXL(@"Disconnect") : nil, ^(NSInteger i, NSString *t) {
        (void)t;
        if (i == 0 && perm) { [self.navigationController pushViewController:[[[CGXPermissionScreen alloc] initWithCore:_core linkId:l[@"id"] title:title] autorelease] animated:YES]; return; }
        if (i != -2) return;
        CGXConfirm(CGXSettingsHUDView(self), [NSString stringWithFormat:CGXL(@"Disconnect this account from «%@»? ChatGPT can no longer use it until you connect it again on the web."), name], CGXL(@"Disconnect"), YES, ^{
            CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"connectors.disconnect", CGXDisconnectParameters(l[@"id"]), [@"connectors.disconnect:" stringByAppendingString:l[@"id"]],
                             @"connectors.operation.reconcile", CGXL(@"Disconnected."), ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [self load]; });
        });
    });
}
- (void)dealloc { [_connectorId release]; [super dealloc]; }
@end

#pragma mark - App detail

@interface CGXAppScreen : CGXAccountFeatureForm { NSDictionary *_plugin; void (^_changed)(void); }
- (id)initWithCore:(CGXAPICore *)core plugin:(NSDictionary *)plugin changed:(void (^)(void))changed;
@end
@implementation CGXAppScreen
- (id)initWithCore:(CGXAPICore *)core plugin:(NSDictionary *)plugin changed:(void (^)(void))changed {
    if ((self = [super initWithCore:core navigator:nil title:CGXText(plugin[@"name"], CGXL(@"App"))])) { _plugin = [plugin copy]; _changed = [changed copy]; }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.app.table"; }
- (void)load { if (CGXAccountFeatureAvailable(_core, @"connectors.get")) [_read perform:@"connectors.get" parameters:@{@"pluginId": _plugin[@"id"]}]; [self render]; }
- (NSDictionary *)plugin { return [_read.result isKindOfClass:NSDictionary.class] ? _read.result : _plugin; }
- (NSString *)operationOf:(NSString *)a { return @{@"install": @"connectors.install", @"enable": @"connectors.enable", @"disable": @"connectors.disable", @"remove": @"connectors.remove"}[a]; }
- (void)render {
    NSDictionary *p = [self plugin]; NSMutableArray *sections = [NSMutableArray array];
    CGXFormRow *head = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(p[@"name"], CGXL(@"App"))];
    head.subtitle = CGXText(p[@"description"], nil); head.glyph = @"apps"; head.tile = CGXTilePurple; head.enabled = NO; head.identifier = @"chat.app.name";
    NSMutableArray *top = [NSMutableArray arrayWithObject:head];
    [self addStateOf:_read to:top empty:nil hasItems:YES identifier:@"chat.app"];
    [sections addObject:[CGXFormSection sectionWithTitle:nil rows:top]];
    NSMutableArray *facts = [NSMutableArray array];
    [facts addObject:[self value:CGXL(@"Installed") value:CGXSettingYesNo(p[@"installed"]) info:nil identifier:@"chat.app.installed"]];
    if ([p[@"installed"] isEqual:@YES]) [facts addObject:[self value:CGXL(@"Turned on") value:CGXSettingYesNo(p[@"enabled"]) info:nil identifier:@"chat.app.enabled"]];
    if (CGXServiceLabel(p[@"status"])) [facts addObject:[self value:CGXL(@"Availability") value:CGXServiceLabel(p[@"status"]) info:nil identifier:@"chat.app.status"]];
    if (CGXServiceLabel(p[@"installationPolicy"])) [facts addObject:[self value:CGXL(@"Installation") value:CGXServiceLabel(p[@"installationPolicy"]) info:nil identifier:@"chat.app.policy"]];
    CGXFormSection *state = [CGXFormSection sectionWithTitle:nil rows:facts];
    if ([p[@"requiresLocalExecutor"] isEqual:@YES]) state.footer = CGXL(@"This app needs a ChatGPT app on a computer. It is not available on iPhone.");
    [sections addObject:state];
    // Actions on fresh state only: after connectors.get when it is callable (the list row may be old).
    NSMutableArray *acts = [NSMutableArray array]; BOOL closed = NO;
    BOOL fresh = !CGXAccountFeatureAvailable(_core, @"connectors.get") || (_read.result && !_read.busy);
    NSDictionary *titles = @{@"install": CGXL(@"Install"), @"enable": CGXL(@"Turn on"), @"disable": CGXL(@"Turn off"), @"remove": CGXL(@"Remove")};
    if (fresh) for (NSString *a in CGXAppActions(p)) {
        if (!CGXAccountFeatureAvailable(_core, [self operationOf:a])) { closed = YES; continue; }
        CGXFormRow *r = [self button:titles[a] info:@{@"action": a} identifier:[@"chat.app." stringByAppendingString:a]]; r.destructive = [a isEqual:@"remove"]; [acts addObject:r];
    }
    if (acts.count || closed) { CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:acts]; if (closed) s.footer = CGXWriteAvailableOnWebNote(); [sections addObject:s]; }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSString *a = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"action"] : nil;
    if (!a) { [super form:f didSelectRow:row]; return; }
    NSDictionary *p = [self plugin], *m = CGXAppMutation(a, p); if (!m) return;
    NSString *name = CGXText(p[@"name"], CGXL(@"this app"));
    NSDictionary *ask = @{@"install": [NSString stringWithFormat:CGXL(@"Install «%@»? ChatGPT can then use it in your chats."), name],
                          @"enable": [NSString stringWithFormat:CGXL(@"Turn on «%@»? ChatGPT can then use it in your chats."), name],
                          @"disable": [NSString stringWithFormat:CGXL(@"Turn off «%@»? ChatGPT stops using it until you turn it on again."), name],
                          @"remove": [NSString stringWithFormat:CGXL(@"Remove «%@» from your apps? ChatGPT can no longer use it."), name]};
    NSDictionary *done = @{@"install": CGXL(@"App installed."), @"enable": CGXL(@"App turned on."), @"disable": CGXL(@"App turned off."), @"remove": CGXL(@"App removed.")};
    CGXConfirm(CGXSettingsHUDView(self), ask[a], row.title, [a isEqual:@"remove"], ^{
        CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, m[@"operation"], m[@"parameters"], m[@"intent"], @"connectors.operation.reconcile", done[a], ^(NSString *o, NSDictionary *r) {
            (void)o; (void)r; [self load]; if (_changed) _changed();
        });
    });
}
- (void)dealloc { [_plugin release]; [_changed release]; [super dealloc]; }
@end

#pragma mark - Apps

#pragma mark - Connections (connectors.installed with includeConnections → connection settings)

// The service's real connections (source connector IDs, never guessed from an app ID). Read on open
// only; its own error and «Read again»; leaving cancels the read (CGXAccountFeatureForm owns the call).
@interface CGXConnectionsScreen : CGXAccountFeatureForm
@end
@implementation CGXConnectionsScreen
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.connections.table"; }
- (void)load { [_read perform:@"connectors.installed" parameters:CGXConnectionsParameters()]; [self render]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; NSArray *list = _read.error ? @[] : CGXConnections(_read.result); NSUInteger n = 0;
    for (NSDictionary *c in list) {
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(c[@"name"], [NSString stringWithFormat:CGXL(@"Connection %lu"), (unsigned long)++n])];
        r.subtitle = CGXServiceLabel(c[@"authStatus"]);
        r.value = CGXPolicyLabel(c[@"privacyControl"]); r.glyph = @"link"; r.tile = CGXTileBlue; r.identifier = @"chat.connections.row";
        BOOL open = CGXAccountFeatureAvailable(_core, @"connectors.settings.get"); r.disclosure = open; r.enabled = open; r.userInfo = open ? @{@"connection": c} : nil; [rows addObject:r];
    }
    [self addStateOf:_read to:rows empty:CGXL(@"No accounts are connected.") hasItems:list.count > 0 identifier:@"chat.connections"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if (list.count) s.footer = CGXL(@"Accounts of other services that your apps use. Open one to see its state, permissions or disconnect it.");
    self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSDictionary *c = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"connection"] : nil;
    if (!c) { [super form:f didSelectRow:row]; return; }
    UIViewController *v = CGXCreateConnectorSettings(_core, c[@"connectorId"]); if (v) [self.navigationController pushViewController:v animated:YES];
}
@end

@interface CGXAppsScreen : CGXAccountFeatureForm { CGXOperationPager *_catalog, *_installed; NSString *_query, *_searched; BOOL _dirty; }
@end
@implementation CGXAppsScreen
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.apps.table"; }
- (void)viewWillAppear:(BOOL)a { if (_dirty && _loaded) { _dirty = NO; [self load]; } [super viewWillAppear:a]; }
- (void)load {
    if (!_installed && CGXAccountFeatureAvailable(_core, @"connectors.installed")) _installed = [self pager:@"connectors.installed" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
    if (!_catalog && CGXAccountFeatureAvailable(_core, @"connectors.catalog")) _catalog = [self pager:@"connectors.catalog" parameters:CGXAppsCatalogParameters(_searched) tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];
    [_installed reload]; [_catalog reload]; [self render];
}
- (CGXFormRow *)row:(NSDictionary *)p {
    CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXText(p[@"name"], CGXL(@"App"))];
    r.subtitle = CGXText(p[@"description"], nil); r.glyph = @"apps"; r.tile = CGXTilePurple;
    if ([p[@"installed"] isEqual:@YES]) r.value = [p[@"enabled"] isEqual:@YES] ? CGXL(@"On") : CGXL(@"Off");
    r.userInfo = @{@"plugin": p}; r.disclosure = YES; r.identifier = @"chat.apps.row"; return r;
}
- (NSString *)trimmed { return [_query ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }
- (void)render {
    NSMutableArray *sections = [NSMutableArray array];
    if (_catalog) {
        CGXFormRow *q = [CGXFormRow rowWithKind:CGXFormRowText title:CGXL(@"Search")]; q.text = _query; q.placeholder = CGXL(@"Search apps"); q.maxLength = 240; q.identifier = @"chat.apps.search";
        NSMutableArray *rows = [NSMutableArray arrayWithObject:q];
        if (![[self trimmed] isEqual:_searched ?: @""]) [rows addObject:[self button:([self trimmed].length ? CGXL(@"Search") : CGXL(@"Show all apps")) info:@"search" identifier:@"chat.apps.search.go"]];
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:rows]];
    }
    if (CGXAccountFeaturesAvailable(_core, @[@"connectors.installed", @"connectors.settings.get"]) && !_searched.length) {
        CGXFormRow *c = [CGXFormRow rowWithKind:CGXFormRowValue title:CGXL(@"Connections")]; c.glyph = @"link"; c.tile = CGXTileBlue; c.disclosure = YES; c.userInfo = @"connections"; c.identifier = @"chat.apps.connections";
        [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[c]]];
    }
    if (_installed && !_searched.length) {
        NSMutableArray *rows = [NSMutableArray array]; for (NSDictionary *p in _installed.items) [rows addObject:[self row:p]];
        [self addStateOfPager:_installed to:rows empty:CGXL(@"No apps are installed.") identifier:@"chat.apps.installed"];
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Installed") rows:rows]];
    }
    if (_catalog) {
        NSMutableArray *rows = [NSMutableArray array]; for (NSDictionary *p in _catalog.items) [rows addObject:[self row:p]];
        [self addStateOfPager:_catalog to:rows empty:(_searched.length ? CGXL(@"Nothing found.") : CGXL(@"The service returned no apps.")) identifier:@"chat.apps.catalog"];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:(_searched.length ? CGXL(@"Results") : CGXL(@"All apps")) rows:rows];
        s.footer = CGXL(@"Apps let ChatGPT use other services in your chats. Open an app to see what you can do with it.");
        [sections addObject:s];
    }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didChangeTextOfRow:(CGXFormRow *)row { (void)f; [_query release]; _query = [row.text copy]; [self render]; }
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    if ([row.userInfo isEqual:@"connections"]) { [self.navigationController pushViewController:[[[CGXConnectionsScreen alloc] initWithCore:_core navigator:nil title:CGXL(@"Connections")] autorelease] animated:YES]; return; }
    if ([row.userInfo isEqual:@"search"]) {
        NSDictionary *p = CGXAppsCatalogParameters([self trimmed]); if (!p) return;
        [self endEditing]; [_searched release]; _searched = [p[@"query"] copy];
        _catalog.parameters = p; [_catalog reload]; [self render]; return; // one explicit search per tap
    }
    NSDictionary *p = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"plugin"] : nil;
    if (!p) { [super form:f didSelectRow:row]; return; }
    CGXAppScreen *d = [[[CGXAppScreen alloc] initWithCore:_core plugin:p changed:^{ _dirty = YES; }] autorelease];
    [self.navigationController pushViewController:d animated:YES];
}
- (void)dealloc { [_query release]; [_searched release]; [super dealloc]; }
@end
UIViewController *CGXCreateConnectorSettings(CGXAPICore *core, NSString *connectorId) {
    if (![connectorId isKindOfClass:NSString.class] || !connectorId.length || connectorId.length > 256 || !CGXAccountFeatureAvailable(core, @"connectors.settings.get")) return nil;
    return [[[CGXConnectorScreen alloc] initWithCore:core connectorId:connectorId] autorelease];
}

UIViewController *CGXCreateAppsSettings(CGXAPICore *core) {
    return [[[CGXAppsScreen alloc] initWithCore:core navigator:nil title:CGXL(@"Apps")] autorelease];
}
UIViewController *CGXCreateAppPermissionsSettings(CGXAPICore *core) {
    return [[[CGXPermissionScreen alloc] initWithCore:core linkId:nil title:CGXL(@"App permissions")] autorelease];
}
