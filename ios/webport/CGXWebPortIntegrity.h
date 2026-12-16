#import <Foundation/Foundation.h>

// Diagnostic only. The caller has already rejected the complete file hash.
NSString *CGXWebPortFailure(NSString *path, NSDictionary *probe, NSString *actual, BOOL stable);

NSArray *CGXWebPortNativeFiles(BOOL system);
NSString *CGXWebPortSystemPath(NSString *relative);
BOOL CGXWebPortValidManifest(id manifest);
BOOL CGXWebPortCacheComplete(NSDictionary *files, NSString *payload, BOOL system);
