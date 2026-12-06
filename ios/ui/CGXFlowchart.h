#import <UIKit/UIKit.h>

typedef struct {
    double engineMs;
    double decodeMs;
    double paintMs;
    NSUInteger jsonBytes;
} CGXFlowchartSpans;

// Rasterizes the flat DrawList emitted by the pinned Merman build.
// The returned image fits within maxPixels in each dimension.
UIImage *CGXFlowchartImage(NSData *source, CGFloat scale, NSUInteger maxPixels, CGXFlowchartSpans *spans);

// Main-thread preview service. A cached NSNull means the source falls back to code.
id CGXCachedFlowchart(NSString *source);
BOOL CGXRequestFlowchart(NSString *source, void (^completion)(UIImage *image));
