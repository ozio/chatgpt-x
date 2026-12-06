#import "CGXFileIcon.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXUserMessageView.h"
#include <math.h>

typedef struct { unsigned top, bottom; } CGXFileBand;

static CGXFileBand CGXFileBandForKind(CGXFileKind k) {
    switch (k) {
        case CGXFileKindPDF:     return (CGXFileBand){0xe0503f, 0xb02a1c};
        case CGXFileKindWord:    return (CGXFileBand){0x4b8ade, 0x2259ad};
        case CGXFileKindSheet:   return (CGXFileBand){0x3fae66, 0x1e7d40};
        case CGXFileKindSlides:  return (CGXFileBand){0xec8c36, 0xbd5e12};
        case CGXFileKindText:    return (CGXFileBand){0x8f9b95, 0x5f6b65};
        case CGXFileKindCode:    return (CGXFileBand){0x4e5f84, 0x27344f};
        case CGXFileKindArchive: return (CGXFileBand){0xc09a4e, 0x8a672a};
        case CGXFileKindAudio:   return (CGXFileBand){0x9a62d2, 0x6b35a0};
        case CGXFileKindVideo:   return (CGXFileBand){0x4a5157, 0x1b2024};
        default:                return (CGXFileBand){0x8f9b95, 0x5f6b65};
    }
}

@implementation CGXFileIcon
+ (void)drawFailureBadgeInCanvas:(CGSize)size {
    CGFloat side=MIN(26,MAX(14,round(size.width*.34)));
    [[CGXUserMessageView badgeImage:NO]drawInRect:CGRectMake(size.width-side,size.height-side*27/26,side,side*27/26)];
}


+ (NSString *)badgeForFileName:(NSString *)name {
    NSString *ext = [[name lastPathComponent] pathExtension];
    if (ext.length < 1 || ext.length > 4) return nil;
    if ([ext rangeOfCharacterFromSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]].location != NSNotFound) return nil;
    return [ext uppercaseString];
}

+ (CGXFileKind)kindForFileName:(NSString *)name glyph:(NSString *)glyph {
    if ([glyph isEqualToString:@"photo"] || [glyph isEqualToString:@"image"]) return CGXFileKindImage;
    if ([glyph isEqualToString:@"voice"] || [glyph isEqualToString:@"mic"]) return CGXFileKindAudio;
    NSString *e = [[[name lastPathComponent] pathExtension] lowercaseString];
    if (!e.length) return CGXFileKindDocument;
    static NSDictionary *map = nil;
    if (!map) {
        NSMutableDictionary *m = [NSMutableDictionary dictionary];
        NSArray *groups = [NSArray arrayWithObjects:
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindPDF], @"pdf", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindWord], @"doc", @"docx", @"rtf", @"pages", @"odt", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindSheet], @"xls", @"xlsx", @"csv", @"tsv", @"numbers", @"ods", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindSlides], @"ppt", @"pptx", @"key", @"odp", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindText], @"txt", @"md", @"log", @"text", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindCode], @"json", @"js", @"ts", @"py", @"html", @"htm", @"css", @"xml", @"swift", @"m", @"h", @"c", @"cpp", @"java", @"sh", @"yml", @"yaml", @"sql", @"rb", @"go", @"rs", @"php", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindArchive], @"zip", @"rar", @"7z", @"gz", @"tar", @"tgz", @"bz2", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindAudio], @"m4a", @"mp3", @"wav", @"caf", @"aac", @"ogg", @"flac", @"aiff", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindVideo], @"mp4", @"mov", @"m4v", @"avi", @"webm", @"mkv", nil],
            [NSArray arrayWithObjects:[NSNumber numberWithInt:CGXFileKindImage], @"png", @"jpg", @"jpeg", @"gif", @"heic", @"webp", @"tif", @"tiff", @"bmp", nil], nil];
        for (NSArray *g in groups) for (NSUInteger i = 1; i < g.count; i++) [m setObject:[g objectAtIndex:0] forKey:[g objectAtIndex:i]];
        map = [m copy];
    }
    NSNumber *k = [map objectForKey:e];
    return k ? (CGXFileKind)[k intValue] : CGXFileKindDocument;
}

#pragma mark - Document sheet

