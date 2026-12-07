#import "CGXImagePartView.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

#pragma mark - Rounded art

// Nothing in the part is clipped by a rounded layer: cornerRadius + clipsToBounds rendered the whole
// art offscreen on every frame while the chat scrolled. Everything drawn over the picture carries
// its own 7-pt corners instead: the art is a bitmap rounded once at its exact size (made off the
// main thread from a big picture, which then never reaches the GPU at full size), the wash and the
// bottom shade are stretchable rounded images, the shutter clips its own drawing.
#define CGX_ART_RADIUS 7
static NSString *const CGXImagePartArtDidRenderNotification = @"CGXImagePartArtDidRender";

static dispatch_queue_t CGXImagePartQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("io.ozio.chatgptx.image-part", DISPATCH_QUEUE_SERIAL); });
    return queue;
}
static BOOL CGXDrawsOnMainThread(UIImage *image) { // a small or already decoded picture: no worker round trip
    CGImageRef cg = image.CGImage;
    return !cg || CGImageGetWidth(cg) * CGImageGetHeight(cg) <= 1024 * 1024;
}

// The picture as the aspect-fill image view showed it, rounded, at `size` points; with `fit` the
// whole picture, centred on white (a chart's own paper). Thread-safe UIKit drawing (iOS 4+): runs
// on the worker for a big picture.
static UIImage *CGXRenderArt(UIImage *source, CGSize size, CGFloat scale, BOOL fit) {
    CGSize is = source.size;
    if (is.width < 1 || is.height < 1 || size.width < 1 || size.height < 1) return nil;
    UIGraphicsBeginImageContextWithOptions(size, NO, scale);
    CGPathRef p = CGXCreateRoundedRectPath(CGRectMake(0, 0, size.width, size.height), CGX_ART_RADIUS);
    CGContextAddPath(UIGraphicsGetCurrentContext(), p); CGContextClip(UIGraphicsGetCurrentContext()); CGPathRelease(p);
    if (fit) { [[UIColor whiteColor] setFill]; UIRectFill(CGRectMake(0, 0, size.width, size.height)); }
    CGFloat q = fit ? MIN(size.width / is.width, size.height / is.height) : MAX(size.width / is.width, size.height / is.height);
    [source drawInRect:CGRectMake((size.width - is.width * q) / 2, (size.height - is.height * q) / 2, is.width * q, is.height * q)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

// Rendered art per picture (its CGImage, kept alive by the entry) and size: a part is created anew
// at every render of its row, and the same picture comes back at the same size.
static NSCache *CGXArtCache(void) {
    static NSCache *cache;
    if (!cache) { cache = [[NSCache alloc] init]; cache.countLimit = 16; cache.totalCostLimit = 16 * 1024 * 1024; }
    return cache;
}
static void CGXArtStore(NSString *key, UIImage *source, UIImage *art, CGFloat scale) {
    [CGXArtCache() setObject:[NSArray arrayWithObjects:source, art ? (id)art : [NSNull null], nil] forKey:key cost:(NSUInteger)(art.size.width * art.size.height * scale * scale * 4)];
}
// The art for `source` at `size`, or nil while a big picture renders on the worker
// (CGXImagePartArtDidRenderNotification follows) or when it cannot be drawn.
static UIImage *CGXArtForImage(UIImage *source, CGSize size, BOOL fit) {
    NSString *key = [NSString stringWithFormat:@"%p-%g-%d-%gx%g%@", (void *)source.CGImage, source.scale, (int)source.imageOrientation, size.width, size.height, fit ? @"-fit" : @""];
    NSArray *hit = source.CGImage ? [CGXArtCache() objectForKey:key] : nil;
    if (hit && [[hit objectAtIndex:0] CGImage] == source.CGImage) { id art = [hit objectAtIndex:1]; return [art isKindOfClass:UIImage.class] ? art : nil; }
    CGFloat scale = [UIScreen mainScreen].scale;
    if (CGXDrawsOnMainThread(source)) { UIImage *art = CGXRenderArt(source, size, scale, fit); if (source.CGImage) CGXArtStore(key, source, art, scale); return art; }
    static NSMutableSet *rendering;
    if (!rendering) rendering = [[NSMutableSet alloc] init];
    if ([rendering containsObject:key]) return nil;
    [rendering addObject:key];
    dispatch_async(CGXImagePartQueue(), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        UIImage *art = [CGXRenderArt(source, size, scale, fit) retain];
        dispatch_async(dispatch_get_main_queue(), ^{
            [rendering removeObject:key];
            CGXArtStore(key, source, art, scale);
            [art release];
            [[NSNotificationCenter defaultCenter] postNotificationName:CGXImagePartArtDidRenderNotification object:nil];
        });
        [pool drain];
    });
    return nil;
}

// Stretchable images with the art's rounded corners: a flat wash and the bottom shade.
static UIImage *CGXWashImage(UIColor *color) {
    CGFloat c[4] = {0, 0, 0, 0};
    const CGFloat *cc = CGColorGetComponents(color.CGColor); size_t n = CGColorGetNumberOfComponents(color.CGColor);
    for (size_t i = 0; i < n && i < 4; i++) c[i] = cc[i];
    NSString *key = [NSString stringWithFormat:@"image-part-wash-%d-%g-%g-%g-%g", (int)n, c[0], c[1], c[2], c[3]];
    return [CGXTheme imageForKey:key size:CGSizeMake(17, 17) capInsets:UIEdgeInsetsMake(8, 8, 8, 8) drawing:^(CGContextRef ctx, CGRect r) {
        CGPathRef p = CGXCreateRoundedRectPath(r, CGX_ART_RADIUS);
        CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, color.CGColor); CGContextFillPath(ctx);
        CGPathRelease(p);
    }];
}
static UIImage *CGXShadeImage(void) {
    return [CGXTheme imageForKey:@"image-part-shade" size:CGSizeMake(17, 37) capInsets:UIEdgeInsetsMake(0, 8, 0, 8) drawing:^(CGContextRef ctx, CGRect r) {
        CGPathRef p = CGXCreateRoundedRectPath(CGRectMake(0, -10, r.size.width, r.size.height + 10), CGX_ART_RADIUS); // bottom corners only
        CGContextAddPath(ctx, p); CGContextClip(ctx); CGPathRelease(p);
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHexA(0, 0), CGXHexA(0, .55), nil], nil);
    }];
}

