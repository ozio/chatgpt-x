#import <Foundation/Foundation.h>
#import "CGXAPISchema.h"
@protocol CGXAPITask <NSObject>
- (void)cancel;
@end
typedef void (^CGXAPIEvent)(NSDictionary *event);
typedef void (^CGXAPIReply)(NSDictionary *result,NSError *error);
@protocol CGXAPIProvider <NSObject>
// Main-thread API. Provider replies/events on main too, bounded/backpressured.
// Context is opaque owner+workspace namespace and generation, never credentials.
- (id<CGXAPITask>)execute:(NSString *)operation parameters:(NSDictionary *)parameters
 context:(NSDictionary *)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
@optional
- (void)didValidate:(NSString *)operation result:(NSDictionary *)result context:(NSDictionary *)context;
- (void)releaseCompletedDraft:(NSString *)draftId context:(NSDictionary *)context;
@end
@class CGXAPIOperations;
@interface CGXAPICore:NSObject {
 NSDictionary *_registry,*_operations,*_context;
 id<CGXAPIProvider> _provider;
 NSMutableSet *_active;
 CGXAPIOperations *_journal;
 NSUInteger _generation;
}
- (id)initWithRegistry:(NSDictionary *)registry provider:(id<CGXAPIProvider>)provider
 journalDirectory:(NSString *)directory error:(NSError **)error;
// Invalidates all old callbacks, then changes cache/journal namespace. The key
// must be supplied by the trusted session adapter, not an editable UI user ID.
- (void)setContextKey:(NSString *)key;
- (id<CGXAPITask>)perform:(NSString *)operation parameters:(NSDictionary *)parameters
 event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (void)cancelAll;
- (NSDictionary *)diagnostics;
@end
