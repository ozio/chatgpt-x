#import "CGXUserMessageView.h"
#import "CGXFileIcon.h"
#import "CGXTheme.h"
#import "CGXComposerView.h"
#import "CGXTextStackView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link
#import <objc/runtime.h>

NSString *const CGXAttachmentThumbnailDidLoadNotification = @"CGXAttachmentThumbnailDidLoad";
static char gPendingThumbnailKey;
void CGXAttachmentSetPendingThumbnail(id attachment, NSString *key) { if (attachment) objc_setAssociatedObject(attachment, &gPendingThumbnailKey, key, OBJC_ASSOCIATION_COPY_NONATOMIC); }
NSString *CGXAttachmentPendingThumbnail(id attachment) { return attachment ? objc_getAssociatedObject(attachment, &gPendingThumbnailKey) : nil; }

static BOOL CGXSameString(NSString *a, NSString *b) { return a == b || [a isEqualToString:b]; }
static BOOL CGXSameImage(UIImage *a, UIImage *b) {
    return a == b || (a && b && a.CGImage && a.CGImage == b.CGImage && a.scale == b.scale && a.imageOrientation == b.imageOrientation);
}
// What the bubble shows of an attachment: a rebuilt array with the same files and pictures
// (each configure and measure builds a new one) keeps its thumbnails.
static BOOL CGXSameAttachment(CGXComposerAttachment *a, CGXComposerAttachment *b) {
    if (a == b) return YES;
    if (![a isKindOfClass:CGXComposerAttachment.class] || ![b isKindOfClass:CGXComposerAttachment.class]) return NO;
    return CGXSameString(a.title, b.title) && CGXSameString(a.glyph, b.glyph) && CGXSameImage(a.image, b.image) && a.failed == b.failed
        && CGXSameString(CGXAttachmentPendingThumbnail(a), CGXAttachmentPendingThumbnail(b));
}

#pragma mark - Bubble

@interface CGXBubbleView : UIView { @public CGXBubbleTint _tint; BOOL _held; CGXTextStackView *_label; UIImageView *_tall; BOOL _dying; NSString *_imageKey; }
@end

@implementation CGXBubbleView
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        _tall = [[UIImageView alloc] initWithFrame:CGRectZero]; // created here, never inside -layoutSubviews
        [self addSubview:_tall];
        _label = [[CGXTextStackView alloc] initWithFrame:CGRectZero];
        [self addSubview:_label];
    }
    return self;
}
- (void)dealloc { _dying = YES; [_label release]; [_tall release]; [_imageKey release]; [super dealloc]; }

// One outline for body and tail ("swoosh"): rounded body whose flat bottom runs
// straight into a sharp tip at the bottom right, with a concave right side above
// it. A single path keeps the 1-pt stroke seamless. The body is size.width - 6
// wide; the tip uses the 6 pt on the right.
static CGPathRef CGXCreateBubblePath(CGSize size) {
    CGFloat r = 17, maxX = size.width - 6, maxY = size.height - 1;
    CGMutablePathRef p = CGPathCreateMutable();
    CGPathMoveToPoint(p, NULL, r, 0);
    CGPathAddArcToPoint(p, NULL, maxX, 0, maxX, maxY, r);
    CGPathAddLineToPoint(p, NULL, maxX, maxY - 14);
    CGPathAddCurveToPoint(p, NULL, maxX, maxY - 5, maxX + 3, maxY - 1, maxX + 6, maxY);
    CGPathAddArcToPoint(p, NULL, 0, maxY, 0, 0, r);
    CGPathAddArcToPoint(p, NULL, 0, 0, maxX, 0, r);
    CGPathCloseSubpath(p);
    return p;
}

