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

// A value in the answer's own format: {style: decimal|percent|currency|unit, currency, unit,
// minimumFractionDigits, maximumFractionDigits, prefix, suffix, compact} or a shorthand string
// ("percent", "currency:EUR", "unit:km"). Percent takes fractions (0.25 → 25 %), as number
// formatters do. Digits are clamped to 0…6; anything unknown falls back to plain numbers.
static NSDictionary *CGXChartFormatSpec(id f) {
    if ([f isKindOfClass:[NSDictionary class]]) return f;
    if (![f isKindOfClass:[NSString class]] || ![f length] || [f length] > 64) return nil;
    NSArray *parts = [f componentsSeparatedByString:@":"];
    NSString *style = [parts[0] lowercaseString], *arg = parts.count > 1 ? parts[1] : nil;
    if ([style isEqual:@"currency"]) return @{@"style": style, @"currency": arg ?: @"USD"};
    if ([style isEqual:@"unit"] && arg) return @{@"style": style, @"unit": arg};
    if ([style isEqual:@"percent"] || [style isEqual:@"decimal"] || [style isEqual:@"compact"]) return @{@"style": style};
    return nil;
}
static NSString *CGXChartFormatted(double v, id format) {
    NSDictionary *f = CGXChartFormatSpec(format);
    if (!f) return CGXChartFormat(v);
    NSString *style = [f[@"style"] isKindOfClass:[NSString class]] ? f[@"style"] : @"decimal";
    NSNumberFormatter *nf = [[[NSNumberFormatter alloc] init] autorelease];
    nf.locale = [NSLocale currentLocale];
    double shown = v; NSString *tail = @"";
    if ([style isEqual:@"compact"] || [f[@"compact"] isEqual:@YES] || [f[@"notation"] isEqual:@"compact"]) {
        double a = fabs(v);
        if (a >= 1e9) { shown = v / 1e9; tail = CGXKitL(@"B (billions)"); } else if (a >= 1e6) { shown = v / 1e6; tail = CGXKitL(@"M (millions)"); } else if (a >= 1e4) { shown = v / 1e3; tail = CGXKitL(@"K (thousands)"); }
        if ([style isEqual:@"compact"]) style = @"decimal";
    }
    if ([style isEqual:@"percent"]) nf.numberStyle = NSNumberFormatterPercentStyle;
    else if ([style isEqual:@"currency"]) {
        nf.numberStyle = NSNumberFormatterCurrencyStyle;
        NSString *code = [f[@"currency"] isKindOfClass:[NSString class]] && [f[@"currency"] length] == 3 ? [f[@"currency"] uppercaseString] : @"USD";
        nf.currencyCode = code;
        if (fabs(shown - round(shown)) < 1e-9) nf.maximumFractionDigits = 0;
    } else nf.numberStyle = NSNumberFormatterDecimalStyle;
    id mn = f[@"minimumFractionDigits"], mx = f[@"maximumFractionDigits"] ?: f[@"decimals"];
    if ([mx isKindOfClass:[NSNumber class]]) nf.maximumFractionDigits = (NSUInteger)MAX(0, MIN(6, [mx intValue]));
    else if (![style isEqual:@"currency"]) nf.maximumFractionDigits = [style isEqual:@"percent"] ? 1 : 2;
    if ([mn isKindOfClass:[NSNumber class]]) nf.minimumFractionDigits = (NSUInteger)MAX(0, MIN((int)nf.maximumFractionDigits, [mn intValue]));
    NSString *out = [nf stringFromNumber:@(shown)] ?: CGXChartFormat(shown);
    out = [out stringByAppendingString:tail];
    if ([style isEqual:@"unit"] && [f[@"unit"] isKindOfClass:[NSString class]] && [f[@"unit"] length] <= 16) out = [NSString stringWithFormat:@"%@ %@", out, f[@"unit"]];
    NSString *pre = [f[@"prefix"] isKindOfClass:[NSString class]] && [f[@"prefix"] length] <= 8 ? f[@"prefix"] : @"", *suf = [f[@"suffix"] isKindOfClass:[NSString class]] && [f[@"suffix"] length] <= 12 ? f[@"suffix"] : @"";
    return [NSString stringWithFormat:@"%@%@%@", pre, out, suf];
}

