#import "CGXFlowchart.h"
#import "CGXTheme.h"
#import <CoreText/CoreText.h>
#include <mach/mach_time.h>
#include <math.h>

typedef struct { const uint8_t *bytes; size_t length; } CGXMermaidFont;
extern int CGXMermanRender(const uint8_t *, size_t, const uint8_t *, size_t,
                           const CGXMermaidFont *, size_t, uint32_t,
                           int (*)(void *, const uint8_t *, size_t), void *);

static double CGXMilliseconds(uint64_t start)
{
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    return (double)(mach_absolute_time() - start) * timebase.numer / timebase.denom / 1e6;
}

static BOOL CGXPresent(id value)
{
    return value != nil && value != [NSNull null];
}

static CGPoint CGXPoint(NSArray *coordinates)
{
    return CGPointMake([coordinates[0] doubleValue], [coordinates[1] doubleValue]);
}

static CGRect CGXBounds(NSDictionary *bounds)
{
    return CGRectMake([bounds[@"x"] doubleValue], [bounds[@"y"] doubleValue],
                      [bounds[@"width"] doubleValue], [bounds[@"height"] doubleValue]);
}

static UIColor *CGXDrawColor(NSDictionary *color)
{
    return [UIColor colorWithRed:[color[@"red"] doubleValue] / 255
                           green:[color[@"green"] doubleValue] / 255
                            blue:[color[@"blue"] doubleValue] / 255
                           alpha:[color[@"alpha"] doubleValue]];
}

static UIBezierPath *CGXPath(NSDictionary *item)
{
    NSString *kind = item[@"kind"];
    if ([kind isEqual:@"rect"]) {
        return [UIBezierPath bezierPathWithRoundedRect:CGXBounds(item[@"bounds"])
                                         cornerRadius:[item[@"radius"] doubleValue]];
    }
    if ([kind isEqual:@"circle"] || [kind isEqual:@"ellipse"]) {
        CGPoint center = CGXPoint(item[@"center"]);
        CGFloat radius = [item[@"radius"] doubleValue];
        CGPoint radii = [kind isEqual:@"circle"] ? CGPointMake(radius, radius) : CGXPoint(item[@"radii"]);
        return [UIBezierPath bezierPathWithOvalInRect:CGRectMake(center.x - radii.x, center.y - radii.y,
                                                                2 * radii.x, 2 * radii.y)];
    }
    UIBezierPath *path = [UIBezierPath bezierPath];
    if ([kind isEqual:@"polygon"]) {
        NSArray *points = item[@"points"];
        if (points.count < 3) return nil;
        [path moveToPoint:CGXPoint(points[0])];
        for (NSUInteger index = 1; index < points.count; index++) [path addLineToPoint:CGXPoint(points[index])];
        [path closePath];
        return path;
    }
    if (![kind isEqual:@"path"] || CGXPresent(item[@"startMarker"]) || CGXPresent(item[@"endMarker"])
        || [item[@"clips"] count]) return nil;
    for (NSDictionary *command in item[@"commands"]) {
        NSString *op = command[@"op"];
        if ([op isEqual:@"close"]) {
            [path closePath];
            continue;
        }
        CGPoint end = CGXPoint(command[@"end"]);
        if ([op isEqual:@"moveTo"]) [path moveToPoint:end];
        else if ([op isEqual:@"lineTo"]) [path addLineToPoint:end];
        else if ([op isEqual:@"quadTo"]) [path addQuadCurveToPoint:end controlPoint:CGXPoint(command[@"control"])];
        else if ([op isEqual:@"cubicTo"]) [path addCurveToPoint:end controlPoint1:CGXPoint(command[@"control1"])
                                                       controlPoint2:CGXPoint(command[@"control2"])];
        else return nil;
    }
    return path;
}