#pragma mark - Instant photo (making)

// While an image is being made it develops like an instant photo: a white print with
// a handwritten caption, its picture dark and blurred at first, lighter and sharper as
// the progress grows. The blur is the picture drawn 12 pt wide and stretched back.
@interface CGXInstantPhoto : UIView { UIView *_window, *_emulsion; UIImageView *_blur, *_sharp; UILabel *_caption; CGFloat _progress; UIImage *_picture; BOOL _active, _built; }
- (void)setPicture:(UIImage *)image;
- (void)setActive:(BOOL)active; // shown: the develop images are made only then
- (void)setProgress:(CGFloat)p animated:(BOOL)animated;
- (void)setCaption:(NSString *)text;
- (void)applyAppearance;
@end
@implementation CGXInstantPhoto
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = .3; self.layer.shadowRadius = 3; self.layer.shadowOffset = CGSizeMake(0, 2);
        _window = [[UIView alloc] initWithFrame:CGRectZero];
        _window.clipsToBounds = YES;
        _window.backgroundColor = CGXHex(0x161b18);
        [self addSubview:_window];
        _blur = [[UIImageView alloc] initWithFrame:CGRectZero]; _blur.contentMode = UIViewContentModeScaleAspectFill;
        _sharp = [[UIImageView alloc] initWithFrame:CGRectZero]; _sharp.contentMode = UIViewContentModeScaleAspectFill; _sharp.alpha = 0;
        _emulsion = [[UIView alloc] initWithFrame:CGRectZero]; _emulsion.backgroundColor = CGXHex(0x161b18); _emulsion.alpha = .94;
        [_window addSubview:_blur]; [_window addSubview:_sharp]; [_window addSubview:_emulsion];
        _caption = [[UILabel alloc] initWithFrame:CGRectZero];
        _caption.backgroundColor = [UIColor clearColor];
        UIFont *pen = [UIFont fontWithName:@"MarkerFelt-Thin" size:16];
        _caption.font = pen ? pen : [UIFont italicSystemFontOfSize:14];
        _caption.textColor = CGXHex(0x2b3f8c); // blue ballpoint
        _caption.textAlignment = NSTextAlignmentCenter;
        _caption.adjustsFontSizeToFitWidth = YES; _caption.minimumScaleFactor = .7;
        [self addSubview:_caption];
        [self applyAppearance];
    }
    return self;
}
- (void)dealloc { [_window release]; [_emulsion release]; [_blur release]; [_sharp release]; [_caption release]; [_picture release]; [super dealloc]; }
- (void)applyAppearance { self.backgroundColor = [CGXTheme isDark] ? CGXHex(0xc9cbc5) : CGXHex(0xf7f6f1); }
- (void)setCaption:(NSString *)text { _caption.text = text; }
// The blur: the picture drawn 12 pt wide (stretched back by the image view).
static UIImage *CGXPhotoBlur(UIImage *image) {
    CGSize s = image.size;
    if (s.width < 1 || s.height < 1) return nil;
    CGSize small = CGSizeMake(12, MAX(1, round(12 * s.height / s.width)));
    UIGraphicsBeginImageContextWithOptions(small, YES, 1);
    [image drawInRect:CGRectMake(0, 0, small.width, small.height)];
    UIImage *blur = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return blur;
}
// The sharp picture at most `side` points (about twice the window) on its longer side: a full-size
// picture is not kept as a texture to be scaled on every frame.
static UIImage *CGXPhotoSharp(UIImage *image, CGFloat side, CGFloat scale) {
    CGSize s = image.size;
    if (s.width < 1 || s.height < 1 || MAX(s.width, s.height) * image.scale <= side * scale) return image;
    CGFloat q = side / MAX(s.width, s.height);
    CGSize t = CGSizeMake(MAX(1, round(s.width * q)), MAX(1, round(s.height * q)));
    UIGraphicsBeginImageContextWithOptions(t, NO, scale);
    [image drawInRect:CGRectMake(0, 0, t.width, t.height)];
    UIImage *sharp = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return sharp;
}
- (void)setPicture:(UIImage *)image {
    if (image == _picture) return;
    [_picture release]; _picture = [image retain]; _built = NO;
    _sharp.image = nil; _blur.image = nil;
    if (_active) [self build];
}
- (void)setActive:(BOOL)active { _active = active; if (active && !_built) [self build]; }
- (void)build {
    _built = YES;
    UIImage *src = _picture;
    if (!src) return;
    CGFloat scale = [UIScreen mainScreen].scale, side = 2 * MAX(160, MAX(_window.bounds.size.width, _window.bounds.size.height));
    if (CGXDrawsOnMainThread(src)) { _sharp.image = CGXPhotoSharp(src, side, scale); _blur.image = CGXPhotoBlur(src); return; }
    dispatch_async(CGXImagePartQueue(), ^{ // keeps self and src until it is back on the main thread
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        UIImage *sharp = [CGXPhotoSharp(src, side, scale) retain], *blur = [CGXPhotoBlur(src) retain];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (_picture == src) { _sharp.image = sharp; _blur.image = blur; }
            [sharp release]; [blur release];
        });
        [pool drain];
    });
}
- (void)setProgress:(CGFloat)p animated:(BOOL)animated {
    _progress = p < 0 ? 0 : (p > 1 ? 1 : p);
    void (^develop)(void) = ^{ _emulsion.alpha = .94 * (1 - _progress); _sharp.alpha = _progress * _progress; };
    if (animated) [UIView animateWithDuration:.6 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:develop completion:nil];
    else develop();
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, m = 9;
    _window.frame = CGRectMake(m, m, w - m * 2, w - m * 2);
    _blur.frame = _sharp.frame = _emulsion.frame = _window.bounds;
    CGFloat strip = self.bounds.size.height - CGRectGetMaxY(_window.frame);
    _caption.frame = CGRectMake(m, CGRectGetMaxY(_window.frame) + floor((strip - 22) / 2), w - m * 2, 22);
    self.layer.shadowPath = [UIBezierPath bezierPathWithRect:self.bounds].CGPath;
}
@end

