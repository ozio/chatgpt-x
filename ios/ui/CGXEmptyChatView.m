#import "CGXEmptyChatView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXEmptyChatView () { UIImageView *_logo; UILabel *_titleLabel, *_messageLabel, *_toggleLabel; UIView *_cell; UIImageView *_ghost; UISwitch *_switch; }
@end

@implementation CGXEmptyChatView
@synthesize temporary = _temporary, showsTemporaryToggle = _showsTemporaryToggle, compact = _compact, temporarySwitch = _switch;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        // Bare debossed mark engraved into the linen: no tile, clip or layer shadow.
        _logo = [[UIImageView alloc] initWithImage:[CGXTheme brandMarkImage:CGXBrandMarkDebossed size:72 grey:NO]];
        _logo.isAccessibilityElement = NO;
        [self addSubview:_logo];
        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont boldSystemFontOfSize:22];
        _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
        _messageLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _messageLabel.font = [UIFont systemFontOfSize:14];
        _messageLabel.numberOfLines = 0;
        _messageLabel.lineBreakMode = NSLineBreakByWordWrapping;
        for (UILabel *l in [NSArray arrayWithObjects:_titleLabel, _messageLabel, nil]) { l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; [self addSubview:l]; }
        _cell = [[UIView alloc] initWithFrame:CGRectZero];
        _cell.backgroundColor = [UIColor whiteColor];
        _cell.layer.cornerRadius = 9;
        _cell.layer.borderWidth = 1;
        _cell.layer.borderColor = CGXHex(0xaebbb4).CGColor;
        [self addSubview:_cell];
        _ghost = [[UIImageView alloc] initWithImage:[CGXGlyph imageNamed:@"ghost" size:20 color:CGXHex(0x4b5d55)]];
        [_cell addSubview:_ghost];
        _toggleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _toggleLabel.backgroundColor = [UIColor clearColor];
        _toggleLabel.font = [UIFont boldSystemFontOfSize:17];
        _toggleLabel.textColor = [CGXTheme inkColor];
        _toggleLabel.text = CGXKitL(@"Temporary chat");
        [_cell addSubview:_toggleLabel];
        _switch = [[UISwitch alloc] init];
        _switch.accessibilityLabel = CGXKitL(@"Temporary chat");
        [_cell addSubview:_switch];
        _cell.hidden = YES;
        self.title = CGXKitL(@"What can I help with?");
        self.message = CGXKitL(@"Ask anything. The answer appears as it is written.");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyAppearance) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self applyAppearance];
    }
    return self;
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_logo release]; [_titleLabel release]; [_messageLabel release]; [_toggleLabel release]; [_cell release]; [_ghost release]; [_switch release]; [super dealloc]; }

- (void)applyAppearance {
    BOOL dark = [CGXTheme isDark];
    CGFloat markSize = [self markSizeForCompact:_compact];
    _logo.image = [CGXTheme brandMarkImage:CGXBrandMarkDebossed size:markSize grey:_temporary];
    _titleLabel.font = [UIFont boldSystemFontOfSize:(CGXIsPad() ? 26 : 22)];
    _messageLabel.font = [UIFont systemFontOfSize:(CGXIsPad() ? 16 : 14)];
    _titleLabel.textColor = dark ? CGXHex(0xa9aaaf) : CGXHex(0x22362c);
    _messageLabel.textColor = dark ? CGXHex(0xa9aaaf) : CGXHex(0x6b7a72);
    _titleLabel.shadowColor = _messageLabel.shadowColor = [CGXTheme engravedShadowColor];
    _titleLabel.shadowOffset = _messageLabel.shadowOffset = [CGXTheme engravedShadowOffset];
    _cell.backgroundColor = [CGXTheme groupedCellColor];
    _cell.layer.borderColor = (dark ? CGXHex(0x0c0c0d) : CGXHex(0xaebbb4)).CGColor;
    _toggleLabel.textColor = [CGXTheme inkColor];
    _ghost.image = [CGXGlyph imageNamed:@"ghost" size:20 color:(dark ? CGXHex(0x9a9ba0) : CGXHex(0x4b5d55))];
}

- (NSString *)title { return _titleLabel.text; }
- (void)setTitle:(NSString *)t { CGXLabelSetText(_titleLabel, t); [self setNeedsLayout]; }
- (NSString *)message { return _messageLabel.text; }
- (void)setMessage:(NSString *)m { CGXLabelSetText(_messageLabel, m); [self setNeedsLayout]; }
- (void)setTemporary:(BOOL)t {
    _temporary = t;
    _logo.image = [CGXTheme brandMarkImage:CGXBrandMarkDebossed size:[self markSizeForCompact:_compact] grey:t];
    _logo.alpha = t ? .75 : 1;
    if (_switch.on != t) _switch.on = t;
}
- (void)setShowsTemporaryToggle:(BOOL)v { _showsTemporaryToggle = v; _cell.hidden = !v; [self setNeedsLayout]; }
- (CGFloat)markSizeForCompact:(BOOL)compact { return compact ? 52 : (CGXIsPad() ? 112 : 72); }
- (void)setCompact:(BOOL)c {
    if (c == _compact) return;
    _compact = c;
    _logo.image = [CGXTheme brandMarkImage:CGXBrandMarkDebossed size:[self markSizeForCompact:_compact] grey:_temporary];
    _cell.alpha = c ? 0 : 1; // fades inside the caller's animation; hidden from VoiceOver below
    _cell.accessibilityElementsHidden = c;
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w compact:(BOOL)compact apply:(BOOL)apply {
    BOOL pad = CGXIsPad();
    CGFloat markSize = [self markSizeForCompact:compact];
    CGFloat y = compact ? 0 : (pad ? (self.bounds.size.height > 760 ? 150 : 110) : 58);
    if (apply) _logo.frame = CGRectMake(floor((w - markSize) / 2), y, markSize, markSize);
    y += markSize + (compact ? 10 : (pad ? 18 : 14));
    CGFloat textMaxW = pad ? MIN(420, w - 48) : (w - 48);
    CGFloat tx = floor((w - textMaxW) / 2);
    CGFloat th = CGXMeasureText(_titleLabel.text, _titleLabel.font, textMaxW).height;
    if (apply) _titleLabel.frame = CGRectMake(tx, y, textMaxW, th);
    y += th + 8;
    CGFloat mh = CGXMeasureText(_messageLabel.text, _messageLabel.font, textMaxW).height;
    if (apply) _messageLabel.frame = CGRectMake(tx, y, textMaxW, mh);
    y += mh;
    if (_showsTemporaryToggle && !compact) {
        y += pad ? 30 : 22;
        CGFloat cw = pad ? MIN(360, w - 48) : (w - 48);
        CGFloat cx = floor((w - cw) / 2);
        if (apply) {
            _cell.frame = CGRectMake(cx, y, cw, 46);
            _ghost.frame = CGRectMake(10, 13, 20, 20);
            _toggleLabel.frame = CGRectMake(36, 12, cw - 36 - 100, 21);
            CGRect sf = _switch.frame;
            _switch.frame = CGRectMake(cw - 10 - sf.size.width, floor((46 - sf.size.height) / 2), sf.size.width, sf.size.height);
        }
        y += 46;
    }
    return y + (compact ? 0 : 20);
}
- (CGFloat)heightForWidth:(CGFloat)width { return [self layoutForWidth:width compact:_compact apply:NO]; }
- (CGFloat)fullHeightForWidth:(CGFloat)width { return [self layoutForWidth:width compact:NO apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutForWidth:self.bounds.size.width compact:_compact apply:YES]; }
@end
