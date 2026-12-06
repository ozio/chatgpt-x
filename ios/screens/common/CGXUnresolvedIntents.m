#import "CGXUnresolvedIntents.h"

static NSMutableSet *gUnresolved;

void CGXMarkIntentUnresolved(NSString *key) { if (!key.length) return; if (!gUnresolved) gUnresolved = [NSMutableSet new]; [gUnresolved addObject:key]; }
BOOL CGXIntentIsUnresolved(NSString *key) { return key.length && [gUnresolved containsObject:key]; }
void CGXForgetUnresolvedIntent(NSString *key) { if (key) [gUnresolved removeObject:key]; }
void CGXResetUnresolvedIntents(void) { [gUnresolved removeAllObjects]; }