+ (void)drawDocumentInCanvas:(CGSize)size kind:(CGXFileKind)kind badge:(NSString *)badge failed:(BOOL)failed {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat aw = size.width - 4, ah = size.height - 4;
    CGFloat sh = floor(MIN(ah, aw / .8)), sw = floor(sh * .8);
    CGFloat x = floor((size.width - sw) / 2), y = floor(1 + (ah - sh) / 2);
    CGFloat f = round(sw * .3), rr = MAX(1, sw * .05);
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, x + sw - f, y);
    CGPathAddLineToPoint(p, NULL, x + sw, y + f);
    CGPathAddArcToPoint(p, NULL, x + sw, y + sh, x, y + sh, rr);
    CGPathAddArcToPoint(p, NULL, x, y + sh, x, y, rr);
    CGPathAddArcToPoint(p, NULL, x, y, x + sw - f, y, rr);
    CGPathCloseSubpath(p);

    // paper with its drop shadow
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, CGXHexA(0, .3).CGColor);
    CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, CGXHex(0xffffff).CGColor); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);

    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, p); CGContextClip(ctx);
    CGXDrawVerticalGradient(ctx, CGRectMake(x, y, sw, sh), [NSArray arrayWithObjects:CGXHex(0xffffff), CGXHex(0xedf1ef), nil], nil);
    BOOL band = kind != CGXFileKindDocument || badge.length;
    CGFloat bandH = round(sh * .25), bandY = round(y + sh - bandH - sh * .11);
    // faint text lines
    if (sw >= 20) {
        CGFloat lh = MAX(1, round(sh * .035)), gap = MAX(lh + 1, round(sh * .085));
        CGFloat ly = y + f + round(gap * .4), stop = band ? bandY - round(gap * .35) : y + sh - gap;
        CGFloat widths[4] = {.68, .58, .68, .44};
        CGContextSetFillColorWithColor(ctx, CGXHex(0xd2d9d5).CGColor);
        for (int i = 0; ly + lh <= stop; i++, ly += gap) CGContextFillRect(ctx, CGRectMake(x + round(sw * .16), ly, round(sw * widths[i % 4]), lh));
    }
    if (band) {
        CGXFileBand c = CGXFileBandForKind(kind);
        CGRect br = CGRectMake(x, bandY, sw, bandH);
        CGXDrawVerticalGradient(ctx, br, [NSArray arrayWithObjects:CGXHex(c.top), CGXHex(c.bottom), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .35).CGColor); CGContextFillRect(ctx, CGRectMake(x, bandY, sw, MAX(.5, bandH * .06)));
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, .18).CGColor); CGContextFillRect(ctx, CGRectMake(x, bandY + bandH - .5, sw, .5));
        if (badge.length) {
            CGFloat pt = MAX(5, floor(bandH * .62));
            UIFont *font = [UIFont boldSystemFontOfSize:pt];
            CGSize ts = [badge sizeWithFont:font];
            while (ts.width > sw * .86 && pt > 5) { pt -= .5; font = [UIFont boldSystemFontOfSize:pt]; ts = [badge sizeWithFont:font]; }
            CGContextSetShadowWithColor(ctx, CGSizeMake(0, -.5), 0, CGXHexA(0, .35).CGColor);
            CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
            [badge drawAtPoint:CGPointMake(x + round((sw - ts.width) / 2), bandY + round((bandH - ts.height) / 2)) withFont:font];
            CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
        } else {
            CGFloat gs = floor(bandH * .78);
            UIImage *g = [CGXGlyph imageNamed:(kind == CGXFileKindAudio ? @"voice" : @"file") size:gs color:[UIColor whiteColor]];
            [g drawInRect:CGRectMake(x + round((sw - gs) / 2), bandY + round((bandH - gs) / 2), gs, gs)];
        }
    }
    CGContextRestoreGState(ctx);

    // folded corner
    CGMutablePathRef fold = CGPathCreateMutable();
    CGPathMoveToPoint(fold, NULL, x + sw - f, y);
    CGPathAddLineToPoint(fold, NULL, x + sw, y + f);
    CGPathAddArcToPoint(fold, NULL, x + sw - f, y + f, x + sw - f, y, MAX(.5, rr * .8));
    CGPathCloseSubpath(fold);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(-.5, 1), 1.5, CGXHexA(0, .22).CGColor);
    CGContextAddPath(ctx, fold); CGContextSetFillColorWithColor(ctx, CGXHex(0xe6ece9).CGColor); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, fold); CGContextClip(ctx);
    CGXDrawVerticalGradient(ctx, CGRectMake(x + sw - f, y, f, f), [NSArray arrayWithObjects:CGXHex(0xfbfcfb), CGXHex(0xd6deda), nil], nil);
    CGContextRestoreGState(ctx);
    CGContextAddPath(ctx, fold); CGContextSetStrokeColorWithColor(ctx, CGXHex(0xb3beb8).CGColor); CGContextSetLineWidth(ctx, .5); CGContextStrokePath(ctx);

    // outline
    CGContextAddPath(ctx, p);
    CGContextSetStrokeColorWithColor(ctx, CGXHex(0xa9b5af).CGColor);
    CGContextSetLineWidth(ctx, .75);
    CGContextStrokePath(ctx);
    CGPathRelease(fold); CGPathRelease(p);
    if(failed)[self drawFailureBadgeInCanvas:size];
}

