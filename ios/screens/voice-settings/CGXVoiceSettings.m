#import "CGXVoiceSettings.h"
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

@interface CGXVoiceLanguageScreen : CGXAccountFeatureForm { NSString *_current; void (^_changed)(void); }
- (id)initWithCore:(CGXAPICore *)core current:(NSString *)current changed:(void (^)(void))changed;
@end
@implementation CGXVoiceLanguageScreen
- (id)initWithCore:(CGXAPICore *)core current:(NSString *)current changed:(void (^)(void))changed {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Language")])) { _current = [current copy]; _changed = [changed copy]; }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.voice.languages"; }
- (void)load { [_read perform:@"voice.languages.list" parameters:@{}]; [self render]; }
- (void)render {
    NSMutableArray *rows = [NSMutableArray array]; BOOL write = CGXAccountFeatureAvailable(_core, @"voice.languages.select");
    for (NSDictionary *l in CGXVoiceLanguages(_read.result, [NSLocale currentLocale])) {
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:l[@"title"]]; r.checked = [l[@"id"] isEqual:_current];
        r.enabled = write; r.userInfo = write ? @{@"language": l[@"id"]} : nil; r.identifier = @"chat.voice.language"; [rows addObject:r];
    }
    BOOL has = rows.count > 0;
    [self addStateOf:_read to:rows empty:CGXL(@"No languages are available.") hasItems:has identifier:@"chat.voice.languages"];
    CGXFormSection *s = [CGXFormSection sectionWithTitle:nil rows:rows];
    if (has) s.footer = write ? CGXL(@"The language you speak in voice conversations. Automatic lets ChatGPT detect it.") : CGXWriteAvailableOnWebNote();
    self.sections = @[s];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSString *lang = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"language"] : nil;
    if (!lang) { [super form:f didSelectRow:row]; return; }
    [self render]; if ([lang isEqual:_current]) return;
    CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"voice.languages.select", CGXVoiceLanguageParameters(lang, _read.result), @"voice.languages.select:account",
                     @"configuration.operation.reconcile", CGXL(@"Language saved."), ^(NSString *o, NSDictionary *r) {
        (void)r; if ([o isEqual:@"confirmed"]) { [_current release]; _current = [lang copy]; }
        if (_changed) _changed(); [self render];
    });
}
- (void)dealloc { [_current release]; [_changed release]; [super dealloc]; }
@end

#pragma mark - Voice

