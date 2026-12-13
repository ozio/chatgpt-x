#import <Foundation/Foundation.h>
// Codex pairing request trace for comparing against the reference client.
// Lines go to NSLog (device syslog, prefix "[CodexPair]") and to
// Library/Caches/codex-pair-debug.log (capped at 64 KB). Secrets never reach it:
// authorization codes, PKCE verifier/challenge, state, Authorization and
// account headers are logged only as "<redacted len=N>"; response bodies only
// as key names, value types, non-secret protocol fields and the server's error
// type/code/param/message (cut to 400 characters).
void CGXCodexPairDebugLog(NSString *line);
NSString *CGXCodexPairDebugRequest(NSURLRequest *request);
NSString *CGXCodexPairDebugResponse(NSDictionary *response,NSError *transport);
NSString *CGXCodexPairDebugQuery(NSString *query);
#ifdef CGX_PUBLIC_RELEASE
// Keep argument type checking and unused-variable diagnostics without evaluating traces.
#define CGXCodexPairDebugLog(...) do { if (0) CGXCodexPairDebugLog(__VA_ARGS__); } while (0)
#endif