// Matte jade (graphite in a temporary chat): one flat fill, a 1-pt darker
// stroke inside the outline, a 1-pt light inner edge on top and a soft drop.
// Nothing depends on the height, so tall bubbles look like short ones.
static void CGXDrawBubble(CGContextRef ctx, CGSize size, CGXBubbleTint tint, BOOL held) {
    BOOL green = tint == CGXBubbleGreen;
    UIColor *fill = green ? CGXHex(0x2b9f63) : CGXHex(0x5b666c);
    UIColor *stroke = green ? CGXHex(0x1e8650) : CGXHex(0x454f55);
    CGPathRef o = CGXCreateBubblePath(size);
    // fill with 0 1px 1px rgba(0,0,0,.15)
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 1, CGXHexA(0, .15).CGColor);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextAddPath(ctx, o); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
    // inset 0 1px 0 rgba(255,255,255,.3) along the top arc: a 2-pt light band,
    // the outer point of which the stroke covers next
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, o); CGContextClip(ctx);
    CGContextClipToRect(ctx, CGRectMake(0, 0, size.width, 19));
    CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .3).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));
    CGContextTranslateCTM(ctx, 0, 2);
    CGContextSetFillColorWithColor(ctx, fill.CGColor);
    CGContextAddPath(ctx, o); CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
    // 1-pt stroke: a 2-pt line clipped to the inside
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, o); CGContextClip(ctx);
    CGContextAddPath(ctx, o);
    CGContextSetLineWidth(ctx, 2);
    CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
    if (held) {
        CGContextSaveGState(ctx);
        CGContextAddPath(ctx, o);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0, .18).CGColor);
        CGContextFillPath(ctx);
        CGContextRestoreGState(ctx);
    }
    CGPathRelease(o);
}
// Every bubble is a shared cached image in an image view, never -drawRect: a
// drawn bubble kept its own bitmap and was redrawn on each cell reuse, and a
// layer taller than the GPU texture limit (2048 pt) is not drawn at all.
// Nothing in the outline depends on the height, so a bubble from 64 pt up is the
// 64-pt rendering stretched in its straight middle. A shorter bubble is drawn at
// its exact height and stretched only sideways; one narrower than the caps is
// drawn at its exact size (a few cached sizes in a whole chat).
- (void)updateImage {
    CGSize size = self.bounds.size;
    if (size.width < 1 || size.height < 1) { _tall.image = nil; [_imageKey release]; _imageKey = nil; return; }
    BOOL narrow = size.width < 48, tall = size.height >= 64;
    CGSize art = CGSizeMake(narrow ? ceil(size.width) : 64, tall ? 64 : ceil(size.height * 2) / 2);
    UIEdgeInsets caps = narrow ? UIEdgeInsetsZero : tall ? UIEdgeInsetsMake(24, 20, 24, 26) : UIEdgeInsetsMake(0, 20, 0, 26);
    NSString *key = [NSString stringWithFormat:@"bubble-%d-%d-%gx%g", _tint, _held, art.width, art.height];
    if (![key isEqualToString:_imageKey]) {
        CGXBubbleTint tint = _tint; BOOL held = _held;
        _tall.image = [CGXTheme imageForKey:key size:art capInsets:caps drawing:^(CGContextRef ctx, CGRect r) { CGXDrawBubble(ctx, r.size, tint, held); }];
        [_imageKey release]; _imageKey = [key copy];
    }
    _tall.frame = self.bounds;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying) return;
    [self updateImage];
}
@end

#pragma mark - Message row

@interface CGXUserMessageView () {
    BOOL _dying;
    CGXBubbleView *_bubble;
    UIButton *_badge;
    UILabel *_meta;
    CGXLampView *_metaLamp;
    NSString *_text, *_metaText;
    NSArray *_attachments;
    NSMutableArray *_thumbs;
    UIButton *_pager;
    // Measured once per change, shared by -layoutSubviews and -heightForWidth: (cells are
    // configured, measured and laid out with the same content many times while scrolling).
    NSAttributedString *_shownText; UIFont *_shownFont; CGFloat _shownLineHeight;
    CGFloat _textMaxWidth; CGSize _textSize; BOOL _textMeasured;
    CGFloat _metaMaxWidth; CGSize _metaSize; BOOL _metaMeasured;
}
@end

