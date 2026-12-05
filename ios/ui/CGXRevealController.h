// CGXRevealController — Facebook-era reveal drawer (app.css #drawer/#front):
// the front screen slides 270 pt right over a dark linen drawer, with a soft
// left shadow; tap or drag the front back to close. Drag the front navigation
// bar (or the shadowed edge) to open. iOS 6 view-controller containment.
#import <UIKit/UIKit.h>
// Posted (object: the controller) when the drawer starts to open, by tap or drag.
extern NSString *const CGXRevealControllerWillOpenDrawerNotification;
// Posted (object: the controller) when iPad split-view pinned state changes (rotation).
extern NSString *const CGXRevealControllerLayoutDidChangeNotification;

@interface CGXRevealController : UIViewController
- (id)initWithFrontViewController:(UIViewController *)front drawerViewController:(UIViewController *)drawer;
@property (nonatomic, readonly) UIViewController *frontViewController;
@property (nonatomic, readonly) UIViewController *drawerViewController;
@property (nonatomic, assign) CGFloat drawerWidth; // 270 on iPhone, 320 on iPad
@property (nonatomic, readonly, getter = isDrawerOpen) BOOL drawerOpen;
@property (nonatomic, readonly, getter = isMasterPinned) BOOL masterPinned; // YES in iPad landscape
- (void)setDrawerOpen:(BOOL)open animated:(BOOL)animated;
- (IBAction)toggleDrawer:(id)sender; // for the ☰ bar button
- (void)setFrontViewController:(UIViewController *)front closeDrawer:(BOOL)close; // drawer row picked
@end

@interface UIViewController (CGXReveal)
@property (nonatomic, readonly) CGXRevealController *rc_revealController;
@end
