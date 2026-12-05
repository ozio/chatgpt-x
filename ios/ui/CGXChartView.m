#import "CGXChartView.h"
#import "CGXTheme.h"

static NSString *CGXChartString(id v) { return [v isKindOfClass:[NSString class]] ? v : [v isKindOfClass:[NSNumber class]] ? [v stringValue] : nil; }
static BOOL CGXChartNumber(id v, double *out) {
    if (![v isKindOfClass:[NSNumber class]] || (CFGetTypeID(v) == CFBooleanGetTypeID())) return NO;
    double d = [v doubleValue]; if (isnan(d) || isinf(d)) return NO;
    if (out) *out = d; return YES;
}
static NSString *CGXChartFormat(double v) {
    if (fabs(v - round(v)) < 1e-9 && fabs(v) < 1e15) return [NSString stringWithFormat:@"%.0f", v];
    NSString *s = [NSString stringWithFormat:@"%.2f", v];
    while ([s hasSuffix:@"0"]) s = [s substringToIndex:s.length - 1];
    if ([s hasSuffix:@"."]) s = [s substringToIndex:s.length - 1];
    return s;
}

@interface CGXChartView () {
    NSString *_type, *_xKey;
    NSArray *_series, *_rows, *_labels, *_ticks; // series: {key, label, color}; rows: data; ticks: {value, label}
    double _min, _max;
    NSInteger _selected; // -1: none
}
@end

@implementation CGXChartView
@synthesize chart = _chart;

+ (BOOL)canShowChart:(id)content {
    if (![content isKindOfClass:[NSDictionary class]]) return NO;
    NSString *type = content[@"chartType"];
    if (![type isKindOfClass:[NSString class]] || !([type isEqual:@"line"] || [type isEqual:@"area"] || [type isEqual:@"bar"])) return NO;
    NSArray *series = content[@"series"], *data = content[@"data"];
    if (![content[@"xKey"] isKindOfClass:[NSString class]] || ![series isKindOfClass:[NSArray class]] || ![data isKindOfClass:[NSArray class]]) return NO;
    if (!series.count || series.count > 12 || !data.count || data.count > 400) return NO;
    for (NSDictionary *s in series) {
        if (![s isKindOfClass:[NSDictionary class]] || ![s[@"dataKey"] isKindOfClass:[NSString class]]) return NO;
        for (NSDictionary *row in data) if ([row isKindOfClass:[NSDictionary class]] && CGXChartNumber(row[s[@"dataKey"]], NULL)) goto next;
        return NO;
        next:;
    }
    return YES;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitImage | UIAccessibilityTraitAdjustable;
        _selected = -1;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_chart release]; [_type release]; [_xKey release]; [_series release]; [_rows release]; [_labels release]; [_ticks release];
    [super dealloc];
}

- (void)themeChanged { [self prepare]; [self setNeedsDisplay]; }

- (void)setChart:(NSDictionary *)chart {
    if (chart == _chart || [chart isEqual:_chart]) return;
    [_chart release]; _chart = [chart copy];
    _selected = -1;
    [self prepare];
    [self setNeedsDisplay];
}