@class CGXChartView;
// VoiceOver elements of a chart with a legend: the plot and each legend entry.
@interface CGXChartAXElement : UIAccessibilityElement { @public CGXChartView *chart; NSInteger series; } // series -1: the plot
@end
@interface CGXChartView () {
    NSArray *_axElements;
    NSString *_type, *_xKey;
    NSArray *_series, *_rows, *_labels, *_ticks; // series: {key, label, color, format?}; rows: data; ticks: {value, label}
    NSArray *_bands, *_lines; // {from, to, label, color} on y or {x0, x1} indices; lines: {value | index, label}
    NSMutableSet *_hidden; // series keys turned off from the legend
    id _axisFormat;
    double _min, _max;
    NSInteger _selected; // -1: none
    BOOL _scrollable, _placed, _panning; // more points than fit: the plot scrolls sideways
    CGFloat _offset; NSInteger _target; // scroll offset; the point to show first (-1: the end)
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
        _hidden = [[NSMutableSet alloc] init];
        UIPanGestureRecognizer *pan = [[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)] autorelease];
        pan.delegate = (id<UIGestureRecognizerDelegate>)self; [self addGestureRecognizer:pan];
        UITapGestureRecognizer *tap = [[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)] autorelease];
        tap.cancelsTouchesInView = NO; [self addGestureRecognizer:tap];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_chart release]; [_type release]; [_xKey release]; [_series release]; [_rows release]; [_labels release]; [_ticks release]; [_bands release]; [_lines release]; [_hidden release]; [_axisFormat release]; for (CGXChartAXElement *e in _axElements) e->chart = nil; [_axElements release];
    [super dealloc];
}

- (void)themeChanged { [self prepare]; [self setNeedsDisplay]; }

- (void)setChart:(NSDictionary *)chart {
    if (chart == _chart || [chart isEqual:_chart]) return;
    [_chart release]; _chart = [chart copy];
    _selected = -1; [_hidden removeAllObjects]; _placed = NO; _offset = 0;
    [self prepare];
    if ([chart[@"cgxViewState"] isKindOfClass:[NSDictionary class]]) self.viewState = chart[@"cgxViewState"];
    [self setNeedsDisplay];
}
- (NSDictionary *)viewState {
    NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:[_hidden allObjects] forKey:@"hidden"];
    if (_selected >= 0) d[@"selected"] = @(_selected);
    return d;
}
- (void)setViewState:(NSDictionary *)state {
    if (![state isKindOfClass:[NSDictionary class]]) return;
    [_hidden removeAllObjects];
    if ([state[@"hidden"] isKindOfClass:[NSArray class]]) for (NSDictionary *s in _series) if ([state[@"hidden"] containsObject:s[@"key"]] && _hidden.count + 1 < _series.count) [_hidden addObject:s[@"key"]];
    NSInteger sel = [state[@"selected"] isKindOfClass:[NSNumber class]] ? [state[@"selected"] integerValue] : -1;
    _selected = sel >= 0 && (NSUInteger)sel < _rows.count ? sel : -1;
    if (_selected >= 0) { _target = _selected; _placed = NO; _offset = 0; } // a scrolling chart opens at the chosen point
    self.accessibilityLabel = [self spokenSummary];
    if (_selected >= 0) [self speakSelected]; else self.accessibilityValue = nil;
    [self setNeedsDisplay];
}

