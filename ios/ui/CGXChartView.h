// CGXChartView — a chart in an answer (the official app's "charts" widget, sent as
// recharts JSON in a client-defined widget reference). Line, area and bar charts:
// a legend with each series' colour, the y-axis ticks the answer gives (or round
// ones), x labels that thin out to fit, and a touch that shows the values at the
// nearest point (formattedData when present). Colours come from
// CGXTheme chartSeriesColors; light and dark. Fixed height, drawn in -drawRect:.
// VoiceOver reads the series and the range of x; the values are read point by
// point when the chart is swiped (adjustable). With two or more series the chart is
// a VoiceOver container: the plot (adjustable) and one button per legend entry,
// "Shown" or "Hidden", that a double tap turns off or on (iOS 6 has no custom actions).
#import <UIKit/UIKit.h>

@interface CGXChartView : UIView
// {chartType: line|area|bar, xKey, series: [{dataKey, label, color?}], data: [{...}],
//  formattedData?: [{...}], axes?: [{dimension: "y", domain: [min, max], ticks: [{value, label}]}]}
@property (nonatomic, copy) NSDictionary *chart;
+ (BOOL)canShowChart:(id)content; // enough to draw: known type, x key, at least one series with numbers
- (CGFloat)heightForWidth:(CGFloat)width;
// What the reader changed: {hidden: [series keys], selected: point index (absent: none)}.
// Setting it after the chart (or a chart carrying it as "cgxViewState") restores it: the
// expanded page opens as the inline chart was left. Unknown keys and indexes are ignored.
@property (nonatomic, copy) NSDictionary *viewState;
@end
