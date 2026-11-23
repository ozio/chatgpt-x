#import "CGXChatCodexRuntime.h"
extern NSString*const CGXChatCodexModelChanged;
@interface CGXChatCodexModel:NSObject{
 id<CGXChatCodexBackend> _backend;NSMutableSet *_calls;NSMutableDictionary *_data;
 NSUInteger _epoch;NSString*_scopeID;NSError *_error;BOOL _stale,_uncertain;
}
- (id)initWithBackend:(id<CGXChatCodexBackend>)backend;
@property(nonatomic,readonly)id<CGXChatCodexBackend> backend;
@property(nonatomic,readonly)NSDictionary*data;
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
