// CGXScrollToBottomButton — round "go to the latest message" button that floats
// over a long chat, bottom right, just above the composer (kit extension; the
// prototype has no equivalent). A 36-pt glass disc with a jade down arrow in a
// 44 × 44 touch target; the shadow is part of a shared cached image, so the
// button costs no offscreen rendering while the chat scrolls under it.
//
// States: hidden / shown (fades and grows in, 0.18 s), pressed, and
// `hasNewContent` — a jade dot when something arrived below while the reader
// was further up (a new message or an answer still being written).
// Light and dark appearance. VoiceOver: button "Scroll to the latest message",
// value "New messages below" with the dot. The owner decides when it is shown
// and scrolls on UIControlEventTouchUpInside; the kit does no scrolling itself.
#import <UIKit/UIKit.h>

@interface CGXScrollToBottomButton : UIControl
+ (CGSize)preferredSize; // 44 × 44
// This button's glass disc (`diameter` pt, soft drop, jade `glyph`) in a
// (diameter + 4) × (diameter + 5) image, for other small round controls over content.
+ (UIImage *)glassDiscWithGlyph:(NSString *)glyph diameter:(CGFloat)diameter pressed:(BOOL)pressed;
@property (nonatomic, assign) BOOL hasNewContent;
@property (nonatomic, readonly, getter=isShown) BOOL shown;
- (void)setShown:(BOOL)shown animated:(BOOL)animated;
@end
