#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// The follow-up shelf of the latest answer: suggestions the service gives on a request of its
// own (chat.followupShelf.get) for an answer marked eligible. One request per answer, never
// retried; a failure leaves the answer without a shelf. Reports through the delegate.
@interface CGXFollowUpShelf : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
// The items ({id,label,prompt,tier,sourceId}) for this answer; asks for them the first time.
- (NSArray *)itemsForMessage:(NSString *)messageId conversation:(NSString *)conversationId;
- (NSArray *)cachedItemsForMessage:(NSString *)messageId; // never asks
- (void)noteSkipped:(NSString *)reason; // diagnostics: why a finished answer got no request
@property (nonatomic, readonly) NSDictionary *diagnostics; // counts and the last outcome, no text
- (void)detach;
@end
