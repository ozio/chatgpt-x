// Gallery pages: each shows one component family in all its states. The named
// scenario switcher (CGXGalleryScenario.h) mirrors the prototype's chat presets: a
// slot appears only when the current scenario lists its capability
// (CGXGalleryHas), and the layout of other slots never moves.
#import <UIKit/UIKit.h>
#import "CGXGalleryScenario.h"

// Scrolling page on light linen; subclasses implement -build and call the add* helpers.
@interface CGXGalleryPage : UIViewController
@property (nonatomic, readonly) UIScrollView *scrollView;
- (void)build;                                 // rebuilt on appear and on scenario/text-size/appearance change
- (void)rebuild;
- (void)addCaption:(NSString *)caption;        // engraved group header
- (void)addNote:(NSString *)note;              // small engraved note
- (void)addView:(UIView *)view;                // full width; height from -heightForWidth: or frame
- (void)addView:(UIView *)view height:(CGFloat)height;
- (void)addSpace:(CGFloat)space;
- (void)addInsetView:(UIView *)view height:(CGFloat)height; // 10 pt side insets
- (void)relayout;                              // after a component changed height
@end

void CGXGalleryAlert(NSString *title, NSString *message);
void CGXGalleryHUD(UIView *anyView, NSString *text);

@interface CGXGalleryThemePage : CGXGalleryPage @end
@interface CGXGalleryStockPage : UITableViewController @end
@interface CGXGalleryTitlePage : CGXGalleryPage @end
@interface CGXGalleryBannerPage : CGXGalleryPage @end
@interface CGXGalleryUserMessagePage : CGXGalleryPage @end
@interface CGXGalleryAnswerPage : CGXGalleryPage @end
@interface CGXGalleryPartsPage : CGXGalleryPage @end
@interface CGXGalleryComposerPage : CGXGalleryPage @end
@interface CGXGalleryActivityPage : CGXGalleryPage @end
@interface CGXGalleryDrawerPage : CGXGalleryPage @end
@interface CGXGalleryGlyphPage : CGXGalleryPage @end
@interface CGXGalleryMarkdownPage : CGXGalleryPage @end
@interface CGXGalleryVisualPage : CGXGalleryPage @end
@interface CGXGalleryEmptyPage : CGXGalleryPage @end
@interface CGXGalleryHUDPage : CGXGalleryPage @end
@interface CGXGalleryPadPage : CGXGalleryPage @end // iPad layout: reading column, form sheet, popovers
// Shell screens and small elements (CGXGalleryScreenPages.m)
@interface CGXGalleryControlsPage : CGXGalleryPage @end
@interface CGXGallerySelectPage : CGXGalleryPage @end
@interface CGXGalleryWelcomePage : CGXGalleryPage @end
@interface CGXGalleryVoicePage : CGXGalleryPage @end
@interface CGXGalleryPINPage : CGXGalleryPage @end
@interface CGXGalleryMediaPage : CGXGalleryPage @end
@interface CGXGalleryGridsPage : CGXGalleryPage @end
@interface CGXGalleryTranslatePage : CGXGalleryPage @end
@interface CGXGallerySheetsPage : CGXGalleryPage @end
@interface CGXGalleryReportPage : CGXGalleryPage @end
