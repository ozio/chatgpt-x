// CGXVoiceViewController — voice conversation (app.css .vscreen):
// deep green radial backdrop, the glossy jade orb (breathes while thinking, pulses
// while speaking, dims when muted, turns amber while reconnecting), state and hint
// lines, an optional transcript, and round buttons Микрофон / Звук / Завершить.
// Turn-based: the caller records, sends, plays; this screen only shows and reports taps.
#import <UIKit/UIKit.h>

typedef enum {
    CGXVoiceListening = 0, // «Слушаю» — tap the orb to finish the phrase
    CGXVoiceSending,       // «Отправляю…»
    CGXVoiceThinking,      // «Думаю…»
    CGXVoiceSpeaking,      // «Говорю» — tap the orb to interrupt (when interruptAvailable)
    CGXVoiceReconnecting,  // amber orb: «Плохая связь», the last phrase is kept and sent once
    CGXVoiceError          // dim orb, caller's text: e.g. limit reached / unavailable
} CGXVoiceState;

@class CGXVoiceViewController;
@protocol CGXVoiceViewControllerDelegate <NSObject>
- (void)voiceDidTapOrb:(CGXVoiceViewController *)voice;
- (void)voiceDidEnd:(CGXVoiceViewController *)voice; // «Завершить»: the caller dismisses
@optional
- (void)voice:(CGXVoiceViewController *)voice didChangeMuted:(BOOL)muted;
- (void)voice:(CGXVoiceViewController *)voice didChangeSoundOff:(BOOL)soundOff;
- (void)voiceDidTapSettings:(CGXVoiceViewController *)voice;
@end

@interface CGXVoiceViewController : UIViewController
@property (nonatomic, assign) CGXVoiceState state;
@property (nonatomic, assign) BOOL muted;                 // mic off (listening shows «Микрофон выключен»)
@property (nonatomic, assign) BOOL soundOff;
@property (nonatomic, assign) BOOL showsMuteControls;     // Микрофон / Звук buttons (voice.mute)
@property (nonatomic, assign) BOOL interruptAvailable;    // hint while speaking
@property (nonatomic, assign) BOOL showsTranscriptToggle; // «Текст» bar button (voice.transcript)
@property (nonatomic, assign) BOOL transcriptShown;
@property (nonatomic, assign) BOOL showsSettings;         // sliders glyph at top right
@property (nonatomic, copy) NSString *stateText, *hintText; // override the default lines (nil: defaults)
@property (nonatomic, copy) NSString *noticeText;         // box instead of the transcript (limit reached)
// Loudness, 0…1: the microphone while listening, the answer while speaking. Set it
// about 30 times a second; the orb then breathes with the voice (grows up to 12 %,
// its glow brightens) instead of the fixed speaking pulse. Never set, or set below
// 0 (no audio to measure): the fixed pulse.
@property (nonatomic, assign) CGFloat level;
@property (nonatomic, assign) id<CGXVoiceViewControllerDelegate> delegate;
- (void)appendTranscriptLine:(NSString *)text speaker:(NSString *)speaker; // «Вы», «ChatGPT»
- (void)clearTranscript;
// Property changes made inside `updates` refresh the screen (and announce the state
// to VoiceOver) once, at the end, instead of once per property.
- (void)performUpdates:(void (^)(void))updates;
@end
