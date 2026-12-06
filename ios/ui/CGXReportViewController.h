// CGXReportViewController — "Report" of a deep research task (prototype): an
// orange research tile with the title and the meta line ("Done · 12 min ·
// 18 sources · 9 pp."), the report body as CGXMarkdownView on an answer card,
// the numbered sources (CGXSourceRowView) and footer pills "Save PDF" /
// "Share". Follows text size and appearance. Actions go to the delegate.
#import <UIKit/UIKit.h>
#import "CGXSourcesSheet.h"

@class CGXReportViewController;
@protocol CGXReportViewControllerDelegate <NSObject>
@optional
- (void)report:(CGXReportViewController *)report didSelectSource:(CGXSourceItem *)source;
- (void)reportDidTapSavePDF:(CGXReportViewController *)report;
- (void)reportDidTapShare:(CGXReportViewController *)report;
@end

@interface CGXReportViewController : UIViewController
- (id)initWithTitle:(NSString *)title markdown:(NSString *)markdown;
@property (nonatomic, copy) NSString *reportTitle, *meta, *markdown;
@property (nonatomic, copy) NSArray *sources;          // CGXSourceItem
@property (nonatomic, assign) BOOL savePDFAvailable;   // research export
@property (nonatomic, assign) BOOL shareAvailable;
@property (nonatomic, assign) id<CGXReportViewControllerDelegate> delegate;
@property (nonatomic, readonly) UIScrollView *scrollView;
@end
