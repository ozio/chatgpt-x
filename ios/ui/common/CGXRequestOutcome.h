#import <Foundation/Foundation.h>

// Service stop signals (challenge, rate limit, login/session): never offered as a retry.
BOOL CGXIsServiceStopSignal(NSString *code);
// Unknown-outcome translation/download requests and the tool stop signal are kept
// process-wide; the owner change (sign-out) forgets them.
void CGXResetUnresolvedRequests(void);
BOOL CGXToolRequestsHalted(void);

void CGXHaltToolRequests(void);
NSString *CGXRequestIssueCode(NSError *error);
BOOL CGXRequestMayHaveDispatched(NSError *error);
void CGXMarkRequestUnresolved(NSString *signature);
BOOL CGXRequestIsUnresolved(NSString *signature);
NSString *CGXRequestSignature(NSString *kind, NSArray *parts);
