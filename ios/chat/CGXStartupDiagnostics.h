#import <Foundation/Foundation.h>

// Startup errors are local. Never attach filesystem paths or underlying errors.
NSError *CGXStartupError(NSString *issue);
NSDictionary *CGXStartupReport(NSDictionary *bootstrap, NSError *error,
                               NSString *version, NSString *build, NSString *systemVersion, NSString *model);
// The only external repair destination, available solely for Substrate failures.
NSURL *CGXStartupPackageURL(NSDictionary *report);
