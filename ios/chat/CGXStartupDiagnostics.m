#import "CGXStartupIntegrity.h"
#import "CGXStartupDiagnostics.h"
#import "../webport/CGXWebPortPreflight.h"
#import "../localization/CGXLocalization.h"

static NSString *const StartupDomain = @"CGXStartup";

NSError *CGXStartupError(NSString *issue) {
    return [NSError errorWithDomain:StartupDomain code:1 userInfo:@{@"issue":issue}];
}

NSError *CGXStartupStorageError(NSError *failure) {
    // Only classify known local failures. Never forward the underlying NSError.
    NSDictionary *stages = @{@"files.parent":@"Documents", @"files.inbox":@"Inbox",
        @"files.directory":@"Vault", @"files.lock":@"Lock", @"files.root_changed":@"Changed",
        @"files.capacity":@"Capacity", @"files.directory_entries":@"Capacity",
        @"files.metadata":@"Metadata", @"files.payload":@"Payload", @"files.orphan":@"Orphan",
        @"files.transaction":@"Journal", @"files.transaction_name":@"Journal", @"files.recovery":@"Journal"};
    id reason = failure.userInfo[NSLocalizedDescriptionKey];
    NSString *stage = [reason isKindOfClass:NSString.class] ? stages[reason] : nil;
    return [NSError errorWithDomain:StartupDomain code:1 userInfo:@{@"issue":@"file_storage", @"storage":stage ?: @"Other"}];
}

BOOL CGXStartupCanSkipStorage(NSError *failure) {
    // Suspect data, recovery failures and unknown conditions still need
    // the diagnostic screen and an explicit decision to continue.
    return [failure.domain isEqual:StartupDomain] && [failure.userInfo[@"issue"] isEqual:@"file_storage"] &&
        [@[@"Inbox",@"Lock",@"Capacity"] containsObject:failure.userInfo[@"storage"] ?: @""];
}

