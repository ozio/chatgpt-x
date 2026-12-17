#import "CGXAppUpdates.h"
#include <assert.h>

static UIAlertView *shown;
static NSURL *opened;
static BOOL installerWorks = YES;

@implementation UIApplication
+ (UIApplication *)sharedApplication {
    static UIApplication *app;
    if (!app) app = [UIApplication new];
    return app;
}
- (BOOL)openURL:(NSURL *)url {
    assert(!opened);
    opened = url;
    return installerWorks || [url.scheme isEqual:@"https"];
}
@end

@implementation UIAlertView
- (id)initWithTitle:(NSString *)title message:(NSString *)message delegate:(id<UIAlertViewDelegate>)delegate
    cancelButtonTitle:(NSString *)cancel otherButtonTitles:(NSString *)first, ... {
    assert(title.length && message.length && cancel.length && (!!delegate == !!first));
    if ((self = [super init])) { self.delegate = delegate; self.message = message; }
    return self;
}
- (NSInteger)firstOtherButtonIndex { return 1; }
- (void)show { assert(!shown); shown = [self retain]; }
- (void)dealloc { [_message release]; [super dealloc]; }
@end

static void Dismiss(NSInteger button) {
    assert(shown && (!button || shown.delegate));
    UIAlertView *alert = shown;
    shown = nil;
    [alert.delegate alertView:alert didDismissWithButtonIndex:button];
    [alert release];
}

@interface RecoveryHost : NSObject <CGXAppUpdateHost>
@property(nonatomic) NSUInteger changes;
@property(nonatomic) BOOL blocked;
@end
@implementation RecoveryHost
- (BOOL)canPresentAppUpdate:(BOOL)manual { return manual; }
- (BOOL)canInstallAppUpdate { return !_blocked; }
- (void)appUpdateChanged { assert(NSThread.isMainThread); _changes++; }
@end

static void Check(CGXAppUpdates *updates, RecoveryHost *host) {
    NSUInteger before = host.changes;
    assert(!shown && !opened);
    [updates checkNow];
    [updates checkNow];
    assert(updates.checking && host.changes == before + 1);
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
    while (updates.checking && limit.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(!updates.checking && host.changes == before + 2 && shown && !opened);
}

void ReplayUpdatePrompts(NSInteger *feedBuild) {
    NSString *domain = NSBundle.mainBundle.bundleIdentifier;
    assert([domain hasPrefix:@"io.ozio.tests.updates."]);
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults removePersistentDomainForName:domain];
    RecoveryHost *host = [RecoveryHost new];
    CGXAppUpdates *updates = [CGXAppUpdates new];
    updates.host = host;
    Check(updates, host);
    assert([updates.availableVersion isEqual:@"1.10.0"]);
    Dismiss(2); // skip
    assert(!updates.availableVersion && !opened);
    Check(updates, host); // manual checks can still offer a skipped version
    Dismiss(0);
    assert(!opened);
    Check(updates, host);
    UIApplication.sharedApplication.applicationState = UIApplicationStateBackground;
    Dismiss(1);
    [updates checkNow];
    assert(!opened && !updates.checking && !shown);
    UIApplication.sharedApplication.applicationState = UIApplicationStateActive;
    Check(updates, host);
    host.blocked = YES;
    Dismiss(1);
    assert(shown && !shown.delegate && !opened);
    Dismiss(0);
    host.blocked = NO;
    Check(updates, host);
    Dismiss(1);
    assert([opened.absoluteString isEqual:@"itms-services://?action=download-manifest&url=https://revivr.sh/chatgpt-x/1.10.0/manifest.plist"]);
    opened = nil;
    installerWorks = NO;
    Check(updates, host);
    Dismiss(1);
    assert([opened.scheme isEqual:@"itms-services"]);
    opened = nil;
    Dismiss(0); // decline Safari
    assert(!opened);
    *feedBuild = 0;
    Check(updates, host);
    Dismiss(1); // failed check must not install a cached release
    assert([opened.absoluteString isEqual:@"https://revivr.sh/chatgpt-x/"]);
    opened = nil;
    *feedBuild = 400; // higher version, same build: offer the site, never an OTA downgrade
    Check(updates, host);
    assert(!updates.availableVersion && shown.delegate && [shown.message containsString:@"revivr.sh"]);
    Dismiss(1);
    assert([opened.absoluteString isEqual:@"https://revivr.sh/chatgpt-x/"]);
    opened = nil;
    *feedBuild = 399;
    Check(updates, host);
    assert(!updates.availableVersion && !shown.delegate);
    Dismiss(0);
    updates.host = nil;
    [updates checkNow];
    assert(!updates.checking && !opened && !shown);
    [updates release];
    [host release];
    [defaults removePersistentDomainForName:domain];
    puts("UPDATE_PROMPTS_OK");
}