- (void)prepare {
    [_type release]; _type = nil; [_xKey release]; _xKey = nil;
    [_series release]; _series = nil; [_rows release]; _rows = nil; [_labels release]; _labels = nil; [_ticks release]; _ticks = nil;
    if (![CGXChartView canShowChart:_chart]) return;
    _type = [_chart[@"chartType"] copy]; _xKey = [_chart[@"xKey"] copy];
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *r in _chart[@"data"]) if ([r isKindOfClass:[NSDictionary class]]) [rows addObject:r];
    _rows = [rows copy];
    NSArray *palette = [CGXTheme chartSeriesColors];
    NSMutableArray *series = [NSMutableArray array];
    for (NSDictionary *s in _chart[@"series"]) {
        NSString *label = CGXChartString(s[@"label"]) ?: s[@"dataKey"];
        UIColor *c = [palette objectAtIndex:series.count % palette.count];
        [series addObject:@{@"key": s[@"dataKey"], @"label": label, @"color": c}];
    }
    _series = [series copy];
    NSMutableArray *labels = [NSMutableArray array];
    for (NSDictionary *r in _rows) [labels addObject:CGXChartString(r[_xKey]) ?: @""];
    _labels = [labels copy];
    // The y range: the axis the answer gives, else the data rounded out to nice steps.
    double lo = INFINITY, hi = -INFINITY, v;
    for (NSDictionary *r in _rows) for (NSDictionary *s in _series) if (CGXChartNumber(r[s[@"key"]], &v)) { lo = MIN(lo, v); hi = MAX(hi, v); }
    if ([_type isEqual:@"bar"] || [_type isEqual:@"area"]) lo = MIN(lo, 0);
    NSMutableArray *ticks = [NSMutableArray array];
    NSDictionary *axis = nil;
    for (NSDictionary *a in ([_chart[@"axes"] isKindOfClass:[NSArray class]] ? _chart[@"axes"] : nil)) if ([a isKindOfClass:[NSDictionary class]] && ![a[@"dimension"] isEqual:@"x"]) { axis = a; break; }
    NSArray *domain = [axis[@"domain"] isKindOfClass:[NSArray class]] ? axis[@"domain"] : nil;
    double d0, d1;
    if (domain.count == 2 && CGXChartNumber(domain[0], &d0) && CGXChartNumber(domain[1], &d1) && d1 > d0) { lo = MIN(lo, d0); hi = MAX(hi, d1); }
    for (NSDictionary *t in ([axis[@"ticks"] isKindOfClass:[NSArray class]] ? axis[@"ticks"] : nil)) {
        if (![t isKindOfClass:[NSDictionary class]] || !CGXChartNumber(t[@"value"], &v) || ticks.count >= 12) continue;
        [ticks addObject:@{@"value": @(v), @"label": CGXChartString(t[@"label"]) ?: CGXChartFormat(v)}];
        lo = MIN(lo, v); hi = MAX(hi, v);
    }
    if (!(hi > lo)) { hi = lo + 1; }
    if (!ticks.count) {
        double span = hi - lo, raw = span / 4, mag = pow(10, floor(log10(raw))), step = mag;
        for (NSNumber *m in @[@1, @2, @2.5, @5, @10]) if (mag * m.doubleValue >= raw) { step = mag * m.doubleValue; break; }
        lo = floor(lo / step) * step; hi = ceil(hi / step) * step;
        for (double t = lo; t <= hi + step / 2 && ticks.count < 12; t += step) [ticks addObject:@{@"value": @(t), @"label": CGXChartFormat(t)}];
    }
    _min = lo; _max = hi;
    _ticks = [ticks copy];
    self.accessibilityLabel = [self spokenSummary];
    self.accessibilityValue = nil;
}

- (NSString *)spokenSummary {
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *s in _series) [names addObject:s[@"label"]];
    NSString *kind = [_type isEqual:@"bar"] ? CGXKitL(@"Bar chart") : CGXKitL(@"Line chart");
    NSString *range = _labels.count ? [NSString stringWithFormat:@"%@ – %@", _labels[0], _labels.lastObject] : @"";
    return [NSString stringWithFormat:@"%@: %@. %@", kind, [names componentsJoinedByString:@", "], range];
}

#pragma mark - Metrics

- (UIFont *)smallFont { return [UIFont systemFontOfSize:MAX(10, [CGXTheme bodyFont].pointSize - 5)]; }
- (UIFont *)legendFont { return [UIFont systemFontOfSize:MAX(11, [CGXTheme bodyFont].pointSize - 3)]; }
- (CGFloat)plotHeight { return CGXIsPad() ? 210 : 170; }

// Legend lines: each entry a dot and its label, wrapped to the width.
- (NSArray *)legendFramesForWidth:(CGFloat)width height:(CGFloat *)height {
    UIFont *f = [self legendFont];
    CGFloat x = 0, y = 0, lh = ceil(f.lineHeight);
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *s in _series) {
        CGFloat w = MIN(width, 14 + ceil([s[@"label"] sizeWithFont:f].width));
        if (x > 0 && x + w > width) { x = 0; y += lh + 4; }
        [out addObject:[NSValue valueWithCGRect:CGRectMake(x, y, w, lh)]];
        x += w + 14;
    }
    if (height) *height = _series.count ? y + lh : 0;
    return out;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    if (!_series.count) return 0;
    CGFloat legend = 0; [self legendFramesForWidth:width height:&legend];
    return legend + 10 + [self plotHeight] + 4 + ceil([self smallFont].lineHeight);
}

