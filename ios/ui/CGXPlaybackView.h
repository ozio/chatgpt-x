// CGXPlaybackView — local audio playback controls as an answer-part box (app.css
// .filecard look): speaker tile, file name, «0:12 / 1:30», jade progress, Play/Pause
// and Stop pills, speed segments 0,5× · 1× · 1,5× · 2×. States: idle,
// playing, paused, stopped, failed (red note + «Повторить»). The caller owns the
// player and reports its real state; the view never pretends to play.
#import "CGXPartView.h"
#import "CGXButton.h"
typedef enum { CGXPlaybackIdle = 0, CGXPlaybackPlaying, CGXPlaybackPaused, CGXPlaybackStopped, CGXPlaybackFailed } CGXPlaybackState;
@class CGXPlaybackView;
@protocol CGXPlaybackViewDelegate <CGXPartViewDelegate>
@optional
- (void)playbackViewDidTapPlay:(CGXPlaybackView *)view;   // idle/paused/stopped: start or resume (caller decides)
- (void)playbackViewDidTapPause:(CGXPlaybackView *)view;
- (void)playbackViewDidTapStop:(CGXPlaybackView *)view;
- (void)playbackViewDidTapRetry:(CGXPlaybackView *)view;
- (void)playbackView:(CGXPlaybackView *)view didChooseRate:(double)rate; // 0.5, 1, 1.5 or 2
@end
@interface CGXPlaybackView : CGXPartView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) CGXPlaybackState state;
@property (nonatomic, assign) NSTimeInterval position, duration;
@property (nonatomic, assign) double rate;            // shown checked segment
@property (nonatomic, assign) BOOL rateAvailable;      // speed segments (default YES)
@property (nonatomic, copy) NSString *failureText;     // failed note; nil: «Не удалось воспроизвести.»
@property (nonatomic, assign) BOOL busy;               // a request runs: pills not enabled
@property (nonatomic, readonly) CGXButton *playButton, *stopButton;
+ (NSString *)timeText:(NSTimeInterval)seconds;        // m:ss
@end