@implementation CGXUserMessageView
@synthesize pagerIndex = _pagerIndex, pagerCount = _pagerCount, copyMenuEnabled = _copyMenuEnabled, tint = _tint, delivery = _delivery, editMenuEnabled = _editMenuEnabled, delegate = _delegate, badgeButton = _badge, bubbleView = _bubble;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _copyMenuEnabled = YES;
        _bubble = [[CGXBubbleView alloc] initWithFrame:CGRectZero];
        [self addSubview:_bubble];
        _badge = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _badge.titleLabel.font = [UIFont boldSystemFontOfSize:16];
        [_badge addTarget:self action:@selector(badgeTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_badge];
        _meta = [[UILabel alloc] initWithFrame:CGRectZero];
        _meta.backgroundColor = [UIColor clearColor];
        _meta.font = [UIFont boldSystemFontOfSize:11];
        [self appearanceChanged];
        _meta.textAlignment = NSTextAlignmentRight;
        _meta.numberOfLines = 0;
        _meta.lineBreakMode = NSLineBreakByWordWrapping;
        [self addSubview:_meta];
        _thumbs = [[NSMutableArray alloc] init];
        _pager = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _pager.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        _pager.hidden = YES;
        [_pager addTarget:self action:@selector(pagerTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_pager];
        _metaLamp = [[CGXLampView alloc] initWithDiameter:7];
        [self addSubview:_metaLamp];
        UILongPressGestureRecognizer *lp = [[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)] autorelease];
        [_bubble addGestureRecognizer:lp];
        _bubble.userInteractionEnabled = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(menuWillHide:) name:UIMenuControllerWillHideMenuNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appearanceChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(thumbnailLoaded:) name:CGXAttachmentThumbnailDidLoadNotification object:nil];
        [self applyDelivery];
    }
    return self;
}

- (void)dealloc {
    _dying = YES;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_bubble release]; [_badge release]; [_meta release]; [_metaLamp release];
    [_text release]; [_metaText release]; [_attachments release]; [_thumbs release]; [_pager release];
    [_shownText release]; [_shownFont release];
    [super dealloc];
}

- (void)appearanceChanged {
    [self updatePager];
    _meta.textColor = [CGXTheme metaTextColor];
    _meta.shadowColor = [CGXTheme engravedShadowColor];
    _meta.shadowOffset = [CGXTheme engravedShadowOffset];
}

- (NSString *)text { return _text; }
// Reused cells set every property on each configure: lay out again only on a change.
- (void)setText:(NSString *)text { if (text == _text || [text isEqualToString:_text]) return; [_text release]; _text = [text copy]; [_shownText release]; _shownText = nil; _textMeasured = NO; [self setNeedsLayout]; }
- (NSString *)metaText { return _metaText; }
- (void)setMetaText:(NSString *)t { if (t == _metaText || [t isEqualToString:_metaText]) return; [_metaText release]; _metaText = [t copy]; _metaMeasured = NO; CGXLabelSetText(_meta, t); _meta.textAlignment = NSTextAlignmentRight; [self setNeedsLayout]; }
- (void)setTint:(CGXBubbleTint)tint { if (tint == _tint && _bubble->_tint == tint) return; _tint = tint; _bubble->_tint = tint; [_bubble setNeedsLayout]; }
- (void)setDelivery:(CGXDeliveryState)d { if (d == _delivery) return; _delivery = d; [self applyDelivery]; [self setNeedsLayout]; }

// "!" / "?" centred by their ink box, not by the line box UIButton uses (that
// leaves cap-height marks high). The ink box is measured once from an alpha-only
// render, since iOS 6 system fonts give no glyph names to CGFont.
static CGRect CGXInkRect(NSString *mark, UIFont *font, CGPoint at) {
    CGFloat sc = [UIScreen mainScreen].scale;
    size_t w = (size_t)(40 * sc), h = (size_t)(40 * sc);
    unsigned char *px = calloc(w * h, 1);
    if (!px) return CGRectNull;
    CGContextRef c = CGBitmapContextCreate(px, w, h, 8, w, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!c) { free(px); return CGRectNull; }
    CGContextTranslateCTM(c, 0, h); CGContextScaleCTM(c, sc, -sc); // top-left origin, points
    UIGraphicsPushContext(c);
    [mark drawAtPoint:at withFont:font];
    UIGraphicsPopContext();
    long x0 = (long)w, y0 = (long)h, x1 = -1, y1 = -1;
    for (size_t y = 0; y < h; y++) for (size_t x = 0; x < w; x++) if (px[y * w + x] > 96) {
        if ((long)x < x0) x0 = x; if ((long)x > x1) x1 = x;
        if ((long)y < y0) y0 = y; if ((long)y > y1) y1 = y;
    }
    CGContextRelease(c); free(px);
    if (x1 < 0) return CGRectNull;
    return CGRectMake(x0 / sc, y0 / sc, (x1 - x0 + 1) / sc, (y1 - y0 + 1) / sc);
}

