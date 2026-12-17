#import "../chat/CGXIncident.h"
#import "../localization/CGXLocalization.h"
#import <UIKit/UIKit.h>
#import "../chat/CGXChatCoordinator.h"
#import "../chat/CGXChatScreens.h"
#import "../chat/CGXChatRemoteImages.h"
#import "../api/attachments/CGXAttachmentPolicy.h"
#import "CGXTheme.h"
#import "CGXFormViewController.h"
#include <sys/utsname.h>
#import "CGXLaunchPolicy.h"
#ifdef CGX_DEV_RECEIPT
#include <unistd.h>
#include <notify.h>
#import <QuartzCore/CALayer.h>

#import "CGXDevelopmentWindow.h"
#endif
#import "../chat/CGXStartupDiagnostics.h"
#import "../chat/CGXStartupUpload.h"
#import "../chat/CGXAppUpdates.h"
#import "../webport/CGXWebPortBootstrap.h"
#import "../screens/conversation-interactions/CGXConversationInteractions.h"
#import "../api/media/CGXLocalMediaDevice.h"
#ifdef CGX_PERF_PROBE
#import "../chat/CGXChatPerfProbe.h"
#endif
#ifdef CGX_CHAT_ACCEPTANCE
void CGXChatAcceptanceStart(UIWindow*,CGXChatCoordinator*);
#endif
static NSDictionary *PreviousCrash;
static NSDictionary *DeviceFacts(void) {
    NSBundle *bundle = NSBundle.mainBundle;
    struct utsname hardware;
    NSString *model = uname(&hardware) == 0 ? [NSString stringWithUTF8String:hardware.machine] : nil;
    NSString *version = [NSString stringWithFormat:@"%@ (%@)",
        [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
        [bundle objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"?"];
    NSMutableDictionary *facts = [NSMutableDictionary dictionaryWithDictionary:@{
        @"version":version, @"system":UIDevice.currentDevice.systemVersion ?: @"?"}];
    if (model && [model rangeOfString:@"^(iPhone|iPad|iPod)[0-9]{1,2},[0-9]{1,2}\\z" options:NSRegularExpressionSearch].location != NSNotFound)
        facts[@"model"] = model;
    return CGXReportDevice(facts);
}

// UIResponder: the end of the responder chain, so lock-screen/headset play-pause reaches -remoteControlReceivedWithEvent:.
@interface ChatGPTXApp:UIResponder<UIApplicationDelegate,CGXFormDelegate,UIAlertViewDelegate,CGXAppUpdateHost>{
    UIAlertView *_reportOffer;
    NSDictionary *_incident;
    BOOL _uploading;
    NSDictionary *_deferredBootstrap;
    NSURL *_launchURL;
    NSTimer *_checkpointTimer;
    CGXFormViewController *_startupForm;
    CGXFormRow *_reportRow, *_updateRow; // owned by the form
    CGXAppUpdates *_startupUpdates;
    UIWindow*_window;CGXChatCoordinator*_coordinator;}
@property(nonatomic,retain)UIWindow*window;
- (void)openChat:(NSDictionary *)bootstrap withoutFiles:(BOOL)withoutFiles;
@end
@implementation ChatGPTXApp
@synthesize window=_window;
static CGXFormRow *StartupFact(NSString *title, NSString *value, NSString *identifier) {
    CGXFormRow *row = [CGXFormRow rowWithKind:CGXFormRowValue title:title];
    row.value = value;
    row.identifier = identifier;
    return row;
}

- (void)clearStartupForm {
    _startupUpdates.host = nil;
    [_startupUpdates release];
    _startupUpdates = nil;
    _startupForm.delegate = nil;
    _reportRow = _updateRow = nil;
    [_startupForm release];
    _startupForm = nil;
}

// Keep the cause and recovery actions above the diagnostic details.
- (void)showStartupFailure:(NSDictionary *)bootstrap error:(NSError *)error {
    NSBundle *bundle = NSBundle.mainBundle;
    struct utsname hardware;
    NSString *model = uname(&hardware) == 0 ? [NSString stringWithUTF8String:hardware.machine] : nil;
    NSDictionary *report = CGXStartupReport(bootstrap, error,
        [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
        [bundle objectForInfoDictionaryKey:@"CFBundleVersion"], UIDevice.currentDevice.systemVersion, model);
    if (CGXIncidentEarlyCrash(PreviousCrash)) {
        NSMutableDictionary *crash = [[PreviousCrash mutableCopy] autorelease];
        crash[@"message"] = [crash[@"code"] isEqual:@"CR02"] ? CGXL(@"The previous launch did not finish") : CGXL(@"ChatGPT X crashed during the previous launch.");
        crash[@"action"] = CGXL(@"Startup paused so you can send a report. Fully close and reopen the app to try again.");
        report = crash;
        [PreviousCrash release];
        PreviousCrash = nil;
    }
    CGXFormViewController *failure = [[[CGXFormViewController alloc] init] autorelease];
    failure.title = @"ChatGPT X";
    failure.delegate = self;

    CGXFormRow *problem = [CGXFormRow rowWithKind:CGXFormRowValue
                                            title:[NSString stringWithFormat:CGXL(@"Error %@"), report[@"code"]]];
    problem.subtitle = report[@"message"];
    problem.glyph = @"warning";
    problem.tile = CGXTileRed;
    problem.identifier = @"startup.reason";

    CGXFormRow *action = [CGXFormRow rowWithKind:CGXFormRowNote title:report[@"action"]];
    action.identifier = @"startup.action";
    NSMutableArray *fix = [NSMutableArray arrayWithObject:action];
    _updateRow = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Check for updates")];
    _updateRow.identifier = @"startup.update";
    [fix addObject:_updateRow];
    if ([report[@"code"] isEqual:@"AP05"]) {
        CGXFormRow *basic = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Continue without files")];
        basic.identifier = @"startup.basic";
        [fix addObject:basic];
    }
    NSURL *package = CGXStartupPackageURL(report);
    if (package) {
        if ([UIApplication.sharedApplication canOpenURL:package]) {
            CGXFormRow *open = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Open package in Cydia")];
            open.identifier = @"startup.cydia";
            open.userInfo = report;
            [fix addObject:open];
        } else {
            action.title = CGXL(@"Cydia is unavailable. Install a fresh copy from revivr.sh over this app.");
        }
    }

    NSMutableArray *facts = [NSMutableArray arrayWithObjects:
        StartupFact(@"ChatGPT X", report[@"version"], @"startup.version"),
        StartupFact(@"iOS", report[@"system"], @"startup.system"), nil];
    if (report[@"model"]) [facts addObject:StartupFact(CGXL(@"Device"), report[@"model"], @"startup.model")];
    if (report[@"phase"]) {
        if (report[@"signal"]) [facts addObject:StartupFact(CGXL(@"Signal"),report[@"signal"],@"startup.signal")];
        [facts addObject:StartupFact(CGXL(@"Phase"),report[@"phase"],@"startup.phase")];
        [facts addObject:StartupFact(CGXL(@"Memory warning"),([report[@"memory"] isEqual:@"warning"] ? CGXL(@"Yes") : CGXL(@"No")),@"startup.memory")];
    }
    if (report[@"elapsed"]) [facts addObject:StartupFact(CGXL(@"Last checkpoint (s)"),report[@"elapsed"],@"startup.elapsed")];
    if (report[@"engine"]) [facts addObject:StartupFact(@"WebPort", report[@"engine"], @"startup.engine")];
    if (report[@"loader"]) [facts addObject:StartupFact(CGXL(@"Loader"), report[@"loader"], @"startup.loader")];
    if (report[@"storage"]) [facts addObject:StartupFact(CGXL(@"File check"), report[@"storage"], @"startup.storage")];
    if (report[@"integrity"]) {
        NSDictionary *reasons = @{@"missing":CGXL(@"File missing"), @"unreadable":CGXL(@"Cannot read file"),
            @"changed":CGXL(@"File changed during verification"), @"signature":CGXL(@"Signature region differs"),
            @"previous":CGXL(@"File matches an older release"), @"short":CGXL(@"File is too short"),
            @"checksum":CGXL(@"Checksum mismatch")};
        NSString *detail = [NSString stringWithFormat:@"%@ · %@", report[@"component"], reasons[report[@"integrity"]]];
        CGXFormRow *check = [CGXFormRow rowWithKind:CGXFormRowNote title:detail];
        check.identifier = @"startup.integrity";
        [facts addObject:check];
    }
    if (report[@"preload"]) {
        NSString *list = [NSString stringWithFormat:CGXL(@"Already loaded · %@"), report[@"preload"]];
        CGXFormRow *libraries = [CGXFormRow rowWithKind:CGXFormRowNote title:list];
        libraries.identifier = @"startup.preload";
        [facts addObject:libraries];
    }
    CGXFormRow *send = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Send error report…")];
    send.identifier = @"startup.send";
    send.userInfo = report;
    [facts addObject:send];
    CGXFormSection *about = [CGXFormSection sectionWithTitle:nil rows:facts];
    about.footer = [CGXL(@"Report it with a photo of this screen:") stringByAppendingString:@"\ngithub.com/ozio/chatgpt-x/issues"];

    failure.sections = @[[CGXFormSection sectionWithTitle:nil rows:@[problem]],
                         [CGXFormSection sectionWithTitle:CGXL(@"What to do") rows:fix], about];
    _startupForm = [failure retain];
    _reportRow = send;
    _window.rootViewController = [[[UINavigationController alloc] initWithRootViewController:failure] autorelease];
    [_window makeKeyAndVisible];
}

// There is no chat controller, session or live draft on this screen.
- (BOOL)canPresentAppUpdate:(BOOL)manual {
    return manual && !_coordinator && !_reportOffer && !_uploading && !_reportRow.busy &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        _startupForm.isViewLoaded && _startupForm.view.window == _window &&
        _startupForm.navigationController.topViewController == _startupForm;
}

- (BOOL)canInstallAppUpdate {
    return [self canPresentAppUpdate:YES] && !_startupUpdates.checking;
}

- (void)refreshStartupActions {
    // Allow scrolling while a request runs, but keep the report ID and
    // installer prompt from racing each other or a transition to basic chat.
    BOOL enabled = !_reportRow.busy && !_updateRow.busy;
    for (CGXFormSection *section in _startupForm.sections)
        for (CGXFormRow *row in section.rows)
            if (row.kind == CGXFormRowButton) row.enabled = enabled;
    [_startupForm.tableView reloadData];
}

- (void)appUpdateChanged {
    _updateRow.busy = _startupUpdates.checking;
    _updateRow.title = _updateRow.busy ? CGXL(@"Checking for updates…") : CGXL(@"Check for updates");
    [self refreshStartupActions];
}

- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    if (form != _startupForm || !row.enabled || _reportOffer || _uploading || _coordinator) return;
    if (row == _updateRow) {
        if (!_startupUpdates) {
            _startupUpdates = [[CGXAppUpdates alloc] init];
            _startupUpdates.host = self;
        }
        [_startupUpdates checkNow];
        return;
    }
    if ([row.identifier isEqual:@"startup.basic"]) {
        row.enabled = NO;
        [self openChat:CGXWebPortDiagnostics() withoutFiles:YES];
        return;
    }
    if ([row.identifier isEqual:@"startup.send"]) {
        _reportOffer = [[UIAlertView alloc] initWithTitle:CGXL(@"Send error report?")
            message:([row.userInfo[@"code"] hasPrefix:@"CR"] ? CGXL(@"Send these details to revivr.sh? Stored for 30 days. No chats or account data.") : CGXL(@"Send the displayed error code, versions, model and WebPort or storage checks to revivr.sh? Stored for 30 days. No chats, filenames or account data."))
            delegate:self cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Send"), nil];
        [_reportOffer show];
        return;
    }
    if ([row.identifier isEqual:@"startup.cydia"]) {
        NSURL *package = CGXStartupPackageURL(row.userInfo);
        if (!package || ![UIApplication.sharedApplication openURL:package]) {
            row.kind = CGXFormRowNote;
            row.identifier = @"startup.cydia.unavailable";
            row.title = CGXL(@"Open Cydia manually and search for Cydia Substrate.");
            [form.tableView reloadData];
        }
    }
}

- (void)offerIncident:(NSDictionary *)incident {
    if (_reportOffer || _uploading || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSDictionary *fields = CGXIncidentFields(incident);
    BOOL crash = [fields[@"code"] hasPrefix:@"CR"];
    NSDictionary *device = crash ? CGXReportDevice(incident) : DeviceFacts();
    if (!fields || !device) return;
    NSMutableDictionary *report = [NSMutableDictionary dictionaryWithDictionary:device];
    [report addEntriesFromDictionary:fields];
    _incident = [report copy];
    NSString *details = crash ? [NSString stringWithFormat:@"%@ · %@\n%@: %@", fields[@"signal"] ?: CGXL(@"No signal recorded"),
        fields[@"phase"], CGXL(@"Memory warning"), ([fields[@"memory"] isEqual:@"warning"] ? CGXL(@"Yes") : CGXL(@"No"))] :
        [NSString stringWithFormat:@"%@ · %@ · %@\nHTTP %@ · %@ · %@\n%@ · %@", fields[@"stage"],
        fields[@"step"], fields[@"issue"], fields[@"http"], fields[@"mime"], fields[@"progress"],
        fields[@"wire"], fields[@"dispatch"]];
    if (fields[@"elapsed"]) details = [details stringByAppendingFormat:@"\n%@: %@", CGXL(@"Last checkpoint (s)"), fields[@"elapsed"]];
    NSString *message = [NSString stringWithFormat:@"%@ · %@\niOS %@ %@\n%@\n\n%@", fields[@"code"],
        device[@"version"], device[@"system"], device[@"model"] ?: @"", details,
        CGXL(@"Send these details to revivr.sh? Stored for 30 days. No chats or account data.")];
    NSString *title = crash ? CGXL(@"Report previous crash?") : CGXL(@"Report send failure?");
    if ([fields[@"code"] isEqual:@"CR02"]) title = CGXL(@"The previous launch did not finish");
    if ([fields[@"code"] isEqual:@"CR03"]) title = CGXL(@"ChatGPT X closed unexpectedly");
    _reportOffer = [[UIAlertView alloc] initWithTitle:title
        message:message delegate:self cancelButtonTitle:crash ? CGXL(@"Not now") : CGXL(@"Cancel") otherButtonTitles:CGXL(@"Send diagnostic report"), nil];
    [_reportOffer show];
}

- (void)offerSendFailure:(NSNotification *)note {
    if ([note.object isKindOfClass:NSDictionary.class] && [note.object[@"code"] isEqual:@"SM01"])
        [self offerIncident:note.object];
}

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (alert != _reportOffer) return;
    BOOL send = index == alert.firstOtherButtonIndex;
    CGXFormRow *row = _reportRow;
    CGXFormViewController *form = _startupForm;
    _reportOffer.delegate = nil;
    [_reportOffer release];
    _reportOffer = nil;
    NSDictionary *incident = [_incident autorelease];
    _incident = nil;
    if (!send || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;

    _uploading = YES;
    if (incident) { row = nil; form = nil; }
    row.busy = YES;
    row.title = CGXL(@"Sending report…");
    [self refreshStartupActions];
    NSString *roots = [NSBundle.mainBundle pathForResource:@"roots" ofType:@"pem"];
    NSDictionary *report = incident ?: row.userInfo;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSString *reference = CGXUploadStartupReport(report, roots);
            dispatch_async(dispatch_get_main_queue(), ^{
                _uploading = NO;
                if (incident) {
                    if (reference) {
                        NSString *message = [NSString stringWithFormat:@"%@\n%@\ngithub.com/ozio/chatgpt-x/issues",
                            reference, CGXL(@"Report saved. Share this ID at")];
                        [[[[UIAlertView alloc] initWithTitle:CGXL(@"Report ID") message:message delegate:nil
                            cancelButtonTitle:CGXL(@"OK") otherButtonTitles:nil] autorelease] show];
                    } else {
                        _incident = [incident retain];
                        _reportOffer = [[UIAlertView alloc] initWithTitle:CGXL(@"Report delivery unconfirmed")
                            message:CGXL(@"Try sending the report again? This will not resend your chat message.")
                            delegate:self cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Try again"),nil];
                        [_reportOffer show];
                    }
                    return;
                }
                row.busy = NO;
                CGXFormSection *about = form.sections.lastObject;
                if (reference) {
                    row.kind = CGXFormRowValue;
                    row.identifier = @"startup.sent";
                    row.title = CGXL(@"Report ID");
                    row.value = reference;
                    row.userInfo = nil;
                    about.footer = [CGXL(@"Report saved. Share this ID at") stringByAppendingString:@"\ngithub.com/ozio/chatgpt-x/issues"];
                } else {
                    row.title = CGXL(@"Try again");
                    about.footer = [CGXL(@"No confirmation. Try again or share a photo at") stringByAppendingString:@"\ngithub.com/ozio/chatgpt-x/issues"];
                }
                [self refreshStartupActions];
            });
        }
    });
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)app; (void)options;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(offerSendFailure:) name:@"CGXOfferIncident" object:nil];
    CGXWebPortFinishLaunch();
    [CGXTheme applyAppearance];
    CGXChatApplySavedLook();
    CGXChatRemoteImagesInstall();
    _window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    NSDictionary *bootstrap = CGXWebPortDiagnostics();
#ifdef CGX_DEV_RECEIPT
    int token;
    notify_register_dispatch("io.ozio.chatgptx.dev.window", &token, dispatch_get_main_queue(), ^(int t) {
        (void)t;
        CaptureDevelopmentWindow(UIApplication.sharedApplication.delegate.window);
    });
    // One-shot UI fixture for a phone with a working engine. Never change the
    // installed libraries or try to initialize WebPort twice.
    NSString *preview = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/CGXPreviewSubstrate.once"];
    if ([bootstrap[@"ready"] boolValue] && unlink(preview.fileSystemRepresentation) == 0)
        bootstrap = @{@"ready":@NO, @"issue":@"substrate_not_found", @"source":@"bundled"};
#endif
    // A4 watchdog samples caught both schema initialization and the first
    // UITextView inside launch. Commit the launch artwork before either.
    struct utsname hardware;
    if ([bootstrap[@"ready"] boolValue] && uname(&hardware) == 0 &&
        CGXDeferChatLaunch(hardware.machine)) {
        UIViewController *launch = [[[UIViewController alloc] init] autorelease];
        launch.view = [[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Default"]] autorelease];
        launch.view.contentMode = UIViewContentModeScaleAspectFill;
        _deferredBootstrap = [bootstrap copy];
        _window.rootViewController = launch;
        [_window makeKeyAndVisible];
    } else {
        [self openChat:bootstrap withoutFiles:NO];
    }
#ifdef CGX_PERF_PROBE
    CGXPerfProbeMark(@"didFinishLaunching");
#endif
    return YES;
}

- (void)openChat:(NSDictionary *)bootstrap withoutFiles:(BOOL)withoutFiles {
    [self clearStartupForm];
    NSError *error = nil;
    if ([bootstrap[@"ready"] boolValue])
        _coordinator = [[CGXChatCoordinator alloc] initWithWindow:_window withoutFiles:withoutFiles error:&error];
    if (!_coordinator) {
        CGXIncidentForeground(NO);
        [self showStartupFailure:bootstrap error:error];
        return;
    }
    CGXIncidentForeground(YES);
    _window.rootViewController = _coordinator.root;
    [_window makeKeyAndVisible];
 // Finish UIKit launch before the provider/auth chain restores the existing session.
 // The full legacy API registry can otherwise consume the iOS6 launch watchdog budget.
 [self performSelector:@selector(startCoordinator) withObject:nil afterDelay:0];
}
- (void)startCoordinator{[_coordinator start];CGXIncidentSetPhase(CGXPhaseApp);
#ifdef CGX_PERF_PROBE
 CGXPerfProbeStart(_coordinator);
#endif
#ifdef CGX_CHAT_ACCEPTANCE
 CGXChatAcceptanceStart(_window,_coordinator);
#endif
}
- (BOOL)application:(UIApplication*)app openURL:(NSURL*)url sourceApplication:(NSString*)source annotation:(id)annotation{(void)app;(void)source;(void)annotation;
#ifdef CGX_PERF_PROBE
 if(CGXPerfProbeHandleURL(url))return YES;
#endif
 if(url.isFileURL)return CGXInboxContainsDeliveredFile(url,NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES)[0]);
 if (_deferredBootstrap && (CGXIsChatRoute(url) || ([url.scheme isEqual:@"chatgptx-auth"] && [url.host isEqual:@"conversation"]))) {
     if (_launchURL || url.absoluteString.length > 4096 || url.user || url.password || url.port) return NO;
     if ([url.scheme isEqual:@"chatgptx-auth"] && (url.query || url.fragment || url.path.length != 37)) return NO;
     _launchURL = [url copy];
     return YES;
 }
 /* chatgpt:/openai:/com.openai.chat:/codex: links: routes.resolve after the session is ready; the draft stays, nothing is sent. */
 if(CGXIsChatRoute(url))return url.absoluteString.length<=4096&&!url.user&&!url.password&&!url.port&&[_coordinator openRouteURL:url];if(![url.scheme isEqual:@"chatgptx-auth"]||url.query||url.fragment||url.user||url.password||url.port)return NO;if([url.host isEqual:@"open"])return !url.path.length;if([url.host isEqual:@"conversation"]&&[url.path hasPrefix:@"/"])return[_coordinator openConversationIdentifier:[url.path substringFromIndex:1]];return NO;
}
- (void)applicationWillResignActive:(UIApplication*)app{(void)app;
#ifdef CGX_DEV_RECEIPT
    ForgetWindow();
#endif
    CGXIncidentForeground(NO);
    [_checkpointTimer invalidate];
    _checkpointTimer = nil;
    [_coordinator deactivate];
}
- (void)checkpoint:(NSTimer *)timer { (void)timer; CGXIncidentCheckpoint(); }
- (void)applicationWillTerminate:(UIApplication *)app { (void)app; CGXIncidentForeground(NO); }
- (void)applicationDidBecomeActive:(UIApplication*)app {
    (void)app;
    CGXIncidentForeground(_coordinator != nil || _deferredBootstrap != nil);
    if (!_checkpointTimer) _checkpointTimer = [NSTimer scheduledTimerWithTimeInterval:15
        target:self selector:@selector(checkpoint:) userInfo:nil repeats:YES];
    if (_deferredBootstrap) {
        [self performSelector:@selector(finishChatLaunch) withObject:nil afterDelay:0.1];
        return;
    }
    [self activateChat];
}
- (void)finishChatLaunch {
    if (!_deferredBootstrap || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    NSDictionary *bootstrap = [_deferredBootstrap autorelease];
    _deferredBootstrap = nil;
    [self openChat:bootstrap withoutFiles:NO];
    if (_launchURL) {
        NSURL *url = [_launchURL autorelease];
        _launchURL = nil;
        if (_coordinator) [self application:UIApplication.sharedApplication openURL:url sourceApplication:nil annotation:nil];
    }
    [self activateChat];
}
- (void)activateChat {
    [_coordinator activate];
    if (PreviousCrash) {
        [self offerIncident:PreviousCrash];
        [PreviousCrash release];
        PreviousCrash = nil;
    }
}
- (void)applicationDidEnterBackground:(UIApplication *)app { (void)app; CGXIncidentBackground(YES); }
- (void)applicationWillEnterForeground:(UIApplication *)app { (void)app; CGXIncidentBackground(NO); }
- (void)applicationDidReceiveMemoryWarning:(UIApplication *)app { (void)app; CGXIncidentMemoryWarning(); }
- (void)remoteControlReceivedWithEvent:(UIEvent*)event{if(event.type==UIEventTypeRemoteControl)[NSNotificationCenter.defaultCenter postNotificationName:CGXMediaRemoteControlNotification object:nil userInfo:@{@"subtype":@(event.subtype)}];} // read aloud: the playback device acts
- (void)dealloc{[_deferredBootstrap release];[_launchURL release];[NSNotificationCenter.defaultCenter removeObserver:self];[_incident release];_reportOffer.delegate=nil;[_reportOffer release];[self clearStartupForm];[_coordinator deactivate];[_coordinator release];[_window release];[super dealloc];}
@end
int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *directory = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches"];
        PreviousCrash = [CGXBeginCrashCapture(directory,DeviceFacts()) retain];
        if (!CGXIncidentEarlyCrash(PreviousCrash))
            CGXWebPortBootstrap(NO, CGXDeferWebCoreBridge(UIDevice.currentDevice.systemVersion.integerValue));
        CGXIncidentSetPhase(CGXPhaseLaunch);
    } // Release the temporary manifest, hashing and image lists before opening chat.
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(ChatGPTXApp.class));
    }
}
