#import <Foundation/Foundation.h>

// A nil refusal means the listed session can be revoked.
NSString *CGXSessionRefusal(NSDictionary *device);
// The catalogue/target IDs expire after 5 minutes: fresh means read less than 4.5 minutes ago.
BOOL CGXSessionCatalogFresh(NSDate *readAt, NSDate *now);
// account.sessions.revoke {catalogId, targetId, confirm:true}; nil: refused, stale or malformed.
NSDictionary *CGXSessionRevokeRequest(NSDictionary *sessions, NSDictionary *device, NSDate *readAt, NSDate *now);
NSDictionary *CGXSessionRevokeAllRequest(void);       // {confirmRevokeAllSessions:true}
NSString *CGXSessionKindText(NSDictionary *device);   // signed-out trusted / unavailable; nil for a session
