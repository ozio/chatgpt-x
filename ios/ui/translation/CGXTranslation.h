#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// translation.translate: one explicit request per tap; a running or uncertain
// translation is never repeated automatically.
@interface CGXTranslation : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) BOOL busy, uncertain;
@property (nonatomic, readonly) NSString *result, *issue, *operationId;
@property (nonatomic, readonly) NSString *refusal; // why the last -translate: returned NO: busy | invalid | restricted | not_repeated
- (BOOL)translate:(NSString *)text from:(NSString *)source to:(NSString *)target;
- (void)cancel;
@end