#pragma mark - Shutter (image ready)

// The iOS Camera shutter: six graphite blades close from the edges to the centre and
// open again, their opening a turning hexagon. Drawn per frame (QuartzCore is not
// linked, so no layer animations); aperture 1 leaves the view fully open. The blades keep
// the art's rounded corners themselves (no clipping layer); their gradient is made once.
static CGGradientRef CGXIrisGradient(void) {
    static CGGradientRef gradient;
    if (!gradient) {
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *colors = [NSArray arrayWithObjects:(id)CGXHex(0x4a4e52).CGColor, (id)CGXHex(0x2a2d30).CGColor, (id)CGXHex(0x1b1d1f).CGColor, nil];
        gradient = CGGradientCreateWithColors(space, (CFArrayRef)colors, NULL);
        CGColorSpaceRelease(space);
    }
    return gradient;
}
@interface CGXIrisView : UIView { CGFloat _aperture, _from, _to; NSTimeInterval _start, _duration; NSTimer *_timer; void (^_done)(void); }
- (void)runFrom:(CGFloat)from to:(CGFloat)to duration:(NSTimeInterval)d completion:(void (^)(void))done;
@end
@implementation CGXIrisView
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) { self.opaque = NO; self.backgroundColor = [UIColor clearColor]; self.userInteractionEnabled = NO; self.contentMode = UIViewContentModeRedraw; _aperture = 1; }
    return self;
}
- (void)dealloc { [_timer invalidate]; [_done release]; [super dealloc]; }
- (void)runFrom:(CGFloat)from to:(CGFloat)to duration:(NSTimeInterval)d completion:(void (^)(void))done {
    [_timer invalidate];
    [_done release]; _done = [done copy];
    _from = from; _to = to; _duration = d; _start = [NSDate timeIntervalSinceReferenceDate];
    _aperture = from; [self setNeedsDisplay];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}