+ (UIImage *)documentIconForFileName:(NSString *)name kind:(CGXFileKind)kind size:(CGSize)size failed:(BOOL)failed {
    NSString *badge = [self badgeForFileName:name];
    NSString *key = [NSString stringWithFormat:@"file-doc-%d-%@-%gx%g-%d", (int)kind, badge ? badge : @"", size.width, size.height, failed ? 1 : 0];
    return [CGXTheme imageForKey:key size:size capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        (void)ctx; (void)r; [CGXFileIcon drawDocumentInCanvas:size kind:kind badge:badge failed:failed];
    }];
}

#pragma mark - Polaroid

+ (void)drawLandscapeInRect:(CGRect)w context:(CGContextRef)ctx {
    CGXDrawVerticalGradient(ctx, w, [NSArray arrayWithObjects:CGXHex(0x8fc9e3), CGXHex(0xdff0f3), nil], nil);
    CGFloat s = w.size.width;
    CGContextSetFillColorWithColor(ctx, CGXHex(0xf6d35a).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(w.origin.x + s * .62, w.origin.y + s * .16, s * .2, s * .2));
    CGFloat bx = w.origin.x, by = CGRectGetMaxY(w);
    CGMutablePathRef back = CGPathCreateMutable();
    CGPathMoveToPoint(back, NULL, bx, by - s * .38);
    CGPathAddCurveToPoint(back, NULL, bx + s * .25, by - s * .58, bx + s * .5, by - s * .5, bx + s * .7, by - s * .36);
    CGPathAddCurveToPoint(back, NULL, bx + s * .82, by - s * .3, bx + s * .92, by - s * .34, bx + s, by - s * .42);
    CGPathAddLineToPoint(back, NULL, bx + s, by); CGPathAddLineToPoint(back, NULL, bx, by); CGPathCloseSubpath(back);
    CGContextAddPath(ctx, back); CGContextSetFillColorWithColor(ctx, CGXHex(0x7dbf96).CGColor); CGContextFillPath(ctx);
    CGMutablePathRef front = CGPathCreateMutable();
    CGPathMoveToPoint(front, NULL, bx, by - s * .2);
    CGPathAddCurveToPoint(front, NULL, bx + s * .3, by - s * .34, bx + s * .6, by - s * .14, bx + s, by - s * .26);
    CGPathAddLineToPoint(front, NULL, bx + s, by); CGPathAddLineToPoint(front, NULL, bx, by); CGPathCloseSubpath(front);
    CGContextAddPath(ctx, front); CGContextSetFillColorWithColor(ctx, CGXHex(0x2f8a57).CGColor); CGContextFillPath(ctx);
    CGPathRelease(back); CGPathRelease(front);
}