// Only report constants selected here. A loader error can contain the full
// installation path, device identifiers or arbitrary library names.
static NSDictionary *Diagnosis(NSString *issue) {
    NSString *package = CGXL(@"Install a fresh copy from revivr.sh over this app. Keep the existing app and its data.");
    NSString *conflict = CGXL(@"Close the app. Check for a conflicting WebPort installation or browser tweak, then reopen ChatGPT X.");
    NSString *storage = CGXL(@"Check free space and reopen the app. Keep your app data.");
    // Since 1.1.9 the app bundles its own hooking library and uses Cydia Substrate
    // only when it is installed, so both a fresh copy and Substrate repair these.
    NSString *hooking = CGXL(@"Install a fresh copy from revivr.sh over this app, or install Cydia Substrate (MobileSubstrate) in Cydia. Then fully close and reopen ChatGPT X.");
    NSString *retry = CGXL(@"Fully close ChatGPT X and open it again.");

    if ([issue isEqual:@"missing_payload"])
        return @{@"code":@"WP01", @"reason":@"missing_payload",
                 @"message":CGXL(@"The WebPort browser engine is missing from the app."), @"action":package};
    if ([issue isEqual:@"invalid_manifest"])
        return @{@"code":@"WP02", @"reason":@"invalid_manifest",
                 @"message":CGXL(@"The list of WebPort files is missing or unreadable."), @"action":package};
    if ([issue isEqual:@"system_engine_preloaded"])
        return @{@"code":@"WP03", @"reason":@"system_engine_preloaded",
                 @"message":CGXL(@"A system browser engine loaded before the built-in engine."), @"action":conflict};
    if ([issue isEqual:@"incompatible_preloaded_system_engine"])
        return @{@"code":@"WP04", @"reason":@"incompatible_preloaded_system_engine",
                 @"message":CGXL(@"The active system WebPort is incompatible with this app."), @"action":CGXL(@"Disable the system WebPort tweak for ChatGPT X only. Fully close the app and reopen it to use the built-in engine.")};
    if ([issue isEqual:@"partial_or_inactive_runtime_preloaded"])
        return @{@"code":@"WP05", @"reason":@"partial_or_inactive_runtime_preloaded",
                 @"message":CGXL(@"Some browser libraries were already loaded, but the engine is incomplete."), @"action":CGXL(@"Check WebPort and its TLS bridge for ChatGPT X. Disable their injection for this app, then fully close and reopen it.")};
    if ([issue isEqual:@"bundle_integrity"])
        return @{@"code":@"WP06", @"reason":@"bundle_integrity",
                 @"message":CGXL(@"The built-in WebPort files failed verification."), @"action":package};
    if ([issue isEqual:@"private_paths"])
        return @{@"code":@"WP07", @"reason":@"private_paths",
                 @"message":CGXL(@"WebPort could not prepare its local folders."), @"action":storage};
    if ([issue isEqual:@"missing_platform_hooking_api"])
        return @{@"code":@"WP08", @"reason":@"missing_platform_hooking_api",
                 @"message":CGXL(@"WebPort's hooking library lacks a function it needs."), @"action":hooking};
    if ([issue isEqual:@"substrate_not_found"])
        return @{@"code":@"WP15", @"reason":@"substrate_not_found",
                 @"message":CGXL(@"WebPort could not find a hooking library."), @"action":hooking};
    if ([issue isEqual:@"substrate_load_failed"])
        return @{@"code":@"WP16", @"reason":@"substrate_load_failed",
                 @"message":CGXL(@"WebPort could not load its hooking library."), @"action":hooking};
    if ([issue isEqual:@"tls_loader"])
        return @{@"code":@"WP09", @"reason":@"tls_loader",
                 @"message":CGXL(@"WebPort could not load the library for secure connections."), @"action":retry};
    if ([issue isEqual:@"namespace_adapter_setup"])
        return @{@"code":@"WP10", @"reason":@"namespace_adapter_setup",
                 @"message":CGXL(@"The built-in browser could not set up its library paths."), @"action":retry};
    if ([issue isEqual:@"engine_loader"])
        return @{@"code":@"WP11", @"reason":@"engine_loader",
                 @"message":CGXL(@"WebPort could not load the browser engine."), @"action":retry};
    if ([issue isEqual:@"namespace_adapter_not_applied"])
        return @{@"code":@"WP12", @"reason":@"namespace_adapter_not_applied",
                 @"message":CGXL(@"The browser engine did not switch to the built-in libraries."), @"action":conflict};
    if ([issue isEqual:@"engine_origin_or_syntax"])
        return @{@"code":@"WP13", @"reason":@"engine_origin_or_syntax",
                 @"message":CGXL(@"The browser failed its library or JavaScript check."), @"action":conflict};
    if ([issue isEqual:@"not_initialized"])
        return @{@"code":@"WP14", @"reason":@"not_initialized",
                 @"message":CGXL(@"WebPort did not start."), @"action":retry};
    if ([issue isEqual:@"app_resources"])
        return @{@"code":@"AP01", @"reason":@"app_resources",
                 @"message":CGXL(@"The app could not read its connection settings."), @"action":package};
    if ([issue isEqual:@"session_setup"])
        return @{@"code":@"AP02", @"reason":@"session_setup",
                 @"message":CGXL(@"ChatGPT X could not prepare the sign-in service."), @"action":retry};
    if ([issue isEqual:@"chat_transport"])
        return @{@"code":@"AP03", @"reason":@"chat_transport",
                 @"message":CGXL(@"ChatGPT X could not start the message service."), @"action":retry};
    if ([issue isEqual:@"dictation_storage"])
        return @{@"code":@"AP04", @"reason":@"dictation_storage",
                 @"message":CGXL(@"The app could not prepare storage for voice recordings."), @"action":storage};
    if ([issue isEqual:@"file_storage"])
        return @{@"code":@"AP05", @"reason":@"file_storage",
                 @"message":CGXL(@"The app could not open local file storage."), @"action":CGXL(@"Check free space and reopen the app. You can continue with basic chat. Attachments and some tools will be unavailable.")};
    if ([issue isEqual:@"attachments"])
        return @{@"code":@"AP06", @"reason":@"attachments",
                 @"message":CGXL(@"The app could not prepare attachments."), @"action":retry};
    if ([issue isEqual:@"message_controls"])
        return @{@"code":@"AP07", @"reason":@"message_controls",
                 @"message":CGXL(@"The app could not prepare message sending."), @"action":retry};
    if ([issue isEqual:@"chat_core"])
        return @{@"code":@"AP08", @"reason":@"chat_core",
                 @"message":CGXL(@"The app could not open the chat configuration or operation log."), @"action":retry};
    if ([issue isEqual:@"session_binding"])
        return @{@"code":@"AP09", @"reason":@"session_binding",
                 @"message":CGXL(@"The app could not connect the session to the chat."), @"action":retry};
    if ([issue isEqual:@"chat_window"])
        return @{@"code":@"AP10", @"reason":@"chat_window",
                 @"message":CGXL(@"The main chat screen could not open."), @"action":retry};
    return @{@"code":@"AP00", @"reason":@"startup_unknown",
             @"message":CGXL(@"ChatGPT X could not start."), @"action":retry};
}