- (void)prepare {
    [_type release]; _type = nil; [_xKey release]; _xKey = nil;
    [_series release]; _series = nil; [_rows release]; _rows = nil; [_labels release]; _labels = nil; [_ticks release]; _ticks = nil;
    [_bands release]; _bands = nil; [_lines release]; _lines = nil; [_axisFormat release]; _axisFormat = nil;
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
        id fmt = s[@"format"] ?: s[@"valueFormat"];
        NSMutableDictionary *row = [NSMutableDictionary dictionaryWithDictionary:@{@"key": s[@"dataKey"], @"label": label, @"color": c}];
        if (CGXChartFormatSpec(fmt)) row[@"format"] = fmt;
        [series addObject:row];
    }
    _series = [series copy];
    NSMutableArray *labels = [NSMutableArray array];
    for (NSDictionary *r in _rows) [labels addObject:CGXChartString(r[_xKey]) ?: @""];
    _labels = [labels copy];
    // The y range: the axis the answer gives, else the data rounded out to nice steps.
    double lo = INFINITY, hi = -INFINITY, v;
    for (NSDictionary *r in _rows) for (NSDictionary *s in _series) if (CGXChartNumber(r[s[@"key"]], &v)) { lo = MIN(lo, v); hi = MAX(hi, v); }
    // Bands and reference lines on the value axis widen it; on x they name points by their label.
    NSMutableArray *bands = [NSMutableArray array], *lines = [NSMutableArray array];
    id rawBands = [_chart[@"bands"] isKindOfClass:[NSArray class]] ? _chart[@"bands"] : _chart[@"referenceAreas"];
    for (NSDictionary *b in ([rawBands isKindOfClass:[NSArray class]] ? rawBands : nil)) {
        if (![b isKindOfClass:[NSDictionary class]] || bands.count >= 8) continue;
        double a, z; NSString *label = CGXChartString(b[@"label"]); id color = b[@"color"] ?: b[@"tone"];
        if (CGXChartNumber(b[@"from"] ?: b[@"y1"], &a) && CGXChartNumber(b[@"to"] ?: b[@"y2"], &z)) { [bands addObject:@{@"from": @(MIN(a, z)), @"to": @(MAX(a, z)), @"label": label ?: @"", @"color": color ?: @""}]; lo = MIN(lo, MIN(a, z)); hi = MAX(hi, MAX(a, z)); continue; }
        NSUInteger i0 = [_labels indexOfObject:CGXChartString(b[@"x1"]) ?: @""], i1 = [_labels indexOfObject:CGXChartString(b[@"x2"]) ?: @""];
        if (i0 != NSNotFound && i1 != NSNotFound) [bands addObject:@{@"x0": @(MIN(i0, i1)), @"x1": @(MAX(i0, i1)), @"label": label ?: @"", @"color": color ?: @""}];
    }
    id rawLines = [_chart[@"referenceLines"] isKindOfClass:[NSArray class]] ? _chart[@"referenceLines"] : _chart[@"targets"];
    for (NSDictionary *l in ([rawLines isKindOfClass:[NSArray class]] ? rawLines : nil)) {
        if (![l isKindOfClass:[NSDictionary class]] || lines.count >= 8) continue;
        NSString *label = CGXChartString(l[@"label"]) ?: @"";
        if (CGXChartNumber(l[@"y"] ?: l[@"value"], &v)) { [lines addObject:@{@"value": @(v), @"label": label}]; lo = MIN(lo, v); hi = MAX(hi, v); continue; }
        NSUInteger i = [_labels indexOfObject:CGXChartString(l[@"x"]) ?: @""]; if (i != NSNotFound) [lines addObject:@{@"index": @(i), @"label": label}];
    }
    _bands = [bands copy]; _lines = [lines copy];
    if ([_type isEqual:@"bar"] || [_type isEqual:@"area"]) lo = MIN(lo, 0);
    NSMutableArray *ticks = [NSMutableArray array];
    NSDictionary *axis = nil;
    for (NSDictionary *a in ([_chart[@"axes"] isKindOfClass:[NSArray class]] ? _chart[@"axes"] : nil)) if ([a isKindOfClass:[NSDictionary class]] && ![a[@"dimension"] isEqual:@"x"]) { axis = a; break; }
    id fmt = axis[@"format"] ?: axis[@"tickFormat"] ?: _chart[@"valueFormat"] ?: (_series.count == 1 ? _series[0][@"format"] : nil);
    _axisFormat = CGXChartFormatSpec(fmt) ? [fmt retain] : nil;
    NSArray *domain = [axis[@"domain"] isKindOfClass:[NSArray class]] ? axis[@"domain"] : nil;
    double d0, d1;
    if (domain.count == 2 && CGXChartNumber(domain[0], &d0) && CGXChartNumber(domain[1], &d1) && d1 > d0) { lo = MIN(lo, d0); hi = MAX(hi, d1); }
    for (NSDictionary *t in ([axis[@"ticks"] isKindOfClass:[NSArray class]] ? axis[@"ticks"] : nil)) {
        if (![t isKindOfClass:[NSDictionary class]] || !CGXChartNumber(t[@"value"], &v) || ticks.count >= 12) continue;
        [ticks addObject:@{@"value": @(v), @"label": CGXChartString(t[@"label"]) ?: CGXChartFormatted(v, _axisFormat)}];
        lo = MIN(lo, v); hi = MAX(hi, v);
    }
    if (!(hi > lo)) { hi = lo + 1; }
    if (!ticks.count) {
        double span = hi - lo, raw = span / 4, mag = pow(10, floor(log10(raw))), step = mag;
        for (NSNumber *m in @[@1, @2, @2.5, @5, @10]) if (mag * m.doubleValue >= raw) { step = mag * m.doubleValue; break; }
        lo = floor(lo / step) * step; hi = ceil(hi / step) * step;
        for (double t = lo; t <= hi + step / 2 && ticks.count < 12; t += step) [ticks addObject:@{@"value": @(t), @"label": CGXChartFormatted(t, _axisFormat)}];
    }
    _min = lo; _max = hi;
    _ticks = [ticks copy];
    // Many points scroll sideways instead of crowding (or when the answer asks): visiblePoints
    // says how many show at once; initialIndex / scrollTo ("start", "end" or an x label) where to open.
    id visible = _chart[@"visiblePoints"] ?: _chart[@"visibleCount"];
    _scrollable = [_chart[@"scrollable"] isEqual:@YES] || ([visible isKindOfClass:[NSNumber class]] && (NSUInteger)[visible intValue] < _rows.count) || _rows.count > ([_type isEqual:@"bar"] ? 24 : 60);
    id to = _chart[@"initialIndex"] ?: _chart[@"scrollTo"] ?: _chart[@"targetPosition"];
    _target = -1;
    if ([to isKindOfClass:[NSNumber class]]) _target = MAX(0, MIN((NSInteger)_rows.count - 1, [to integerValue]));
    else if ([to isEqual:@"start"]) _target = 0;
    else if ([to isKindOfClass:[NSString class]] && [_labels indexOfObject:to] != NSNotFound) _target = (NSInteger)[_labels indexOfObject:to];
    self.accessibilityLabel = [self spokenSummary];
    self.accessibilityValue = nil;
    self.isAccessibilityElement = _series.count < 2; // otherwise a container: plot and legend buttons
    for (CGXChartAXElement *e in _axElements) e->chart = nil; [_axElements release]; _axElements = nil;
}

