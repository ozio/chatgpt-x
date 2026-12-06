#import <Foundation/Foundation.h>

static inline BOOL CGXModelStringWithinLimit(id v, NSUInteger max) { return [v isKindOfClass:[NSString class]] && [v length] > 0 && [v length] <= max; }
