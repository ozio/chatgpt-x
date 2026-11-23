// CGXEmptyStateView — an empty or blocked screen on linen, iOS 6 style: a large
// line glyph debossed into the linen (engraved shadow), a bold engraved title, a
// centred explanation and up to two 44 pt buttons (green primary, white secondary)
// stacked under it. Used when a section has nothing to show yet («Подключите
// компьютер», «Нет задач»). The caller adds targets to the exposed buttons.
// Light/dark, VoiceOver (title as header).
#import <UIKit/UIKit.h>
@class CGXButton;

@interface CGXEmptyStateView : UIView
@property (nonatomic, copy) NSString *glyph;   // CGXGlyph name, drawn at 64 pt
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, readonly) CGXButton *primaryButton;   // nil until primaryTitle is set
@property (nonatomic, readonly) CGXButton *secondaryButton;
@property (nonatomic, copy) NSString *primaryTitle, *secondaryTitle; // nil hides the button
- (CGFloat)heightForWidth:(CGFloat)width;
@end