static NSString *VersionText(NSString *value) {
    if (![value isKindOfClass:NSString.class] || !value.length || value.length > 20 ||
        [value rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789."] invertedSet]].location != NSNotFound)
        return @"?";
    return value;
}

static NSString *LoaderHint(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    for (NSString *signature in @[@"image not found", @"symbol not found", @"wrong architecture",
                                  @"code signature invalid", @"permission denied", @"operation not permitted"]) {
        if ([value rangeOfString:signature options:NSCaseInsensitiveSearch].location != NSNotFound) return signature;
    }
    return nil;
}

NSDictionary *CGXStartupReport(NSDictionary *bootstrap, NSError *error,
                               NSString *version, NSString *build, NSString *systemVersion, NSString *model) {
    BOOL engine = ![bootstrap[@"ready"] boolValue];
    id issue = engine ? bootstrap[@"issue"] : [error.domain isEqual:StartupDomain] ? error.userInfo[@"issue"] : nil;
    NSDictionary *diagnosis = Diagnosis([issue isKindOfClass:NSString.class] ? issue : nil);
    NSString *source = [bootstrap[@"source"] isEqual:@"bundled"] ? @"bundled" :
                       [bootstrap[@"source"] isEqual:@"system"] ? @"system" :
                       [bootstrap[@"source"] isEqual:@"system-active"] ? @"system-active" : nil;
    BOOL loading = [@[@"WP09", @"WP11", @"WP16"] containsObject:diagnosis[@"code"]];
    NSString *hint = engine && loading ? LoaderHint(bootstrap[@"loaderError"]) : nil;
    // Accept hardware families only. A device name can identify its owner.
    BOOL knownModel = [model isKindOfClass:NSString.class] && model.length <= 12 &&
        [model rangeOfString:@"^(iPhone|iPad|iPod)[0-9]{1,2},[0-9]{1,2}\\z" options:NSRegularExpressionSearch].location != NSNotFound;
    NSMutableDictionary *report = [NSMutableDictionary dictionaryWithDictionary:diagnosis];
    report[@"version"] = [NSString stringWithFormat:@"%@ (%@)", VersionText(version), VersionText(build)];
    report[@"system"] = VersionText(systemVersion);
    if (knownModel) report[@"model"] = model;
    if (source) report[@"engine"] = source;
    if (hint) report[@"loader"] = hint;
    NSArray *images = bootstrap[@"effectiveImages"] ?: bootstrap[@"initialImages"];
    if ([@[@"WP04", @"WP05"] containsObject:report[@"code"]] && [images isKindOfClass:NSArray.class]) {
        NSString *components = CGXWebPortComponents(images);
        if (components.length) report[@"preload"] = components;
    }
    if ([report[@"code"] isEqual:@"AP05"] && [error.domain isEqual:StartupDomain] && error.userInfo[@"storage"])
        report[@"storage"] = error.userInfo[@"storage"];
    if (engine && [report[@"code"] isEqual:@"WP06"] && [bootstrap[@"integrityFile"] isKindOfClass:NSString.class]) {
        NSString *component = CGXIntegrityComponents()[bootstrap[@"integrityFile"]];
        NSString *failure = bootstrap[@"integrityFailure"];
        if (CGXValidIntegrityCheck(component, failure)) {
            report[@"component"] = component;
            report[@"integrity"] = failure;
            if ([failure isEqual:@"changed"] || [failure isEqual:@"unreadable"])
                report[@"action"] = CGXL(@"Fully close ChatGPT X and reopen it. If this happens again, reinstall from revivr.sh over the existing app.");
            if ([failure isEqual:@"signature"])
                report[@"action"] = CGXL(@"Install the original IPA from revivr.sh without re-signing it. Keep the existing app and its data.");
        }
    }
    return report;
}

NSURL *CGXStartupPackageURL(NSDictionary *report) {
    if (![@[@"WP08", @"WP15", @"WP16"] containsObject:report[@"code"] ?: @""]) return nil;
    return [NSURL URLWithString:@"cydia://package/mobilesubstrate"];
}
