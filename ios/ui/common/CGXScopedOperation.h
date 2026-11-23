#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// One Core operation at a time (reads and local work). A new -perform: cancels the old
// call; late callbacks are dropped. Reports through CGXChatModelDelegate.
@interface CGXScopedOperation : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) BOOL busy;
@property (nonatomic, readonly) NSString *operation;
@property (nonatomic, readonly) NSDictionary *result, *lastEvent;
@property (nonatomic, readonly) NSError *error;
@property (nonatomic, readonly) NSUInteger events;
- (BOOL)perform:(NSString *)operation parameters:(NSDictionary *)parameters; // NO: not callable (nothing runs)
- (void)cancel;
- (void)reset;
@end
