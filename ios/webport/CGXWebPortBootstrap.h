#import <Foundation/Foundation.h>
// Call once on the main thread before UIApplicationMain / any WebView.
// A failed or partially initialized engine is never retried in this process.
BOOL CGXWebPortBootstrap(BOOL requireBundled);
NSDictionary *CGXWebPortDiagnostics(void);
NSDictionary *CGXWebPortResourceAudit(void);
