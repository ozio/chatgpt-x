// CGXInkFade — new text in a streaming answer appears like ink: each piece that
// arrives fades in from transparent over 0.35 s instead of popping in.
// The owner tells it the text shown so far (-noteText:), asks it to colour an
// attributed copy (-apply:), and redraws on a timer while -isFading. iOS 6 has
// no per-character offset, so only the alpha moves.
#import <Foundation/Foundation.h>

@interface CGXInkFade : NSObject
- (void)noteText:(NSString *)text; // what is shown now; a new tail starts fading
- (void)reset;                     // nothing fades (stream ended, text replaced)
- (BOOL)isFading;
// Changes only when -apply: would colour the text differently (alphas are quantised to
// CGXInkLevels steps): a timer tick with the same signature need not repaint.
- (NSUInteger)signature;
// A copy whose fading characters have their foreground colours scaled by their alpha.
- (NSAttributedString *)apply:(NSAttributedString *)text;
@end
