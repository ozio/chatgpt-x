#import "../common/CGXChatModelDelegate.h"
#import "CGXConversationSearch.h"
#import "../common/CGXModelValidation.h"
#import "../common/CGXRequestOutcome.h"

@interface CGXConversationSearch () { CGXAPICore *_core; id<CGXAPITask> _task; NSUInteger _epoch; NSMutableArray *_items; NSMutableSet *_tokens, *_ids; NSString *_query, *_next, *_issue; BOOL _busy, _loaded; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXConversationSearch
@synthesize delegate = _delegate, query = _query, nextToken = _next, busy = _busy, loaded = _loaded, issue = _issue;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _items = [NSMutableArray new]; _tokens = [NSMutableSet new]; _ids = [NSMutableSet new]; } return self; }
- (void)dealloc { _delegate = nil; [self cancel]; [_core release]; [_items release]; [_tokens release]; [_ids release]; [_query release]; [_next release]; [_issue release]; [super dealloc]; }
- (NSArray *)items { return [[_items copy] autorelease]; }
- (void)cancel { _epoch++; [_task cancel]; [_task release]; _task = nil; _busy = NO; }
- (void)reset { [self cancel]; [_items removeAllObjects]; [_tokens removeAllObjects]; [_ids removeAllObjects]; [_next release]; _next = nil; [_issue release]; _issue = nil; _loaded = NO; }
- (void)setQuery:(NSString *)query {
    NSString *q = [query isKindOfClass:[NSString class]] ? [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    if (q.length > 256) q = [q substringToIndex:[q rangeOfComposedCharacterSequenceAtIndex:255].location];
    if ([q isEqual:_query]) return;
    [self reset]; [_query release]; _query = [q copy];
}
- (BOOL)page:(NSString *)token {
    if (_busy || !_query.length) return NO;
    _busy = YES; [_issue release]; _issue = nil;
    NSUInteger epoch = ++_epoch; __block BOOL finished = NO; NSString *query = [[_query copy] autorelease];
    id<CGXAPITask> t = [_core perform:@"history.search" parameters:@{@"query": query, @"pageToken": token ?: (id)[NSNull null], @"limit": @20} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch || ![query isEqual:_query]) return;
        [_task release]; _task = nil; _busy = NO;
        if (e || ![self accept:r token:token]) { [_issue release]; _issue = [(e ? CGXRequestIssueCode(e) : @"invalid_response") copy]; }
        [_delegate chatModelDidChange:self];
    }];
    if (!finished && epoch == _epoch) _task = [t retain];
    [_delegate chatModelDidChange:self];
    return YES;
}
- (BOOL)accept:(NSDictionary *)page token:(NSString *)token {
    if (![page isKindOfClass:[NSDictionary class]] || ![page[@"items"] isKindOfClass:[NSArray class]]) return NO;
    id next = page[@"nextToken"];
    if (next != [NSNull null] && (!CGXModelStringWithinLimit(next, 1024) || [next isEqual:token] || [_tokens containsObject:next])) return NO;
    NSMutableArray *add = [NSMutableArray array];
    for (NSDictionary *row in page[@"items"]) {
        if (![row isKindOfClass:[NSDictionary class]] || !CGXModelStringWithinLimit(row[@"id"], 128) || ![row[@"title"] isKindOfClass:[NSString class]]) return NO;
        if ([_ids containsObject:row[@"id"]]) continue;
        [_ids addObject:row[@"id"]]; [add addObject:row];
    }
    if (_items.count + add.count > 500) return NO;
    [_items addObjectsFromArray:add];
    if (token) [_tokens addObject:token];
    [_next release]; _next = next == [NSNull null] ? nil : [next copy];
    if (_next) [_tokens addObject:_next];
    _loaded = YES; return YES;
}
- (BOOL)search { if (_loaded || _busy) return NO; return [self page:nil]; }
- (BOOL)loadMore { return _next ? [self page:_next] : NO; }
@end