static void CGXPaintPath(CGContextRef context, CGPathRef path, NSDictionary *paint)
{
    NSDictionary *fill = paint[@"fill"], *stroke = paint[@"stroke"];
    CGContextSaveGState(context);
    CGContextAddPath(context, path);
    if (CGXPresent(fill)) CGContextSetFillColorWithColor(context, CGXDrawColor(fill).CGColor);
    if (CGXPresent(stroke)) {
        CGContextSetStrokeColorWithColor(context, CGXDrawColor(stroke[@"color"]).CGColor);
        CGContextSetLineWidth(context, [stroke[@"width"] doubleValue]);
        NSString *join = stroke[@"lineJoin"], *cap = stroke[@"lineCap"];
        CGContextSetLineJoin(context, [join isEqual:@"round"] ? kCGLineJoinRound :
                             [join isEqual:@"bevel"] ? kCGLineJoinBevel : kCGLineJoinMiter);
        CGContextSetLineCap(context, [cap isEqual:@"round"] ? kCGLineCapRound :
                            [cap isEqual:@"square"] ? kCGLineCapSquare : kCGLineCapButt);
        if (CGXPresent(stroke[@"dash"])) {
            CGPoint dash = CGXPoint(stroke[@"dash"]);
            if (dash.x > 0 && dash.y >= 0) {
                CGFloat lengths[] = {dash.x, dash.y};
                CGContextSetLineDash(context, 0, lengths, 2);
            }
        }
    }
    if (CGXPresent(fill) || CGXPresent(stroke)) {
        CGContextDrawPath(context, CGXPresent(fill) ? (CGXPresent(stroke) ? kCGPathFillStroke : kCGPathFill) : kCGPathStroke);
    } else {
        CGContextBeginPath(context);
    }
    CGContextRestoreGState(context);
}

static void CGXPaintText(CGContextRef context, NSDictionary *item, NSDictionary *run)
{
    NSDictionary *style = item[@"style"];
    CGFloat size = [style[@"size"] doubleValue];
    UIFont *font = nil;
    for (NSDictionary *family in style[@"families"]) {
        if (![family[@"kind"] isEqual:@"named"]) continue;
        NSString *name = [family[@"name"] stringByReplacingOccurrencesOfString:@" " withString:@""];
        font = [UIFont fontWithName:name size:size];
        if (font) break;
    }
    BOOL bold = CGXPresent(style[@"weight"]) && [style[@"weight"] integerValue] >= 600;
    font = font ?: [UIFont systemFontOfSize:size];
    CTFontRef base = CTFontCreateWithName((CFStringRef)font.fontName, size, NULL);
    CTFontSymbolicTraits traits = bold ? kCTFontBoldTrait : 0;
    if (![style[@"style"] isEqual:@"normal"]) traits |= kCTFontItalicTrait;
    CTFontRef variant = traits ? CTFontCreateCopyWithSymbolicTraits(base, size, NULL, traits, traits) : NULL;
    NSDictionary *attributes = @{(id)kCTFontAttributeName: (id)(variant ?: base),
                                 (id)kCTForegroundColorAttributeName: (id)CGXDrawColor(style[@"fill"]).CGColor};
    NSAttributedString *text = [[[NSAttributedString alloc] initWithString:run[@"text"] attributes:attributes] autorelease];
    CTLineRef line = CTLineCreateWithAttributedString((CFAttributedStringRef)text);
    CGFloat ascent, descent;
    CGFloat width = CTLineGetTypographicBounds(line, &ascent, &descent, NULL);
    CGPoint position = CGXPoint(run[@"position"]);
    position.y += [run[@"dy"] doubleValue];
    CGFloat fit = (CGXPresent(item[@"textLength"]) && width > 0) ? [item[@"textLength"] doubleValue] / width : 1;
    if ([item[@"anchor"] isEqual:@"middle"]) position.x -= width * fit / 2;
    else if ([item[@"anchor"] isEqual:@"end"]) position.x -= width * fit;
    if ([item[@"baseline"] isEqual:@"central"] || [item[@"baseline"] isEqual:@"middle"]) position.y += (ascent - descent) / 2;
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, position.x, position.y);
    CGContextScaleCTM(context, fit, -1);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGContextSetTextPosition(context, 0, 0);
    CTLineDraw(line, context);
    CGContextRestoreGState(context);
    CFRelease(line);
    if (variant) CFRelease(variant);
    CFRelease(base);
}

