#import "../CGXAPICore.h"
#import "../transport/CGXSessionRequestTransport.h"
typedef BOOL(^CGXPersonalPreferencesPolicyBinder)(NSDictionary *policy,NSDictionary *context);
// Source-recovered PERSONAL-account preflight for exactly three existing writes.
// Separate private AccountNetwork supplies authenticated account structure;
// existing B/E providers supply fresh setting DTOs and still own revision/locks,
// durable mutation journal, no-replay, dispatch receipts and readback.
@interface CGXPersonalPreferencesPolicy:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXSessionRequestTransport>)HTTP registry:(NSDictionary *)registry memoryBinder:(CGXPersonalPreferencesPolicyBinder)memory privacyBinder:(CGXPersonalPreferencesPolicyBinder)privacy;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
