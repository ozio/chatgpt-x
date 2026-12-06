// CGXFollowUpListView — suggested follow-ups under an answer: one full-width row per
// suggestion, a jade turning arrow ("followUp" glyph) and the suggestion in body type
// with a dotted underline, up to three lines (then "…"). A tap highlights the row and
// calls the delegate; the app puts the prompt in the message field (it never sends).
// Disabled (an older answer, a read-only chat): grey, no taps, VoiceOver says so.
// Follows the appearance and the text size; one accessibility element per row.
#import <UIKit/UIKit.h>

@class CGXFollowUpListView;
@protocol CGXFollowUpListViewDelegate <NSObject>
- (void)followUpList:(CGXFollowUpListView *)list didSelectItemAtIndex:(NSUInteger)index;
@end

@interface CGXFollowUpListView : UIView
@property (nonatomic, copy) NSArray *items;          // NSString labels
@property (nonatomic, assign) BOOL enabled;          // default YES
@property (nonatomic, assign) id<CGXFollowUpListViewDelegate> delegate;
- (CGFloat)heightForWidth:(CGFloat)width;            // 0 without items
@end