static BOOL CGXPaintGroup(CGContextRef context, NSDictionary *group)
{
    NSDictionary *effects = CGXPresent(group[@"effects"]) ? group[@"effects"] : nil;
    NSDictionary *transform = effects[@"transform"];
    CGContextSaveGState(context);
    if (CGXPresent(transform)) {
        NSArray *columns = transform[@"columns"];
        CGPoint x = CGXPoint(columns[0]), y = CGXPoint(columns[1]), delta = CGXPoint(transform[@"translation"]);
        CGContextConcatCTM(context, CGAffineTransformMake(x.x, x.y, y.x, y.y, delta.x, delta.y));
    }
    if (CGXPresent(effects[@"clip"])) CGContextClipToRect(context, CGXBounds(effects[@"clip"]));
    BOOL translucent = CGXPresent(effects[@"opacity"]) && [effects[@"opacity"] doubleValue] < 1;
    if (translucent) {
        CGContextSetAlpha(context, [effects[@"opacity"] doubleValue]);
        CGContextBeginTransparencyLayer(context, NULL);
    }
    BOOL complete = YES;
    for (NSDictionary *item in group[@"items"]) {
        NSString *kind = item[@"kind"];
        if ([kind isEqual:@"text"]) CGXPaintText(context, item, item);
        else if ([kind isEqual:@"textRuns"]) {
            for (NSDictionary *run in item[@"runs"]) CGXPaintText(context, item, run);
        } else {
            UIBezierPath *path = CGXPath(item);
            if (!path) { complete = NO; break; }
            CGXPaintPath(context, path.CGPath, item[@"paint"]);
        }
    }
    if (translucent) CGContextEndTransparencyLayer(context);
    CGContextRestoreGState(context);
    return complete;
}

static int CGXCollectDiagram(void *output, const uint8_t *data, size_t length)
{
    *(NSData **)output = [[NSData alloc] initWithBytes:data length:length];
    return 0;
}

static UIImage *CGXDrawListImage(NSData *data, UIColor *background, CGFloat scale,
                                 NSUInteger maxPixels, CGXFlowchartSpans *spans)
{
    uint64_t start = mach_absolute_time();
    spans->jsonBytes = data.length;
    NSDictionary *drawList = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    spans->decodeMs = CGXMilliseconds(start);

    if (![drawList[@"schemaVersion"] isEqual:@1] || ![drawList[@"groups"] count]
        || [drawList[@"markers"] count] || [drawList[@"edgeLayers"][@"paths"] count]) return nil;
    CGRect box = CGXBounds(drawList[@"viewport"][@"viewBox"]);
    if (CGRectIsEmpty(box) || !isfinite(box.size.width) || !isfinite(box.size.height)) return nil;

    // Keep small diagrams sharp when the Photos-style viewer fits them to the
    // screen. Clamp the long side before allocating the bitmap.
    start = mach_absolute_time();
    CGFloat longSide = MAX(box.size.width, box.size.height);
    CGFloat factor = MIN(MAX(1, 480 / longSide), maxPixels / (scale * longSide));
    CGSize size = CGSizeMake(ceil(box.size.width * factor * scale) / scale,
                             ceil(box.size.height * factor * scale) / scale);
    UIGraphicsBeginImageContextWithOptions(size, YES, scale);
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIImage *image = nil;
    if (context) {
        CGContextSetFillColorWithColor(context, background.CGColor);
        CGContextFillRect(context, (CGRect){CGPointZero, size});
        CGContextScaleCTM(context, factor, factor);
        CGContextTranslateCTM(context, -box.origin.x, -box.origin.y);
        BOOL complete = YES;
        for (NSDictionary *group in drawList[@"groups"]) {
            @autoreleasepool {
                complete = CGXPaintGroup(context, group);
            }
            if (!complete) break;
        }
        if (complete) {
            UIImage *bitmap = UIGraphicsGetImageFromCurrentImageContext();
            if (bitmap) image = [UIImage imageWithCGImage:bitmap.CGImage scale:scale * factor orientation:UIImageOrientationUp];
        }
    }
    UIGraphicsEndImageContext();
    spans->paintMs = CGXMilliseconds(start);
    return image;
}

static void CGXAddFontURL(NSMutableOrderedSet *urls, CTFontRef font)
{
    if (!font) return;
    NSURL *url = (NSURL *)CTFontCopyAttribute(font, kCTFontURLAttribute);
    if (url.isFileURL) [urls addObject:url];
    [url release];
}

