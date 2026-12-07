#import "CGXSVGView.h"
#import "CGXTheme.h"
#import "CGXMarkdownText.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)
#include <math.h>

#pragma mark - Reading

// Nodes are plain dictionaries: type, props (kebab-case keys), children (nodes or NSString).
static NSString *CGXSVGKebab(NSString *k) {
    static NSDictionary *map;
    if (!map) map = [@{@"strokeWidth": @"stroke-width", @"strokeOpacity": @"stroke-opacity", @"fillOpacity": @"fill-opacity",
                       @"strokeLinecap": @"stroke-linecap", @"strokeLinejoin": @"stroke-linejoin", @"strokeDasharray": @"stroke-dasharray",
                       @"fontSize": @"font-size", @"fontWeight": @"font-weight", @"textAnchor": @"text-anchor", @"fontFamily": @"font-family",
                       @"dominantBaseline": @"dominant-baseline", @"fillRule": @"fill-rule", @"letterSpacing": @"letter-spacing",
                       @"fontStyle": @"font-style", @"strokeMiterlimit": @"stroke-miterlimit"} retain];
    return [map objectForKey:k] ?: k;
}

static NSDictionary *CGXSVGNormal(NSDictionary *props) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *k in props) {
        if (![k isKindOfClass:[NSString class]]) continue;
        id v = [props objectForKey:k];
        if ([v isKindOfClass:[NSNumber class]]) v = [v stringValue];
        if (![v isKindOfClass:[NSString class]]) continue;
        if ([k isEqualToString:@"style"]) { // "fill:#fff;stroke-width:2"
            for (NSString *decl in [v componentsSeparatedByString:@";"]) {
                NSRange c = [decl rangeOfString:@":"]; if (c.location == NSNotFound) continue;
                NSString *name = [[decl substringToIndex:c.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                NSString *val = [[decl substringFromIndex:c.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (name.length && val.length) [out setObject:val forKey:name];
            }
            continue;
        }
        [out setObject:v forKey:CGXSVGKebab(k)];
    }
    return out;
}

static NSDictionary *CGXSVGFromElement(id e, NSUInteger depth) {
    if (![e isKindOfClass:[NSDictionary class]] || depth > 24) return nil;
    NSString *type = [e objectForKey:@"type"]; if (![type isKindOfClass:[NSString class]]) return nil;
    NSMutableArray *kids = [NSMutableArray array];
    id children = [e objectForKey:@"children"];
    if ([children isKindOfClass:[NSArray class]]) for (id c in children) {
        if ([c isKindOfClass:[NSString class]]) [kids addObject:c];
        else { NSDictionary *n = CGXSVGFromElement(c, depth + 1); if (n) [kids addObject:n]; }
    }
    id props = [e objectForKey:@"props"];
    return @{@"type": [type lowercaseString], @"props": CGXSVGNormal([props isKindOfClass:[NSDictionary class]] ? props : @{}), @"children": kids};
}

@interface CGXSVGReader : NSObject <NSXMLParserDelegate> { @public NSMutableArray *_stack; NSDictionary *_root; NSUInteger _count; BOOL _failed; }
@end
@implementation CGXSVGReader
- (id)init { if ((self = [super init])) _stack = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [_stack release]; [_root release]; [super dealloc]; }
- (void)parser:(NSXMLParser *)p didStartElement:(NSString *)name namespaceURI:(NSString *)ns qualifiedName:(NSString *)q attributes:(NSDictionary *)attrs {
    if (++_count > 4000 || _stack.count > 24) { _failed = YES; [p abortParsing]; return; }
    NSRange colon = [name rangeOfString:@":"]; if (colon.location != NSNotFound) name = [name substringFromIndex:colon.location + 1];
    NSMutableDictionary *n = [NSMutableDictionary dictionaryWithObjectsAndKeys:[name lowercaseString], @"type", CGXSVGNormal(attrs), @"props", [NSMutableArray array], @"children", nil];
    if (_stack.count) [[[_stack lastObject] objectForKey:@"children"] addObject:n];
    else { [_root release]; _root = [n retain]; }
    [_stack addObject:n];
}
- (void)parser:(NSXMLParser *)p didEndElement:(NSString *)name namespaceURI:(NSString *)ns qualifiedName:(NSString *)q { if (_stack.count) [_stack removeLastObject]; }
- (void)parser:(NSXMLParser *)p foundCharacters:(NSString *)s { if (_stack.count && s.length) [[[_stack lastObject] objectForKey:@"children"] addObject:s]; }
- (void)parser:(NSXMLParser *)p parseErrorOccurred:(NSError *)e { _failed = YES; }
@end

#pragma mark - Values

static NSArray *CGXSVGNumbers(NSString *s) {
    NSMutableArray *out = [NSMutableArray array];
    if (![s isKindOfClass:[NSString class]]) return out;
    NSScanner *sc = [NSScanner scannerWithString:s];
    sc.charactersToBeSkipped = [NSCharacterSet characterSetWithCharactersInString:@" ,\t\n\r"];
    while (![sc isAtEnd] && out.count < 20000) {
        double d;
        if ([sc scanDouble:&d]) [out addObject:[NSNumber numberWithDouble:d]];
        else { sc.scanLocation = sc.scanLocation + 1; }
    }
    return out;
}

static CGFloat CGXSVGLength(NSString *s, CGFloat fallback) {
    if (![s isKindOfClass:[NSString class]] || !s.length || [s hasSuffix:@"%"]) return fallback;
    double d; NSScanner *sc = [NSScanner scannerWithString:s];
    return [sc scanDouble:&d] && isfinite(d) ? (CGFloat)d : fallback;
}

static UIColor *CGXSVGHex(NSString *h) {
    unsigned v = 0; [[NSScanner scannerWithString:h] scanHexInt:&v];
    if (h.length == 3) return [UIColor colorWithRed:((v >> 8) & 15) / 15.0 green:((v >> 4) & 15) / 15.0 blue:(v & 15) / 15.0 alpha:1];
    if (h.length == 6) return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
    if (h.length == 8) return [UIColor colorWithRed:((v >> 24) & 255) / 255.0 green:((v >> 16) & 255) / 255.0 blue:((v >> 8) & 255) / 255.0 alpha:(v & 255) / 255.0];
    return nil;
}

// nil: "none" (or unreadable); the current text colour for currentColor.
static UIColor *CGXSVGColor(NSString *s, UIColor *current) {
    if (![s isKindOfClass:[NSString class]]) return nil;
    s = [[s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
    if (!s.length || [s isEqualToString:@"none"] || [s isEqualToString:@"transparent"] || [s hasPrefix:@"url("]) return nil;
    if ([s isEqualToString:@"currentcolor"] || [s isEqualToString:@"inherit"]) return current;
    if ([s hasPrefix:@"#"]) return CGXSVGHex([s substringFromIndex:1]);
    if ([s hasPrefix:@"rgb"]) {
        NSArray *n = CGXSVGNumbers([s stringByReplacingOccurrencesOfString:@"%" withString:@""]);
        if (n.count < 3) return nil;
        CGFloat a = n.count > 3 ? [[n objectAtIndex:3] floatValue] : 1;
        return [UIColor colorWithRed:[[n objectAtIndex:0] floatValue] / 255.0 green:[[n objectAtIndex:1] floatValue] / 255.0 blue:[[n objectAtIndex:2] floatValue] / 255.0 alpha:a];
    }
    static NSDictionary *named;
    if (!named) named = [@{@"black": @"000000", @"white": @"ffffff", @"red": @"ff0000", @"green": @"008000", @"blue": @"0000ff", @"gray": @"808080", @"grey": @"808080",
                           @"orange": @"ffa500", @"yellow": @"ffff00", @"purple": @"800080", @"pink": @"ffc0cb", @"brown": @"a52a2a", @"teal": @"008080",
                           @"navy": @"000080", @"silver": @"c0c0c0", @"lightgray": @"d3d3d3", @"lightgrey": @"d3d3d3", @"darkgray": @"a9a9a9", @"gold": @"ffd700",
                           @"lime": @"00ff00", @"cyan": @"00ffff", @"magenta": @"ff00ff", @"crimson": @"dc143c", @"tomato": @"ff6347", @"coral": @"ff7f50",
                           @"skyblue": @"87ceeb", @"steelblue": @"4682b4", @"slategray": @"708090", @"indigo": @"4b0082", @"violet": @"ee82ee"} retain];
    NSString *hex = [named objectForKey:s];
    return hex ? CGXSVGHex(hex) : nil;
}

static CGAffineTransform CGXSVGTransform(NSString *s) {
    CGAffineTransform t = CGAffineTransformIdentity;
    if (![s isKindOfClass:[NSString class]]) return t;
    NSRegularExpression *re = CGXCachedRegex(@"(matrix|translate|scale|rotate|skewX|skewY)\\s*\\(([^)]*)\\)", 0);
    for (NSTextCheckingResult *m in [re matchesInString:s options:0 range:NSMakeRange(0, s.length)]) {
        NSString *op = [s substringWithRange:[m rangeAtIndex:1]];
        NSArray *n = CGXSVGNumbers([s substringWithRange:[m rangeAtIndex:2]]);
        CGFloat a = n.count > 0 ? [[n objectAtIndex:0] floatValue] : 0, b = n.count > 1 ? [[n objectAtIndex:1] floatValue] : 0;
        CGAffineTransform x = CGAffineTransformIdentity;
        if ([op isEqualToString:@"matrix"] && n.count >= 6) x = CGAffineTransformMake(a, b, [[n objectAtIndex:2] floatValue], [[n objectAtIndex:3] floatValue], [[n objectAtIndex:4] floatValue], [[n objectAtIndex:5] floatValue]);
        else if ([op isEqualToString:@"translate"]) x = CGAffineTransformMakeTranslation(a, b);
        else if ([op isEqualToString:@"scale"]) x = CGAffineTransformMakeScale(a, n.count > 1 ? b : a);
        else if ([op isEqualToString:@"rotate"]) {
            CGFloat r = a * M_PI / 180;
            if (n.count >= 3) { CGFloat cx = b, cy = [[n objectAtIndex:2] floatValue]; x = CGAffineTransformTranslate(CGAffineTransformRotate(CGAffineTransformMakeTranslation(cx, cy), r), -cx, -cy); }
            else x = CGAffineTransformMakeRotation(r);
        }
        else if ([op isEqualToString:@"skewX"]) x = CGAffineTransformMake(1, 0, tan(a * M_PI / 180), 1, 0, 0);
        else if ([op isEqualToString:@"skewY"]) x = CGAffineTransformMake(1, tan(a * M_PI / 180), 0, 1, 0, 0);
        t = CGAffineTransformConcat(x, t);
    }
    return t;
}

#pragma mark - Paths

static void CGXSVGArc(CGMutablePathRef p, CGPoint p0, CGFloat rx, CGFloat ry, CGFloat phiDeg, BOOL large, BOOL sweep, CGPoint p1) {
    if (CGPointEqualToPoint(p0, p1)) return;
    rx = fabs(rx); ry = fabs(ry);
    if (rx < 1e-6 || ry < 1e-6) { CGPathAddLineToPoint(p, NULL, p1.x, p1.y); return; }
    double phi = phiDeg * M_PI / 180, c = cos(phi), s = sin(phi);
    double dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2;
    double x1 = c * dx + s * dy, y1 = -s * dx + c * dy;
    double lambda = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry);
    if (lambda > 1) { double k = sqrt(lambda); rx *= k; ry *= k; }
    double num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1, den = rx * rx * y1 * y1 + ry * ry * x1 * x1;
    double coef = (large == sweep ? -1 : 1) * sqrt(MAX(0, den > 0 ? num / den : 0));
    double cxp = coef * rx * y1 / ry, cyp = -coef * ry * x1 / rx;
    double cx = c * cxp - s * cyp + (p0.x + p1.x) / 2, cy = s * cxp + c * cyp + (p0.y + p1.y) / 2;
    double ux = (x1 - cxp) / rx, uy = (y1 - cyp) / ry, vx = (-x1 - cxp) / rx, vy = (-y1 - cyp) / ry;
    double start = atan2(uy, ux), delta = atan2(ux * vy - uy * vx, ux * vx + uy * vy);
    if (!sweep && delta > 0) delta -= 2 * M_PI; else if (sweep && delta < 0) delta += 2 * M_PI;
    CGAffineTransform t = CGAffineTransformScale(CGAffineTransformRotate(CGAffineTransformMakeTranslation(cx, cy), phi), rx, ry);
    CGPathAddRelativeArc(p, &t, 0, 0, 1, start, delta);
}

static CGPathRef CGXSVGPathData(NSString *d) {
    if (![d isKindOfClass:[NSString class]] || d.length > 200000) return NULL;
    CGMutablePathRef p = CGPathCreateMutable();
    NSUInteger i = 0, n = d.length; unichar cmd = 0;
    CGPoint cur = CGPointZero, start = CGPointZero, ctrl = CGPointZero; unichar last = 0;
    NSMutableArray *nums = [NSMutableArray array];
    // Reads the numbers after a command letter (flags of "A" may be written without separators).
    while (i < n) {
        unichar ch = [d characterAtIndex:i];
        if (isalpha(ch) && ch != 'e' && ch != 'E') { cmd = ch; i++; }
        else if (!cmd) { i++; continue; }
        [nums removeAllObjects];
        while (i < n) {
            unichar c = [d characterAtIndex:i];
            if (isalpha(c) && c != 'e' && c != 'E') break;
            if (c == ' ' || c == ',' || c == '\t' || c == '\n' || c == '\r') { i++; continue; }
            BOOL flag = (cmd == 'a' || cmd == 'A') && (nums.count % 7 == 3 || nums.count % 7 == 4) && (c == '0' || c == '1');
            if (flag) { [nums addObject:[NSNumber numberWithDouble:c - '0']]; i++; continue; }
            NSUInteger s = i; BOOL dot = NO, exp = NO;
            if (c == '-' || c == '+') i++;
            while (i < n) {
                unichar x = [d characterAtIndex:i];
                if (isdigit(x)) i++;
                else if (x == '.' && !dot && !exp) { dot = YES; i++; }
                else if ((x == 'e' || x == 'E') && !exp) { exp = YES; i++; if (i < n && ([d characterAtIndex:i] == '-' || [d characterAtIndex:i] == '+')) i++; }
                else break;
            }
            if (i == s) { i++; continue; }
            [nums addObject:[NSNumber numberWithDouble:[[d substringWithRange:NSMakeRange(s, i - s)] doubleValue]]];
        }
        BOOL rel = islower(cmd); unichar up = toupper(cmd);
        NSUInteger k = 0, cnt = nums.count;
        #define NUM(j) ((CGFloat)[[nums objectAtIndex:k + (j)] doubleValue])
        if (up == 'Z') { CGPathCloseSubpath(p); cur = start; last = 'Z'; continue; }
        NSUInteger need = up == 'M' || up == 'L' || up == 'T' ? 2 : up == 'H' || up == 'V' ? 1 : up == 'S' || up == 'Q' ? 4 : up == 'C' ? 6 : up == 'A' ? 7 : 0;
        if (!need) continue;
        BOOL first = YES;
        while (k + need <= cnt) {
            CGPoint o = rel ? cur : CGPointZero;
            switch (up) {
                case 'M':
                    cur = CGPointMake(o.x + NUM(0), o.y + NUM(1));
                    if (first) { CGPathMoveToPoint(p, NULL, cur.x, cur.y); start = cur; } else CGPathAddLineToPoint(p, NULL, cur.x, cur.y);
                    break;
                case 'L': cur = CGPointMake(o.x + NUM(0), o.y + NUM(1)); CGPathAddLineToPoint(p, NULL, cur.x, cur.y); break;
                case 'H': cur.x = (rel ? cur.x : 0) + NUM(0); CGPathAddLineToPoint(p, NULL, cur.x, cur.y); break;
                case 'V': cur.y = (rel ? cur.y : 0) + NUM(0); CGPathAddLineToPoint(p, NULL, cur.x, cur.y); break;
                case 'C': {
                    CGPoint c1 = CGPointMake(o.x + NUM(0), o.y + NUM(1)), c2 = CGPointMake(o.x + NUM(2), o.y + NUM(3)); cur = CGPointMake(o.x + NUM(4), o.y + NUM(5));
                    CGPathAddCurveToPoint(p, NULL, c1.x, c1.y, c2.x, c2.y, cur.x, cur.y); ctrl = c2; break;
                }
                case 'S': {
                    CGPoint c1 = (last == 'C' || last == 'S') ? CGPointMake(2 * cur.x - ctrl.x, 2 * cur.y - ctrl.y) : cur;
                    CGPoint c2 = CGPointMake(o.x + NUM(0), o.y + NUM(1)); cur = CGPointMake(o.x + NUM(2), o.y + NUM(3));
                    CGPathAddCurveToPoint(p, NULL, c1.x, c1.y, c2.x, c2.y, cur.x, cur.y); ctrl = c2; break;
                }
                case 'Q': {
                    CGPoint c1 = CGPointMake(o.x + NUM(0), o.y + NUM(1)); cur = CGPointMake(o.x + NUM(2), o.y + NUM(3));
                    CGPathAddQuadCurveToPoint(p, NULL, c1.x, c1.y, cur.x, cur.y); ctrl = c1; break;
                }
                case 'T': {
                    CGPoint c1 = (last == 'Q' || last == 'T') ? CGPointMake(2 * cur.x - ctrl.x, 2 * cur.y - ctrl.y) : cur;
                    cur = CGPointMake(o.x + NUM(0), o.y + NUM(1));
                    CGPathAddQuadCurveToPoint(p, NULL, c1.x, c1.y, cur.x, cur.y); ctrl = c1; break;
                }
                case 'A': {
                    CGPoint to = CGPointMake(o.x + NUM(5), o.y + NUM(6));
                    CGXSVGArc(p, cur, NUM(0), NUM(1), NUM(2), NUM(3) != 0, NUM(4) != 0, to); cur = to; break;
                }
            }
            last = up == 'M' ? (first ? 'M' : 'L') : up;
            first = NO; k += need;
            if (CGPathIsEmpty(p) && up != 'M') CGPathMoveToPoint(p, NULL, cur.x, cur.y);
        }
        #undef NUM
    }
    return p;
}

#pragma mark - View

@interface CGXSVGView () { NSDictionary *_root; CGRect _viewBox; CGFloat _width; BOOL _fill; }
@end

@implementation CGXSVGView

+ (CGXSVGView *)viewWithRoot:(NSDictionary *)root {
    if (![[root objectForKey:@"type"] isEqualToString:@"svg"]) return nil;
    NSDictionary *a = [root objectForKey:@"props"];
    NSArray *vb = CGXSVGNumbers([a objectForKey:@"viewbox"] ?: [a objectForKey:@"viewBox"]);
    CGFloat w = CGXSVGLength([a objectForKey:@"width"], 0), h = CGXSVGLength([a objectForKey:@"height"], 0);
    CGRect box = vb.count == 4 ? CGRectMake([[vb objectAtIndex:0] floatValue], [[vb objectAtIndex:1] floatValue], [[vb objectAtIndex:2] floatValue], [[vb objectAtIndex:3] floatValue])
                               : CGRectMake(0, 0, w, h);
    if (!(box.size.width > 0 && box.size.height > 0) || box.size.width > 100000 || box.size.height > 100000) return nil;
    CGXSVGView *v = [[[CGXSVGView alloc] initWithFrame:CGRectZero] autorelease];
    v->_root = [root retain];
    v->_viewBox = box;
    NSString *ws = [a objectForKey:@"width"];
    v->_fill = !ws.length || [ws hasSuffix:@"%"];
    v->_width = v->_fill ? 0 : w;
    v.isAccessibilityElement = YES;
    v.accessibilityTraits = UIAccessibilityTraitImage;
    NSMutableArray *words = [NSMutableArray array];
    [v collectText:root into:words];
    v.accessibilityLabel = words.count ? [words componentsJoinedByString:@", "] : nil;
    return v;
}

+ (UIImage *)imageWithSVG:(NSString *)source side:(CGFloat)side background:(UIColor *)background {
    CGXSVGView *v = source.length && side >= 1 ? [self viewWithSVG:source] : nil;
    if (!v) return nil;
    CGFloat inner = side * .84, w = MIN(inner, [v preferredWidthForWidth:inner]), h = [v heightForWidth:w];
    if (h > inner) { w = floor(w * inner / h); h = [v heightForWidth:w]; }
    if (w < 1 || h < 1) return nil;
    v.frame = CGRectMake(0, 0, w, h);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [(background ? background : [CGXTheme cardColor]) setFill];
    CGContextFillRect(ctx, CGRectMake(0, 0, side, side));
    CGContextTranslateCTM(ctx, round((side - w) / 2), round((side - h) / 2));
    [v.layer renderInContext:ctx];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (CGXSVGView *)viewWithSVG:(NSString *)source {
    if (![source isKindOfClass:[NSString class]] || source.length > 300000) return nil;
    NSRange open = [source rangeOfString:@"<svg"]; if (open.location == NSNotFound) return nil;
    NSString *xml = [source substringFromIndex:open.location];
    // XML needs every entity declared; answers use a few HTML ones.
    for (NSArray *pair in @[@[@"&nbsp;", @"&#160;"], @[@"&mdash;", @"&#8212;"], @[@"&ndash;", @"&#8211;"], @[@"&middot;", @"&#183;"], @[@"&times;", @"&#215;"]])
        xml = [xml stringByReplacingOccurrencesOfString:pair[0] withString:pair[1]];
    NSXMLParser *p = [[[NSXMLParser alloc] initWithData:[xml dataUsingEncoding:NSUTF8StringEncoding]] autorelease];
    CGXSVGReader *r = [[[CGXSVGReader alloc] init] autorelease];
    p.delegate = r;
    [p parse];
    if (r->_failed && !r->_root) return nil;
    return [self viewWithRoot:r->_root];
}

+ (CGXSVGView *)viewWithElement:(NSDictionary *)svg { return [self viewWithRoot:CGXSVGFromElement(svg, 0)]; }

- (id)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.contentMode = UIViewContentModeRedraw; } return self; }
- (void)dealloc { [_root release]; [super dealloc]; }

- (void)collectText:(id)n into:(NSMutableArray *)out {
    if (out.count > 40) return;
    if ([n isKindOfClass:[NSString class]]) { NSString *t = [n stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]; if (t.length) [out addObject:t]; return; }
    if (![n isKindOfClass:[NSDictionary class]]) return;
    BOOL text = [[n objectForKey:@"type"] isEqualToString:@"text"] || [[n objectForKey:@"type"] isEqualToString:@"tspan"];
    for (id c in [n objectForKey:@"children"]) if (text || [c isKindOfClass:[NSDictionary class]]) [self collectText:c into:out];
}

- (CGFloat)preferredWidthForWidth:(CGFloat)w { return _fill || _width <= 0 ? w : MIN(w, _width); }
- (CGFloat)heightForWidth:(CGFloat)w { CGFloat pw = [self preferredWidthForWidth:w]; return ceil(MIN(pw * _viewBox.size.height / _viewBox.size.width, 2000)); }

// Presentation attributes inherit: the nearest element on the chain that sets one wins.
- (NSString *)attr:(NSString *)k in:(NSArray *)chain {
    for (NSInteger i = (NSInteger)chain.count - 1; i >= 0; i--) { NSString *v = [[chain objectAtIndex:(NSUInteger)i] objectForKey:k]; if (v) return v; }
    return nil;
}

- (void)drawRect:(CGRect)rect {
    if (!_root) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGSize size = self.bounds.size;
    CGFloat s = MIN(size.width / _viewBox.size.width, size.height / _viewBox.size.height);
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, (size.width - _viewBox.size.width * s) / 2, (size.height - _viewBox.size.height * s) / 2);
    CGContextScaleCTM(ctx, s, s);
    CGContextTranslateCTM(ctx, -_viewBox.origin.x, -_viewBox.origin.y);
    NSUInteger budget = 6000;
    [self draw:_root chain:[NSArray array] context:ctx budget:&budget];
    CGContextRestoreGState(ctx);
}

- (void)draw:(NSDictionary *)node chain:(NSArray *)chain context:(CGContextRef)ctx budget:(NSUInteger *)budget {
    if (![node isKindOfClass:[NSDictionary class]] || !*budget) return;
    (*budget)--;
    NSString *type = [node objectForKey:@"type"];
    NSDictionary *a = [node objectForKey:@"props"];
    if ([@[@"defs", @"style", @"script", @"title", @"desc", @"clippath", @"mask", @"lineargradient", @"radialgradient", @"pattern", @"symbol", @"filter", @"foreignobject", @"image", @"use", @"marker"] containsObject:type]) return;
    NSArray *here = [chain arrayByAddingObject:a];
    CGContextSaveGState(ctx);
    if ([a objectForKey:@"transform"]) CGContextConcatCTM(ctx, CGXSVGTransform([a objectForKey:@"transform"]));
    CGFloat opacity = 1; for (NSDictionary *d in here) if ([d objectForKey:@"opacity"]) opacity *= MAX(0, MIN(1, CGXSVGLength([d objectForKey:@"opacity"], 1)));
    if ([type isEqualToString:@"svg"] || [type isEqualToString:@"g"] || [type isEqualToString:@"a"]) {
        for (id c in [node objectForKey:@"children"]) [self draw:c chain:here context:ctx budget:budget];
    } else if ([type isEqualToString:@"text"]) {
        [self drawText:node chain:here context:ctx opacity:opacity];
    } else {
        CGPathRef path = [self pathFor:type attrs:a];
        if (path) { [self paint:path chain:here context:ctx opacity:opacity closed:![type isEqualToString:@"line"] && ![type isEqualToString:@"polyline"]]; CGPathRelease(path); }
    }
    CGContextRestoreGState(ctx);
}

- (CGPathRef)pathFor:(NSString *)type attrs:(NSDictionary *)a CF_RETURNS_RETAINED {
    #define L(k) CGXSVGLength([a objectForKey:k], 0)
    if ([type isEqualToString:@"path"]) return CGXSVGPathData([a objectForKey:@"d"]);
    CGMutablePathRef p = CGPathCreateMutable();
    if ([type isEqualToString:@"rect"]) {
        CGRect r = CGRectMake(L(@"x"), L(@"y"), L(@"width"), L(@"height"));
        CGFloat rx = [a objectForKey:@"rx"] ? L(@"rx") : L(@"ry"), ry = [a objectForKey:@"ry"] ? L(@"ry") : rx;
        rx = MIN(rx, r.size.width / 2); ry = MIN(ry, r.size.height / 2);
        if (r.size.width > 0 && r.size.height > 0) { if (rx > 0 && ry > 0) { // CGPathAddRoundedRect is iOS 7: quarter ellipses at the corners
            CGFloat x0 = r.origin.x, y0 = r.origin.y, x1 = CGRectGetMaxX(r), y1 = CGRectGetMaxY(r), k = 0.5523;
            CGPathMoveToPoint(p, NULL, x0 + rx, y0);
            CGPathAddLineToPoint(p, NULL, x1 - rx, y0); CGPathAddCurveToPoint(p, NULL, x1 - rx + rx * k, y0, x1, y0 + ry - ry * k, x1, y0 + ry);
            CGPathAddLineToPoint(p, NULL, x1, y1 - ry); CGPathAddCurveToPoint(p, NULL, x1, y1 - ry + ry * k, x1 - rx + rx * k, y1, x1 - rx, y1);
            CGPathAddLineToPoint(p, NULL, x0 + rx, y1); CGPathAddCurveToPoint(p, NULL, x0 + rx - rx * k, y1, x0, y1 - ry + ry * k, x0, y1 - ry);
            CGPathAddLineToPoint(p, NULL, x0, y0 + ry); CGPathAddCurveToPoint(p, NULL, x0, y0 + ry - ry * k, x0 + rx - rx * k, y0, x0 + rx, y0);
            CGPathCloseSubpath(p);
        } else CGPathAddRect(p, NULL, r); }
    } else if ([type isEqualToString:@"circle"]) {
        CGFloat r = L(@"r"); if (r > 0) CGPathAddEllipseInRect(p, NULL, CGRectMake(L(@"cx") - r, L(@"cy") - r, 2 * r, 2 * r));
    } else if ([type isEqualToString:@"ellipse"]) {
        CGFloat rx = L(@"rx"), ry = L(@"ry"); if (rx > 0 && ry > 0) CGPathAddEllipseInRect(p, NULL, CGRectMake(L(@"cx") - rx, L(@"cy") - ry, 2 * rx, 2 * ry));
    } else if ([type isEqualToString:@"line"]) {
        CGPathMoveToPoint(p, NULL, L(@"x1"), L(@"y1")); CGPathAddLineToPoint(p, NULL, L(@"x2"), L(@"y2"));
    } else if ([type isEqualToString:@"polyline"] || [type isEqualToString:@"polygon"]) {
        NSArray *n = CGXSVGNumbers([a objectForKey:@"points"]);
        for (NSUInteger i = 0; i + 1 < n.count; i += 2) {
            CGFloat x = [[n objectAtIndex:i] floatValue], y = [[n objectAtIndex:i + 1] floatValue];
            if (i == 0) CGPathMoveToPoint(p, NULL, x, y); else CGPathAddLineToPoint(p, NULL, x, y);
        }
        if ([type isEqualToString:@"polygon"] && n.count >= 4) CGPathCloseSubpath(p);
    } else { CGPathRelease(p); return NULL; }
    #undef L
    return p;
}

- (UIColor *)textColor { return [CGXTheme answerTextColor]; }

- (void)paint:(CGPathRef)path chain:(NSArray *)chain context:(CGContextRef)ctx opacity:(CGFloat)opacity closed:(BOOL)closed {
    if (CGPathIsEmpty(path)) return;
    UIColor *current = [self attr:@"color" in:chain] ? (CGXSVGColor([self attr:@"color" in:chain], [self textColor]) ?: [self textColor]) : [self textColor];
    NSString *fs = [self attr:@"fill" in:chain];
    UIColor *fill = fs ? CGXSVGColor(fs, current) : (closed ? current : nil); // an unset fill is black in SVG; the text colour reads in both themes
    UIColor *stroke = CGXSVGColor([self attr:@"stroke" in:chain], current);
    CGFloat fo = CGXSVGLength([self attr:@"fill-opacity" in:chain], 1), so = CGXSVGLength([self attr:@"stroke-opacity" in:chain], 1);
    if (fill) {
        CGContextAddPath(ctx, path);
        CGContextSetFillColorWithColor(ctx, [fill colorWithAlphaComponent:CGColorGetAlpha(fill.CGColor) * fo * opacity].CGColor);
        if ([[self attr:@"fill-rule" in:chain] isEqualToString:@"evenodd"]) CGContextEOFillPath(ctx); else CGContextFillPath(ctx);
    }
    if (stroke) {
        CGFloat w = CGXSVGLength([self attr:@"stroke-width" in:chain], 1);
        if (w <= 0) return;
        CGContextAddPath(ctx, path);
        CGContextSetStrokeColorWithColor(ctx, [stroke colorWithAlphaComponent:CGColorGetAlpha(stroke.CGColor) * so * opacity].CGColor);
        CGContextSetLineWidth(ctx, w);
        NSString *cap = [self attr:@"stroke-linecap" in:chain], *join = [self attr:@"stroke-linejoin" in:chain];
        CGContextSetLineCap(ctx, [cap isEqualToString:@"round"] ? kCGLineCapRound : [cap isEqualToString:@"square"] ? kCGLineCapSquare : kCGLineCapButt);
        CGContextSetLineJoin(ctx, [join isEqualToString:@"round"] ? kCGLineJoinRound : [join isEqualToString:@"bevel"] ? kCGLineJoinBevel : kCGLineJoinMiter);
        NSArray *dash = CGXSVGNumbers([self attr:@"stroke-dasharray" in:chain]);
        if (dash.count && dash.count <= 16) {
            CGFloat d[32]; NSUInteger n = dash.count % 2 ? dash.count * 2 : dash.count;
            for (NSUInteger i = 0; i < n; i++) d[i] = [[dash objectAtIndex:i % dash.count] floatValue];
            CGContextSetLineDash(ctx, 0, d, n);
        }
        CGContextStrokePath(ctx);
    }
}

- (void)drawText:(NSDictionary *)node chain:(NSArray *)chain context:(CGContextRef)ctx opacity:(CGFloat)opacity {
    NSDictionary *a = [node objectForKey:@"props"];
    NSMutableString *text = [NSMutableString string];
    for (id c in [node objectForKey:@"children"]) {
        if ([c isKindOfClass:[NSString class]]) [text appendString:c];
        else if ([c isKindOfClass:[NSDictionary class]]) for (id cc in [c objectForKey:@"children"]) if ([cc isKindOfClass:[NSString class]]) [text appendString:cc]; // tspan
    }
    NSString *t = [[text stringByReplacingOccurrencesOfString:@"\n" withString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!t.length || t.length > 2000) return;
    CGFloat size = CGXSVGLength([self attr:@"font-size" in:chain], 16);
    if (size <= 0 || size > 400) return;
    NSString *weight = [self attr:@"font-weight" in:chain];
    BOOL bold = [weight isEqualToString:@"bold"] || [weight isEqualToString:@"bolder"] || [weight integerValue] >= 600;
    UIFont *font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    UIColor *current = [self textColor];
    NSString *fs = [self attr:@"fill" in:chain];
    UIColor *fill = fs ? CGXSVGColor(fs, current) : current;
    if (!fill) return;
    CGFloat fo = CGXSVGLength([self attr:@"fill-opacity" in:chain], 1);
    CGFloat x = CGXSVGLength([a objectForKey:@"x"], 0), y = CGXSVGLength([a objectForKey:@"y"], 0);
    x += CGXSVGLength([a objectForKey:@"dx"], 0); y += CGXSVGLength([a objectForKey:@"dy"], 0);
    CGFloat w = [t sizeWithFont:font].width;
    NSString *anchor = [self attr:@"text-anchor" in:chain];
    if ([anchor isEqualToString:@"middle"]) x -= w / 2; else if ([anchor isEqualToString:@"end"]) x -= w;
    NSString *base = [self attr:@"dominant-baseline" in:chain];
    // y is the baseline unless dominant-baseline says otherwise; UIKit draws from the line's top.
    CGFloat top = y - font.ascender;
    if ([base isEqualToString:@"middle"] || [base isEqualToString:@"central"]) top = y - (font.ascender - font.descender) / 2;
    else if ([base isEqualToString:@"hanging"] || [base isEqualToString:@"text-before-edge"]) top = y;
    [[fill colorWithAlphaComponent:CGColorGetAlpha(fill.CGColor) * fo * opacity] set];
    [t drawAtPoint:CGPointMake(x, top) withFont:font];
}
@end
