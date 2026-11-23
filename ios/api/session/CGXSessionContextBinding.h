#import "../CGXAPISessionProvider.h"
@class CGXAPIWebAdapter;
// Foundation-only session/context synchronization, exercised without UIKit.
@interface CGXSessionContextBinding:NSObject<CGXAPISessionObserver>
- (id)initWithCore:(CGXAPICore*)core adapter:(CGXAPIWebAdapter*)adapter session:(CGXWebSession*)session
 invalidate:(void(^)(void))invalidate changed:(void(^)(void))changed;
- (void)stop;
@end