static void CGXDrawBadgeMark(CGContextRef ctx, BOOL uncertain, CGPoint center) {
    NSString *mark = uncertain ? @"?" : @"!";
    UIFont *font = [UIFont boldSystemFontOfSize:16];
    CGPoint probe = CGPointMake(10, 5);
    CGRect ink = CGXInkRect(mark, font, probe);
    CGFloat sc = [UIScreen mainScreen].scale;
    CGPoint at = CGPointMake(center.x - 4, center.y - 10); // fallback: rough line-box centring
    if (!CGRectIsNull(ink)) {
        at.x = round((probe.x + center.x - CGRectGetMidX(ink)) * sc) / sc;
        at.y = round((probe.y + center.y - CGRectGetMidY(ink)) * sc) / sc;
    }
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, -.5), 0, CGXHexA(0, .25).CGColor);
    UIGraphicsPushContext(ctx);
    [[UIColor whiteColor] set];
    [mark drawAtPoint:at withFont:font];
    UIGraphicsPopContext();
    CGContextRestoreGState(ctx);
}

+ (UIImage *)badgeImage:(BOOL)uncertain {
    NSString *key = uncertain ? @"badge-unk-3" : @"badge-err-3";
    return [CGXTheme imageForKey:key size:CGSizeMake(26, 27) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect b) {
        CGRect r = CGRectMake(1, 1, 24, 24);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 2, CGXHexA(0, .4).CGColor);
        CGContextSetFillColorWithColor(ctx, CGXHex(uncertain ? 0x9a6400 : 0x8a1206).CGColor);
        CGContextFillEllipseInRect(ctx, r);
        CGContextRestoreGState(ctx);
        CGContextSaveGState(ctx);
        CGContextAddEllipseInRect(ctx, CGRectInset(r, 1, 1));
        CGContextClip(ctx);
        NSArray *c = uncertain ? [NSArray arrayWithObjects:CGXHex(0xffd36e), CGXHex(0xe29a0e), nil] : [NSArray arrayWithObjects:CGXHex(0xf37a6c), CGXHex(0xd01e0c), nil];
        CGXDrawVerticalGradient(ctx, r, c, nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .4).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 2, 26, 1));
        CGContextRestoreGState(ctx);
        CGXDrawBadgeMark(ctx, uncertain, CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)));
        (void)b;
    }];
}

- (void)applyDelivery {
    BOOL badge = _delivery == CGXDeliveryFailed || _delivery == CGXDeliveryUncertain;
    _badge.hidden = !badge;
    if (badge) {
        BOOL unk = _delivery == CGXDeliveryUncertain;
        [_badge setBackgroundImage:[CGXUserMessageView badgeImage:unk] forState:UIControlStateNormal];
        [_badge setTitle:nil forState:UIControlStateNormal]; // the mark is drawn into the image
        _badge.accessibilityLabel = unk ? CGXKitL(@"Delivery not confirmed") : CGXKitL(@"Not sent");
    }
    switch (_delivery) {
        case CGXDeliveryQueued:
        case CGXDeliverySending: _metaLamp.state = CGXLampBusy; _metaLamp.hidden = NO; break;
        case CGXDeliveryUncertain: _metaLamp.state = CGXLampWarn; _metaLamp.hidden = NO; break;
        default: _metaLamp.state = CGXLampOff; _metaLamp.hidden = YES; break;
    }
}

