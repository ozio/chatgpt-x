#import "CGXGalleryScenario.h"
#import "CGXTheme.h"

NSString *const CGXGalleryScenarioDidChangeNotification = @"CGXGalleryScenarioDidChangeNotification";
static NSString *const CGXGalleryScenarioKey = @"RCGalleryScenario";
static NSString *const CGXGalleryLegacyStageKey = @"RCFeatureStage"; // read only, never written here
static NSString *const CGXGalleryDefaultScenario = @"media";
static NSString *gScenario = nil;

// Each scenario lists every capability it shows. Lists are independent: a
// scenario may drop something another one has. Terminated by CGXGalleryCapCount.
static const CGXGalleryCapability kCore[] = { CGXGalleryCapCount };

static const CGXGalleryCapability kText[] = {
    CGXGalleryCapMarkdown, CGXGalleryCapHoldMenu, CGXGalleryCapSafeRetry, CGXGalleryCapStop, CGXGalleryCapDictation,
    CGXGalleryCapCount };

static const CGXGalleryCapability kMedia[] = {
    CGXGalleryCapMarkdown, CGXGalleryCapHoldMenu, CGXGalleryCapSafeRetry, CGXGalleryCapStop, CGXGalleryCapDictation,
    CGXGalleryCapModelPicker, CGXGalleryCapTemporaryChat, CGXGalleryCapEditMessage, CGXGalleryCapAttachments,
    CGXGalleryCapWebSearch, CGXGalleryCapChatSearch, CGXGalleryCapAnswerActions, CGXGalleryCapReasoning,
    CGXGalleryCapVoice, CGXGalleryCapDictationRecovery, CGXGalleryCapTranslate, CGXGalleryCapFileDownloads,
    CGXGalleryCapCount };

static const CGXGalleryCapability kTools[] = {
    CGXGalleryCapMarkdown, CGXGalleryCapHoldMenu, CGXGalleryCapSafeRetry, CGXGalleryCapStop, CGXGalleryCapDictation,
    CGXGalleryCapModelPicker, CGXGalleryCapTemporaryChat, CGXGalleryCapEditMessage, CGXGalleryCapAttachments,
    CGXGalleryCapWebSearch, CGXGalleryCapChatSearch, CGXGalleryCapAnswerActions, CGXGalleryCapReasoning,
    CGXGalleryCapVoice, CGXGalleryCapDictationRecovery, CGXGalleryCapTranslate, CGXGalleryCapFileDownloads,
    CGXGalleryCapCopyCode, CGXGalleryCapReadAloud, CGXGalleryCapSharing, CGXGalleryCapContinueAnswer,
    CGXGalleryCapExpandComposer, CGXGalleryCapLiveDictation, CGXGalleryCapRichParts, CGXGalleryCapLibrary,
    CGXGalleryCapProjects, CGXGalleryCapChatManagement, CGXGalleryCapAccountPlan, CGXGalleryCapImageViewer,
    CGXGalleryCapTranslateOptions, CGXGalleryCapAccountSettings,
    CGXGalleryCapCount };

static const CGXGalleryCapability kFull[] = {
    CGXGalleryCapMarkdown, CGXGalleryCapHoldMenu, CGXGalleryCapSafeRetry, CGXGalleryCapStop, CGXGalleryCapDictation,
    CGXGalleryCapModelPicker, CGXGalleryCapTemporaryChat, CGXGalleryCapEditMessage, CGXGalleryCapAttachments,
    CGXGalleryCapWebSearch, CGXGalleryCapChatSearch, CGXGalleryCapAnswerActions, CGXGalleryCapReasoning,
    CGXGalleryCapVoice, CGXGalleryCapDictationRecovery, CGXGalleryCapTranslate, CGXGalleryCapFileDownloads,
    CGXGalleryCapCopyCode, CGXGalleryCapReadAloud, CGXGalleryCapSharing, CGXGalleryCapContinueAnswer,
    CGXGalleryCapExpandComposer, CGXGalleryCapLiveDictation, CGXGalleryCapRichParts, CGXGalleryCapLibrary,
    CGXGalleryCapProjects, CGXGalleryCapChatManagement, CGXGalleryCapAccountPlan, CGXGalleryCapImageViewer,
    CGXGalleryCapTranslateOptions, CGXGalleryCapAccountSettings,
    CGXGalleryCapMoreActions, CGXGalleryCapPDFExport, CGXGalleryCapMailSend, CGXGalleryCapImagesAndGPTs,
    CGXGalleryCapScheduledTasks, CGXGalleryCapLockedChats, CGXGalleryCapNewProject, CGXGalleryCapGlobalSearch,
    CGXGalleryCapSignUp, CGXGalleryCapVoiceTranscript, CGXGalleryCapScanner, CGXGalleryCapImageTools,
    CGXGalleryCapLibraryOrganize, CGXGalleryCapExtraModes,
    CGXGalleryCapCount };

