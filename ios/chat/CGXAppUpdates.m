#import "CGXAppUpdates.h"
#import "CGXAppRelease.h"
#import "../localization/CGXLocalization.h"

static NSString *const LastAttempt = @"CGXAppUpdateLastAttempt";
static NSString *const Latest = @"CGXAppUpdateLatest";
static NSString *const Skipped = @"CGXAppUpdateSkippedVersion";

@interface CGXAppUpdates () <UIAlertViewDelegate> {
    NSDictionary *_available;
    UIAlertView *_offer;
    BOOL _manual, _checkedThisLaunch, _lastCheckFailed, _offeringWebsite;
    NSString *_offeredVersion;
    NSUInteger _retries;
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

- (NSString *)availableVersion {
    NSString *version = _available[@"version"];
    return [version isEqual:[NSUserDefaults.standardUserDefaults stringForKey:Skipped]] ? nil : version;
}

- (void)notice:(NSString *)message {
    [[[[UIAlertView alloc] initWithTitle:@"ChatGPT X" message:message delegate:nil
        cancelButtonTitle:CGXL(@"OK") otherButtonTitles:nil] autorelease] show];
}

// Safari can still reach the download page if the app's CA bundle is missing.
- (void)offerWebsite:(NSString *)message {
    _offeringWebsite = YES;
    _offer = [[UIAlertView alloc] initWithTitle:@"revivr.sh" message:message delegate:self
        cancelButtonTitle:CGXL(@"Cancel") otherButtonTitles:CGXL(@"Open in Safari"), nil];
    [_offer show];
}

- (void)offerIfReady:(BOOL)manual {
    if (!_available || _offer || !_host) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (!CGXAppUpdateShouldOffer(_available[@"version"], [defaults stringForKey:Skipped],
                                 _offeredVersion, manual)) return;
    if (![_host canPresentAppUpdate:manual] || (!manual && ![_host canInstallAppUpdate])) {
        // Allow startup synchronization to finish without fetching the feed again.
        if (!manual && _retries && UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
            _retries--;
            [self performSelector:@selector(retryOffer) withObject:nil afterDelay:5];
        }
        return;
    }
    NSString *message = [NSString stringWithFormat:
        CGXL(@"ChatGPT X %@ (build %@), %@ MB. Requires AppSync Unified. Confirm in iOS, then wait for installation on the Home screen."),
        _available[@"version"], _available[@"build"], @(([_available[@"bytes"] integerValue] + 500000) / 1000000)];
    _offer = [[UIAlertView alloc] initWithTitle:CGXL(@"Update available") message:message delegate:self
        cancelButtonTitle:CGXL(@"Later") otherButtonTitles:CGXL(@"Install"), CGXL(@"Skip This Version"), nil];
    [_offer show];
    [_offeredVersion release];
    _offeredVersion = [_available[@"version"] copy];
}

- (void)retryOffer {
    if (!_checking) [self offerIfReady:NO];
}

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (alert != _offer) return;
    BOOL confirm = index == alert.firstOtherButtonIndex;
    BOOL skip = index == alert.firstOtherButtonIndex + 1;
    _offer.delegate = nil;
    [_offer release];
    _offer = nil;
    if (_offeringWebsite) {
        _offeringWebsite = NO;
        if (confirm && _host && UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
            ![UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://revivr.sh/chatgpt-x/"]])
            [self notice:@"https://revivr.sh/chatgpt-x/"];
        return;
    }
    if (skip) {
        [NSUserDefaults.standardUserDefaults setObject:_available[@"version"] forKey:Skipped];
        [NSUserDefaults.standardUserDefaults synchronize]; // persist before a forced exit on iOS 6
        [_host appUpdateChanged];
        return;
    }
    if (!confirm || !_host || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (![_host canInstallAppUpdate]) {
        [self notice:CGXL(@"Finish any active tasks and save or clear your draft before updating.")];
        return;
    }
    NSURL *url = CGXAppInstallURL(_available);
    if (!url || ![UIApplication.sharedApplication openURL:url]) {
        [self offerWebsite:CGXL(@"Could not open the iOS installer. Open revivr.sh in Safari to download the IPA.")];
    }
}

- (void)finished:(NSDictionary *)release {
    BOOL manual = _manual;
    _manual = _checking = NO;
    CGXReleaseComparison comparison = CGXCompareAppRelease(release, NSBundle.mainBundle.infoDictionary);
    _lastCheckFailed = comparison == CGXReleaseUnknown;
    if (release) {
        [_available release];
        _available = comparison == CGXReleaseNewer ? [release copy] : nil;
        if (_available) [NSUserDefaults.standardUserDefaults setObject:_available forKey:Latest];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:Latest];
    }
    [_host appUpdateChanged];
    if (comparison == CGXReleaseNewer) [self offerIfReady:manual];
    else if (manual && [_host canPresentAppUpdate:YES]) {
        if (comparison == CGXReleaseNotNewer) [self notice:CGXL(@"No newer version is available.")];
        else [self offerWebsite:CGXL(@"Could not check for updates. Open revivr.sh to check manually.")];
    }
}

- (void)check:(BOOL)manual {
    if (_offer || !_host || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (manual) _manual = YES;
    if (_checking) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(retryOffer) object:nil];
    _retries = 3;
    if (!manual && _checkedThisLaunch && !CGXAppUpdateDue([defaults objectForKey:LastAttempt], [NSDate date], _lastCheckFailed)) {
        [self offerIfReady:NO];
        return;
    }
    _checkedThisLaunch = YES;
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
    [_offeredVersion release];
    [super dealloc];
}
@end
