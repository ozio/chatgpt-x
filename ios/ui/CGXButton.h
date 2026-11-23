// CGXButton — content buttons from kit.css: large 44 pt (.button white/green/red/dark)
// and the App Store 2012 capsule (.pill plain/go/red). Bar buttons stay UIBarButtonItem.
#import <UIKit/UIKit.h>

typedef enum {
    CGXButtonStyleLarge = 0, CGXButtonStyleLargeGreen, CGXButtonStyleLargeRed, CGXButtonStyleLargeDark,
    CGXButtonStylePill, CGXButtonStylePillGo, CGXButtonStylePillRed,
    CGXButtonStylePillDark // graphite capsule for dark media bars (read-aloud player)
} CGXButtonStyle;

@interface CGXButton : UIButton
+ (id)buttonWithStyle:(CGXButtonStyle)style title:(NSString *)title;
@property (nonatomic, assign) CGXButtonStyle style;
+ (UIImage *)backgroundImageForStyle:(CGXButtonStyle)style pressed:(BOOL)pressed;
@end
