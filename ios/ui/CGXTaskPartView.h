// CGXTaskPartView — long-running or gated work in an answer (app.css .research):
// tile + title + status line, optional progress, rows with status lamps (deep
// research steps) or key/value rows (app action approval), footer pills.
#import "CGXPartView.h"
#import "CGXGlyph.h"
#import "CGXLampView.h"
#import "CGXButton.h"

@interface CGXTaskRow : NSObject
+ (id)stepWithText:(NSString *)text lamp:(CGXLampState)lamp;   // lamp Off: no lamp
+ (id)paramWithKey:(NSString *)key value:(NSString *)value;
@property (nonatomic, copy) NSString *text, *key;
@property (nonatomic, assign) CGXLampState lamp;
@end

@interface CGXTaskPartView : CGXPartView
- (id)initWithGlyph:(NSString *)glyph tile:(CGXTileColor)tile;
@property (nonatomic, copy) NSString *title, *subtitle;
@property (nonatomic, assign) CGFloat progress;      // < 0 hides the bar
@property (nonatomic, copy) NSArray *rows;           // CGXTaskRow
@property (nonatomic, copy) NSArray *footerButtons;  // CGXButton pills, left to right
// Views the work produced (a code run's pictures: CGXImagePartView), full width under the
// rows, above the footer; a CGXPartView is sized by -heightForWidth:, any other view keeps
// its height. The card adds them as subviews; another owner may move them back out.
@property (nonatomic, copy) NSArray *mediaViews;
@end