+ (void)drawPolaroidInCanvas:(CGSize)size photo:(UIImage *)photo tilt:(CGFloat)degrees failed:(BOOL)failed {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat t = degrees * (CGFloat)M_PI / 180, c = fabs(cos(t)), s = fabs(sin(t));
    CGFloat aw = size.width - 5, ah = size.height - 5, k = .86;
    CGFloat u = floor(MIN(aw / (k * c + s), ah / (k * s + c)));
    CGFloat cw = round(u * k), ch = u;
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, size.width / 2, (size.height - 1) / 2);
    CGContextRotateCTM(ctx, t);
    CGRect card = CGRectMake(-cw / 2, -ch / 2, cw, ch);
    CGPathRef cp = CGXCreateRoundedRectPath(card, MAX(.5, cw * .02));
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1.5), 2.5, CGXHexA(0, .38).CGColor);
    CGContextAddPath(ctx, cp); CGContextSetFillColorWithColor(ctx, CGXHex(0xfcfcf8).CGColor); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, cp); CGContextClip(ctx);
    CGXDrawVerticalGradient(ctx, card, [NSArray arrayWithObjects:CGXHex(0xfefefb), CGXHex(0xf0f0ea), nil], nil);
    CGContextRestoreGState(ctx);
    CGFloat m = MAX(2, round(cw * .075));
    CGRect win = CGRectMake(card.origin.x + m, card.origin.y + m, cw - 2 * m, cw - 2 * m);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, win);
    if (photo) {
        CGSize ps = photo.size; CGFloat q = MAX(win.size.width / MAX(1, ps.width), win.size.height / MAX(1, ps.height));
        [photo drawInRect:CGRectMake(CGRectGetMidX(win) - ps.width * q / 2, CGRectGetMidY(win) - ps.height * q / 2, ps.width * q, ps.height * q)];
    } else [self drawLandscapeInRect:win context:ctx];
    CGContextRestoreGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, CGXHexA(0, .16).CGColor); CGContextSetLineWidth(ctx, .5);
    CGContextStrokeRect(ctx, CGRectInset(win, .25, .25));
    CGContextAddPath(ctx, cp);
    CGContextSetStrokeColorWithColor(ctx, CGXHexA(0x55615b, .35).CGColor);
    CGContextSetLineWidth(ctx, .5);
    CGContextStrokePath(ctx);
    CGPathRelease(cp);
    CGContextRestoreGState(ctx);
    if(failed)[self drawFailureBadgeInCanvas:size];
}

+ (UIImage *)polaroidWithPhoto:(UIImage *)photo size:(CGSize)size tilt:(CGFloat)degrees failed:(BOOL)failed {
    if (!photo) {
        NSString *key = [NSString stringWithFormat:@"file-polaroid-%gx%g-%g-%d", size.width, size.height, degrees, failed ? 1 : 0];
        return [CGXTheme imageForKey:key size:size capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
            (void)ctx; (void)r; [CGXFileIcon drawPolaroidInCanvas:size photo:nil tilt:degrees failed:failed];
        }];
    }
    // A print of a photo is cached per picture (its CGImage, which the entry keeps alive, so the
    // address cannot be reused while cached), size, tilt and failed state: chat cells ask for the
    // same print at every configure.
    static NSCache *prints;
    if (!prints) { prints = [[NSCache alloc] init]; prints.countLimit = 48; }
    NSString *key = [NSString stringWithFormat:@"%p-%g-%d-%gx%g-%g-%d", (void *)photo.CGImage, photo.scale, (int)photo.imageOrientation, size.width, size.height, degrees, failed ? 1 : 0];
    NSArray *hit = photo.CGImage ? [prints objectForKey:key] : nil;
    if (hit && [[hit objectAtIndex:0] CGImage] == photo.CGImage) return [hit objectAtIndex:1];
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    [self drawPolaroidInCanvas:size photo:photo tilt:degrees failed:failed];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (img && photo.CGImage) [prints setObject:[NSArray arrayWithObjects:photo, img, nil] forKey:key];
    return img;
}

+ (UIImage *)iconForFileName:(NSString *)name glyph:(NSString *)glyph photo:(UIImage *)photo size:(CGSize)size failed:(BOOL)failed {
    CGXFileKind kind = [self kindForFileName:name glyph:glyph];
    if (photo || kind == CGXFileKindImage) return [self polaroidWithPhoto:photo size:size tilt:0 failed:failed];
    return [self documentIconForFileName:name kind:kind size:size failed:failed];
}
@end