- (void)tick {
    CGFloat t = (CGFloat)(([NSDate timeIntervalSinceReferenceDate] - _start) / _duration);
    if (t >= 1) t = 1;
    // Closing speeds up into the centre; opening springs out and slows at the edge.
    CGFloat e = _to < _from ? t * t : 1 - (1 - t) * (1 - t);
    _aperture = _from + (_to - _from) * e;
    [self setNeedsDisplay];
    if (t < 1) return;
    [_timer invalidate]; _timer = nil;
    void (^done)(void) = [_done autorelease]; _done = nil;
    if (done) done();
}
- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGRect b = self.bounds;
    CGPoint c = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    CGFloat R = hypot(b.size.width, b.size.height) / 2 + 2, r = _aperture * R * 1.16; // 1.16: the hexagon's flats clear the corners
    if (_aperture >= 1) return;
    CGFloat turn = (1 - _aperture) * M_PI / 4;
    CGPoint v[6];
    for (int i = 0; i < 6; i++) v[i] = CGPointMake(c.x + r * cos(turn + i * M_PI / 3), c.y + r * sin(turn + i * M_PI / 3));
    CGMutablePathRef hole = CGPathCreateMutable();
    CGPathAddLines(hole, NULL, v, 6); CGPathCloseSubpath(hole);
    CGContextSaveGState(ctx);
    CGPathRef corners = CGXCreateRoundedRectPath(b, CGX_ART_RADIUS);
    CGContextAddPath(ctx, corners); CGContextClip(ctx); CGPathRelease(corners);
    CGContextAddRect(ctx, b); CGContextAddPath(ctx, hole); CGContextEOClip(ctx);
    CGContextDrawLinearGradient(ctx, CGXIrisGradient(), CGPointMake(0, CGRectGetMinY(b)), CGPointMake(0, CGRectGetMaxY(b)), 0);
    // Blade seams: each side of the opening runs on past its corner to the edge.
    CGContextSetLineWidth(ctx, 1);
    for (int i = 0; i < 6; i++) {
        CGPoint a = v[i], n = v[(i + 1) % 6];
        CGFloat dx = n.x - a.x, dy = n.y - a.y, len = hypot(dx, dy);
        if (len < .01) { dx = cos(turn + i * M_PI / 3 + M_PI / 2); dy = sin(turn + i * M_PI / 3 + M_PI / 2); len = 1; }
        CGPoint far = CGPointMake(n.x + dx / len * 2 * R, n.y + dy / len * 2 * R);
        CGContextSetStrokeColorWithColor(ctx, CGXHexA(0, .55).CGColor);
        CGContextMoveToPoint(ctx, n.x, n.y + 1); CGContextAddLineToPoint(ctx, far.x, far.y + 1); CGContextStrokePath(ctx);
        CGContextSetStrokeColorWithColor(ctx, CGXHexA(0xffffff, .16).CGColor);
        CGContextMoveToPoint(ctx, n.x, n.y); CGContextAddLineToPoint(ctx, far.x, far.y); CGContextStrokePath(ctx);
    }
    CGContextRestoreGState(ctx);
    CGPathRelease(hole);
}
@end

