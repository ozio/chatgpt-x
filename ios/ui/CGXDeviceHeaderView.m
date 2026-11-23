#import "CGXDeviceHeaderView.h"
#import "CGXTheme.h"

@interface CGXDeviceHeaderView () { NSString *_glyph; UIImageView *_tileV; UILabel *_nameL, *_statusL; CGXLampView *_lampV; }
@end

@implementation CGXDeviceHeaderView
@synthesize tile = _tile;

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 320, 140);
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _tileV = [[UIImageView alloc] initWithFrame:CGRectZero]; [self addSubview:_tileV];
        _nameL = [[UILabel alloc] initWithFrame:CGRectZero]; _nameL.font = [UIFont boldSystemFontOfSize:20]; _nameL.numberOfLines = 2;
        _statusL = [[UILabel alloc] initWithFrame:CGRectZero]; _statusL.font = [UIFont systemFontOfSize:14];
        for (UILabel *l in [NSArray arrayWithObjects:_nameL, _statusL, nil]) { l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.lineBreakMode = NSLineBreakByTruncatingTail; [self addSubview:l]; }
        _lampV = [[CGXLampView alloc] initWithDiameter:9]; [self addSubview:_lampV];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitHeader;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_glyph release]; [_tileV release]; [_nameL release]; [_statusL release]; [_lampV release]; [super dealloc]; }

- (NSString *)glyph { return _glyph; }
- (void)setGlyph:(NSString *)g { [_glyph release]; _glyph = [g copy]; [self refresh]; }
- (void)setTile:(CGXTileColor)t { _tile = t; [self refresh]; }
- (NSString *)name { return _nameL.text; }
- (void)setName:(NSString *)n { CGXLabelSetText(_nameL, CGXDisplayText(n)); [self refresh]; }
- (NSString *)status { return _statusL.text; }
- (void)setStatus:(NSString *)s { _statusL.text = s; [self refresh]; }
- (CGXLampState)lamp { return _lampV.state; }
- (void)setLamp:(CGXLampState)l { _lampV.state = l; [self refresh]; }

- (void)refresh {
    _tileV.image = _glyph.length ? [CGXGlyph tileNamed:_glyph color:_tile size:57] : nil;
    _nameL.textColor = [CGXTheme isDark] ? CGXHex(0xe3ece7) : CGXHex(0x22362c);
    _statusL.textColor = [CGXTheme noteTextColor];
    _nameL.shadowColor = _statusL.shadowColor = [CGXTheme engravedShadowColor];
    _nameL.shadowOffset = _statusL.shadowOffset = [CGXTheme engravedShadowOffset];
    _lampV.hidden = _lampV.state == CGXLampOff || !_statusL.text.length;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", _nameL.text ? _nameL.text : @"", _statusL.text ? _statusL.text : @""];
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 20;
    if (apply) _tileV.frame = CGRectMake(floor((w - 57) / 2), y, 57, 57);
    y += 57 + 10;
    CGFloat nh = MIN(ceil(_nameL.font.lineHeight * 2), CGXMeasureText(_nameL.text, _nameL.font, w - 40).height);
    if (apply) _nameL.frame = CGRectMake(20, y, w - 40, nh);
    y += nh + 2;
    CGFloat sh = ceil(_statusL.font.lineHeight);
    if (apply) {
        CGFloat sw = MIN(w - 60, ceil([_statusL sizeThatFits:CGSizeMake(w - 60, sh)].width)), lw = _lampV.hidden ? 0 : 14;
        CGFloat x = floor((w - sw - lw) / 2);
        _lampV.center = CGPointMake(x + 5, y + sh / 2 + 1);
        _statusL.frame = CGRectMake(x + lw, y, sw, sh);
    }
    y += sh;
    return y + 6;
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layoutForWidth:w apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)s { return CGSizeMake(s.width, [self heightForWidth:s.width]); }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutForWidth:self.bounds.size.width apply:YES]; }
@end
