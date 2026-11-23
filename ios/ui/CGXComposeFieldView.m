#import "CGXComposeFieldView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

@interface CGXComposeFieldView () { UILabel *_labelL, *_valueL; NSString *_value, *_placeholder; CGXLampView *_lampV; UIImageView *_chevron; UISwitch *_toggle; UIView *_line; }
@end

@implementation CGXComposeFieldView
@synthesize showsChevron = _showsChevron, showsSwitch = _showsSwitch, toggle = _toggle;
+ (CGFloat)height { return 44; }

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 320, 44);
    if ((self = [super initWithFrame:frame])) {
        _labelL = [[UILabel alloc] initWithFrame:CGRectZero]; _labelL.font = [UIFont systemFontOfSize:15];
        _valueL = [[UILabel alloc] initWithFrame:CGRectZero]; _valueL.font = [UIFont systemFontOfSize:15]; _valueL.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UILabel *l in [NSArray arrayWithObjects:_labelL, _valueL, nil]) { l.backgroundColor = [UIColor clearColor]; [self addSubview:l]; }
        _lampV = [[CGXLampView alloc] initWithDiameter:8]; [self addSubview:_lampV];
        _chevron = [[UIImageView alloc] initWithFrame:CGRectZero]; [self addSubview:_chevron];
        _toggle = [[UISwitch alloc] initWithFrame:CGRectZero]; _toggle.hidden = YES; [self addSubview:_toggle];
        _line = [[UIView alloc] initWithFrame:CGRectZero]; [self addSubview:_line];
        _showsChevron = YES;
        self.isAccessibilityElement = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_labelL release]; [_valueL release]; [_value release]; [_placeholder release]; [_lampV release]; [_chevron release]; [_toggle release]; [_line release]; [super dealloc]; }

- (NSString *)label { return _labelL.text; }
- (void)setLabel:(NSString *)l { _labelL.text = l; [self refresh]; }
- (NSString *)value { return _value; }
- (void)setValue:(NSString *)v { [_value release]; _value = [v copy]; [self refresh]; }
- (NSString *)placeholder { return _placeholder; }
- (void)setPlaceholder:(NSString *)p { [_placeholder release]; _placeholder = [p copy]; [self refresh]; }
- (CGXLampState)lamp { return _lampV.state; }
- (void)setLamp:(CGXLampState)l { _lampV.state = l; [self refresh]; }
- (void)setShowsChevron:(BOOL)s { _showsChevron = s; [self refresh]; }
- (void)setShowsSwitch:(BOOL)s { _showsSwitch = s; [self refresh]; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; [self refresh]; }

- (void)refresh {
    BOOL dark = [CGXTheme isDark], hl = self.highlighted && !_showsSwitch;
    self.backgroundColor = hl ? CGXHex(dark ? 0x24533c : 0xdcefe4) : (dark ? [CGXTheme cardColor] : [UIColor whiteColor]);
    _labelL.textColor = [CGXTheme answerSecondaryColor];
    BOOL empty = !_value.length;
    _valueL.text = CGXDisplayText(empty ? (_placeholder ? _placeholder : @"") : _value);
    _valueL.textColor = empty ? [CGXTheme answerSecondaryColor] : [CGXTheme answerTextColor];
    _lampV.hidden = _lampV.state == CGXLampOff || empty;
    _toggle.hidden = !_showsSwitch;
    _chevron.hidden = _showsSwitch || !_showsChevron;
    _chevron.image = [CGXGlyph imageNamed:@"down" size:16 color:CGXHex(dark ? 0x6b7f75 : 0xa3b0a9)];
    _chevron.transform = CGAffineTransformMakeRotation(-M_PI_2);
    _line.backgroundColor = dark ? CGXHex(0x2c3d35) : CGXHex(0xd5ddd8);
    self.accessibilityLabel = _labelL.text;
    self.accessibilityValue = _showsSwitch ? (_toggle.on ? CGXKitL(@"On") : CGXKitL(@"Off")) : _valueL.text;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat lw = ceil([_labelL sizeThatFits:CGSizeMake(140, h)].width);
    _labelL.frame = CGRectMake(10, 0, lw, h - 1);
    CGFloat right = w - 10;
    if (!_toggle.hidden) { CGSize s = _toggle.frame.size; _toggle.frame = CGRectMake(w - 10 - s.width, floor((h - s.height) / 2), s.width, s.height); right = _toggle.frame.origin.x - 8; }
    else if (!_chevron.hidden) { _chevron.frame = CGRectMake(w - 10 - 16, floor((h - 16) / 2), 16, 16); right = w - 10 - 16 - 6; }
    CGFloat x = 10 + lw + 6;
    if (!_lampV.hidden) { _lampV.center = CGPointMake(x + 4, floor(h / 2)); x += 14; }
    _valueL.frame = CGRectMake(x, 0, MAX(20, right - x), h - 1);
    _line.frame = CGRectMake(0, h - 1, w, 1);
}
@end