- (NSString *)spokenSummary {
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *s in _series) if ([self seriesShown:s]) [names addObject:s[@"label"]];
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

- (CGRect)currentPlot { CGFloat legendH = 0; [self legendFramesForWidth:self.bounds.size.width height:&legendH]; return [self plotRectInBounds:self.bounds legend:legendH]; }
- (BOOL)seriesShown:(NSDictionary *)s { return ![_hidden containsObject:s[@"key"]]; }
- (CGRect)plotRectInBounds:(CGRect)b legend:(CGFloat)legend {
    UIFont *f = [self smallFont];
    CGFloat yw = 0;
    for (NSDictionary *t in _ticks) yw = MAX(yw, ceil([t[@"label"] sizeWithFont:f].width));
    CGFloat left = yw + 6;
    return CGRectMake(b.origin.x + left, b.origin.y + legend + 10 + ceil(f.lineHeight / 2), b.size.width - left - 4, [self plotHeight] - ceil(f.lineHeight / 2));
}

- (CGFloat)yFor:(double)v in:(CGRect)p { return CGRectGetMaxY(p) - (CGFloat)((v - _min) / (_max - _min)) * p.size.height; }
// The scrolled plot: as wide as its points need, shifted by the offset. Not scrolling: the plot.
- (CGFloat)contentWidthFor:(CGRect)p {
    if (!_scrollable) return p.size.width;
    id visible = _chart[@"visiblePoints"] ?: _chart[@"visibleCount"];
    NSUInteger per = [visible isKindOfClass:[NSNumber class]] && [visible intValue] >= 2 ? (NSUInteger)[visible intValue] : ([_type isEqual:@"bar"] ? 12 : 30);
    return MAX(p.size.width, ceil(p.size.width * _rows.count / MAX((NSUInteger)1, MIN(per, _rows.count))));
}
- (CGRect)contentRectFor:(CGRect)p { CGRect c = p; c.size.width = [self contentWidthFor:p]; c.origin.x -= _offset; return c; }
- (CGFloat)maxOffsetFor:(CGRect)p { return MAX(0, [self contentWidthFor:p] - p.size.width); }
- (CGFloat)xForIndex:(NSUInteger)i in:(CGRect)visibleRect {
    CGRect p = [self contentRectFor:visibleRect];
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
        BOOL on = [self seriesShown:_series[i]]; CGRect dot = CGRectMake(r.origin.x, r.origin.y + floor((r.size.height - 8) / 2), 8, 8);
        if (on) { [(UIColor *)_series[i][@"color"] setFill]; CGContextFillEllipseInRect(ctx, dot); }
        else { [(UIColor *)_series[i][@"color"] setStroke]; CGContextSetLineWidth(ctx, 1.5f); CGContextStrokeEllipseInRect(ctx, CGRectInset(dot, .75f, .75f)); } // turned off from the legend
        [(on ? ink : meta) set];
        [_series[i][@"label"] drawInRect:CGRectMake(r.origin.x + 14, r.origin.y, r.size.width - 14, r.size.height) withFont:lf lineBreakMode:NSLineBreakByTruncatingTail];
    }
    CGRect p = [self plotRectInBounds:b legend:legendH];
    if (_scrollable && !_placed && p.size.width > 0) { // where the chart opens: once per chart, later scrolling stays the reader's
        _placed = YES; CGFloat maxOff = [self maxOffsetFor:p];
        if (_target < 0) _offset = maxOff;
        else { _offset = 0; _offset = MAX(0, MIN(maxOff, [self xForIndex:(NSUInteger)_target in:p] - p.origin.x - p.size.width / 2)); }
    }
    _offset = MAX(0, MIN(_offset, [self maxOffsetFor:p]));
    // Bands on the value axis, under everything else.
    for (NSDictionary *band in _bands) if (band[@"from"]) {
        CGFloat y0 = [self yFor:[band[@"to"] doubleValue] in:p], y1 = [self yFor:[band[@"from"] doubleValue] in:p];
        UIColor *c = [self bandColor:band[@"color"]];
        [[c colorWithAlphaComponent:.12f] setFill]; CGContextFillRect(ctx, CGRectMake(p.origin.x, y0, p.size.width, MAX(1, y1 - y0)));
        if ([band[@"label"] length]) { [c set]; [band[@"label"] drawInRect:CGRectMake(p.origin.x + 4, y0 + 1, p.size.width - 8, ceil(small.lineHeight)) withFont:small lineBreakMode:NSLineBreakByTruncatingTail]; }
    }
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
    // Everything on x scrolls with the plot: clipped to it (labels below it too).
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, _scrollable ? CGRectMake(p.origin.x, 0, p.size.width + 4, b.size.height) : CGRectMake(p.origin.x - 6, 0, p.size.width + 10, b.size.height));
    for (NSDictionary *band in _bands) if (band[@"x0"]) {
        CGRect c = [self contentRectFor:p]; NSUInteger n0 = _rows.count; CGFloat half = [_type isEqual:@"bar"] ? c.size.width / n0 / 2 : 0;
        CGFloat x0 = [self xForIndex:[band[@"x0"] unsignedIntegerValue] in:p] - half, x1 = [self xForIndex:[band[@"x1"] unsignedIntegerValue] in:p] + half;
        UIColor *col = [self bandColor:band[@"color"]];
        [[col colorWithAlphaComponent:.12f] setFill]; CGContextFillRect(ctx, CGRectMake(x0, p.origin.y, MAX(2, x1 - x0), p.size.height));
        if ([band[@"label"] length]) { [col set]; [band[@"label"] drawInRect:CGRectMake(x0 + 3, p.origin.y + 1, MAX(30, x1 - x0 - 6), ceil(small.lineHeight)) withFont:small lineBreakMode:NSLineBreakByTruncatingTail]; }
    }
    // X labels: as many as fit without touching.
    NSUInteger n = _rows.count; CGFloat widest = 0;
    for (NSString *l in _labels) widest = MAX(widest, [l sizeWithFont:small].width);
    CGFloat slot = n ? [self contentWidthFor:p] / n : p.size.width;
    NSUInteger every = MAX((NSUInteger)1, (NSUInteger)ceil((widest + 8) / MAX(1, slot)));
    [meta set];
    for (NSUInteger i = 0; i < n; i += every) {
        CGSize s = [_labels[i] sizeWithFont:small];
        CGFloat x = [self xForIndex:i in:p] - s.width / 2;
        if (!_scrollable) x = MAX(p.origin.x - 4, MIN(x, CGRectGetMaxX(p) - s.width));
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
        NSMutableArray *shown = [NSMutableArray array]; for (NSDictionary *sr in _series) if ([self seriesShown:sr]) [shown addObject:sr];
        bw = MAX(2, floor(group / MAX((NSUInteger)1, shown.count)));
        for (NSUInteger i = 0; i < n; i++) for (NSUInteger k = 0; k < shown.count; k++) {
            if (!CGXChartNumber(_rows[i][shown[k][@"key"]], &v)) continue;
            CGFloat x = [self xForIndex:i in:p] - group / 2 + k * bw, y = [self yFor:v in:p];
            [(UIColor *)shown[k][@"color"] setFill];
            CGContextFillRect(ctx, CGRectMake(x, MIN(y, zero), MAX(1, bw - 1), MAX(1, fabs(zero - y))));
        }
    } else {
        BOOL area = [_type isEqual:@"area"];
        for (NSDictionary *s in _series) {
            if (![self seriesShown:s]) continue;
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
    // Reference lines: dashed, with their label at the line's start.
    for (NSDictionary *l in _lines) {
        [[CGXTheme answerSecondaryColor] setStroke]; CGFloat dash[2] = {4, 3}; CGContextSetLineDash(ctx, 0, dash, 2); CGContextSetLineWidth(ctx, 1);
        if (l[@"value"]) { CGFloat y = round([self yFor:[l[@"value"] doubleValue] in:p]) + .5f; CGContextMoveToPoint(ctx, p.origin.x, y); CGContextAddLineToPoint(ctx, CGRectGetMaxX(p), y); CGContextStrokePath(ctx); [[CGXTheme answerSecondaryColor] set]; if ([l[@"label"] length]) [l[@"label"] drawAtPoint:CGPointMake(p.origin.x + 4, y - ceil(small.lineHeight) - 1) withFont:small]; }
        else { CGFloat x = round([self xForIndex:[l[@"index"] unsignedIntegerValue] in:p]) + .5f; CGContextMoveToPoint(ctx, x, p.origin.y); CGContextAddLineToPoint(ctx, x, CGRectGetMaxY(p)); CGContextStrokePath(ctx); [[CGXTheme answerSecondaryColor] set]; if ([l[@"label"] length]) [l[@"label"] drawAtPoint:CGPointMake(x + 3, p.origin.y + 1) withFont:small]; }
        CGContextSetLineDash(ctx, 0, NULL, 0);
    }
    CGContextRestoreGState(ctx);
    if (_selected >= 0 && (NSUInteger)_selected < n) [self drawCalloutAt:(NSUInteger)_selected plot:p context:ctx];
}

- (UIColor *)bandColor:(id)token {
    NSString *t = [token isKindOfClass:[NSString class]] ? [token lowercaseString] : @"";
    if ([t isEqual:@"success"] || [t isEqual:@"green"] || [t isEqual:@"positive"]) return [CGXTheme successInkColor];
    if ([t isEqual:@"danger"] || [t isEqual:@"error"] || [t isEqual:@"red"] || [t isEqual:@"negative"]) return [CGXTheme errorInkColor];
    if ([t isEqual:@"warning"] || [t isEqual:@"orange"] || [t isEqual:@"yellow"]) return [CGXTheme cautionInkColor];
    if ([t isEqual:@"info"] || [t isEqual:@"blue"] || [t isEqual:@"accent"]) return [CGXTheme attentionInkColor];
    return [CGXTheme answerSecondaryColor];
}

- (NSString *)valueText:(NSUInteger)i series:(NSDictionary *)s {
    NSArray *formatted = [_chart[@"formattedData"] isKindOfClass:[NSArray class]] ? _chart[@"formattedData"] : nil;
    NSString *f = i < formatted.count && [formatted[i] isKindOfClass:[NSDictionary class]] ? CGXChartString(formatted[i][s[@"key"]]) : nil;
    double v; return f ?: (CGXChartNumber(_rows[i][s[@"key"]], &v) ? CGXChartFormatted(v, s[@"format"] ?: _axisFormat) : @"—");
}

// The values at the touched point, in a small card above the plot.
- (void)drawCalloutAt:(NSUInteger)i plot:(CGRect)p context:(CGContextRef)ctx {
    UIFont *f = [self legendFont], *bold = [UIFont boldSystemFontOfSize:f.pointSize];
    CGFloat lh = ceil(f.lineHeight), w = ceil([_labels[i] sizeWithFont:bold].width);
    NSMutableArray *lines = [NSMutableArray array];
    NSMutableArray *shown = [NSMutableArray array];
    for (NSDictionary *s in _series) { if (![self seriesShown:s]) continue; [shown addObject:s]; NSString *l = [NSString stringWithFormat:@"%@  %@", s[@"label"], [self valueText:i series:s]]; [lines addObject:l]; w = MAX(w, 14 + ceil([l sizeWithFont:f].width)); }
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
        [(UIColor *)shown[k][@"color"] setFill];
        CGContextFillEllipseInRect(ctx, CGRectMake(box.origin.x + 8, y + floor((lh - 7) / 2), 7, 7));
        [[CGXTheme answerTextColor] set];
        [lines[k] drawInRect:CGRectMake(box.origin.x + 22, y, w - 30, lh) withFont:f lineBreakMode:NSLineBreakByTruncatingTail];
    }
}