// Built once per text and text size (the same object each time, so the label keeps it).
- (NSAttributedString *)attributedText {
    UIFont *font = [CGXTheme bodyFont];
    CGFloat lh = [CGXTheme bodyLineHeight:NO];
    if (_shownText && lh == _shownLineHeight && [font isEqual:_shownFont]) return _shownText;
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = lh; ps.maximumLineHeight = lh;
    // matte bubble: plain white text, no engraved shadow
    NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, [UIColor whiteColor], NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil];
    [_shownText release]; _shownText = [[NSAttributedString alloc] initWithString:CGXDisplayText(_text ? _text : @"") attributes:a];
    [_shownFont release]; _shownFont = [font retain]; _shownLineHeight = lh; _textMeasured = NO;
    return _shownText;
}
- (CGSize)textSizeForMaxWidth:(CGFloat)mw text:(NSAttributedString *)at {
    if (_textMeasured && mw == _textMaxWidth && at == _shownText) return _textSize;
    CGRect tr = [at boundingRectWithSize:CGSizeMake(mw, 10000) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
    if (at != _shownText) return tr.size;
    _textMaxWidth = mw; _textSize = tr.size; _textMeasured = YES;
    return _textSize;
}
- (CGSize)metaSizeForMaxWidth:(CGFloat)mw {
    if (_metaMeasured && mw == _metaMaxWidth) return _metaSize;
    _metaSize = CGXMeasureText(_metaText, _meta.font, mw); _metaMaxWidth = mw; _metaMeasured = YES;
    return _metaSize;
}

// Geometry shared by layout and height: iPhone has 10 pt side margins and 46 pt left inset;
// iPad centres a 700 pt max reading column with 22 pt side margins and 22% left inset.
- (BOOL)hasBubble { return _text.length > 0; }
- (CGFloat)thumbsHeight { return _attachments.count ? 74 + 4 : 0; }
- (CGFloat)columnWidthForWidth:(CGFloat)width { return MIN(width, [CGXTheme readingColumnMaxWidth]); }
- (CGFloat)rightEdgeForWidth:(CGFloat)width {
    CGFloat colW = [self columnWidthForWidth:width];
    CGFloat margin = CGXIsPad() ? 22 : 10;
    return floor((width + colW) / 2) - margin;
}

- (CGRect)bubbleFrameForWidth:(CGFloat)width text:(NSAttributedString *)at {
    CGFloat rightEdge = [self rightEdgeForWidth:width];
    if (![self hasBubble]) return CGRectMake(rightEdge, [self thumbsHeight], 0, 0);
    BOOL pad = CGXIsPad();
    BOOL badge = _delivery == CGXDeliveryFailed || _delivery == CGXDeliveryUncertain;
    CGFloat colW = [self columnWidthForWidth:width];
    CGFloat margin = pad ? 22 : 10;
    CGFloat leftReserve = pad ? floor((colW - margin * 2) * .22) : 46;
    CGFloat maxBubble = colW - margin * 2 - leftReserve - (badge ? 30 : 0);
    CGSize ts = [self textSizeForMaxWidth:MAX(40, maxBubble - 26 - 6) text:at];
    CGFloat bw = ceil(ts.width) + 26 + 6, bh = ceil(ts.height) + 17 + 1;
    return CGRectMake(rightEdge - bw + 6, [self thumbsHeight], bw, bh);
}

- (CGFloat)pagerHeight { return _pagerCount >= 2 ? 3 + 16 : 0; }

- (CGFloat)metaHeightForWidth:(CGFloat)width {
    if (!_metaText.length || _delivery == CGXDeliverySent) return 0;
    CGFloat lampW = _metaLamp.hidden ? 0 : 10;
    CGFloat colW = [self columnWidthForWidth:width];
    CGFloat margin = CGXIsPad() ? 22 : 10;
    CGSize s = [self metaSizeForMaxWidth:colW - margin * 2 - lampW];
    return 3 + ceil(s.height);
}

- (CGFloat)heightForWidth:(CGFloat)width {
    CGRect bf = [self bubbleFrameForWidth:width text:[self attributedText]];
    return CGRectGetMaxY(bf) + [self pagerHeight] + [self metaHeightForWidth:width] + (CGXIsPad() ? 14 : 12);
}
- (CGSize)sizeThatFits:(CGSize)size { CGFloat w = size.width > 0 ? size.width : 320; return CGSizeMake(w, [self heightForWidth:w]); }

- (void)rebuildThumbs {
    for (UIView *v in _thumbs) [v removeFromSuperview];
    [_thumbs removeAllObjects];
    for (CGXComposerAttachment *a in _attachments) {
        // A picture still decoding (CGXAttachmentPendingThumbnail) shows the empty print until it arrives.
        // The sent file itself (CGXFileIcon): Polaroid for pictures, paper sheet for documents.
        UIImageView *t = [[[UIImageView alloc] initWithImage:[CGXFileIcon iconForFileName:a.title glyph:a.glyph photo:a.image size:CGSizeMake(74, 74) failed:a.failed]] autorelease];
        t.frame = CGRectMake(0, 0, 74, 74);
        t.isAccessibilityElement = YES;
        t.accessibilityLabel = a.title;t.accessibilityValue=a.failed?CGXKitL(@"Error"):nil;
        [self addSubview:t];
        [_thumbs addObject:t];
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying) return;
    CGFloat w = self.bounds.size.width;
    CGFloat rightEdge = [self rightEdgeForWidth:w];
    CGFloat colW = [self columnWidthForWidth:w];
    CGFloat margin = CGXIsPad() ? 22 : 10;
    CGFloat x = rightEdge;
    for (UIView *t in [_thumbs reverseObjectEnumerator]) { x -= 74; t.frame = CGRectMake(x, 0, 74, 74); x -= 4; }
    NSAttributedString *at = [self attributedText];
    CGRect bf = [self bubbleFrameForWidth:w text:at];
    _bubble.hidden = ![self hasBubble];
    _bubble.frame = bf;
    if (_bubble->_label.attributedText != at) _bubble->_label.attributedText = at;
    _bubble->_label.frame = CGRectMake(13, 8, MAX(0, bf.size.width - 26 - 6), MAX(0, bf.size.height - 17 - 1));
    [_bubble setNeedsLayout];
    _badge.frame = CGRectMake(bf.origin.x - 6 - 26, CGRectGetMaxY(bf) - 4 - 27 + 1, 26, 27);
    CGFloat y = CGRectGetMaxY(bf);
    _pager.hidden = _pagerCount < 2;
    if (!_pager.hidden) {
        CGFloat pw = ceil([[_pager titleForState:UIControlStateNormal] sizeWithFont:_pager.titleLabel.font].width) + 12;
        _pager.frame = CGRectMake(rightEdge - pw + 6, y + 1, pw, 18);
        y += [self pagerHeight];
    }
    CGFloat mh = [self metaHeightForWidth:w];
    _meta.hidden = mh == 0;
    if (mh > 0) {
        CGFloat lampW = _metaLamp.hidden ? 0 : 10;
        CGSize s = [self metaSizeForMaxWidth:colW - margin * 2 - lampW];
        CGFloat tw = ceil(s.width);
        _meta.frame = CGRectMake(rightEdge - tw, y + 3, tw, ceil(s.height));
        UIFont *f = _meta.font;
        CGFloat midY = y + 3 + (f.lineHeight > 0 ? f.ascender - (f.xHeight + f.capHeight) / 4 : 7);
        CGFloat scale = [UIScreen mainScreen].scale;
        _metaLamp.center = CGPointMake(rightEdge - tw - 10 + 3.5, (floor(midY * scale) - 1) / scale);
    } else _metaLamp.hidden = YES;
    self.accessibilityLabel = _text;
}

- (NSArray *)attachments { return _attachments; }
// Reused cells get a new array at every configure: thumbnails are rebuilt only when what they show changes.
- (void)setAttachments:(NSArray *)a {
    if (a == _attachments || (!a.count && !_attachments.count)) return;
    BOOL same = a.count == _attachments.count;
    for (NSUInteger i = 0; same && i < a.count; i++) same = CGXSameAttachment([a objectAtIndex:i], [_attachments objectAtIndex:i]);
    [_attachments release]; _attachments = [a copy];
    if (!same) [self rebuildThumbs];
}
- (void)thumbnailLoaded:(NSNotification *)n {
    UIImage *image = [n.userInfo objectForKey:@"image"];
    if (![image isKindOfClass:UIImage.class] || ![n.object isKindOfClass:NSString.class] || _thumbs.count != _attachments.count) return;
    for (NSUInteger i = 0; i < _attachments.count; i++) {
        CGXComposerAttachment *a = [_attachments objectAtIndex:i];
        if (a.image || ![CGXAttachmentPendingThumbnail(a) isEqualToString:n.object]) continue; // this cell shows another file now
        [(UIImageView *)[_thumbs objectAtIndex:i] setImage:[CGXFileIcon iconForFileName:a.title glyph:a.glyph photo:image size:CGSizeMake(74, 74) failed:a.failed]];
    }
}
- (void)setPagerIndex:(NSUInteger)i { if (i == _pagerIndex) return; _pagerIndex = i; [self updatePager]; }
- (void)setPagerCount:(NSUInteger)n { if (n == _pagerCount) return; _pagerCount = n; [self updatePager]; }
- (void)updatePager {
    if (_pagerCount < 2) { [self setNeedsLayout]; return; }
    NSString *num = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)_pagerIndex + 1, (unsigned long)_pagerCount];
    NSMutableAttributedString *t = [[[NSMutableAttributedString alloc] initWithString:[NSString stringWithFormat:@"‹  %@  ›", num] attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:12], NSFontAttributeName, [CGXTheme metaTextColor], NSForegroundColorAttributeName, nil]] autorelease];
    [t addAttribute:NSForegroundColorAttributeName value:([CGXTheme isDark] ? CGXHex(0x7fdcab) : CGXHex(0x2f7a55)) range:NSMakeRange(3, num.length)];
    [_pager setAttributedTitle:t forState:UIControlStateNormal];
    [_pager setTitle:t.string forState:UIControlStateNormal];
    _pager.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"Version %@"), num];
    [self setNeedsLayout];
}
- (void)pagerTapped { if ([_delegate respondsToSelector:@selector(userMessageViewDidTapPager:)]) [_delegate userMessageViewDidTapPager:self]; }

