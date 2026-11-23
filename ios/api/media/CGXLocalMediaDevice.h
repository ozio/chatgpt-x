#import "CGXLocalMediaPlatform.h"
// Uses public iOS6 AVAudioPlayer and Photos write API. No application views.
// Background read aloud: the app declares UIBackgroundModes audio. While the
// host holds playback (only around its own app-background teardown), -suspend
// cancels photo saves but keeps a playing or paused player; any other suspend
// stops it. The playing player publishes lock-screen Now Playing details and
// answers headset/lock-screen play/pause through CGXMediaRemoteControlNotification.
extern NSString *const CGXMediaRemoteControlNotification;     // userInfo @"subtype": NSNumber (UIEventSubtype), posted by the app delegate
extern NSString *const CGXMediaPlaybackDidChangeNotification; // the device changed playback state on its own (remote control)
@interface CGXLocalMediaDevice:NSObject<CGXLocalMediaPlatform>
- (void)setHoldsPlayback:(BOOL)hold;
- (BOOL)holdsPlayback; // hold requested and a player is playing or paused
@end