@interface CGXVoiceScreen : CGXAccountFeatureForm { CGXScopedOperation *_catalog, *_modes, *_preview, *_status; NSDictionary *_catalogFor, *_playback; NSString *_sampleName; NSTimer *_timer; BOOL _dirty; }
@end
@implementation CGXVoiceScreen
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super initWithCore:core navigator:nav title:title])) {
        _catalog = [[self call] retain]; _modes = [[self call] retain]; _preview = [[self call] retain]; _status = [[self call] retain];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(background:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.voice.table"; }
- (void)viewWillAppear:(BOOL)a { if (_dirty && _loaded) { _dirty = NO; [self load]; } [super viewWillAppear:a]; }
- (void)viewWillDisappear:(BOOL)a { [super viewWillDisappear:a]; [self stopSample]; }
- (void)background:(NSNotification *)n { (void)n; [self stopSample]; [self render]; }
- (NSDictionary *)settings { return [_read.result isKindOfClass:NSDictionary.class] ? _read.result : nil; }
- (BOOL)voiceOff { return [[self settings][@"voiceEnabled"] isEqual:@NO]; }
- (void)load {
    [_catalogFor release]; _catalogFor = nil;
    [_read perform:@"voice.settings.get" parameters:@{}];
    if (CGXAccountFeatureAvailable(_core, @"voice.modes.list")) [_modes perform:@"voice.modes.list" parameters:@{}];
    [self render];
}
- (void)chatModelDidChange:(id)m {
    // The voices depend on the account's mode and language: read them once the settings arrived.
    NSDictionary *want = m == _read ? CGXVoiceCatalogParameters([self settings]) : nil;
    if (want && ![want isEqual:_catalogFor] && CGXAccountFeatureAvailable(_core, @"voice.catalog.list")) { [_catalogFor release]; _catalogFor = [want copy]; [_catalog perform:@"voice.catalog.list" parameters:want]; }
    if (m == _preview || m == _status) {
        CGXScopedOperation *c = m; NSDictionary *r = [c.result isKindOfClass:NSDictionary.class] ? c.result : nil;
        if (r && !c.busy) { [_playback release]; _playback = [r copy]; }
        if (c.error && !c.busy) { [_playback release]; _playback = nil; CGXSay(CGXSettingsHUDView(self), CGXOperationErrorText(c.error)); }
        BOOL playing = [_playback[@"state"] isEqual:@"playing"] || [_playback[@"state"] isEqual:@"paused"];
        if (playing && !_timer && CGXAccountFeatureAvailable(_core, @"voice.preview.status")) _timer = [[NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick:) userInfo:nil repeats:YES] retain];
        if (!playing && !c.busy) [self stopTimer];
    }
    [super chatModelDidChange:m];
}
- (void)tick:(NSTimer *)t { (void)t; if (!_status.busy && !_preview.busy) [_status perform:@"voice.preview.status" parameters:@{}]; }
- (void)stopTimer { [_timer invalidate]; [_timer release]; _timer = nil; }
- (void)stopSample {
    BOOL active = _preview.busy || [_playback[@"state"] isEqual:@"playing"] || [_playback[@"state"] isEqual:@"paused"];
    [self stopTimer]; [_preview cancel]; [_status cancel];
    if (active && CGXAccountFeatureAvailable(_core, @"voice.preview.stop")) [_core perform:@"voice.preview.stop" parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) { (void)r; (void)e; }];
    [_playback release]; _playback = nil;
}
- (void)render {
    NSDictionary *s = [self settings], *cat = [_catalog.result isKindOfClass:NSDictionary.class] ? _catalog.result : nil;
    NSMutableArray *sections = [NSMutableArray array]; BOOL off = [self voiceOff];
    if (!s) { NSMutableArray *rows = [NSMutableArray array]; [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.voice"]; self.sections = @[[CGXFormSection sectionWithTitle:nil rows:rows]]; return; }
    if (off) [sections addObject:[CGXFormSection sectionWithTitle:nil rows:@[[self note:CGXL(@"Voice is turned off for this account.")]]]];
    // Voices of the current mode and language.
    NSMutableArray *voices = [NSMutableArray array]; NSString *selected = CGXText(cat[@"selectedVoiceId"], CGXText(s[@"voiceId"], nil));
    BOOL select = !off && CGXAccountFeatureAvailable(_core, @"voice.catalog.select"), sample = CGXAccountFeatureAvailable(_core, @"voice.preview.start");
    for (NSDictionary *v in cat[@"items"]) {
        if (![v isKindOfClass:NSDictionary.class] || !CGXText(v[@"id"], nil)) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:CGXText(v[@"name"], CGXL(@"Voice"))];
        NSString *accent = CGXText(v[@"accent"], nil), *desc = CGXText(v[@"description"], nil);
        r.subtitle = accent && desc ? [NSString stringWithFormat:@"%@ · %@", desc, accent] : (desc ?: accent);
        r.checked = [v[@"id"] isEqual:selected];
        BOOL act = select || (sample && [v[@"previewAvailable"] isEqual:@YES]); r.enabled = act; r.userInfo = act ? @{@"voice": v} : nil; r.identifier = @"chat.voice.voice"; [voices addObject:r];
    }
    BOOL has = voices.count > 0;
    if (CGXAccountFeatureAvailable(_core, @"voice.catalog.list")) [self addStateOf:_catalog to:voices empty:CGXL(@"No voices for this mode and language.") hasItems:has identifier:@"chat.voice.voices"];
    if (voices.count) { CGXFormSection *v = [CGXFormSection sectionWithTitle:CGXL(@"Voice") rows:voices]; if (has && !select && !off) v.footer = CGXWriteAvailableOnWebNote(); [sections addObject:v]; }
    // The sample that is playing (read back through voice.preview.status).
    NSString *playing = CGXPlaybackText(_playback);
    if (playing || _preview.busy) {
        CGXFormRow *p = [self value:(_sampleName ?: CGXL(@"Sample")) value:(playing ?: CGXL(@"Loading…")) info:nil identifier:@"chat.voice.sample"]; p.glyph = @"speaker"; p.tile = CGXTileOrange;
        NSMutableArray *rows = [NSMutableArray arrayWithObject:p];
        if (CGXAccountFeatureAvailable(_core, @"voice.preview.stop")) [rows addObject:[self button:CGXL(@"Stop") info:@"stop" identifier:@"chat.voice.sample.stop"]];
        [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Sample") rows:rows]];
    }
    // Voice mode.
    NSMutableArray *modes = [NSMutableArray array]; BOOL modeWrite = !off && CGXAccountFeatureAvailable(_core, @"voice.modes.select");
    for (NSDictionary *m in _modes.result[@"items"]) {
        NSString *name = [m isKindOfClass:NSDictionary.class] ? CGXVoiceModeName(m[@"id"]) : nil; if (!name) continue;
        CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowCheck title:name]; r.checked = [m[@"current"] isEqual:@YES];
        r.enabled = modeWrite; r.userInfo = modeWrite ? @{@"mode": m[@"id"]} : nil; r.identifier = [@"chat.voice.mode." stringByAppendingString:m[@"id"]]; [modes addObject:r];
    }
    if (!modes.count && CGXVoiceModeName(s[@"mode"])) [modes addObject:[self value:CGXL(@"Voice mode") value:CGXVoiceModeName(s[@"mode"]) info:nil identifier:@"chat.voice.mode"]];
    else if (!modes.count) [self addStateOf:_modes to:modes empty:nil hasItems:NO identifier:@"chat.voice.modes"];
    if (modes.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Voice mode") rows:modes]];
    // Language (its own list screen).
    NSString *lang = CGXVoiceLanguageName(s[@"language"], [NSLocale currentLocale]) ?: CGXL(@"Unknown");
    BOOL langs = CGXAccountFeatureAvailable(_core, @"voice.languages.list") && CGXText(s[@"language"], nil);
    CGXFormSection *l = [CGXFormSection sectionWithTitle:nil rows:@[[self value:CGXL(@"Language") value:lang info:(langs ? @"language" : nil) identifier:@"chat.voice.language"]]];
    l.footer = CGXL(@"ChatGPT X has no voice conversations. These settings are saved to your ChatGPT account and apply in other ChatGPT apps.");
    [sections addObject:l];
    self.sections = sections;
}
- (void)play:(NSDictionary *)v {
    NSDictionary *p = CGXVoicePreviewParameters(_catalog.result, v[@"id"]); if (!p) return;
    [self stopSample];
    [_sampleName release]; _sampleName = [CGXText(v[@"name"], nil) copy];
    [_preview perform:@"voice.preview.start" parameters:p]; [self render];
}
- (void)useVoice:(NSDictionary *)v {
    CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"voice.catalog.select", CGXVoiceSelectParameters(_catalog.result, v[@"id"]), @"voice.catalog.select:account",
                     @"configuration.operation.reconcile", CGXL(@"Voice saved."), ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [self load]; });
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    id info = row.userInfo;
    if ([info isEqual:@"stop"]) { [self stopSample]; [self render]; return; }
    if ([info isEqual:@"language"]) {
        UIViewController *c = [[[CGXVoiceLanguageScreen alloc] initWithCore:_core current:[self settings][@"language"] changed:^{ _dirty = YES; }] autorelease];
        [self.navigationController pushViewController:c animated:YES]; return;
    }
    if ([info isKindOfClass:NSDictionary.class] && info[@"mode"]) {
        [self render]; NSDictionary *p = CGXVoiceModeParameters(info[@"mode"], [self settings]);
        if (row.checked || !p) return;
        CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"voice.modes.select", p, @"voice.modes.select:account", @"configuration.operation.reconcile", CGXL(@"Voice mode saved."),
                         ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [self load]; });
        return;
    }
    NSDictionary *v = [info isKindOfClass:NSDictionary.class] ? info[@"voice"] : nil;
    if (!v) { [super form:f didSelectRow:row]; return; }
    [self render];
    NSMutableArray *buttons = [NSMutableArray array], *actions = [NSMutableArray array];
    if (!row.checked && ![self voiceOff] && CGXAccountFeatureAvailable(_core, @"voice.catalog.select")) { [buttons addObject:CGXL(@"Use this voice")]; [actions addObject:@"use"]; }
    if ([v[@"previewAvailable"] isEqual:@YES] && CGXAccountFeatureAvailable(_core, @"voice.preview.start")) { [buttons addObject:CGXL(@"Play sample")]; [actions addObject:@"play"]; }
    if (!buttons.count) return;
    CGXShowActionSheet(CGXSettingsHUDView(self), row.title, buttons, nil, ^(NSInteger i, NSString *t) {
        (void)t; if (i < 0 || (NSUInteger)i >= actions.count) return;
        if ([actions[(NSUInteger)i] isEqual:@"use"]) [self useVoice:v]; else [self play:v];
    });
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopTimer]; [_catalog release]; [_modes release]; [_preview release]; [_status release]; [_catalogFor release]; [_playback release]; [_sampleName release];
    [super dealloc];
}
@end

