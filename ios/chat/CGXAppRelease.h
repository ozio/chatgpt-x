#import <Foundation/Foundation.h>

// Public revivr.sh metadata, completely separate from the account transport.
// A malformed or incompatible response is nil, distinct from an older release.
NSDictionary *CGXAppReleaseFromResponse(NSDictionary *response);
NSDictionary *CGXFetchAppRelease(NSString *roots); // worker thread only
typedef enum {
    CGXReleaseUnknown, CGXReleaseNotNewer, CGXReleaseNewer
} CGXReleaseComparison;
CGXReleaseComparison CGXCompareAppRelease(NSDictionary *release, NSDictionary *info);
BOOL CGXAppReleaseIsNewer(NSDictionary *release, NSDictionary *info);
NSURL *CGXAppInstallURL(NSDictionary *release);
BOOL CGXAppUpdateDue(NSDate *lastAttempt, NSDate *now, BOOL failed);
BOOL CGXAppUpdateShouldOffer(NSString *version, NSString *skipped, NSString *offered, BOOL manual);
