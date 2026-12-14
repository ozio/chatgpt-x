#import <Foundation/Foundation.h>

// Startup errors are local. Never attach filesystem paths or underlying errors.
NSError *CGXStartupError(NSString *issue);
NSError *CGXStartupStorageError(NSError *failure);
BOOL CGXStartupCanSkipStorage(NSError *failure);
// A report holds only constants and validated values, each shown as its own line:
// code (WP01…, AP00…), reason (internal name of the code), message, action,
// version "1.2.3 (388)", system "6.1.4" ("?" when unreadable) and, when known,
// model "iPhone5,2", engine (WebPort source) and loader (a recognized loader error).
NSDictionary *CGXStartupReport(NSDictionary *bootstrap, NSError *error,
                               NSString *version, NSString *build, NSString *systemVersion, NSString *model);
// The only external repair destination, available solely for Substrate failures.
NSURL *CGXStartupPackageURL(NSDictionary *report);