#pragma mark - Voice session (transcript, voice limits)

@interface CGXVoiceSessionScreen : CGXAccountFeatureForm { NSString *_session; CGXScopedOperation *_usage, *_set; }
- (id)initWithCore:(CGXAPICore *)core session:(NSString *)session;
@end
@implementation CGXVoiceSessionScreen
- (id)initWithCore:(CGXAPICore *)core session:(NSString *)session {
    if ((self = [super initWithCore:core navigator:nil title:CGXL(@"Voice conversation")])) { _session = [session copy]; _usage = [[self call] retain]; _set = [[self call] retain]; }
    return self;
}
- (void)viewDidLoad { [super viewDidLoad]; self.tableView.accessibilityIdentifier = @"chat.voice_session.table"; }
- (void)load {
    if (CGXAccountFeatureAvailable(_core, @"voice.transcript.get")) [_read perform:@"voice.transcript.get" parameters:@{@"sessionId": _session}];
    if (CGXAccountFeatureAvailable(_core, @"voice.usage.get")) [_usage perform:@"voice.usage.get" parameters:@{@"sessionId": _session}];
    [self render];
}
- (void)render {
    NSMutableArray *sections = [NSMutableArray array];
    NSDictionary *t = [_set.result isKindOfClass:NSDictionary.class] ? _set.result : [_read.result isKindOfClass:NSDictionary.class] ? _read.result : nil;
    if (CGXAccountFeatureAvailable(_core, @"voice.transcript.get")) {
        NSMutableArray *rows = [NSMutableArray array];
        if ([t[@"visible"] isKindOfClass:NSNumber.class]) {
            if (CGXAccountFeatureAvailable(_core, @"voice.transcript.set")) { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowSwitch title:CGXL(@"Show transcript")]; r.on = [t[@"visible"] boolValue]; r.enabled = !_set.busy; r.identifier = @"chat.voice_session.transcript"; [rows addObject:r]; }
            else [rows addObject:[self value:CGXL(@"Show transcript") value:CGXSettingYesNo(t[@"visible"]) info:nil identifier:@"chat.voice_session.transcript"]];
        } else [self addStateOf:_read to:rows empty:nil hasItems:NO identifier:@"chat.voice_session.transcript"];
        if (_set.error) [rows addObject:[self note:CGXOperationErrorText(_set.error)]];
        CGXFormSection *s = [CGXFormSection sectionWithTitle:CGXL(@"Transcript") rows:rows];
        if ([t[@"uiShown"] isEqual:@NO]) s.footer = CGXL(@"ChatGPT X shows no live voice screen. The transcript appears where the voice conversation is shown.");
        [sections addObject:s];
    }
    if (CGXAccountFeatureAvailable(_core, @"voice.usage.get")) {
        NSDictionary *u = [_usage.result isKindOfClass:NSDictionary.class] ? _usage.result : nil; NSArray *notices = CGXVoiceNotices(u);
        BOOL canSwitch = CGXAccountFeatureAvailable(_core, @"voice.usage.useStandard");
        for (NSDictionary *n in notices) {
            NSMutableArray *rows = [NSMutableArray array];
            if ([n[@"text"] length]) [rows addObject:[self note:n[@"text"]]];
            if ([n[@"hint"] length]) [rows addObject:[self note:n[@"hint"]]];
            if (n[@"resetsAfter"]) [rows addObject:[self value:CGXL(@"Resets") value:(CGXRelativeDate(n[@"resetsAfter"]) ?: n[@"resetsAfter"]) info:nil identifier:@"chat.voice_session.resets"]];
            if ([n[@"switchToStandard"] isEqual:@YES] && canSwitch) [rows addObject:[self button:CGXL(@"Switch to standard voice") info:@{@"notice": n[@"id"]} identifier:@"chat.voice_session.standard"]];
            NSString *title = [n[@"title"] length] ? n[@"title"] : ([n[@"kind"] isEqual:@"exceeded"] ? CGXL(@"Voice limit reached") : CGXL(@"Voice limit"));
            [sections addObject:[CGXFormSection sectionWithTitle:title rows:rows]];
        }
        if (!notices.count) {
            NSMutableArray *rows = [NSMutableArray array];
            if (![self addStateOf:_usage to:rows empty:nil hasItems:NO identifier:@"chat.voice_session.usage"] && u) [rows addObject:[self note:([u[@"observed"] isEqual:@YES] ? CGXL(@"No voice limit notices.") : CGXL(@"No voice limit information yet."))]];
            if (rows.count) [sections addObject:[CGXFormSection sectionWithTitle:CGXL(@"Voice limits") rows:rows]];
        }
    }
    self.sections = sections;
}
- (void)form:(CGXFormViewController *)f didToggleRow:(CGXFormRow *)row {
    (void)f; BOOL on = row.on; [self render]; // the switch moves when the result arrives
    [_set perform:@"voice.transcript.set" parameters:@{@"sessionId": _session, @"visible": @(on)}]; [self render];
}
- (void)form:(CGXFormViewController *)f didSelectRow:(CGXFormRow *)row {
    NSString *notice = [row.userInfo isKindOfClass:NSDictionary.class] ? row.userInfo[@"notice"] : nil;
    if (!notice) { [super form:f didSelectRow:row]; return; }
    CGXConfirm(CGXSettingsHUDView(self), CGXL(@"Switch to standard voice? Your voice mode setting changes to Standard."), CGXL(@"Switch to standard voice"), NO, ^{
        CGXRunSettingsMutation(CGXSettingsHUDView(self), _core, @"voice.usage.useStandard", @{@"sessionId": _session, @"noticeId": notice}, [@"voice.usage.useStandard:" stringByAppendingString:_session],
                         @"configuration.operation.reconcile", CGXL(@"Switched to standard voice."), ^(NSString *o, NSDictionary *r) { (void)o; (void)r; [self load]; });
    });
}
- (void)dealloc { [_session release]; [_usage release]; [_set release]; [super dealloc]; }
@end
UIViewController *CGXCreateVoiceSession(CGXAPICore *core, NSString *conversationId) {
    id<CGXAccountFeatureHost> host = CGXCurrentAccountFeatureHost();
    if (!(CGXAccountFeatureAvailable(core, @"voice.transcript.get") || CGXAccountFeatureAvailable(core, @"voice.usage.get")) || ![host respondsToSelector:@selector(chatVoiceSessionIdForConversation:)]) return nil;
    NSString *session = [host chatVoiceSessionIdForConversation:conversationId];
    if (![session isKindOfClass:NSString.class] || !session.length || session.length > 36) return nil;
    return [[[CGXVoiceSessionScreen alloc] initWithCore:core session:session] autorelease];
}

UIViewController *CGXCreateVoicePreferences(CGXAPICore *core) {
    return [[[CGXVoiceScreen alloc] initWithCore:core navigator:nil title:CGXL(@"Voice")] autorelease];
}
