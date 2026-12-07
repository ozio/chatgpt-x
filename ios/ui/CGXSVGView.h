// CGXSVGView — a small SVG picture drawn natively in an answer: an ```svg block,
// or the <svg> of a visual answer. Covers what answers use: svg (viewBox, width,
// height), g, rect, circle, ellipse, line, polyline, polygon, path (all commands,
// arcs included), text/tspan; fill, stroke and their opacities, opacity, stroke
// width, caps, joins and dashes, transform, font size, weight and text-anchor.
// "currentColor" (and an unset fill) is the answer's text colour, so diagrams
// read in both themes. Gradients, filters, images and scripts are ignored.
// +viewWithSVG: returns nil for anything it cannot read, so the caller can show
// the source as code instead.
#import <UIKit/UIKit.h>

@interface CGXSVGView : UIView
+ (CGXSVGView *)viewWithSVG:(NSString *)source;
// The same, from an element tree: @{@"type": @"svg", @"props": {...}, @"children": [...]}
// with text children as NSString (CGXDILScript nodes). camelCase props are accepted.
+ (CGXSVGView *)viewWithElement:(NSDictionary *)svg;
- (CGFloat)heightForWidth:(CGFloat)width;
- (CGFloat)preferredWidthForWidth:(CGFloat)width; // "112px" stays 112 pt (or less); "100%" fills
// The picture on a square of `background`, fitted with a margin (a preview tile, an
// image viewer). "currentColor" takes the current theme's answer ink, so draw it
// again when the appearance changes. nil when the source cannot be read.
+ (UIImage *)imageWithSVG:(NSString *)source side:(CGFloat)side background:(UIColor *)background;
@end
