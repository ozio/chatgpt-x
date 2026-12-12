#import "CGXAppUpdates.h"
#import "CGXAppRelease.h"
#import "../localization/CGXLocalization.h"

static NSString *const LastAttempt = @"CGXAppUpdateLastAttempt";
static NSString *const Latest = @"CGXAppUpdateLatest";
static NSString *const Announced = @"CGXAppUpdateAnnouncedBuild";

@interface CGXAppUpdates () <UIAlertViewDelegate> {
    NSDictionary *_available;
    UIAlertView *_offer;
    BOOL _manual;
}
@end

@implementation CGXAppUpdates
@synthesize checking = _checking, host = _host;

- (id)init {
    if ((self = [super init])) {
        NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:Latest];
        if (CGXAppReleaseIsNewer(saved, NSBundle.mainBundle.infoDictionary) &&
            [saved[@"bytes"] isKindOfClass:NSNumber.class]) _available = [saved copy];
    }
    return self;
}

- (NSString *)availableVersion { return _available[@"version"]; }

- (void)notice:(NSString *)message {
    [[[[UIAlertView alloc] initWithTitle:@"ChatGPT X" message:message delegate:nil
        cancelButtonTitle:CGXL(@"OK") otherButtonTitles:nil] autorelease] show];
}

- (void)offerIfReady:(BOOL)manual {
    if (!_available || _offer || ![_host canPresentAppUpdate:manual]) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (!manual && ([_available[@"build"] isEqual:[defaults stringForKey:Announced]] ||
                    ![_host canInstallAppUpdate])) return;
    NSString *message = [NSString stringWithFormat:
        CGXL(@"ChatGPT X %@ (build %@), %@ MB. Requires AppSync Unified. Confirm in iOS, then wait for installation on the Home screen."),
        _available[@"version"], _available[@"build"], @(([_available[@"bytes"] integerValue] + 500000) / 1000000)];
    _offer = [[UIAlertView alloc] initWithTitle:CGXL(@"Update available") message:message delegate:self
        cancelButtonTitle:CGXL(@"Later") otherButtonTitles:CGXL(@"Install"), nil];
    [_offer show];
    [defaults setObject:_available[@"build"] forKey:Announced];
}

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (alert != _offer) return;
    BOOL install = index == alert.firstOtherButtonIndex;
    _offer.delegate = nil;
    [_offer release];
    _offer = nil;
    if (!install || !_host || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (![_host canInstallAppUpdate]) {
        [self notice:CGXL(@"Finish any active tasks and save or clear your draft before updating.")];
        return;
    }
    NSURL *url = CGXAppInstallURL(_available);
    if (!url || ![UIApplication.sharedApplication openURL:url]) {
        [self notice:CGXL(@"Could not open the iOS installer. Open revivr.sh in Safari to download the IPA.")];
    }
}

- (void)finished:(NSDictionary *)release {
    BOOL manual = _manual;
    _manual = _checking = NO;
    if (release) {
        [_available release];
        _available = CGXAppReleaseIsNewer(release, NSBundle.mainBundle.infoDictionary) ? [release copy] : nil;
        if (_available) [NSUserDefaults.standardUserDefaults setObject:_available forKey:Latest];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:Latest];
    }
    [_host appUpdateChanged];
    if (release && _available) [self offerIfReady:manual];
    else if (manual && [_host canPresentAppUpdate:YES])
        [self notice:release ? CGXL(@"No newer version is available.") :
            CGXL(@"Could not check for updates. Try again later.")];
}

- (void)check:(BOOL)manual {
    if (_offer || !_host || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (manual) _manual = YES;
    if (_checking) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (!manual && !CGXAppUpdateDue([defaults objectForKey:LastAttempt], [NSDate date])) {
        [self offerIfReady:NO];
        return;
    }
    [defaults setObject:[NSDate date] forKey:LastAttempt];
    _checking = YES;
    [_host appUpdateChanged];
    NSString *roots = [NSBundle.mainBundle pathForResource:@"roots" ofType:@"pem"];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        @autoreleasepool {
            NSDictionary *release = CGXFetchAppRelease(roots);
            dispatch_async(dispatch_get_main_queue(), ^{ [self finished:release]; });
        }
    });
}

- (void)checkAutomatically {
#if !defined(CGX_CHAT_ACCEPTANCE) && !defined(CGX_PERF_PROBE)
    [self check:NO];
#endif
}
- (void)checkNow { [self check:YES]; }
- (void)dealloc {
    _offer.delegate = nil;
    [_offer release];
    [_available release];
    [super dealloc];
}
@end
