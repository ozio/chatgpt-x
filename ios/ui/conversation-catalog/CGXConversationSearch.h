#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// history.search paging (replaces the drawer's local title filter).
@interface CGXConversationSearch : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSString *query;
@property (nonatomic, readonly) NSArray *items;   // SearchItem DTOs
@property (nonatomic, readonly) NSString *nextToken;
@property (nonatomic, readonly) BOOL busy, loaded;
@property (nonatomic, readonly) NSString *issue;  // error code or nil
- (void)setQuery:(NSString *)query;               // trims; cancels the previous query; does not read
- (BOOL)search;                                   // first page of the current query
- (BOOL)loadMore;
- (void)cancel;
- (void)reset;
@end
