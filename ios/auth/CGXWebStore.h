#import "CGXWebSession.h"
@interface CGXWebKeychain:NSObject<CGXWebStore>{NSString *_service,*_legacyService;NSDictionary *_durable;NSData *_pending;BOOL _flushScheduled;}
- (id)initWithBundle:(NSString *)bundle;
@end
@interface CGXWebSystemJar:NSObject<CGXWebCookieJar>
@end
