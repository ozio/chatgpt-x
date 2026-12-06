#import "CGXChatCodexRuntime.h"
extern NSString*const CGXChatCodexModelChanged;
@interface CGXChatCodexModel:NSObject{
 id<CGXChatCodexBackend> _backend;NSMutableSet *_calls;NSMutableDictionary *_data;
 NSUInteger _epoch;NSString*_scopeID;NSError *_error;BOOL _stale,_uncertain;
 NSDictionary *_frozen;BOOL _frozenValid;
}
- (id)initWithBackend:(id<CGXChatCodexBackend>)backend;
@property(nonatomic,readonly)id<CGXChatCodexBackend> backend;
@property(nonatomic,readonly)NSDictionary*data;
// One slot of data without copying the others: the stored value is already an
// immutable JSON snapshot. Unlike data, it is not dropped when all slots together
// exceed 6 MB.
- (id)slot:(NSString*)name;
@property(nonatomic,readonly)NSError*error;
@property(nonatomic,readonly)BOOL busy,stale,uncertain;
- (id<CGXAPITask>)call:(NSString*)operation parameters:(NSDictionary*)parameters slot:(NSString*)slot mutation:(BOOL)mutation completion:(CGXAPIReply)completion;
- (void)cancel;
- (void)rebind;
- (BOOL)sameAccount;
@end
// Pure source-shaped projection; no UIKit or transport dependency.
NSArray*CGXChatCodexHistoryRows(NSDictionary*snapshot,NSDictionary*status,NSDictionary*plans,NSString*thread);
NSDictionary*CGXChatCodexInputResponse(NSDictionary*request,NSArray*selections);
NSArray*CGXChatCodexOfferedDecisions(NSDictionary*request,BOOL allow);