- (CGRect)plotRectInBounds:(CGRect)b legend:(CGFloat)legend {
    UIFont *f = [self smallFont];
    CGFloat yw = 0;
    for (NSDictionary *t in _ticks) yw = MAX(yw, ceil([t[@"label"] sizeWithFont:f].width));
    CGFloat left = yw + 6;
    return CGRectMake(b.origin.x + left, b.origin.y + legend + 10 + ceil(f.lineHeight / 2), b.size.width - left - 4, [self plotHeight] - ceil(f.lineHeight / 2));
}

- (CGFloat)yFor:(double)v in:(CGRect)p { return CGRectGetMaxY(p) - (CGFloat)((v - _min) / (_max - _min)) * p.size.height; }
- (CGFloat)xForIndex:(NSUInteger)i in:(CGRect)p {
    NSUInteger n = _rows.count;
    if ([_type isEqual:@"bar"]) return p.origin.x + (i + .5f) * p.size.width / n;
    return n < 2 ? CGRectGetMidX(p) : p.origin.x + 6 + i * (p.size.width - 12) / (n - 1);
}

#pragma mark - Drawing

- (void)drawRect:(CGRect)rect {
    if (!_series.count) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    UIColor *ink = [CGXTheme answerTextColor], *meta = [CGXTheme answerSecondaryColor];
    UIFont *small = [self smallFont], *lf = [self legendFont];
    CGFloat legendH = 0;
    NSArray *legend = [self legendFramesForWidth:b.size.width height:&legendH];
    for (NSUInteger i = 0; i < _series.count; i++) {
        CGRect r = [legend[i] CGRectValue];
        [(UIColor *)_series[i][@"color"] setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(r.origin.x, r.origin.y + floor((r.size.height - 8) / 2), 8, 8));
        [ink set];
        [_series[i][@"label"] drawInRect:CGRectMake(r.origin.x + 14, r.origin.y, r.size.width - 14, r.size.height) withFont:lf lineBreakMode:NSLineBreakByTruncatingTail];
    }
    CGRect p = [self plotRectInBounds:b legend:legendH];
    // Grid lines and y labels.
    CGContextSetLineWidth(ctx, 1 / [UIScreen mainScreen].scale);
    for (NSDictionary *t in _ticks) {
        CGFloat y = round([self yFor:[t[@"value"] doubleValue] in:p] * 2) / 2;
        [[CGXTheme hairlineColor] setStroke];
        CGContextMoveToPoint(ctx, p.origin.x, y); CGContextAddLineToPoint(ctx, CGRectGetMaxX(p), y); CGContextStrokePath(ctx);
        [meta set];
        CGSize s = [t[@"label"] sizeWithFont:small];
        [t[@"label"] drawAtPoint:CGPointMake(p.origin.x - 6 - s.width, y - s.height / 2) withFont:small];
    }
    // X labels: as many as fit without touching.
    NSUInteger n = _rows.count; CGFloat widest = 0;
    for (NSString *l in _labels) widest = MAX(widest, [l sizeWithFont:small].width);
    CGFloat slot = n ? p.size.width / n : p.size.width;
    NSUInteger every = MAX((NSUInteger)1, (NSUInteger)ceil((widest + 8) / MAX(1, slot)));
    [meta set];
    for (NSUInteger i = 0; i < n; i += every) {
        CGSize s = [_labels[i] sizeWithFont:small];
        CGFloat x = [self xForIndex:i in:p] - s.width / 2;
        x = MAX(p.origin.x - 4, MIN(x, CGRectGetMaxX(p) - s.width));
        [_labels[i] drawAtPoint:CGPointMake(x, CGRectGetMaxY(p) + 4) withFont:small];
    }
    if (_selected >= 0 && (NSUInteger)_selected < n) {
        CGFloat x = round([self xForIndex:(NSUInteger)_selected in:p]);
        if ([_type isEqual:@"bar"]) { [[CGXTheme cardHeldColor] setFill]; CGContextFillRect(ctx, CGRectMake(x - slot / 2, p.origin.y, slot, p.size.height)); }
        else { [[CGXTheme cardStrokeColor] setStroke]; CGContextSetLineWidth(ctx, 1); CGContextMoveToPoint(ctx, x + .5f, p.origin.y); CGContextAddLineToPoint(ctx, x + .5f, CGRectGetMaxY(p)); CGContextStrokePath(ctx); }
    }
    double v;
    if ([_type isEqual:@"bar"]) {
        CGFloat group = slot * .72f, bw = MAX(2, floor(group / _series.count)), zero = [self yFor:MAX(_min, MIN(_max, 0)) in:p];
        for (NSUInteger i = 0; i < n; i++) for (NSUInteger k = 0; k < _series.count; k++) {
            if (!CGXChartNumber(_rows[i][_series[k][@"key"]], &v)) continue;
            CGFloat x = [self xForIndex:i in:p] - group / 2 + k * bw, y = [self yFor:v in:p];
            [(UIColor *)_series[k][@"color"] setFill];
            CGContextFillRect(ctx, CGRectMake(x, MIN(y, zero), MAX(1, bw - 1), MAX(1, fabs(zero - y))));
        }
    } else {
        BOOL area = [_type isEqual:@"area"];
        for (NSDictionary *s in _series) {
            UIColor *c = s[@"color"];
            CGMutablePathRef path = CGPathCreateMutable();
            BOOL open = NO; CGPoint first = CGPointZero, last = CGPointZero;
            for (NSUInteger i = 0; i < n; i++) {
                if (!CGXChartNumber(_rows[i][s[@"key"]], &v)) { open = NO; continue; }
                CGPoint pt = CGPointMake([self xForIndex:i in:p], [self yFor:v in:p]);
                if (!open) { CGPathMoveToPoint(path, NULL, pt.x, pt.y); if (CGPointEqualToPoint(first, CGPointZero)) first = pt; } else CGPathAddLineToPoint(path, NULL, pt.x, pt.y);
                open = YES; last = pt;
            }
            if (area && !CGPointEqualToPoint(first, CGPointZero)) {
                CGMutablePathRef fill = CGPathCreateMutableCopy(path);
                CGPathAddLineToPoint(fill, NULL, last.x, CGRectGetMaxY(p)); CGPathAddLineToPoint(fill, NULL, first.x, CGRectGetMaxY(p)); CGPathCloseSubpath(fill);
                [[c colorWithAlphaComponent:.16f] setFill]; CGContextAddPath(ctx, fill); CGContextFillPath(ctx); CGPathRelease(fill);
            }
            [c setStroke]; CGContextSetLineWidth(ctx, 2); CGContextSetLineJoin(ctx, kCGLineJoinRound); CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextAddPath(ctx, path); CGContextStrokePath(ctx); CGPathRelease(path);
            for (NSUInteger i = 0; i < n; i++) {
                if (!CGXChartNumber(_rows[i][s[@"key"]], &v)) continue;
                CGFloat r = (NSInteger)i == _selected ? 4 : (n <= 24 ? 2.5f : 0);
                if (!r) continue;
                CGPoint pt = CGPointMake([self xForIndex:i in:p], [self yFor:v in:p]);
                [[CGXTheme cardColor] setFill]; CGContextFillEllipseInRect(ctx, CGRectMake(pt.x - r - 1, pt.y - r - 1, 2 * r + 2, 2 * r + 2));
                [c setFill]; CGContextFillEllipseInRect(ctx, CGRectMake(pt.x - r, pt.y - r, 2 * r, 2 * r));
            }
        }
    }
    if (_selected >= 0 && (NSUInteger)_selected < n) [self drawCalloutAt:(NSUInteger)_selected plot:p context:ctx];
}

