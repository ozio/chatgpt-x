// CGXChartViewController — a chart of an answer on its own page, as wide as the screen
// allows: the expanded presentation of a chart widget (CGXVisualAnswerView's expand mark).
// The same chart data as the inline one; legend toggles, selection and sideways scrolling
// work as there. A Done button closes it. Light and dark; VoiceOver reads the chart.
#import <UIKit/UIKit.h>

// Posted when the page goes away (closes), if its chart carried a CGXChartTokenKey: userInfo holds that
// token and "viewState" (as CGXChartView's), so the inline chart it came from can take
// the hidden series and chosen point the reader left on the page.
extern NSString *const CGXChartViewStateDidChangeNotification;
extern NSString *const CGXChartTokenKey;

@interface CGXChartViewController : UIViewController
- (id)initWithChart:(NSDictionary *)chart title:(NSString *)title;
@property (nonatomic, readonly) NSDictionary *chart;
// A navigation controller (jade bar) around a new page, ready to present as a form sheet.
+ (UINavigationController *)navigationControllerWithChart:(NSDictionary *)chart title:(NSString *)title;
@end