typedef struct { const char *ident; const CGXGalleryCapability *caps; } CGXGalleryScenarioSpec;
static const CGXGalleryScenarioSpec kScenarios[] = {
    { "core", kCore }, { "text", kText }, { "media", kMedia }, { "tools", kTools }, { "full", kFull } };
static const unsigned kScenarioCount = sizeof kScenarios / sizeof kScenarios[0];

static const CGXGalleryScenarioSpec *CGXGalleryScenarioSpecFor(NSString *ident) {
    if (![ident isKindOfClass:[NSString class]]) return NULL;
    for (unsigned i = 0; i < kScenarioCount; i++)
        if ([ident isEqualToString:[NSString stringWithUTF8String:kScenarios[i].ident]]) return &kScenarios[i];
    return NULL;
}

NSArray *CGXGalleryScenarioIDs(void) {
    NSMutableArray *ids = [NSMutableArray arrayWithCapacity:kScenarioCount];
    for (unsigned i = 0; i < kScenarioCount; i++) [ids addObject:[NSString stringWithUTF8String:kScenarios[i].ident]];
    return ids;
}

NSString *CGXGalleryScenarioForLegacyStage(int stage) {
    stage = MAX(6, MIN(10, stage)); // the old stage switch clamped every value it read
    switch (stage) {
        case 10: return @"core";
        case 9: return @"text";
        case 8: return @"media";
        case 7: return @"tools";
        default: return @"full";
    }
}

NSString *CGXGalleryScenarioCurrent(void) {
    if (!gScenario) {
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        NSString *stored = [d objectForKey:CGXGalleryScenarioKey];
        if (!CGXGalleryScenarioSpecFor(stored)) {
            id legacy = [d objectForKey:CGXGalleryLegacyStageKey];
            stored = [legacy isKindOfClass:[NSNumber class]] ? CGXGalleryScenarioForLegacyStage([legacy intValue]) : nil;
        }
        gScenario = [(stored ? stored : CGXGalleryDefaultScenario) copy];
    }
    return gScenario;
}

void CGXGallerySetScenario(NSString *ident) {
    if (!CGXGalleryScenarioSpecFor(ident) || [ident isEqualToString:CGXGalleryScenarioCurrent()]) return;
    [gScenario release];
    gScenario = [ident copy];
    [[NSUserDefaults standardUserDefaults] setObject:gScenario forKey:CGXGalleryScenarioKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:CGXGalleryScenarioDidChangeNotification object:nil];
}

NSString *CGXGalleryScenarioShortTitle(NSString *ident) {
    if ([ident isEqualToString:@"core"]) return CGXKitL(@"Core");
    if ([ident isEqualToString:@"text"]) return CGXKitL(@"Text");
    if ([ident isEqualToString:@"media"]) return CGXKitL(@"Media");
    if ([ident isEqualToString:@"tools"]) return CGXKitL(@"Tools");
    if ([ident isEqualToString:@"full"]) return CGXKitL(@"All");
    return ident;
}

NSString *CGXGalleryScenarioTitle(NSString *ident) {
    if ([ident isEqualToString:@"core"]) return CGXKitL(@"Core chat");
    if ([ident isEqualToString:@"text"]) return CGXKitL(@"Reliable text");
    if ([ident isEqualToString:@"media"]) return CGXKitL(@"Model, attachments, voice");
    if ([ident isEqualToString:@"tools"]) return CGXKitL(@"Library and tools");
    if ([ident isEqualToString:@"full"]) return CGXKitL(@"All features");
    return ident;
}

BOOL CGXGalleryScenarioHas(NSString *ident, CGXGalleryCapability capability) {
    const CGXGalleryScenarioSpec *s = CGXGalleryScenarioSpecFor(ident);
    if (!s) return NO;
    for (const CGXGalleryCapability *c = s->caps; *c != CGXGalleryCapCount; c++) if (*c == capability) return YES;
    return NO;
}

BOOL CGXGalleryHas(CGXGalleryCapability capability) { return CGXGalleryScenarioHas(CGXGalleryScenarioCurrent(), capability); }
