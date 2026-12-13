#import "../localization/CGXLocalization.h"
#import <UIKit/UIKit.h>
#import "../chat/CGXChatCoordinator.h"
#import "../chat/CGXChatScreens.h"
#import "../chat/CGXChatRemoteImages.h"
#import "../api/attachments/CGXAttachmentPolicy.h"
#import "CGXTheme.h"
#import "CGXFormViewController.h"
#include <sys/utsname.h>
#ifdef CGX_DEV_RECEIPT
#include <unistd.h>
#endif
#import "../chat/CGXStartupDiagnostics.h"
#import "../chat/CGXStartupUpload.h"
#import "../webport/CGXWebPortBootstrap.h"
#import "../screens/conversation-interactions/CGXConversationInteractions.h"
#import "../api/media/CGXLocalMediaDevice.h"
#ifdef CGX_PERF_PROBE
#import "../chat/CGXChatPerfProbe.h"
#endif
#ifdef CGX_CHAT_ACCEPTANCE
void CGXChatAcceptanceStart(UIWindow*,CGXChatCoordinator*);
#endif
// UIResponder: the end of the responder chain, so lock-screen/headset play-pause reaches -remoteControlReceivedWithEvent:.
@interface ChatGPTXApp:UIResponder<UIApplicationDelegate,CGXFormDelegate,UIAlertViewDelegate>{
    UIAlertView *_reportOffer;
    CGXFormRow *_reportRow;
    CGXFormViewController *_reportForm;
    UIWindow*_window;UIView*_privacy;CGXChatCoordinator*_coordinator;}
@property(nonatomic,retain)UIWindow*window;
@end
@implementation ChatGPTXApp
@synthesize window=_window;
static CGXFormRow *StartupFact(NSString *title, NSString *value, NSString *identifier) {
    CGXFormRow *row = [CGXFormRow rowWithKind:CGXFormRowValue title:title];
    row.value = value;
    row.identifier = identifier;
    return row;
}

// One screen, readable in a single photo of an iPhone 5: the code and the cause,
// what to do, then the facts a bug report needs in Settings › About style.
- (void)showStartupFailure:(NSDictionary *)bootstrap error:(NSError *)error {
    NSBundle *bundle = NSBundle.mainBundle;
    struct utsname hardware;
    NSString *model = uname(&hardware) == 0 ? [NSString stringWithUTF8String:hardware.machine] : nil;
    NSDictionary *report = CGXStartupReport(bootstrap, error,
        [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"],
        [bundle objectForInfoDictionaryKey:@"CFBundleVersion"], UIDevice.currentDevice.systemVersion, model);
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
    NSURL *package = CGXStartupPackageURL(report);
    if (package) {
        if ([UIApplication.sharedApplication canOpenURL:package]) {
            CGXFormRow *open = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Open package in Cydia")];
            open.identifier = @"startup.cydia";
            open.userInfo = report;
            [fix addObject:open];
        } else {
            action.title = CGXL(@"Cydia is unavailable. This app requires a jailbroken device with Cydia Substrate.");
        }
    }

    NSMutableArray *facts = [NSMutableArray arrayWithObjects:
        StartupFact(@"ChatGPT X", report[@"version"], @"startup.version"),
        StartupFact(@"iOS", report[@"system"], @"startup.system"), nil];
    if (report[@"model"]) [facts addObject:StartupFact(CGXL(@"Device"), report[@"model"], @"startup.model")];
    if (report[@"engine"]) [facts addObject:StartupFact(@"WebPort", report[@"engine"], @"startup.engine")];
    if (report[@"loader"]) [facts addObject:StartupFact(CGXL(@"Loader"), report[@"loader"], @"startup.loader")];
    CGXFormRow *send = [CGXFormRow rowWithKind:CGXFormRowButton title:CGXL(@"Send error report…")];
    send.identifier = @"startup.send";
    send.userInfo = report;
    [facts addObject:send];
    CGXFormSection *about = [CGXFormSection sectionWithTitle:nil rows:facts];
    about.footer = [CGXL(@"Report it with a photo of this screen:") stringByAppendingString:@"\ngithub.com/ozio/chatgpt-x/issues"];

    failure.sections = @[[CGXFormSection sectionWithTitle:nil rows:@[problem]],
                         [CGXFormSection sectionWithTitle:CGXL(@"What to do") rows:fix], about];
    _window.rootViewController = [[[UINavigationController alloc] initWithRootViewController:failure] autorelease];
    [_window makeKeyAndVisible];
}

- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row {
    if ([row.identifier isEqual:@"startup.send"] && !row.busy && !_reportOffer) {
        _reportRow = [row retain];
        _reportForm = [form retain];
        _reportOffer = [[UIAlertView alloc] initWithTitle:CGXL(@"Send error report?")
            message:CGXL(@"Send the error code, app and iOS versions, device model and WebPort details shown here to revivr.sh? Stored for 30 days. No chats or account data.")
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

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (alert != _reportOffer) return;
    BOOL send = index == alert.firstOtherButtonIndex;
    CGXFormRow *row = [_reportRow autorelease];
    CGXFormViewController *form = [_reportForm autorelease];
    _reportRow = nil;
    _reportForm = nil;
    _reportOffer.delegate = nil;
    [_reportOffer release];
    _reportOffer = nil;
    if (!send || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;

    row.busy = YES;
    row.title = CGXL(@"Sending report…");
    [form.tableView reloadData];
    NSString *roots = [NSBundle.mainBundle pathForResource:@"roots" ofType:@"pem"];
    NSDictionary *report = row.userInfo;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSString *reference = CGXUploadStartupReport(report, roots);
            dispatch_async(dispatch_get_main_queue(), ^{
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
                [form.tableView reloadData];
            });
        }
    });
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)app; (void)options;
    [CGXTheme applyAppearance];
    CGXChatApplySavedLook();
    CGXChatRemoteImagesInstall();
    _window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    NSDictionary *bootstrap = CGXWebPortDiagnostics();
#ifdef CGX_DEV_RECEIPT
    // One-shot UI fixture for a phone with a working engine. Never change the
    // installed libraries or try to initialize WebPort twice.
    NSString *preview = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches/CGXPreviewSubstrate.once"];
    if ([bootstrap[@"ready"] boolValue] && unlink(preview.fileSystemRepresentation) == 0)
        bootstrap = @{@"ready":@NO, @"issue":@"substrate_not_found", @"source":@"bundled"};
#endif
    NSError *error = nil;
    if ([bootstrap[@"ready"] boolValue])
        _coordinator = [[CGXChatCoordinator alloc] initWithWindow:_window error:&error];
    if (!_coordinator) {
        [self showStartupFailure:bootstrap error:error];
        return YES;
    }
    _window.rootViewController = _coordinator.root;
    [_window makeKeyAndVisible];
 // Finish UIKit launch before the provider/auth chain restores the existing session.
 // The full legacy API registry can otherwise consume the iOS6 launch watchdog budget.
 [self performSelector:@selector(startCoordinator) withObject:nil afterDelay:0];
#ifdef CGX_PERF_PROBE
 CGXPerfProbeMark(@"didFinishLaunching");
#endif
 return YES;}
