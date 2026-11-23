#import "CGXWebSession.h"
@interface CGXWebTransport:NSObject<CGXWebProvider>{NSString *_roots;NSTimeInterval (^_clock)(void);}
- (id)initWithRoots:(NSString *)roots clock:(NSTimeInterval (^)(void))clock;
@end