#pragma mark - Touch and VoiceOver

- (void)selectAtPoint:(CGPoint)pt {
    if (!_rows.count) return;
    CGFloat legendH = 0; [self legendFramesForWidth:self.bounds.size.width height:&legendH];
    if (pt.y < legendH + 4) return; // the legend, not the plot
    CGRect p = [self plotRectInBounds:self.bounds legend:legendH];
    NSInteger best = 0; CGFloat d = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < _rows.count; i++) { CGFloat e = fabs([self xForIndex:i in:p] - pt.x); if (e < d) { d = e; best = (NSInteger)i; } }
    if (best != _selected) { _selected = best; [self setNeedsDisplay]; }
}
// A chart that fits scrubs under the finger; a scrolling one pans sideways and selects on a tap.
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { if (!_scrollable) [self selectAtPoint:[[touches anyObject] locationInView:self]]; }
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event { if (!_scrollable && !_panning) [self selectAtPoint:[[touches anyObject] locationInView:self]]; }

// A tap on a legend entry turns its series off or back on (one always stays on).
- (void)tap:(UITapGestureRecognizer *)g {
    CGPoint pt = [g locationInView:self];
    NSArray *frames = [self legendFramesForWidth:self.bounds.size.width height:NULL];
    for (NSUInteger i = 0; i < frames.count && i < _series.count; i++) {
        if (!CGRectContainsPoint(CGRectInset([frames[i] CGRectValue], -6, -6), pt)) continue;
        [self toggleSeriesAtIndex:i];
        return;
    }
    if (_scrollable) [self selectAtPoint:pt];
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    if (!_scrollable) return NO;
    CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:self];
    return fabs(v.x) > fabs(v.y); // up and down still scroll the conversation
}
- (void)pan:(UIPanGestureRecognizer *)g {
    _panning = g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged;
    CGRect p = [self currentPlot];
    _offset = MAX(0, MIN([self maxOffsetFor:p], _offset - [g translationInView:self].x));
    [g setTranslation:CGPointZero inView:self];
    [self setNeedsDisplay];
}