- (NSString *)valueText:(NSUInteger)i series:(NSDictionary *)s {
    NSArray *formatted = [_chart[@"formattedData"] isKindOfClass:[NSArray class]] ? _chart[@"formattedData"] : nil;
    NSString *f = i < formatted.count && [formatted[i] isKindOfClass:[NSDictionary class]] ? CGXChartString(formatted[i][s[@"key"]]) : nil;
    double v; return f ?: (CGXChartNumber(_rows[i][s[@"key"]], &v) ? CGXChartFormat(v) : @"—");
}

// The values at the touched point, in a small card above the plot.
- (void)drawCalloutAt:(NSUInteger)i plot:(CGRect)p context:(CGContextRef)ctx {
    UIFont *f = [self legendFont], *bold = [UIFont boldSystemFontOfSize:f.pointSize];
    CGFloat lh = ceil(f.lineHeight), w = ceil([_labels[i] sizeWithFont:bold].width);
    NSMutableArray *lines = [NSMutableArray array];
    for (NSDictionary *s in _series) { NSString *l = [NSString stringWithFormat:@"%@  %@", s[@"label"], [self valueText:i series:s]]; [lines addObject:l]; w = MAX(w, 14 + ceil([l sizeWithFont:f].width)); }
    w = MIN(w + 16, p.size.width); CGFloat h = 8 + lh * (lines.count + 1) + 6;
    CGFloat x = [self xForIndex:i in:p] + 10; if (x + w > CGRectGetMaxX(p)) x = [self xForIndex:i in:p] - 10 - w; x = MAX(p.origin.x, x);
    CGRect box = CGRectMake(x, p.origin.y + 2, w, MIN(h, p.size.height));
    UIBezierPath *bp = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:6];
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 3, [UIColor colorWithWhite:0 alpha:.18f].CGColor);
    [[CGXTheme cardColor] setFill]; [bp fill];
    CGContextRestoreGState(ctx);
    [[CGXTheme cardStrokeColor] setStroke]; bp.lineWidth = 1 / [UIScreen mainScreen].scale; [bp stroke];
    [[CGXTheme answerTextColor] set];
    [_labels[i] drawInRect:CGRectMake(box.origin.x + 8, box.origin.y + 5, w - 16, lh) withFont:bold lineBreakMode:NSLineBreakByTruncatingTail];
    for (NSUInteger k = 0; k < lines.count; k++) {
        CGFloat y = box.origin.y + 5 + lh * (k + 1);
        if (y + lh > CGRectGetMaxY(box)) break;
        [(UIColor *)_series[k][@"color"] setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(box.origin.x + 8, y + floor((lh - 7) / 2), 7, 7));
        [[CGXTheme answerTextColor] set];
        [lines[k] drawInRect:CGRectMake(box.origin.x + 22, y, w - 30, lh) withFont:f lineBreakMode:NSLineBreakByTruncatingTail];
    }
}

