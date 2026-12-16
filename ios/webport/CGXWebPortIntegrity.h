#import <Foundation/Foundation.h>

// Diagnostic only. The caller has already rejected the complete file hash.
NSString *CGXWebPortFailure(NSString *path, NSDictionary *probe, BOOL readable, BOOL stable);