// Preview states use their own role labels (CGXPartView recolours them for dark), wrapped through
// CGXLabelSetText, sized from the body text step; the making label keeps its original look.
// Everything drawn over the picture (art, preview/making wash, bottom shade, tap target) lives in
// _clip: 1 pt inside the part's stroke with the concentric 7 pt radius, so all four corners are
// rounded and nothing covers the border (art used to sit on the stroke; wash and shade were square).
// _clip no longer clips: each layer in it brings its own rounded corners (see Rounded art).
@interface CGXImagePartView () { UIView *_clip; UIImageView *_art, *_wash, *_shade; UIView *_making; UILabel *_makingLabel, *_previewTitle, *_previewDetail, *_captionLabel; NSString *_caption; CGXProgressView *_bar; UIImage *_image, *_artSource; CGXInstantPhoto *_photo; CGXIrisView *_iris; }
@end

@implementation CGXImagePartView
@synthesize making = _making_, progress = _progress, progressUnknown = _progressUnknown, actionsEnabled = _actionsEnabled, viewerAvailable = _viewerAvailable, previewState = _previewState, fitsImage = _fitsImage, saveButton = _save, sendButton = _send, artButton = _artButton;

+ (UIImage *)placeholderArt {
    return [CGXTheme imageForKey:@"image-part-placeholder" size:CGSizeMake(16, 230) capInsets:UIEdgeInsetsMake(0, 4, 0, 4) drawing:^(CGContextRef ctx, CGRect r) {
        CGXDrawVerticalGradient(ctx, r, [NSArray arrayWithObjects:CGXHex(0xdfe9e3), CGXHex(0x9cbfae), CGXHex(0x3f6b55), CGXHex(0x24453a), nil],
                               [NSArray arrayWithObjects:[NSNumber numberWithFloat:0], [NSNumber numberWithFloat:.5], [NSNumber numberWithFloat:.51], [NSNumber numberWithFloat:1], nil]);
    }];
}
// The placeholder as the aspect-fill art view showed it (the whole 16 × 230 bitmap scaled
// uniformly, not by its caps), rounded at `size`: one rendering per size.
+ (UIImage *)placeholderArtForSize:(CGSize)size {
    static NSMutableDictionary *cache;
    if (!cache) cache = [[NSMutableDictionary alloc] init];
    NSString *key = [NSString stringWithFormat:@"%gx%g", size.width, size.height];
    UIImage *art = [cache objectForKey:key];
    if (art) return art;
    UIImage *ph = [CGXImagePartView placeholderArt];
    art = CGXRenderArt([UIImage imageWithCGImage:ph.CGImage scale:ph.scale orientation:UIImageOrientationUp], size, [UIScreen mainScreen].scale, NO);
    if (art) { if (cache.count > 8) [cache removeAllObjects]; [cache setObject:art forKey:key]; }
    return art;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _clip = [[UIView alloc] initWithFrame:CGRectZero];
        _clip.backgroundColor = [UIColor clearColor];
        [self addSubview:_clip];
        _art = [[UIImageView alloc] initWithFrame:CGRectZero]; // rounded art of its exact size (-updateArt)
        [_clip addSubview:_art];
        _artButton = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _artButton.accessibilityLabel = CGXKitL(@"Image");
        [_clip addSubview:_artButton];
        _shade = [[UIImageView alloc] initWithImage:CGXShadeImage()];
        _shade.userInteractionEnabled = NO;
        [_clip addSubview:_shade];
        _save = [[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Save")] retain];
        _send = [[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Send")] retain];
        [self addSubview:_save]; [self addSubview:_send];
        _making = [[UIView alloc] initWithFrame:CGRectZero];
        _making.backgroundColor = [UIColor clearColor];
        _wash = [[UIImageView alloc] initWithFrame:CGRectZero]; // the wash, with the art's corners
        _wash.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [_making addSubview:_wash];
        _makingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _makingLabel.backgroundColor = [UIColor clearColor];
        _makingLabel.font = [UIFont boldSystemFontOfSize:13];
        _makingLabel.textColor = CGXHex(0x2c3d35);
        _makingLabel.shadowColor = [UIColor whiteColor]; _makingLabel.shadowOffset = CGSizeMake(0, 1);
        _makingLabel.textAlignment = NSTextAlignmentCenter;
        _makingLabel.text = CGXKitL(@"Creating image…");
        [_making addSubview:_makingLabel];
        _previewTitle = [[self labelWithRole:CGXPartTextTitle font:nil] retain];
        _previewDetail = [[self labelWithRole:CGXPartTextSecondary font:nil] retain];
        _captionLabel = [[self labelWithRole:CGXPartTextSecondary font:nil] retain];
        _captionLabel.numberOfLines = 3; _captionLabel.hidden = YES; _captionLabel.isAccessibilityElement = NO; // read with the art
        [self addSubview:_captionLabel];
        for (UILabel *l in [NSArray arrayWithObjects:_previewTitle, _previewDetail, nil]) {
            l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping; l.textAlignment = NSTextAlignmentCenter; l.shadowOffset = CGSizeMake(0, 1);
            [_making addSubview:l]; // still a role label: -applyAppearance recolours it
        }
        _bar = [[CGXProgressView alloc] initWithFrame:CGRectMake(0, 0, 160, 9)];
        [_making addSubview:_bar];
        _making.userInteractionEnabled = NO; // taps reach artButton below; Save/Send stay above it
        [_clip insertSubview:_making belowSubview:_shade];
        _photo = [[CGXInstantPhoto alloc] initWithFrame:CGRectZero];
        [_photo setCaption:CGXKitL(@"Creating image…")];
        [_photo setPicture:[CGXImagePartView placeholderArt]];
        [_clip insertSubview:_photo belowSubview:_shade];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(textSizeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateArt) name:CGXImagePartArtDidRenderNotification object:nil];
        [self applyPreviewLook];
        [self refresh];
    }
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self name:CGXThemeTextSizeDidChangeNotification object:nil]; [[NSNotificationCenter defaultCenter] removeObserver:self name:CGXImagePartArtDidRenderNotification object:nil]; [_wash release]; [_artSource release]; [_previewTitle release]; [_previewDetail release]; [_captionLabel release]; [_caption release]; [_clip release]; [_art release]; [_artButton release]; [_shade release]; [_save release]; [_send release]; [_making release]; [_makingLabel release]; [_bar release]; [_image release]; [_photo release]; [_iris release]; [super dealloc]; }

- (UIImage *)image { return _image; }
- (void)setImage:(UIImage *)img { if (img == _image) return; [_image release]; _image = [img retain]; [_photo setPicture:img ? img : [CGXImagePartView placeholderArt]]; [self updateArt]; if (_fitsImage) [self setNeedsLayout]; }
- (void)setFitsImage:(BOOL)f { if (f == _fitsImage) return; _fitsImage = f; [self setNeedsLayout]; [self updateArt]; }
- (NSString *)caption { return _caption; }
- (void)setCaption:(NSString *)c { if (c == _caption || [c isEqualToString:_caption]) return; [_caption release]; _caption = [c length] ? [c copy] : nil; CGXLabelSetText(_captionLabel, _caption ?: @""); _captionLabel.hidden = !_caption; [self refresh]; }
// Art height: 228 pt, or with fitsImage the shown picture's own shape (clamped).
- (CGFloat)artHeightForWidth:(CGFloat)w {
    BOOL gone = _previewState == CGXImagePreviewDeleted || _previewState == CGXImagePreviewBlocked || _previewState == CGXImagePreviewLoading;
    CGSize is = _image.size;
    if (!_fitsImage || _making_ || gone || is.width < 1 || is.height < 1) return 228;
    return MAX(96, MIN(420, round((w - 2) * is.height / is.width)));
}
// While a preview downloads the art stays neutral, so a picture set just before Shown
// first appears when the shutter opens (its rounded art is made meanwhile). A big picture is
// rendered on the worker: until then the placeholder, or the same picture at the old size, stays.
- (void)updateArt {
    CGSize size = _clip.bounds.size;
    if (size.width < 1 || size.height < 1) return; // laid out later
    UIImage *art = _image ? CGXArtForImage(_image, size, _fitsImage) : nil;
    BOOL gone = !_making_ && (_previewState == CGXImagePreviewDeleted || _previewState == CGXImagePreviewBlocked); // never a picture kept from before
    BOOL picture = _image && !gone && (_making_ || _previewState != CGXImagePreviewLoading);
    if (picture && !art && _artSource == _image) return;
    if (!picture || !art) art = [CGXImagePartView placeholderArtForSize:size];
    if (_art.image != art) _art.image = art;
    UIImage *source = picture && art ? _image : nil;
    if (source != _artSource) { [_artSource release]; _artSource = [source retain]; }
}
- (BOOL)making { return _making_; }
- (void)setMaking:(BOOL)m {
    if (m == _making_) return;
    if (!m && self.window && !_iris.superview) { [self shutter:^{ _making_ = NO; [self refresh]; [self setNeedsLayout]; [self layoutIfNeeded]; }]; return; }
    _making_ = m;
    if (m) [_photo setProgress:_progress animated:NO];
    [self refresh];
}
// Progress moves the bar and the print only: no full refresh and relayout per step.
- (void)setProgress:(CGFloat)p {
    _progress = p; [_bar setProgress:p animated:YES]; [_photo setProgress:p animated:YES];
    if (_making_) self.accessibilityValue = [self makingValue];
}
- (NSString *)makingValue { return _progressUnknown ? nil : [NSString stringWithFormat:@"%d %%", (int)round(MAX(0, MIN(1, _progress)) * 100)]; }
- (void)setProgressUnknown:(BOOL)u { if (u == _progressUnknown) return; _progressUnknown = u; [self refresh]; }
- (void)setViewerAvailable:(BOOL)v { if (_viewerAvailable == v) return; _viewerAvailable = v; [self refresh]; }
- (void)setActionsEnabled:(BOOL)v { _actionsEnabled = v; [self refresh]; }
- (void)setPreviewState:(CGXImagePreviewState)s {
    if (s == _previewState) return;
    if (s == CGXImagePreviewShown && _previewState == CGXImagePreviewLoading && !_making_ && self.window) { [self shutter:^{ _previewState = s; [self refresh]; [self setNeedsLayout]; [self layoutIfNeeded]; }]; return; }
    _previewState = s; [self refresh];
}

// The image is ready: the shutter closes over what was shown, `change` swaps in the
// picture behind it, and the shutter opens on it (0.2 s closing, 0.35 s opening).
- (void)shutter:(void (^)(void))change {
    if (!_iris) _iris = [[CGXIrisView alloc] initWithFrame:CGRectZero];
    _iris.frame = _clip.bounds;
    [_clip addSubview:_iris];
    change = [[change copy] autorelease];
    [_iris runFrom:1 to:0 duration:.2 completion:^{
        change();
        [_clip bringSubviewToFront:_iris];
        [_iris runFrom:0 to:1 duration:.35 completion:^{ [_iris removeFromSuperview]; }];
    }];
}

// Body text step: title one point under the body, detail three (XS 13/11 … XL 21/19).
- (void)applyPreviewLook {
    CGFloat pt = [CGXTheme bodyFont].pointSize;
    _previewTitle.font = [UIFont boldSystemFontOfSize:pt - 1]; _previewDetail.font = _captionLabel.font = [UIFont systemFontOfSize:pt - 3];
    _previewTitle.shadowColor = _previewDetail.shadowColor = [CGXTheme engravedShadowColor];
}
- (void)applyAppearance { [super applyAppearance]; [self applyPreviewLook]; [_photo applyAppearance]; [self refresh]; }
- (void)textSizeChanged { [self applyPreviewLook]; [self refresh]; }

- (void)refresh {
    CGXImagePreviewState s = _making_ ? CGXImagePreviewNone : _previewState;
    NSString *title = nil, *detail = nil, *hint = nil;
    switch (s) {
        case CGXImagePreviewOffer: title = CGXKitL(@"Tap to show"); hint = CGXKitL(@"Downloads and shows the image"); break;
        case CGXImagePreviewLoading: title = CGXKitL(@"Downloading image…"); break;
        case CGXImagePreviewFailed: title = CGXKitL(@"Could not show the image"); detail = CGXKitL(@"Tap to retry"); hint = CGXKitL(@"Downloads the image again"); break;
        case CGXImagePreviewUnknown: title = CGXKitL(@"Download result unknown"); detail = CGXKitL(@"The download is not repeated"); break;
        case CGXImagePreviewUnavailable: title = CGXKitL(@"Preview unavailable"); break;
        case CGXImagePreviewDeleted: title = CGXKitL(@"Image deleted"); detail = CGXKitL(@"It is no longer in the account"); break;
        case CGXImagePreviewBlocked: title = CGXKitL(@"Image blocked"); detail = CGXKitL(@"The service does not show it"); break;
        default: break;
    }
    BOOL loading = s == CGXImagePreviewLoading;
    [self updateArt];
    CGXLabelSetText(_previewTitle, title ?: @""); CGXLabelSetText(_previewDetail, detail ?: @"");
    _previewTitle.hidden = !title; _previewDetail.hidden = !detail; _makingLabel.hidden = !_making_;
    // Preview overlay: the card colour of the appearance; the making overlay keeps its old wash.
    _wash.image = CGXWashImage(_making_ ? CGXHexA(0xf0f6f3, .55) : [[CGXTheme cardColor] colorWithAlphaComponent:.82]);
    if (_making_) title = CGXKitL(@"Creating image…");
    _bar.hidden = !(_making_ || loading);
    BOOL pole = loading || (_making_ && _progressUnknown);
    if (_bar.indeterminate != pole) _bar.indeterminate = pole;
    _making.hidden = !title || _making_;
    _photo.hidden = !_making_; _art.hidden = _making_; [_photo setActive:_making_];
    BOOL bar = !_making_;
    if (s == CGXImagePreviewDeleted || s == CGXImagePreviewBlocked) bar = NO; // nothing to save or send
    _shade.hidden = !bar || !_actionsEnabled;
    _save.hidden = _send.hidden = !(bar && _actionsEnabled);
    // The art is a button only where a tap does something: viewer (None), Offer, Failed.
    BOOL tappable = !_making_ && (s == CGXImagePreviewNone || s == CGXImagePreviewOffer || s == CGXImagePreviewFailed || (s == CGXImagePreviewShown && _viewerAvailable));
    _artButton.enabled = tappable || s == CGXImagePreviewShown;
    _artButton.userInteractionEnabled = tappable;
    _artButton.accessibilityTraits = s == CGXImagePreviewShown ? (UIAccessibilityTraitImage | (tappable ? UIAccessibilityTraitButton : 0)) : UIAccessibilityTraitButton;
    if (s == CGXImagePreviewShown && tappable) hint = CGXKitL(@"Open image");
    _artButton.accessibilityLabel = !title ? (_caption ?: CGXKitL(@"Image")) : detail ? [NSString stringWithFormat:@"%@. %@", title, detail] : title;
    _artButton.accessibilityHint = hint;
    self.accessibilityLabel = _making_ ? title : (_caption ?: CGXKitL(@"Image"));
    self.accessibilityValue = _making_ ? [self makingValue] : nil;
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat ah = [self artHeightForWidth:w], ch = _caption ? MIN(ceil(CGXMeasureText(_caption, _captionLabel.font, w - 24).height), ceil(_captionLabel.font.lineHeight * 3)) : 0;
    if (apply) {
        _clip.frame = CGRectMake(1, 1, w - 2, ah);
        _captionLabel.frame = CGRectMake(12, ah + 2 + 6, w - 24, ch);
        CGRect art = _clip.bounds;
        _art.frame = art; _artButton.frame = art; _making.frame = art; _wash.frame = _making.bounds;
        [self updateArt];
        _makingLabel.frame = CGRectMake(0, 92, art.size.width, 17);
        _bar.frame = CGRectMake(floor((art.size.width - 160) / 2), 92 + 17 + 8, 160, 9);
        if (!_making_) { // preview: measured, wrapped and centred above the Save / Send strip
            CGFloat lw = art.size.width - 24, top = 6, avail = ah + 2 - 38 - 4 - top;
            CGFloat th = _previewTitle.hidden ? 0 : ceil(CGXMeasureText(_previewTitle.text, _previewTitle.font, lw).height);
            CGFloat dh = _previewDetail.hidden ? 0 : ceil(CGXMeasureText(_previewDetail.text, _previewDetail.font, lw).height);
            CGFloat bh = _bar.hidden ? 0 : 8 + 9;
            th = MIN(th, avail - bh); dh = MIN(dh, MAX(0, avail - bh - th - 4)); // XL never runs into the strip
            CGFloat total = th + (dh > 0 ? 4 + dh : 0) + bh, y = top + MAX(0, floor((avail - total) / 2));
            _previewTitle.frame = CGRectMake(12, y, lw, th); y += th;
            if (dh > 0) { _previewDetail.frame = CGRectMake(12, y + 4, lw, dh); y += 4 + dh; }
            _previewDetail.hidden = _previewDetail.hidden || dh <= 0;
            if (bh) _bar.frame = CGRectMake(floor((art.size.width - 160) / 2), y + 8, 160, 9);
        }
        CGFloat ph = 228 - 16, pw = MIN(art.size.width - 16, round(ph * .84));
        _photo.frame = CGRectMake(floor((art.size.width - pw) / 2), 8, pw, ph);
        if (_iris.superview) _iris.frame = art;
        _shade.frame = CGRectMake(0, ah - 37, art.size.width, 37); // bottom 38 pt of the part, under the pills
        CGFloat x = w - 6;
        for (CGXButton *b in [NSArray arrayWithObjects:_send, _save, nil]) { CGRect f = b.frame; x -= f.size.width; b.frame = CGRectMake(x, ah + 2 - 6 - 26, f.size.width, 26); x -= 6; }
    }
    return ah + 2 + (ch > 0 ? 6 + ch + 8 : 0);
}
@end
