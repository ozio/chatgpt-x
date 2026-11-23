#import "CGXChatOperationControls.h"
#import "../CGXAPIOperations.h"

@class CGXChatControlCall;
@interface CGXChatOperationControls(){
 id<CGXAPIProvider>_next;id<CGXChatControlHTTP>_HTTP;id<CGXDictationRecorder>_recorder;CGXAPIOperations*_coreJournal,*_controls;
 NSSet*_capabilities;NSMutableSet*_calls;NSMutableDictionary*_generations,*_drafts;NSString*_scope,*_recordingKey,*_recordingID;NSUInteger _epoch,_retries,_stopRequests,_transcriptions;
}
- (void)cancel:(CGXChatControlCall *)call;
- (BOOL)current:(CGXChatControlCall *)call;
- (void)complete:(CGXChatControlCall *)call result:(NSDictionary *)result error:(NSError *)error;
- (void)adopt:(id<CGXAPITask>)task call:(CGXChatControlCall *)call;
@end
@interface CGXChatControlCall:NSObject<CGXAPITask>{@public CGXChatOperationControls*owner;NSString*command,*control,*capture,*retryDraft;NSDictionary*parameters,*context;CGXAPIReply reply;CGXAPIEvent event;id<CGXAPITask>child;BOOL terminal,dispatched,ownsCore;}
@end

@interface CGXChatOperationControls (Dictation)
- (void)updateRecordingForScopeChange:(BOOL)changingScope;
- (void)restoreRecordingForCurrentScope;
- (void)clearRecording;
- (void)performDictation:(CGXChatControlCall *)call;
@end