#pragma mark - Touch and VoiceOver

- (void)selectAtPoint:(CGPoint)pt {
    if (!_rows.count) return;
    CGFloat legendH = 0; [self legendFramesForWidth:self.bounds.size.width height:&legendH];
    CGRect p = [self plotRectInBounds:self.bounds legend:legendH];
    NSInteger best = 0; CGFloat d = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < _rows.count; i++) { CGFloat e = fabs([self xForIndex:i in:p] - pt.x); if (e < d) { d = e; best = (NSInteger)i; } }
    if (best != _selected) { _selected = best; [self setNeedsDisplay]; }
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { [self selectAtPoint:[[touches anyObject] locationInView:self]]; }
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event { [self selectAtPoint:[[touches anyObject] locationInView:self]]; }

- (void)speakSelected {
    if (_selected < 0 || (NSUInteger)_selected >= _rows.count) { self.accessibilityValue = nil; return; }
    NSMutableArray *parts = [NSMutableArray arrayWithObject:_labels[(NSUInteger)_selected]];
    for (NSDictionary *s in _series) [parts addObject:[NSString stringWithFormat:@"%@ %@", s[@"label"], [self valueText:(NSUInteger)_selected series:s]]];
    self.accessibilityValue = [parts componentsJoinedByString:@", "];
    [self setNeedsDisplay];
}
- (void)accessibilityIncrement { if (!_rows.count) return; _selected = MIN((NSInteger)_rows.count - 1, _selected + 1); [self speakSelected]; }
- (void)accessibilityDecrement { if (!_rows.count) return; _selected = MAX(0, _selected < 0 ? 0 : _selected - 1); [self speakSelected]; }
@end
