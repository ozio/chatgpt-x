#import "CGXStartupDiagnostics.h"
#import "../localization/CGXLocalization.h"

static NSString *const StartupDomain = @"CGXStartup";

NSError *CGXStartupError(NSString *issue) {
    return [NSError errorWithDomain:StartupDomain code:1 userInfo:@{@"issue":issue}];
}

// Only report constants selected here. A loader error can contain the full
// installation path, device identifiers or arbitrary library names.
static NSDictionary *Diagnosis(NSString *issue) {
    NSString *package = CGXL(@"Install a fresh copy from revivr.sh over this app. Keep the existing app and its data.");
    NSString *conflict = CGXL(@"Close the app. Check for a conflicting WebPort installation or browser tweak, then reopen ChatGPT X.");
    NSString *storage = CGXL(@"Check free space and reopen the app. Keep your app data.");
    NSString *substrate = CGXL(@"Check Cydia Substrate in Cydia for a compatible update. Then fully close and reopen ChatGPT X.");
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
                 @"message":CGXL(@"The active system WebPort is incompatible with this app."), @"action":conflict};
    if ([issue isEqual:@"partial_or_inactive_runtime_preloaded"])
        return @{@"code":@"WP05", @"reason":@"partial_or_inactive_runtime_preloaded",
                 @"message":CGXL(@"Some browser libraries were already loaded, but the engine is incomplete."), @"action":conflict};
    if ([issue isEqual:@"bundle_integrity"])
        return @{@"code":@"WP06", @"reason":@"bundle_integrity",
                 @"message":CGXL(@"The built-in WebPort files failed verification."), @"action":package};
    if ([issue isEqual:@"private_paths"])
        return @{@"code":@"WP07", @"reason":@"private_paths",
                 @"message":CGXL(@"WebPort could not prepare its local folders."), @"action":storage};
    if ([issue isEqual:@"missing_platform_hooking_api"])
        return @{@"code":@"WP08", @"reason":@"missing_platform_hooking_api",
                 @"message":CGXL(@"The loaded Cydia Substrate lacks a function WebPort needs."), @"action":substrate};
    if ([issue isEqual:@"substrate_not_found"])
        return @{@"code":@"WP15", @"reason":@"substrate_not_found",
                 @"message":CGXL(@"WebPort could not find Cydia Substrate."),
                 @"action":CGXL(@"Find Cydia Substrate (MobileSubstrate) in Cydia and tap Install. Then fully close and reopen ChatGPT X.")};
    if ([issue isEqual:@"substrate_load_failed"])
        return @{@"code":@"WP16", @"reason":@"substrate_load_failed",
                 @"message":CGXL(@"WebPort could not load Cydia Substrate."), @"action":substrate};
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
                 @"message":CGXL(@"The app could not open local file storage."), @"action":storage};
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
    NSString *versionLine = [NSString stringWithFormat:@"ChatGPT X %@ (%@) · iOS %@", VersionText(version),
                             VersionText(build), VersionText(systemVersion)];
    // Accept hardware families only. A device name can identify its owner.
    BOOL knownModel = [model isKindOfClass:NSString.class] && model.length <= 12 &&
        [model rangeOfString:@"^(iPhone|iPad|iPod)[0-9]{1,2},[0-9]{1,2}\\z" options:NSRegularExpressionSearch].location != NSNotFound;
    NSMutableArray *lines = [NSMutableArray arrayWithObject:versionLine];
    NSMutableArray *runtime = [NSMutableArray array];
    if (knownModel) [runtime addObject:model];
    if (source) [runtime addObject:[@"WebPort " stringByAppendingString:source]];
    if (runtime.count) [lines addObject:[runtime componentsJoinedByString:@" · "]];
    [lines addObject:diagnosis[@"reason"]];
    if (hint) [lines addObject:hint];
    return @{@"code":diagnosis[@"code"], @"message":diagnosis[@"message"], @"action":diagnosis[@"action"],
             @"details":[lines componentsJoinedByString:@"\n"]};
}

NSURL *CGXStartupPackageURL(NSDictionary *report) {
    if (![@[@"WP08", @"WP15", @"WP16"] containsObject:report[@"code"] ?: @""]) return nil;
    return [NSURL URLWithString:@"cydia://package/mobilesubstrate"];
}