// Turns a series off or back on; the last one shown stays. NO when nothing changed.
- (BOOL)toggleSeriesAtIndex:(NSUInteger)i {
    if (_series.count < 2 || i >= _series.count) return NO;
    NSString *key = _series[i][@"key"];
    if ([_hidden containsObject:key]) [_hidden removeObject:key];
    else if (_hidden.count + 1 < _series.count) [_hidden addObject:key];
    else return NO;
    self.accessibilityLabel = [self spokenSummary];
    [self setNeedsDisplay];
    return YES;
}

#pragma mark - VoiceOver container (two or more series)
- (NSArray *)axElements {
    if (_axElements || _series.count < 2) return _axElements;
    NSMutableArray *a = [NSMutableArray array];
    for (NSInteger i = -1; i < (NSInteger)_series.count; i++) { CGXChartAXElement *e = [[[CGXChartAXElement alloc] initWithAccessibilityContainer:self] autorelease]; e->chart = self; e->series = i; [a addObject:e]; }
    _axElements = [a copy];
    return _axElements;
}
- (NSInteger)accessibilityElementCount { return self.isAccessibilityElement ? 0 : (NSInteger)[self axElements].count; }
- (id)accessibilityElementAtIndex:(NSInteger)index { NSArray *a = [self axElements]; return index >= 0 && (NSUInteger)index < a.count ? a[(NSUInteger)index] : nil; }
- (NSInteger)indexOfAccessibilityElement:(id)element { NSUInteger i = [[self axElements] indexOfObject:element]; return i == NSNotFound ? NSNotFound : (NSInteger)i; }
- (CGRect)axScreenFrameForSeries:(NSInteger)series {
    CGRect r = self.bounds;
    if (series >= 0) { NSArray *frames = [self legendFramesForWidth:self.bounds.size.width height:NULL]; if ((NSUInteger)series < frames.count) r = CGRectInset([frames[(NSUInteger)series] CGRectValue], -4, -4); }
    else { CGFloat legendH = 0; [self legendFramesForWidth:self.bounds.size.width height:&legendH]; r.origin.y += legendH; r.size.height -= legendH; }
    return self.window ? [self.window convertRect:[self convertRect:r toView:nil] toWindow:nil] : CGRectZero;
}
- (NSString *)axLabelForSeries:(NSInteger)series { return series < 0 ? self.accessibilityLabel : _series[(NSUInteger)series][@"label"]; }
- (NSString *)axValueForSeries:(NSInteger)series { return series < 0 ? self.accessibilityValue : ([self seriesShown:_series[(NSUInteger)series]] ? CGXKitL(@"Shown") : CGXKitL(@"Hidden")); }

