// CGXActivitySheet — the "+" sheet in the iOS 6 UIActivityViewController look
// (kit.css .actgrid): dark glass panel sliding up over a dim on iPhone, or
// hosted inside a stock UIPopoverController on iPad (without the Cancel button).
#import <UIKit/UIKit.h>
#import "CGXGlyph.h"

@interface CGXActivityItem : NSObject
+ (id)itemWithTitle:(NSString *)title glyph:(NSString *)glyph tile:(CGXTileColor)tile;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, assign) CGXTileColor tile;
@property (nonatomic, assign) BOOL on; // active mode (web search, image…) gets the ring
@end

@class CGXActivitySheet;
@protocol CGXActivitySheetDelegate <NSObject>
@optional
- (void)activitySheet:(CGXActivitySheet *)sheet didSelectItemAtIndex:(NSUInteger)index; // after dismissal
- (void)activitySheetDidCancel:(CGXActivitySheet *)sheet;
@end

@interface CGXActivitySheet : UIView
- (id)initWithTitle:(NSString *)title items:(NSArray *)items;
@property (nonatomic, copy) NSString *cancelTitle; // "Отмена"
@property (nonatomic, assign) id<CGXActivitySheetDelegate> delegate;
@property (nonatomic, readonly) NSArray *items;
- (void)showInView:(UIView *)view; // usually the window
- (void)showFromRect:(CGRect)rect inView:(UIView *)view; // iPad: UIPopoverController anchored to rect
- (void)showFromBarButtonItem:(UIBarButtonItem *)item inView:(UIView *)fallbackView; // iPad: UIPopoverController from bar button
- (void)dismiss;
// Closes the sheet open as an iPad popover, without delegate callbacks. Call it before replacing
// the screen that owns it in code: the popover outlives that screen, and the delegate is not retained.
+ (void)dismissPresentedSheet;
@end
