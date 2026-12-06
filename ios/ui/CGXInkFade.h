// CGXInkFade — new text in a streaming answer appears like ink: each piece that
// arrives slides up from a little below its place and fades in over 0.35 s
// instead of popping in.
// iOS 6 has no per-character offset in a label, so a fading piece is hidden in the
// label (-hide:) and drawn on a small layer of its own: the label's lines around
// it, rendered with only that piece visible, placed over the label in a host view
// and moved by Core Animation (no repaint per frame). When the piece has settled
// the owner repaints the label (its -signature changed) and the layer goes.
// The owner tells it the text shown so far (-noteText:), paints the label with
// -hide:, calls -showInLabel:host: once the label is laid out (and after each
// repaint), and repaints on a timer while -isFading.
#import <UIKit/UIKit.h>

@interface CGXInkFade : NSObject
- (void)noteText:(NSString *)text; // what is shown now; a new tail starts fading
- (void)reset;                     // nothing fades (stream ended, text replaced); removes the layers
- (BOOL)isFading;
// Changes when a piece starts or settles: a timer tick with the same signature need not repaint.
- (NSUInteger)signature;
// A copy whose fading characters are transparent (they are drawn on their own layers).
- (NSAttributedString *)hide:(NSAttributedString *)text;
// Places the moving layers for the pieces that have none yet over `label` (which shows the
// text last given to -hide:), as subviews of `host`, which must outlive the label; removes
// the layers of pieces that settled. Call after the label is laid out at its final width.
- (void)showInLabel:(UILabel *)label host:(UIView *)host;
// The same for a label that shows the text from `offset` on (the last label of a CGXTextStackView).
- (void)showInLabel:(UILabel *)label textOffset:(NSUInteger)offset host:(UIView *)host;
@end
