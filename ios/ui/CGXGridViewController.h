// CGXGridViewController — collection screens from the drawer (s-tools.js):
//  • Images: 3-up 100 pt thumbnails on linen (app.css .grid);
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
@property (nonatomic, copy) NSString *title, *subtitle, *detail; // detail: «Автор: …» line (GPT)
@property (nonatomic, retain) UIImage *image;                    // thumbnail (images, library pictures)
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, assign) CGXTileColor tile;
@property (nonatomic, assign) BOOL fileIcon;                     // a concrete file: CGXFileIcon from title + glyph ("photo" → Polaroid) instead of the tile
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
@property (nonatomic, readonly) UITableView *tableView;
- (void)reloadData;
@end