- (void)speakSelected {
    if (_selected < 0 || (NSUInteger)_selected >= _rows.count) { self.accessibilityValue = nil; return; }
    NSMutableArray *parts = [NSMutableArray arrayWithObject:_labels[(NSUInteger)_selected]];
    for (NSDictionary *s in _series) if ([self seriesShown:s]) [parts addObject:[NSString stringWithFormat:@"%@ %@", s[@"label"], [self valueText:(NSUInteger)_selected series:s]]];
    self.accessibilityValue = [parts componentsJoinedByString:@", "];
    if (_scrollable) { // keep the spoken point in view
        CGRect p = [self currentPlot]; CGFloat x = [self xForIndex:(NSUInteger)_selected in:p];
        if (x < p.origin.x + 12 || x > CGRectGetMaxX(p) - 12) _offset = MAX(0, MIN([self maxOffsetFor:p], _offset + x - CGRectGetMidX(p)));
    }
    [self setNeedsDisplay];
}
- (void)accessibilityIncrement { if (!_rows.count) return; _selected = MIN((NSInteger)_rows.count - 1, _selected + 1); [self speakSelected]; }
- (void)accessibilityDecrement { if (!_rows.count) return; _selected = MAX(0, _selected < 0 ? 0 : _selected - 1); [self speakSelected]; }
@end

@implementation CGXChartAXElement
- (NSString *)accessibilityLabel { return [chart axLabelForSeries:series]; }
- (NSString *)accessibilityValue { return [chart axValueForSeries:series]; }
- (NSString *)accessibilityHint { return series < 0 ? nil : CGXKitL(@"Double-tap to show or hide this series."); }
- (UIAccessibilityTraits)accessibilityTraits { return series < 0 ? (UIAccessibilityTraitImage | UIAccessibilityTraitAdjustable) : UIAccessibilityTraitButton; }
- (CGRect)accessibilityFrame { return [chart axScreenFrameForSeries:series]; }
- (BOOL)accessibilityActivate { return series >= 0 && [chart toggleSeriesAtIndex:(NSUInteger)series]; }
- (void)accessibilityIncrement { if (series < 0) [chart accessibilityIncrement]; }
- (void)accessibilityDecrement { if (series < 0) [chart accessibilityDecrement]; }
@end