static NSArray *CGXMermaidFontData(NSData *source)
{
    NSMutableOrderedSet *urls = [NSMutableOrderedSet orderedSet];
    CTFontRef regular = CTFontCreateWithName(CFSTR("Helvetica"), 14, NULL);
    CTFontRef bold = CTFontCreateWithName(CFSTR("Helvetica-Bold"), 14, NULL);
    CGXAddFontURL(urls, regular);
    CGXAddFontURL(urls, bold);
    NSString *text = [[[NSString alloc] initWithData:source encoding:NSUTF8StringEncoding] autorelease];
    for (NSUInteger i = 0; regular && i < text.length && urls.count < 3; i++) {
        unichar ch = [text characterAtIndex:i];
        if (ch < 0x300) continue;
        NSRange range = [text rangeOfComposedCharacterSequenceAtIndex:i];
        CTFontRef fallback = CTFontCreateForString(regular, (CFStringRef)text, CFRangeMake(range.location, range.length));
        CGXAddFontURL(urls, fallback);
        if (fallback) CFRelease(fallback);
        i = NSMaxRange(range) - 1;
    }
    if (regular) CFRelease(regular);
    if (bold) CFRelease(bold);
    NSMutableArray *fonts = [NSMutableArray arrayWithCapacity:urls.count];
    NSUInteger remaining = 16 * 1024 * 1024;
    for (NSURL *url in urls) {
        NSNumber *size = nil;
        if (![url getResourceValue:&size forKey:NSURLFileSizeKey error:NULL] || size.unsignedLongLongValue > remaining) continue;
        NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:NULL];
        if (data.length && data.length <= remaining) { [fonts addObject:data]; remaining -= data.length; }
    }
    return fonts;
}

static UIImage *CGXMermaidImage(NSData *source, NSData *style, UIColor *background, CGFloat scale,
                                NSUInteger maxPixels, CGXFlowchartSpans *spans)
{
    if (!spans || !source.length || source.length > 65536 || scale <= 0 || !maxPixels || maxPixels > 1536) return nil;
    *spans = (CGXFlowchartSpans){0};
    uint64_t start = mach_absolute_time();
    NSData *data = nil;
    if (!CGXMermanRender(source.bytes, source.length, style.bytes, style.length, NULL, 0, 0, CGXCollectDiagram, &data)) {
        spans->engineMs = CGXMilliseconds(start);
        UIImage *image = CGXDrawListImage(data, background, scale, maxPixels, spans);
        [data release];
        data = nil;
        if (image) return image;
    }
    NSArray *fonts = CGXMermaidFontData(source);
    CGXMermaidFont entries[3];
    for (NSUInteger i = 0; i < fonts.count; i++) {
        NSData *font = fonts[i];
        entries[i] = (CGXMermaidFont){font.bytes, font.length};
    }
    if (CGXMermanRender(source.bytes, source.length, style.bytes, style.length, entries, fonts.count,
                       (uint32_t)maxPixels, CGXCollectDiagram, &data)) return nil;
    spans->engineMs = CGXMilliseconds(start);
    start = mach_absolute_time();
    UIImage *image = [UIImage imageWithData:data scale:2];
    spans->decodeMs = CGXMilliseconds(start);
    [data release];
    return image;
}

UIImage *CGXFlowchartImage(NSData *source, CGFloat scale, NSUInteger maxPixels, CGXFlowchartSpans *spans)
{
    return CGXMermaidImage(source, nil, [UIColor whiteColor], scale, maxPixels, spans);
}

static NSString *CGXMermaidHex(UIColor *color)
{
    CGFloat red = 0, green = 0, blue = 0, white = 0;
    if (![color getRed:&red green:&green blue:&blue alpha:NULL] && [color getWhite:&white alpha:NULL])
        red = green = blue = white;
    return [NSString stringWithFormat:@"#%02x%02x%02x", (unsigned)lround(red * 255),
            (unsigned)lround(green * 255), (unsigned)lround(blue * 255)];
}

