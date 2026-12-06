// CGXImageViewerController — image lightbox (S.lightbox in design/uxui/js/s-sheets.js,
// app.css .lightbox) in the iOS 6 Photos idiom: black backdrop, the image fitted under
// black translucent bars, zoom/pan (double tap zooms), a single tap fades the bars and
// status bar. Navigation bar: "Done" on the left, one Action button on the right that
// opens a black translucent action sheet ("Save to Photos", "Share…"). The
// prompt is a caption band below the navigation bar. A bottom toolbar appears only for
// editing tools ("Edit"). Actions go to the delegate; nothing is saved here.
// Feedback for an action (saving, saved, failure) belongs in `viewer.view`: the
// presenting screen is off-screen while the viewer is up. -showHUDText:kind:seconds:
// does that and keeps a busy HUD so -finishHUDWithText: can resolve it.
#import <UIKit/UIKit.h>
#import "CGXHUD.h"

@class CGXImageViewerController;
@protocol CGXImageViewerControllerDelegate <NSObject>
@optional
- (void)imageViewerDidTapSave:(CGXImageViewerController *)viewer;
- (void)imageViewerDidTapShare:(CGXImageViewerController *)viewer;
- (void)imageViewerDidTapEdit:(CGXImageViewerController *)viewer;
- (void)imageViewerDidFinish:(CGXImageViewerController *)viewer; // without it the viewer dismisses itself
@end

@interface CGXImageViewerController : UIViewController <UIScrollViewDelegate>
- (id)initWithImage:(UIImage *)image caption:(NSString *)caption;
@property (nonatomic, retain) UIImage *image;
@property (nonatomic, copy) NSString *caption;
@property (nonatomic, assign) BOOL saveAvailable, shareAvailable, editAvailable; // save/share YES by default
@property (nonatomic, assign) BOOL barsHidden;
@property (nonatomic, assign) id<CGXImageViewerControllerDelegate> delegate;
- (void)setBarsHidden:(BOOL)hidden animated:(BOOL)animated;
// HUD centred over the image. Busy stays (and replaces an earlier busy HUD) until
// -finishHUDWithText: (check, then hides) or -hideHUD.
- (CGXHUD *)showHUDText:(NSString *)text kind:(CGXHUDKind)kind seconds:(NSTimeInterval)seconds;
- (void)finishHUDWithText:(NSString *)text;
- (void)hideHUD;
// A group of pictures: a swipe sideways (when not zoomed) or the arrows in the bottom bar move
// between them, the title shows "2 of 5" and the caption the picture's title and source.
// items: {image (UIImage shown at once, optional), title, attribution}. Setting items shows
// items[index]; -loadItem (if set) is asked for each picture shown and answers through
// -setImage:forItemAtIndex:, which ignores a picture that is no longer shown.
@property (nonatomic, copy) NSArray *items;
@property (nonatomic, assign) NSUInteger index;
@property (nonatomic, copy) void (^loadItem)(CGXImageViewerController *viewer, NSUInteger index);
- (void)setImage:(UIImage *)image forItemAtIndex:(NSUInteger)index;
+ (UINavigationController *)navigationControllerWithImage:(UIImage *)image caption:(NSString *)caption delegate:(id<CGXImageViewerControllerDelegate>)delegate;
@end
