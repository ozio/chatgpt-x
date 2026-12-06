#import "CGXActionBar.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXActionBar () { NSMutableArray *_buttons; UIButton *_sources, *_memory, *_pager; UIImageView *_bg; CGFloat _leading; }
@end

@implementation CGXActionBar
@synthesize sourceIcons = _sourceIcons;
@synthesize actions = _actions, sourcesCount = _sourcesCount, pagerIndex = _pagerIndex, pagerCount = _pagerCount, speaking = _speaking, delegate = _delegate;

+ (CGFloat)height { return CGXIsPad() ? 40 : 36; }
+ (CGFloat)buttonWidth { return CGXIsPad() ? 36 : 30; }
- (CGFloat)leading { return _leading; }
- (void)setLeading:(CGFloat)v { if (_leading == v) return; _leading = v; [self setNeedsLayout]; }

+ (UIImage *)pressedImage {
    return [CGXTheme imageForKey:@"actionbar-pressed" size:CGSizeMake(4, 4) capInsets:UIEdgeInsetsMake(1, 1, 1, 1) drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetFillColorWithColor(ctx, CGXHexA(0x1f8a57, .15).CGColor); CGContextFillRect(ctx, r);
    }];
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        _bg = [[UIImageView alloc] initWithImage:[CGXActionBar backgroundImage]];
        [self addSubview:_bg];
        _buttons = [[NSMutableArray alloc] init];
        _sources = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _sources.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        [_sources setTitleColor:[CGXTheme linkColor] forState:UIControlStateNormal];
        [_sources setBackgroundImage:[CGXActionBar pressedImage] forState:UIControlStateHighlighted];
        [_sources addTarget:self action:@selector(tapSources) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_sources];
        _memory = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _memory.adjustsImageWhenHighlighted = NO;
        [_memory setBackgroundImage:[CGXActionBar pressedImage] forState:UIControlStateHighlighted];
        [_memory addTarget:self action:@selector(tapMemory) forControlEvents:UIControlEventTouchUpInside];
        _memory.accessibilityLabel = CGXKitL(@"Memory used");
        _memory.accessibilityHint = CGXKitL(@"Shows the saved memory and past chats this answer used");
        [self addSubview:_memory];
        _pager = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _pager.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        [_pager setTitleColor:CGXHex(0x2f7a55) forState:UIControlStateNormal];
        [_pager addTarget:self action:@selector(tapPager) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_pager];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_sourceIcons release]; [_buttons release]; [_sources release]; [_memory release]; [_pager release]; [_bg release]; [super dealloc]; }

- (BOOL)isEmpty { return (_actions & 0x1f) == 0 && _sourcesCount == 0 && !_memoryShown && _pagerCount < 2; }

- (void)setActions:(NSUInteger)a { if (a == _actions) return; _actions = a; [self rebuild]; }
- (void)setSourcesCount:(NSUInteger)n { if (n == _sourcesCount) return; _sourcesCount = n; [self rebuild]; }
- (void)setPagerIndex:(NSUInteger)i { if (i == _pagerIndex) return; _pagerIndex = i; [self rebuild]; }
- (void)setPagerCount:(NSUInteger)n { if (n == _pagerCount) return; _pagerCount = n; [self rebuild]; }
- (void)setMemoryShown:(BOOL)v { if (v == _memoryShown) return; _memoryShown = v; [self rebuild]; }
- (void)setSpeaking:(BOOL)s { if (s == _speaking) return; _speaking = s; [self rebuild]; }

- (void)setSourceIcons:(NSArray *)images { if (_sourceIcons == images || [_sourceIcons isEqual:images] || (!_sourceIcons.count && !images.count)) return; [_sourceIcons release]; _sourceIcons = [images copy]; [self rebuild]; }
- (UIImage *)favicons {
    NSUInteger count = MIN((NSUInteger)3,_sourceIcons.count);
    if (!count) return [CGXGlyph imageNamed:@"link" size:16 color:[CGXTheme answerSecondaryColor]];
    // Cached by the icon set and stroke colour: every rebuild (reused cell, theme, speaking) asked
    // for the same composite again. UIImage keys compare by identity; a few sets are on screen at once.
    static NSMutableDictionary *cache = nil;
    if (!cache) cache = [[NSMutableDictionary alloc] init];
    UIColor *stroke = [CGXTheme cardStrokeColor];
    NSMutableArray *key = [NSMutableArray arrayWithObject:(stroke ? stroke : (id)[NSNull null])];
    for (NSUInteger i=0;i<count;i++) [key addObject:_sourceIcons[i]];
    UIImage *cached = [cache objectForKey:key];
    if (cached) return cached;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26,16),NO,0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    for (NSUInteger i=0;i<count;i++) { CGRect r=CGRectMake(i*5,0,16,16); CGPathRef p=CGXCreateRoundedRectPath(r,4); CGContextSaveGState(ctx); CGContextAddPath(ctx,p); CGContextClip(ctx); [[UIColor whiteColor]setFill]; CGContextFillRect(ctx,r); [_sourceIcons[i] drawInRect:CGRectInset(r,1,1)]; CGContextRestoreGState(ctx); CGContextAddPath(ctx,p); CGContextSetStrokeColorWithColor(ctx,[CGXTheme cardStrokeColor].CGColor); CGContextSetLineWidth(ctx,.5); CGContextStrokePath(ctx); CGPathRelease(p); }
    UIImage *image=UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext();
    if (image) { if (cache.count >= 24) [cache removeAllObjects]; [cache setObject:image forKey:[[key copy] autorelease]]; }
    return image;
}

