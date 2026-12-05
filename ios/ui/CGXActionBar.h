// CGXActionBar — the strip under a finished answer (app.css .actions): copy,
// another variant, read aloud, share, more; "Источники N" and a version pager
// float right; "Память" sits left of "Источники" when the answer used memory. Only the actions the current stage has are present; slots never
// show disabled "soon" buttons.
#import <UIKit/UIKit.h>

typedef enum {
    CGXAnswerActionCopy = 1 << 0,
    CGXAnswerActionRegenerate = 1 << 1,
    CGXAnswerActionSpeak = 1 << 2,
    CGXAnswerActionShare = 1 << 3,
    CGXAnswerActionMore = 1 << 4,
    CGXAnswerActionSources = 1 << 5, // tapped "Источники"
    CGXAnswerActionPager = 1 << 6,   // tapped the version pager
    CGXAnswerActionMemory = 1 << 7   // tapped "Память" (the memory this answer used)
} CGXAnswerAction;

@class CGXActionBar;
@protocol CGXActionBarDelegate <NSObject>
- (void)actionBar:(CGXActionBar *)bar didSelectAction:(CGXAnswerAction)action;
@end

@interface CGXActionBar : UIView
@property (nonatomic, assign) NSUInteger actions;       // CGXAnswerAction mask (Copy…More)
@property (nonatomic, copy) NSArray *sourceIcons; // UIImage, up to three site favicons; no networking in the kit
@property (nonatomic, assign) NSUInteger sourcesCount;  // 0 hides "Источники"
@property (nonatomic, assign) BOOL memoryShown;         // "Память" with a brain, left of "Источники": the answer used saved memory or past chats
@property (nonatomic, assign) NSUInteger pagerIndex;    // 0-based
@property (nonatomic, assign) NSUInteger pagerCount;    // < 2 hides the pager
@property (nonatomic, assign) BOOL speaking;            // speaker glyph turns jade
@property (nonatomic, assign) id<CGXActionBarDelegate> delegate;
@property (nonatomic, assign) CGFloat leading;           // space before the first slot (aligns the first glyph with the text)
@property (nonatomic, readonly) BOOL isEmpty;
- (void)reveal;    // the slots pop in one by one (an answer has just finished)
+ (CGFloat)height; // 36
+ (CGFloat)buttonWidth; // one action slot: 30, iPad 36 (the glyph is 16 pt in its middle)
@end
