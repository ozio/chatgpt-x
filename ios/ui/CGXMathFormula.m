#import "CGXMathFormula.h"
#import "CGXMarkdownDocument.h"
#import "compat.h"
#import "MTMathListBuilder.h"
#import "MTFontManager.h"
#import "MTMathListDisplay.h"
#import "MTTypesetter.h"

// iosMath (ARC, its own archive) returns autoreleased objects by Cocoa naming rules; this
// file is MRC and retains what it keeps. An exception inside iosMath is a rejected formula.

static const NSUInteger CGXMathLongest = 2000;

BOOL CGXMathParses(NSString *tex) {
    if (![tex isKindOfClass:NSString.class] || !tex.length || tex.length > CGXMathLongest) return NO;
    NSString *typeset = CGXMathTeXForTypesetting(tex, NULL);
    if (!typeset.length) return NO;
    @try { NSError *error = nil; MTMathList *list = [MTMathListBuilder buildFromString:typeset error:&error]; return list && !error; }
    @catch (NSException *e) { return NO; }
}

@interface CGXMathFormula () { MTMathListDisplay *_display; BOOL _boxed; }
@end

@implementation CGXMathFormula
- (void)dealloc { [_display release]; [super dealloc]; }

+ (CGXMathFormula *)formulaWithTeX:(NSString *)tex fontSize:(CGFloat)size display:(BOOL)display {
    if (![tex isKindOfClass:NSString.class] || !tex.length || tex.length > CGXMathLongest || size < 4) return nil;
    static NSCache *cache = nil; static int font = -1;
    if (font < 0) { // iosMath reads the font from mathFonts.bundle in the app bundle
        NSString *bundle = [[NSBundle mainBundle] pathForResource:@"mathFonts" ofType:@"bundle"];
        font = bundle && [[NSFileManager defaultManager] fileExistsAtPath:[bundle stringByAppendingPathComponent:@"latinmodern-math.otf"]]
            && [[NSFileManager defaultManager] fileExistsAtPath:[bundle stringByAppendingPathComponent:@"latinmodern-math.plist"]];
        cache = [[NSCache alloc] init]; cache.countLimit = 256;
    }
    if (!font) return nil;
    NSString *key = [NSString stringWithFormat:@"%.2f|%d|%@", size, display, tex];
    id hit = [cache objectForKey:key];
    if (hit) return hit == [NSNull null] ? nil : hit;
    CGXMathFormula *f = nil;
    @try {
        NSError *error = nil; BOOL boxed = NO;
        NSString *typeset = CGXMathTeXForTypesetting(tex, &boxed);
        MTMathList *list = typeset.length ? [MTMathListBuilder buildFromString:typeset error:&error] : nil;
        if (list && !error) {
            MTFont *mf = [[MTFontManager fontManager] latinModernFontWithSize:size];
            MTMathListDisplay *d = mf ? [MTTypesetter createLineForMathList:list font:mf style:display ? kMTLineStyleDisplay : kMTLineStyleText] : nil;
            if (d && d.width > 0 && d.width < 8000 && d.ascent + d.descent > 0 && d.ascent + d.descent < 800) { // bounded: anything bigger reads as text
                f = [[[CGXMathFormula alloc] init] autorelease]; f->_display = [d retain]; f->_boxed = boxed; }
        }
    } @catch (NSException *e) { f = nil; }
    [cache setObject:f ?: (id)[NSNull null] forKey:key];
    return f;
}
// A boxed formula (\boxed{…} around all of it) gets a frame with 4 pt of room inside.
- (CGFloat)width { return _display.width + (_boxed ? 10 : 0); }
- (CGFloat)ascent { return _display.ascent + (_boxed ? 5 : 0); }
- (CGFloat)descent { return _display.descent + (_boxed ? 5 : 0); }
- (void)drawAtBaseline:(CGPoint)origin scale:(CGFloat)scale color:(UIColor *)color {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx || !_display) return;
    CGContextSaveGState(ctx);
    // iosMath draws in Core Text's space: y up, the baseline at the display's position.
    CGContextTranslateCTM(ctx, origin.x, origin.y);
    CGContextScaleCTM(ctx, scale, -scale);
    if (_boxed) {
        [(color ?: [UIColor blackColor]) setStroke];
        CGContextSetLineWidth(ctx, 1 / scale / [UIScreen mainScreen].scale * 2);
        CGContextStrokeRect(ctx, CGRectMake(.5f, -_display.descent - 4.5f, _display.width + 9, _display.ascent + _display.descent + 9));
        CGContextTranslateCTM(ctx, 5, 0);
    }
    CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
    _display.textColor = color ?: [UIColor blackColor];
    _display.position = CGPointZero;
    @try { [_display draw:ctx]; } @catch (NSException *e) {}
    CGContextRestoreGState(ctx);
}
@end