#pragma mark - Edit menu

- (BOOL)canBecomeFirstResponder { return YES; }
- (BOOL)canPerformAction:(SEL)action withSender:(id)sender {
    if (action == @selector(copy:)) return YES;
    if (action == @selector(rc_edit:)) return _editMenuEnabled;
    return NO;
}
- (void)copy:(id)sender {
    if ([_delegate respondsToSelector:@selector(userMessageViewDidRequestCopy:)]) [_delegate userMessageViewDidRequestCopy:self];
    else [UIPasteboard generalPasteboard].string = _text ? _text : @"";
}
- (void)rc_edit:(id)sender { if ([_delegate respondsToSelector:@selector(userMessageViewDidRequestEdit:)]) [_delegate userMessageViewDidRequestEdit:self]; }

- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !_copyMenuEnabled) return;
    [self becomeFirstResponder];
    _bubble->_held = YES; [_bubble setNeedsLayout];
    UIMenuController *m = [UIMenuController sharedMenuController];
    m.menuItems = _editMenuEnabled ? [NSArray arrayWithObject:[[[UIMenuItem alloc] initWithTitle:CGXKitL(@"Edit") action:@selector(rc_edit:)] autorelease]] : nil;
    [m setTargetRect:_bubble.frame inView:self];
    [m setMenuVisible:YES animated:YES];
}
- (void)menuWillHide:(NSNotification *)n {
    if (!_bubble->_held) return;
    _bubble->_held = NO; [_bubble setNeedsLayout];
}

- (void)badgeTapped { if ([_delegate respondsToSelector:@selector(userMessageViewDidTapBadge:)]) [_delegate userMessageViewDidTapBadge:self]; }
@end
