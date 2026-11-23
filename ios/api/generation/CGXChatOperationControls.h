#import "../CGXAPICore.h"
#import "../dictation/CGXDictationRecorder.h"
// Private runtime boundary. Unsigned requests and audio bytes never enter DTOs.
@protocol CGXChatControlHTTP <NSObject>
- (id<CGXAPITask>)performRequest:(NSURLRequest*)request context:(NSDictionary*)context completion:(void(^)(NSDictionary*response,NSError*error))completion;
@end
// Put OUTSIDE the existing local/session/native-send provider chain. Pass the
// SAME directory to this provider and Core for immutable no-dispatch retry.
// Optional HTTP capabilities default to empty: explicit candidate enabling is
// separate from native service admission and never enables a remote fallback.
@interface CGXChatOperationControls:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next HTTP:(id<CGXChatControlHTTP>)HTTP recorder:(id<CGXDictationRecorder>)recorder coreJournalDirectory:(NSString*)directory controlJournalDirectory:(NSString*)controls capabilities:(NSSet*)capabilities error:(NSError**)error;
// Trusted in-process send host only, if the actual generation supplied one.
- (BOOL)bindConduitToken:(NSString*)token operation:(NSString*)operation context:(NSDictionary*)context;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