- (void)rebuild {
    for (UIView *b in _buttons) [b removeFromSuperview];
    [_buttons removeAllObjects];
    struct { CGXAnswerAction a; const char *glyph; NSString *label; } spec[] = {
        {CGXAnswerActionCopy, "copy", CGXKitL(@"Copy")}, {CGXAnswerActionRegenerate, "regen", CGXKitL(@"Regenerate")},
        {CGXAnswerActionSpeak, "speaker", CGXKitL(@"Read aloud")}, {CGXAnswerActionShare, "share", CGXKitL(@"Share")}, {CGXAnswerActionMore, "more", CGXKitL(@"More")}};
    for (int i = 0; i < 5; i++) {
        if (!(_actions & spec[i].a)) continue;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        BOOL on = spec[i].a == CGXAnswerActionSpeak && _speaking;
        UIColor *glyphColor = on ? ([CGXTheme isDark] ? CGXHex(0x6fd29d) : [CGXTheme jadeColor]) : ([CGXTheme isDark] ? CGXHex(0x9a9ba0) : CGXHex(0x5d6f66));
        [b setImage:[CGXGlyph imageNamed:[NSString stringWithUTF8String:spec[i].glyph] size:18 color:glyphColor] forState:UIControlStateNormal];
        [b setBackgroundImage:[CGXActionBar pressedImage] forState:UIControlStateHighlighted];
        b.adjustsImageWhenHighlighted = NO;
        b.tag = spec[i].a;
        b.accessibilityLabel = spec[i].label;
        [b addTarget:self action:@selector(tapAction:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:b];
        [_buttons addObject:b];
    }
    UIColor *link = [CGXTheme isDark] ? CGXHex(0x7fdcab) : [CGXTheme linkColor];
    [_sources setTitleColor:link forState:UIControlStateNormal];
    [_pager setTitleColor:([CGXTheme isDark] ? CGXHex(0x7fdcab) : CGXHex(0x2f7a55)) forState:UIControlStateNormal];
    _sources.hidden = _sourcesCount == 0;
    if (_sourcesCount) {
        [_sources setImage:[self favicons] forState:UIControlStateNormal];
        [_sources setTitle:[NSString stringWithFormat:CGXKitL(@" Sources %lu"), (unsigned long)_sourcesCount] forState:UIControlStateNormal];
        _sources.adjustsImageWhenHighlighted = NO;
    }
    _memory.hidden = !_memoryShown;
    // Kept quiet on purpose: the brain alone, in the colour of the other action glyphs.
    if (_memoryShown) [_memory setImage:[CGXGlyph imageNamed:@"brain" size:18 color:([CGXTheme isDark] ? CGXHex(0x9a9ba0) : CGXHex(0x5d6f66))] forState:UIControlStateNormal];
    _pager.hidden = _pagerCount < 2;
    if (_pagerCount >= 2) [_pager setTitle:[NSString stringWithFormat:@"‹  %lu / %lu  ›", (unsigned long)_pagerIndex + 1, (unsigned long)_pagerCount] forState:UIControlStateNormal];
    _bg.image = [CGXActionBar backgroundImage];
    [self setNeedsLayout];
}

- (void)applyTitles:(BOOL)compact {
    if (_sourcesCount) [_sources setTitle:(compact ? [NSString stringWithFormat:@" %lu", (unsigned long)_sourcesCount] : [NSString stringWithFormat:CGXKitL(@" Sources %lu"), (unsigned long)_sourcesCount]) forState:UIControlStateNormal];
    if (_pagerCount >= 2) [_pager setTitle:(compact ? [NSString stringWithFormat:@"%lu/%lu", (unsigned long)_pagerIndex + 1, (unsigned long)_pagerCount] : [NSString stringWithFormat:@"‹  %lu / %lu  ›", (unsigned long)_pagerIndex + 1, (unsigned long)_pagerCount]) forState:UIControlStateNormal];
}

- (CGFloat)sourcesWidth { return ceil([[_sources titleForState:UIControlStateNormal] sizeWithFont:_sources.titleLabel.font].width) + 26 + 16; }
- (CGFloat)memoryWidth { return [CGXActionBar buttonWidth]; }
- (CGFloat)pagerWidth { return ceil([[_pager titleForState:UIControlStateNormal] sizeWithFont:_pager.titleLabel.font].width) + 10; }

// Bounds and centre, not frame: -reveal scales the slots while they may be laid out.
static void CGXPlace(UIView *v, CGRect r) { v.bounds = CGRectMake(0, 0, r.size.width, r.size.height); v.center = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r)); }

