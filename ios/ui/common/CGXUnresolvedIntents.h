#import <Foundation/Foundation.h>

// Unknown-outcome writes, keyed by intent (e.g. "conversations.delete:<id>"): never sent
// again with a new operation ID; the owner change (sign-out) forgets them.
void CGXMarkIntentUnresolved(NSString *key);
BOOL CGXIntentIsUnresolved(NSString *key);
void CGXForgetUnresolvedIntent(NSString *key); // only after proof: confirmed completion or a proven unsent refusal
void CGXResetUnresolvedIntents(void);
