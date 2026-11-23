#import "CGXRequestOutcome.h"

NSString *CGXRequestIssueCode(NSError *e) { NSString *c = e.userInfo[@"code"]; return [c isKindOfClass:[NSString class]] ? c : @"unknown"; }
BOOL CGXRequestMayHaveDispatched(NSError *e) { return ![e.userInfo[@"dispatch"] isEqual:@"none"]; }

BOOL CGXIsServiceStopSignal(NSString *code) {
    return [@[@"service_challenge", @"rate_limited", @"access_denied", @"not_authenticated", @"login_required", @"auth_failed", @"session_recovery", @"stale_context"] containsObject:code ?: @""];
}
// Requests whose outcome is unknown (possible dispatch, cancelled after start). The
// same request is not issued again under a new operation ID; process-wide, cleared
// on an owner change. Also the service stop signal for repeatable tool requests.
static NSMutableSet *gUnresolved; static BOOL gToolsHalted;
void CGXMarkRequestUnresolved(NSString *signature) { if (!gUnresolved) gUnresolved = [NSMutableSet new]; if (signature) [gUnresolved addObject:signature]; }
BOOL CGXRequestIsUnresolved(NSString *signature) { return signature && [gUnresolved containsObject:signature]; }
void CGXResetUnresolvedRequests(void) { [gUnresolved removeAllObjects]; gToolsHalted = NO; }
BOOL CGXToolRequestsHalted(void) { return gToolsHalted; }
NSString *CGXRequestSignature(NSString *kind, NSArray *parts) { NSMutableString *s = [NSMutableString stringWithString:kind]; for (id p in parts) [s appendFormat:@"\x1f%@", p]; return s; }

void CGXHaltToolRequests(void) { gToolsHalted = YES; }
