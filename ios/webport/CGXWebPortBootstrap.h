#import <Foundation/Foundation.h>
// Call once on the main thread before UIApplicationMain / any WebView.
// A failed or partially initialized engine is never retried in this process.
BOOL CGXWebPortBootstrap(BOOL requireBundled, BOOL deferBridge);
// Call before creating the first app view. No-op after a failed or skipped bootstrap.
void CGXWebPortFinishLaunch(void);
NSDictionary *CGXWebPortDiagnostics(void);
NSDictionary *CGXWebPortResourceAudit(void);
