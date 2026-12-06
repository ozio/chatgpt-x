#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
@class CGXDictationModel;
@protocol CGXDictationModelDelegate<NSObject>
- (void)dictationChanged:(CGXDictationModel *)dictation;
@end
@interface CGXDictationModel:NSObject {
 CGXAPICore *_core;id<CGXAPITask>_task;id<CGXDictationModelDelegate>_delegate;
 NSString *_recordingId,*_assetId,*_phase,*_text,*_issue,*_operationId,*_retryOperation;
 NSUInteger _epoch,_maximumDurationMS,_durationMS,_bytes;BOOL _busy,_uncertain,_disposed;
 NSTimer *_limit;
}
@property(nonatomic,assign)id<CGXDictationModelDelegate>delegate;
@property(nonatomic,readonly)NSString *recordingId;
@property(nonatomic,readonly)NSString *phase;
@property(nonatomic,readonly)NSString *issue;
@property(nonatomic,copy)NSString *text;
@property(nonatomic,readonly)BOOL busy;
@property(nonatomic,readonly)BOOL uncertain;
@property(nonatomic,assign)NSUInteger maximumDurationMS;
- (id)initWithCore:(CGXAPICore *)core recordingId:(NSString *)identifier;
- (void)restoreRecording;
- (void)start;
- (void)stop;
- (void)transcribe;
- (void)retry;
- (void)discard;
- (void)prepareForBackground;
- (BOOL)canTranscribe;
- (BOOL)canRetry;
- (NSString *)insertingInto:(NSString *)draft range:(NSRange)range;
- (NSDictionary *)diagnostics;
@end
