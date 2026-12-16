#import <Foundation/Foundation.h>

extern NSString *const CGXAPIWireErrorDomain;
// Private account data stays in returned DTOs in process, never in NSError text.
NSDictionary *CGXAPIWireHistory(NSData *data, NSUInteger offset, NSUInteger limit, NSError **error);
NSDictionary *CGXAPIWireConversation(NSData *data, NSString *expectedID, NSError **error);
// The same, shown at chosen (a node of the mapping) unless the server head descends from it.
NSDictionary *CGXAPIWireConversationAt(NSData *data, NSString *expectedID, NSString *chosen, NSError **error);
// The source line of the last check that rejected wire data (0: none yet), for diagnostics.
int CGXAPIWireLastFailureLine(void);
/* Visual answers kept as fallback text because a member was too large (diagnostics). */
int CGXAPIWireVisualsDropped(void);
NSDictionary *CGXAPIWireModels(NSData *data, NSError **error);
NSDictionary *CGXAPIWireSearch(NSData *data, NSString *previousCursor, NSError **error);

// Map a server cursor into an opaque token using only the current search bindings.
NSDictionary *CGXAPIWireBindSearchPage(NSDictionary *page, NSMutableDictionary *bindings);

// Consumes ORIGINAL vendor SSE, unlike CGXEvents' normalized bridge events.
// feed returns bounded events: identity/messageSnapshot/status/complete/done.
// complete is an observed upstream completion marker; EOF/DONE alone isn't proof
// of persistence. Caller separately reconciles server IDs with a read.
@interface CGXAPIDeltaDecoder : NSObject {
    NSMutableData *_pending;
    NSMutableDictionary *_state;
    NSString *_path,*_operation;
    id _context;
    BOOL _encodingSeen,_done,_complete,_failed,_visibleMessage;
    NSUInteger _bytes,_events;
    NSUInteger _deltaFrames,_analysisFrames,_hiddenAssistantFrames,_visibleAssistantFrames;
    NSUInteger _toolFrames;NSDictionary *_toolShape,*_callShape;NSString *_imageToolMessage;NSMutableArray *_runs;NSMutableDictionary *_openRun;NSString *_runsSignature;
    NSUInteger _blocks;
    NSMutableDictionary *_frameInfo;
    NSDictionary *_failureInfo;
    NSArray *_failureEvents;
    NSString *_failureIssue;
    id _deltaPayload;
    NSMutableDictionary *_contexts;
    NSUInteger _metadataDrops; NSDictionary *_firstDrop;
}
// Process a prefix ending at a complete frame when a transport read contains
// many snapshots. The caller drains the returned batch before feeding the rest.
- (NSArray *)feedChunk:(NSData *)bytes consumed:(NSUInteger *)consumed error:(NSError **)error;
- (NSArray *)feed:(NSData *)bytes final:(BOOL)final error:(NSError **)error;
// Counts only; no message IDs/text/metadata. A rejected delta frame adds its
// shape: key names, operation and path when they are plain protocol words, the
// context number and the value's type, never its contents.
- (NSDictionary *)diagnostics;
// Failure metadata is fixed enums/counts/optional hashes of protocol tags only.
// NSError remains generic. Account DTOs stay exclusively in the event channel.
- (NSString *)failureIssue;
- (NSArray *)takeFailureEvents;
@property(nonatomic,readonly) BOOL done;
@property(nonatomic,readonly) BOOL complete;
@end
