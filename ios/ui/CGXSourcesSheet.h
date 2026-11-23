// CGXSourcesSheet — «Источники» (prototype S.sources): a modal grouped list
// «N источников» with a numbered row per source (site initial tile, title, host)
// with optional caller-supplied footer; «Готово» closes. Tapping a row
// goes to the delegate (the caller confirms and opens the URL). CGXSourceRowView is
// the same row as a plain view for other screens (e.g. CGXReportViewController).
#import <UIKit/UIKit.h>

@interface CGXSourceItem : NSObject
+ (id)sourceWithTitle:(NSString *)title host:(NSString *)host URL:(NSURL *)url;
@property (nonatomic, copy) NSString *title, *host;
@property (nonatomic, retain) NSURL *URL;
@property (nonatomic, retain) UIImage *icon; // favicon; nil: initial on a tile
@end

// «1 источник», «3 источника», «12 источников»
NSString *CGXSourcesCountTitle(NSUInteger count);

@interface CGXSourceRowView : UIControl
- (id)initWithSource:(CGXSourceItem *)source number:(NSUInteger)number;
@property (nonatomic, retain) CGXSourceItem *source;
@property (nonatomic, assign) NSUInteger number; // 1-based, 0 hides it
@property (nonatomic, assign) BOOL followsAppearance; // YES: answer colours (cards); NO: ink on white grouped cells
- (CGFloat)heightForWidth:(CGFloat)width;
+ (UIImage *)tileForSource:(CGXSourceItem *)source; // 29 pt
@end

@class CGXSourcesSheet;
@protocol CGXSourcesSheetDelegate <NSObject>
- (void)sourcesSheet:(CGXSourcesSheet *)sheet didSelectSource:(CGXSourceItem *)source;
@optional
- (void)sourcesSheetDidFinish:(CGXSourcesSheet *)sheet; // without it the sheet dismisses itself
@end

@interface CGXSourcesSheet : UITableViewController
- (id)initWithSources:(NSArray *)sources; // CGXSourceItem
@property (nonatomic, copy) NSArray *sources;
@property (nonatomic, copy) NSString *footer; // nil by default
@property (nonatomic, assign) id<CGXSourcesSheetDelegate> delegate;
+ (UINavigationController *)navigationControllerWithSources:(NSArray *)sources delegate:(id<CGXSourcesSheetDelegate>)delegate;
@end
