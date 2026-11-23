#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// assets.download per (message, file): {state: ready|downloading|saved|failed (no dispatch, may try again)|
// uncertain (possible dispatch or cancelled: never repeated)|blocked (stop signal)|unavailable, progress, bytes, name, issue, assetId}.
@interface CGXAttachmentDownloads : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
- (NSDictionary *)stateForFile:(NSString *)fileId message:(NSString *)messageId;
- (BOOL)download:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId;
- (void)cancelAll;
@end