static NSData *CGXMermaidStyle(void)
{
    NSString *surface = CGXMermaidHex([CGXTheme insetSurfaceColor]);
    NSString *background = CGXMermaidHex([CGXTheme cardColor]);
    NSString *ink = CGXMermaidHex([CGXTheme answerTextColor]);
    NSString *border = CGXMermaidHex([CGXTheme cardStrokeColor]);
    NSString *accent = CGXMermaidHex([CGXTheme linkColor]);
    NSString *line = CGXMermaidHex([CGXTheme metaTextColor]);
    NSMutableDictionary *palette = [NSMutableDictionary dictionaryWithDictionary:@{
        @"darkMode": @([CGXTheme isDark]), @"background": background, @"mainBkg": surface,
        @"primaryColor": surface, @"primaryBorderColor": accent, @"primaryTextColor": ink,
        @"secondaryColor": surface, @"tertiaryColor": background, @"tertiaryTextColor": ink,
        @"lineColor": line, @"textColor": ink, @"edgeLabelBackground": background,
        @"clusterBkg": surface, @"clusterBorder": border, @"actorBkg": surface,
        @"actorBorder": accent, @"actorTextColor": ink, @"actorLineColor": border,
        @"signalColor": line, @"signalTextColor": ink, @"labelBoxBkgColor": surface,
        @"labelBoxBorderColor": border, @"labelTextColor": ink, @"noteBkgColor": surface,
        @"noteBorderColor": border, @"noteTextColor": ink,
        @"fontFamily": @"Helvetica, Arial, sans-serif",
        @"fontSize": [NSString stringWithFormat:@"%.0fpx", [CGXTheme bodyFont].pointSize]
    }];
    NSArray *colors = [CGXTheme chartSeriesColors];
    NSMutableArray *series = [NSMutableArray arrayWithCapacity:colors.count];
    for (UIColor *color in colors) [series addObject:CGXMermaidHex(color)];
    for (NSUInteger index = 0; index < 12 && series.count; index++) {
        NSString *color = series[index % series.count];
        palette[[NSString stringWithFormat:@"pie%lu", (unsigned long)index + 1]] = color;
        palette[[NSString stringWithFormat:@"cScale%lu", (unsigned long)index]] = color;
    }
    palette[@"xyChart"] = @{@"backgroundColor": background, @"titleColor": ink,
                            @"xAxisLabelColor": ink, @"yAxisLabelColor": ink,
                            @"plotColorPalette": [series componentsJoinedByString:@","]};
    return [NSJSONSerialization dataWithJSONObject:palette options:0 error:NULL];
}

static NSArray *CGXMermaidCacheKey(NSString *source)
{
    return @[source, @([CGXTheme isDark]), @([CGXTheme bodyFont].pointSize)];
}

static NSCache *CGXFlowchartCache(void)
{
    static NSCache *cache;
    if (!cache) {
        cache = [[NSCache alloc] init];
        cache.totalCostLimit = 10 * 1024 * 1024;
        cache.countLimit = 32;
    }
    return cache;
}

id CGXCachedFlowchart(NSString *source)
{
    return [CGXFlowchartCache() objectForKey:CGXMermaidCacheKey(source)];
}

BOOL CGXRequestFlowchart(NSString *source, void (^completion)(UIImage *image))
{
    static dispatch_queue_t queue;
    static NSMutableDictionary *pending;
    if (!queue) {
        queue = dispatch_queue_create("io.ozio.chatgptx.mermaid", DISPATCH_QUEUE_SERIAL);
        pending = [[NSMutableDictionary alloc] init];
    }
    NSArray *key = CGXMermaidCacheKey(source);
    NSMutableArray *waiters = pending[key];
    if (waiters) {
        if (waiters.count >= 8) return NO;
        [waiters addObject:[[completion copy] autorelease]];
        return YES;
    }
    if (pending.count >= 6) return NO;
    pending[key] = [NSMutableArray arrayWithObject:[[completion copy] autorelease]];
    CGFloat scale = [UIScreen mainScreen].scale;
    NSData *style = CGXMermaidStyle();
    UIColor *background = [CGXTheme cardColor];
    dispatch_async(queue, ^{
        @autoreleasepool {
            NSData *data = [source dataUsingEncoding:NSUTF8StringEncoding];
            CGXFlowchartSpans spans;
            UIImage *image = CGXMermaidImage(data, style, background, scale, 1536, &spans);
            dispatch_async(dispatch_get_main_queue(), ^{
                NSUInteger cost = image ? CGImageGetBytesPerRow(image.CGImage) * CGImageGetHeight(image.CGImage) : source.length;
                [CGXFlowchartCache() setObject:image ?: (id)[NSNull null] forKey:key cost:cost];
                NSArray *callbacks = [[pending[key] retain] autorelease];
                [pending removeObjectForKey:key];
                for (void (^ready)(UIImage *) in callbacks) ready(image);
            });
        }
    });
    return YES;
}