- (void)layoutSubviews {
    [super layoutSubviews];
    [self applyTitles:NO];
    CGFloat bw = [CGXActionBar buttonWidth];
    CGFloat need = _leading + _buttons.count * bw + (_sources.hidden ? 0 : [self sourcesWidth]) + (_memory.hidden ? 0 : [self memoryWidth]) + (_pager.hidden ? 0 : [self pagerWidth] + 6);
    if (need > self.bounds.size.width) [self applyTitles:YES];
    _sources.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"Sources: %lu"), (unsigned long)_sourcesCount];
    CGFloat x = _leading, h = self.bounds.size.height;
    _bg.frame = self.bounds;
    for (UIButton *b in _buttons) { CGXPlace(b, CGRectMake(x, 1, bw, h - 1)); x += bw; }
    CGFloat right = self.bounds.size.width;
    if (!_sources.hidden) {
        CGFloat w = [self sourcesWidth];
        CGXPlace(_sources, CGRectMake(right - w, 1, w, h - 1));
        right -= w;
    }
    if (!_memory.hidden) {
        CGFloat w = [self memoryWidth];
        CGXPlace(_memory, CGRectMake(right - w, 1, w, h - 1));
        right -= w;
    }
    if (!_pager.hidden) {
        CGFloat w = [self pagerWidth];
        CGXPlace(_pager, CGRectMake(right - w - 6, 1, w, h - 1));
    }
}

+ (UIImage *)backgroundImage {
    BOOL dark = [CGXTheme isDark];
    CGFloat h = CGXIsPad() ? 39 : 35;
    return [CGXTheme imageForKey:(dark ? (CGXIsPad() ? @"actionbar-bg-graphite-pad" : @"actionbar-bg-graphite") : (CGXIsPad() ? @"actionbar-bg-light-pad" : @"actionbar-bg-light")) size:CGSizeMake(24, h) capInsets:UIEdgeInsetsMake(0, 11, 0, 11) drawing:^(CGContextRef ctx, CGRect b) {
        CGMutablePathRef p = CGPathCreateMutable();
        CGFloat r = 9, maxX = CGRectGetMaxX(b), maxY = CGRectGetMaxY(b);
        CGPathMoveToPoint(p, NULL, 0, 0);
        CGPathAddLineToPoint(p, NULL, maxX, 0);
        CGPathAddArcToPoint(p, NULL, maxX, maxY, 0, maxY, r);
        CGPathAddArcToPoint(p, NULL, 0, maxY, 0, 0, r);
        CGPathCloseSubpath(p);
        CGContextAddPath(ctx, p);
        CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, b, [NSArray arrayWithObjects:CGXHex(dark ? 0x26272a : 0xfbfcfb), CGXHex(dark ? 0x1e1f22 : 0xf0f4f2), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHex(dark ? 0x333438 : 0xe3e9e6).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, 0, b.size.width, 1));
        CGPathRelease(p);
    }];
}

// The glyphs pop in one after another, 40 ms apart, from 60 % to a slight
// overshoot and back, like icons settling on the home screen after unlocking.
- (void)reveal {
    NSMutableArray *items = [NSMutableArray arrayWithArray:_buttons];
    if (!_pager.hidden) [items addObject:_pager];
    if (!_memory.hidden) [items addObject:_memory];
    if (!_sources.hidden) [items addObject:_sources];
    [items enumerateObjectsUsingBlock:^(UIView *v, NSUInteger i, BOOL *stop) {
        [v.layer removeAllAnimations];
        v.alpha = 0;
        v.transform = CGAffineTransformMakeScale(.6, .6);
        [UIView animateWithDuration:.16 delay:.04 * i options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction animations:^{
            v.alpha = 1;
            v.transform = CGAffineTransformMakeScale(1.12, 1.12);
        } completion:^(BOOL finished) {
            [UIView animateWithDuration:.1 delay:0 options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
                v.transform = CGAffineTransformIdentity;
            } completion:^(BOOL done) { v.transform = CGAffineTransformIdentity; v.alpha = 1; }];
        }];
    }];
}

- (void)tapAction:(UIButton *)b { [_delegate actionBar:self didSelectAction:(CGXAnswerAction)b.tag]; }
- (void)tapSources { [_delegate actionBar:self didSelectAction:CGXAnswerActionSources]; }
- (void)tapMemory { [_delegate actionBar:self didSelectAction:CGXAnswerActionMemory]; }
- (void)tapPager { [_delegate actionBar:self didSelectAction:CGXAnswerActionPager]; }
@end
