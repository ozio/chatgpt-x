#import "CGXWebSession.h"
@interface CGXWebKeychain:NSObject<CGXWebStore>{NSString *_service,*_legacyService;}
- (id)initWithBundle:(NSString *)bundle;
@end
@interface CGXWebSystemJar:NSObject<CGXWebCookieJar>
@end
