// CGXPartPlaceholderView — honest stand-in for an answer part this stage cannot
// render yet (app.css .part.ph): tile + bold kind + "saved in the conversation".
// Account content is never dropped silently.
#import <UIKit/UIKit.h>
#import "CGXGlyph.h"

@interface CGXPartPlaceholderView : UIView
- (id)initWithGlyph:(NSString *)glyph tile:(CGXTileColor)tile title:(NSString *)title text:(NSString *)text;
+ (NSString *)defaultText; // "This part of the answer cannot be shown on the iPhone yet — it is saved in the conversation."
- (CGFloat)heightForWidth:(CGFloat)width;
@end