- (void)startCoordinator{[_coordinator start];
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
 /* chatgpt:/openai:/com.openai.chat:/codex: links: routes.resolve after the session is ready; the draft stays, nothing is sent. */
 if(CGXIsChatRoute(url))return url.absoluteString.length<=4096&&!url.user&&!url.password&&!url.port&&[_coordinator openRouteURL:url];if(![url.scheme isEqual:@"chatgptx-auth"]||url.query||url.fragment||url.user||url.password||url.port)return NO;if([url.host isEqual:@"open"])return !url.path.length;if([url.host isEqual:@"conversation"]&&[url.path hasPrefix:@"/"])return[_coordinator openConversationIdentifier:[url.path substringFromIndex:1]];return NO;
}
- (void)applicationWillResignActive:(UIApplication*)app{(void)app;[_coordinator deactivate];if(!_privacy){_privacy=[[UIView alloc]initWithFrame:_window.bounds];_privacy.backgroundColor=[CGXTheme contentBackgroundColor];[_window addSubview:_privacy];}}
- (void)applicationDidBecomeActive:(UIApplication*)app{(void)app;[_privacy removeFromSuperview];[_privacy release];_privacy=nil;[_coordinator activate];}
- (void)remoteControlReceivedWithEvent:(UIEvent*)event{if(event.type==UIEventTypeRemoteControl)[NSNotificationCenter.defaultCenter postNotificationName:CGXMediaRemoteControlNotification object:nil userInfo:@{@"subtype":@(event.subtype)}];} // read aloud: the playback device acts
- (void)dealloc{_reportOffer.delegate=nil;[_reportOffer release];[_reportRow release];[_reportForm release];[_coordinator deactivate];[_coordinator release];[_privacy release];[_window release];[super dealloc];}
@end
int main(int argc,char**argv){NSAutoreleasePool*p=[NSAutoreleasePool new];CGXWebPortBootstrap(NO);int result=UIApplicationMain(argc,argv,nil,NSStringFromClass(ChatGPTXApp.class));[p drain];return result;}
