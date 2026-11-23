#import "CGXTimelineNoteView.h"
#import "CGXTheme.h"

@interface CGXTimelineNoteView () { UIImageView *_bg; UILabel *_label; CGXLampView *_lampView; UIActivityIndicatorView *_spin; NSString *_text; }
@end

@implementation CGXTimelineNoteView
@synthesize style = _style, lamp = _lamp;

- (id)initWithStyle:(CGXTimelineNoteStyle)style {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 300, 28)])) {
        _style = style;
        self.backgroundColor = [UIColor clearColor];
        _bg = [[UIImageView alloc] initWithFrame:CGRectZero]; [self addSubview:_bg];
        _label = [[UILabel alloc] initWithFrame:CGRectZero]; _label.backgroundColor = [UIColor clearColor];
        UIFont *mono = [UIFont fontWithName:@"Menlo-Regular" size:11]; if (!mono) mono = [UIFont fontWithName:@"Courier" size:12];
        _label.font = style == CGXTimelineNoteMeta ? mono : [UIFont boldSystemFontOfSize:style == CGXTimelineNoteCapsule ? 12 : 13];
        _label.numberOfLines = style == CGXTimelineNoteActivity ? 1 : 0;
        _label.textAlignment = style == CGXTimelineNoteCapsule ? NSTextAlignmentCenter : NSTextAlignmentLeft;
        [self addSubview:_label];
        _lampView = [[CGXLampView alloc] initWithDiameter:style == CGXTimelineNoteMeta ? 6 : 7]; [self addSubview:_lampView];
        _spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _spin.transform = CGAffineTransformMakeScale(.7, .7);
        [self addSubview:_spin];
        if (style == CGXTimelineNoteActivity) [_spin startAnimating]; else _spin.hidden = YES;
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitStaticText | (style == CGXTimelineNoteActivity ? UIAccessibilityTraitUpdatesFrequently : 0);
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (id)initWithFrame:(CGRect)frame { (void)frame; return [self initWithStyle:CGXTimelineNoteCapsule]; }
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_bg release]; [_label release]; [_lampView release]; [_spin release]; [_text release]; [super dealloc]; }

- (NSString *)text { return _text; }
- (void)setText:(NSString *)t { if ([t isEqualToString:_text]) return; [_text release]; _text = [t copy]; [self refresh]; }
- (void)setLamp:(CGXLampState)l { _lamp = l; [self refresh]; }

- (void)refresh {
    BOOL dark = [CGXTheme isDark];
    if (_style != CGXTimelineNoteActivity) CGXLabelSetText(_label, CGXDisplayText(_text)); else _label.text = CGXDisplayText(_text);
    _label.textColor = _style == CGXTimelineNoteCapsule ? (dark ? CGXHex(0xb8c9c0) : [CGXTheme headerInkColor]) : [CGXTheme noteTextColor];
    if (_style == CGXTimelineNoteMeta) _label.textColor = _lamp == CGXLampError ? CGXHex(dark ? 0xff8c7f : 0xb0261a) : [CGXTheme metaTextColor];
    _label.shadowColor = [CGXTheme engravedShadowColor]; _label.shadowOffset = [CGXTheme engravedShadowOffset];
    _lampView.state = _lamp; _lampView.hidden = _style == CGXTimelineNoteActivity || _lamp == CGXLampOff;
    _spin.activityIndicatorViewStyle = dark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray;
    _bg.hidden = _style != CGXTimelineNoteCapsule;
    _bg.image = [CGXTheme imageForKey:(dark ? @"cx-capsule-d" : @"cx-capsule") size:CGSizeMake(24, 22) capInsets:UIEdgeInsetsMake(11, 11, 10, 11) drawing:^(CGContextRef ctx, CGRect r) {
        CGPathRef p = CGXCreateRoundedRectPath(r, 11);
        CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, (dark ? CGXHexA(0x000000, .35) : CGXHexA(0xffffff, .55)).CGColor); CGContextFillPath(ctx);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0x000000, .1).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, r.size.width, 1));
        CGContextRestoreGState(ctx); CGPathRelease(p);
    }];
    self.accessibilityLabel = _text;
    [self setNeedsLayout];
}

- (CGFloat)labelWidthFor:(CGFloat)w { return w - 60 - (_lampView.hidden ? 0 : 12) - 20; }
- (CGFloat)heightForWidth:(CGFloat)width {
    if (_style == CGXTimelineNoteActivity) return 26;
    if (_style == CGXTimelineNoteMeta) return MAX(16, ceil(CGXMeasureText(_label.text, _label.font, width - 8 - 12).height)) + 6;
    return MAX(22, ceil(CGXMeasureText(_label.text, _label.font, [self labelWidthFor:width]).height) + 8) + 4;
}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    if (_style == CGXTimelineNoteActivity) {
        _spin.center = CGPointMake(12, 13);
        _label.frame = CGRectMake(26, 0, w - 30, 26);
        return;
    }
    if (_style == CGXTimelineNoteMeta) {
        CGFloat lx = _lampView.hidden ? 4 : 16;
        _lampView.center = CGPointMake(7, 3 + 8);
        _label.frame = CGRectMake(lx, 3, w - lx - 4, ceil(CGXMeasureText(_label.text, _label.font, w - lx - 4).height));
        return;
    }
    CGFloat lw = [self labelWidthFor:w];
    CGSize ts = CGXMeasureText(_label.text, _label.font, lw);
    CGFloat tw = ceil(MIN(lw, ts.width)), th = ceil(ts.height), lampW = _lampView.hidden ? 0 : 12;
    CGFloat bw = tw + lampW + 20, bh = MAX(22, th + 8), bx = floor((w - bw) / 2);
    _bg.frame = CGRectMake(bx, 2, bw, bh);
    _lampView.center = CGPointMake(bx + 10 + 3.5, 2 + bh / 2);
    _label.frame = CGRectMake(bx + 10 + lampW, 2 + floor((bh - th) / 2), tw, th);
}
@end
