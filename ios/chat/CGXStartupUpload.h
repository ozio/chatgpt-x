#import <Foundation/Foundation.h>

// Call off the main thread only after the user confirms. Returns the server
// reference for a saved report, or nil if delivery could not be confirmed.
NSString *CGXUploadStartupReport(NSDictionary *report, NSString *roots);
