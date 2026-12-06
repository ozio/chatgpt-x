// CGXBannerView — strip under the navigation bar (app.css .banner): warn (amber,
// "session expired · Log in") and err (red, "no connection, draft saved").
#import <UIKit/UIKit.h>
#import "CGXButton.h"

typedef enum { CGXBannerWarning = 0, CGXBannerError, CGXBannerBusy } CGXBannerKind;

@interface CGXBannerView : UIView
- (id)initWithKind:(CGXBannerKind)kind text:(NSString *)text actionTitle:(NSString *)actionTitle;
@property (nonatomic, assign) CGXBannerKind kind;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, readonly) CGXButton *actionButton; // nil without actionTitle; add a target
- (CGFloat)heightForWidth:(CGFloat)width;
@end
