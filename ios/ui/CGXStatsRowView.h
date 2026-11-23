// CGXStatsRowView — engraved figures under a profile header (prototype
// css/codex.css .cx-prof .st, Codex capability «codex.profile»): up to four equal
// columns, a bold number over a small grey caption; a number may be tinted green
// (added lines) or red (removed). Use under CGXAccountHeaderView. Light/dark, VoiceOver
// (one element per column: «caption: value»).
#import <UIKit/UIKit.h>

typedef enum { CGXStatPlain = 0, CGXStatAdded, CGXStatRemoved } CGXStatTint;

@interface CGXStatItem : NSObject
+ (id)itemWithValue:(NSString *)value caption:(NSString *)caption tint:(CGXStatTint)tint;
@property (nonatomic, copy) NSString *value, *caption;
@property (nonatomic, assign) CGXStatTint tint;
@end

@interface CGXStatsRowView : UIView
@property (nonatomic, copy) NSArray *items; // CGXStatItem, up to 4
- (CGFloat)heightForWidth:(CGFloat)width;   // 46
@end
