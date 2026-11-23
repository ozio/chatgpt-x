#import <Foundation/Foundation.h>
// Pure adapters over the existing renderer; no WebView or executable HTML.
NSArray *CGXMessagePresentationRows(NSArray *messages);
NSString *CGXReadableMessageText(NSString *source,BOOL markdown);
NSDictionary *CGXMessageCopyParameters(NSString *messageId,NSString *text);
@interface CGXMessagePresentationCache:NSObject{NSMutableDictionary *_messages;NSUInteger _parses;}
- (NSArray *)rowsForMessages:(NSArray *)messages;
- (NSUInteger)parseCount;
@end
