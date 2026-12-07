// CGXGridViewController — collection screens from the drawer (s-tools.js):
//  • Images: the camera roll of iOS 6 Photos — square previews edge to edge on paper,
//    4 pt apart, four across on the iPhone (75 pt) and ~120 pt squares on the iPad.
//    A preview still coming is a quiet grey square; the one being fetched shows a
//    spinner; a preview that arrives fades in. Under the grid: a spinner while more
//    is loading, then a count ("48 images") or an error with an action. Before the
//    first page, two rows of grey squares and the spinner. Scrolling near the end
//    asks the delegate for more (-gridDidScrollNearEnd:);
//  • GPT: grouped cells with a 40 pt glossy tile, name, description and author;
//  • Library: grouped file rows (kind tile or thumbnail, name, size · date),
//    or the same items as a 3-up grid (files as a tile + name card).
// Optional search bar and light segmented control in the header, an empty state,
// sections with headers/footers. Selection, search and segment changes go to the delegate.
#import <UIKit/UIKit.h>
#import "CGXGlyph.h"

typedef enum { CGXGridStyleImages = 0, CGXGridStyleGPT, CGXGridStyleLibrary } CGXGridStyle;

@interface CGXGridItem : NSObject
+ (id)itemWithTitle:(NSString *)title subtitle:(NSString *)subtitle glyph:(NSString *)glyph tile:(CGXTileColor)tile;
+ (id)itemWithImage:(UIImage *)image title:(NSString *)title;
@property (nonatomic, copy) NSString *title, *subtitle, *detail; // detail: "By …" line (GPT)
@property (nonatomic, retain) UIImage *image;                    // thumbnail (images, library pictures)
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, assign) CGXTileColor tile;
@property (nonatomic, assign) BOOL photoPlaceholder;             // Images: a picture whose preview is not here yet (a quiet grey square)
@property (nonatomic, assign) BOOL loading;                      // Images: its preview is being fetched now (a spinner on the square)
@property (nonatomic, assign) BOOL fileIcon;                     // a concrete file: CGXFileIcon from title + glyph ("photo" → Polaroid) instead of the tile;
                                                                 // Images: the icon alone on a grey square (a picture with no preview)
@property (nonatomic, copy) NSString *value;                     // right-aligned value (folder count)
@property (nonatomic, assign) BOOL showsDisclosure;
@property (nonatomic, retain) id userInfo;
@end

@interface CGXGridSection : NSObject
+ (id)sectionWithTitle:(NSString *)title items:(NSArray *)items;
@property (nonatomic, copy) NSString *title, *footer;
@property (nonatomic, copy) NSArray *items;
@end

@class CGXGridViewController;
@protocol CGXGridViewControllerDelegate <NSObject>
@optional
- (void)grid:(CGXGridViewController *)grid didSelectItem:(CGXGridItem *)item;
- (void)grid:(CGXGridViewController *)grid searchTextDidChange:(NSString *)text;
- (void)grid:(CGXGridViewController *)grid searchDidSubmit:(NSString *)text; // keyboard «Search»: one explicit query (network searches)
- (void)grid:(CGXGridViewController *)grid didSelectSegment:(NSInteger)index;
// Scrolling stopped (or the list was redrawn): -visibleItems changed. For loading
// thumbnails of what is on screen only.
- (void)gridVisibleItemsDidChange:(CGXGridViewController *)grid;
// Images: the grid is within a screen of its end (or shorter than the screen).
// Load the next page if there is one; asked again after every reload.
- (void)gridDidScrollNearEnd:(CGXGridViewController *)grid;
- (void)gridDidTapFooterAction:(CGXGridViewController *)grid; // Images: the footer's button ("Try again")
@end

@interface CGXGridViewController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
- (id)initWithStyle:(CGXGridStyle)style title:(NSString *)title;
@property (nonatomic, readonly) CGXGridStyle style;
@property (nonatomic, assign) BOOL showsGrid;                 // Library: grid instead of rows
@property (nonatomic, copy) NSArray *sections;                // CGXGridSection
@property (nonatomic, copy) NSString *searchPlaceholder;      // non-nil shows the search bar
@property (nonatomic, copy) NSArray *segmentTitles;           // non-nil shows the light segmented control
@property (nonatomic, assign) NSInteger selectedSegment;
@property (nonatomic, copy) NSString *emptyTitle, *emptyText; // shown when there are no items
@property (nonatomic, copy) NSString *emptyGlyph;             // tile above the empty title
@property (nonatomic, assign) id<CGXGridViewControllerDelegate> delegate;
// Images: under the grid. loadingMore shows a spinner (and, with no items yet, two
// rows of grey squares); footerText is the count or an error; footerActionTitle a
// link-style button under it.
@property (nonatomic, assign) BOOL loadingMore;
@property (nonatomic, copy) NSString *footerText, *footerActionTitle;
@property (nonatomic, readonly) UITableView *tableView;
- (void)reloadData;
// The items on screen, top to bottom, then those of the next row (or the next few
// rows in a list), so a thumbnail is ready just before it scrolls in.
- (NSArray *)visibleItems;
@end
