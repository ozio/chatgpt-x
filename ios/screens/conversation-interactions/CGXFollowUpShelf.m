#import "CGXFollowUpShelf.h"
#import "../common/CGXScopedOperation.h"
#import "../common/CGXOperationAccess.h"

@interface CGXFollowUpShelf () <CGXChatModelDelegate> {
    CGXAPICore *_core; CGXScopedOperation *_call; NSMutableSet *_asked; NSMutableDictionary *_items; NSString *_pending, *_last, *_skipped; NSUInteger _requests, _shown;
}
@end
// After the service refuses the shelf (404), it is not asked again for a week: the route
// may not be open to this client, and one refused request per answer would be waste.
static NSString *const kShelfPause = @"CGXFollowUpShelfPausedUntil";
static BOOL ShelfPaused(void) { id until = [NSUserDefaults.standardUserDefaults objectForKey:kShelfPause]; return [until isKindOfClass:NSDate.class] && [until timeIntervalSinceNow] > 0 && [until timeIntervalSinceNow] < 8 * 86400; }
@implementation CGXFollowUpShelf
- (id)initWithCore:(CGXAPICore *)core {
    if ((self = [super init])) { _core = [core retain]; _call = [[CGXScopedOperation alloc] initWithCore:core]; _call.delegate = self; _asked = [[NSMutableSet alloc] init]; _items = [[NSMutableDictionary alloc] init]; }
    return self;
}
- (NSArray *)itemsForMessage:(NSString *)messageId conversation:(NSString *)conversationId {
    if (![messageId isKindOfClass:NSString.class] || ![conversationId isKindOfClass:NSString.class]) return nil;
    NSString *key = [messageId lowercaseString];
    if (_items[key]) return _items[key];
    if ([_asked containsObject:key] || _call.busy || !CGXCanPerformOperation(_core, @"chat.followupShelf.get")) return nil;
    if (ShelfPaused()) { [_last release]; _last = [@"paused" copy]; return nil; }
    [_asked addObject:key]; [_pending release]; _pending = [key copy]; _requests++; [_last release]; _last = [@"requested" copy];
    if (![_call perform:@"chat.followupShelf.get" parameters:@{@"conversationId":conversationId, @"messageId":messageId}]) { [_pending release]; _pending = nil; }
    return nil;
}
- (NSArray *)cachedItemsForMessage:(NSString *)messageId { return [messageId isKindOfClass:NSString.class] ? _items[[messageId lowercaseString]] : nil; }
- (void)noteSkipped:(NSString *)reason { if ([reason isEqual:_skipped]) return; [_skipped release]; _skipped = [reason copy]; }
- (NSDictionary *)diagnostics { return @{@"requests":@(_requests), @"last":_last ?: @"none", @"items":@(_shown), @"skipped":_skipped ?: @"none", @"available":@(CGXCanPerformOperation(_core, @"chat.followupShelf.get")), @"paused":@(ShelfPaused())}; }
- (void)chatModelDidChange:(id)model {
    if (model != _call || _call.busy || !_pending) return;
    NSString *key = [[_pending retain] autorelease]; [_pending release]; _pending = nil;
    NSDictionary *r = _call.error ? nil : _call.result;
    [_last release]; _last = [(_call.error ? [@"error:" stringByAppendingString:_call.error.userInfo[@"code"] ?: @"unknown"] : @"received") copy];
    if ([_call.error.userInfo[@"code"] isEqual:@"not_found"]) [NSUserDefaults.standardUserDefaults setObject:[NSDate dateWithTimeIntervalSinceNow:7 * 86400] forKey:kShelfPause];
    if (![[r[@"messageId"] lowercaseString] isEqual:key]) return; // failed or not this answer: no shelf, no retry
    NSArray *items = [r[@"items"] isKindOfClass:NSArray.class] ? r[@"items"] : @[];
    _items[key] = items; _shown = items.count;
    if (items.count) [_delegate chatModelDidChange:self];
}
- (void)detach { _delegate = nil; _call.delegate = nil; [_call cancel]; }
- (void)dealloc { [self detach]; [_call release]; [_core release]; [_asked release]; [_items release]; [_pending release]; [_last release]; [_skipped release]; [super dealloc]; }
@end
