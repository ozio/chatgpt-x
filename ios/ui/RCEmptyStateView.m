#import "RCEmptyStateView.h"
#import "RCTheme.h"
#import "RCGlyph.h"
#import "RCButton.h"

@interface RCEmptyStateView () { NSString *_glyph; UIImageView *_shadow, *_icon; UILabel *_titleL, *_messageL; RCButton *_primary, *_secondary; }
@end

@implementation RCEmptyStateView
@synthesize primaryButton = _primary, secondaryButton = _secondary;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _shadow = [[UIImageView alloc] initWithFrame:CGRectZero]; _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
        [self addSubview:_shadow]; [self addSubview:_icon];
        _titleL = [[UILabel alloc] initWithFrame:CGRectZero]; _titleL.font = [UIFont boldSystemFontOfSize:20]; _titleL.accessibilityTraits = UIAccessibilityTraitHeader;
        _messageL = [[UILabel alloc] initWithFrame:CGRectZero]; _messageL.font = [UIFont systemFontOfSize:15];
        for (UILabel *l in [NSArray arrayWithObjects:_titleL, _messageL, nil]) { l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.numberOfLines = 0; l.lineBreakMode = NSLineBreakByWordWrapping; [self addSubview:l]; }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:RCThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_glyph release]; [_shadow release]; [_icon release]; [_titleL release]; [_messageL release]; [_primary release]; [_secondary release]; [super dealloc]; }

- (NSString *)glyph { return _glyph; }
- (void)setGlyph:(NSString *)g { [_glyph release]; _glyph = [g copy]; [self refresh]; }
- (NSString *)title { return _titleL.text; }
- (void)setTitle:(NSString *)t { RCLabelSetText(_titleL, t); [self setNeedsLayout]; }
- (NSString *)message { return _messageL.text; }
- (void)setMessage:(NSString *)m { RCLabelSetText(_messageL, m); [self setNeedsLayout]; }
- (NSString *)primaryTitle { return [_primary titleForState:UIControlStateNormal]; }
- (void)setPrimaryTitle:(NSString *)t {
    if (t.length && !_primary) { _primary = [[RCButton buttonWithStyle:RCButtonStyleLargeGreen title:t] retain]; [self addSubview:_primary]; }
    [_primary setTitle:t forState:UIControlStateNormal]; _primary.hidden = !t.length; [self setNeedsLayout];
}
- (NSString *)secondaryTitle { return [_secondary titleForState:UIControlStateNormal]; }
- (void)setSecondaryTitle:(NSString *)t {
    if (t.length && !_secondary) { _secondary = [[RCButton buttonWithStyle:RCButtonStyleLarge title:t] retain]; [self addSubview:_secondary]; }
    [_secondary setTitle:t forState:UIControlStateNormal]; _secondary.hidden = !t.length; [self setNeedsLayout];
}

- (void)refresh {
    BOOL dark = [RCTheme isDark];
    // Debossed: the glyph in a dim linen tone over a 1 pt highlight below (light) or above (dark).
    _icon.image = _glyph.length ? [RCGlyph imageNamed:_glyph size:64 color:RCHex(dark ? 0x0f2219 : 0x9fb0a7)] : nil;
    _shadow.image = _glyph.length ? [RCGlyph imageNamed:_glyph size:64 color:dark ? RCHex(0x3a5c4b) : [UIColor colorWithWhite:1 alpha:.85]] : nil;
    _titleL.textColor = dark ? RCHex(0xb8c9c0) : RCHex(0x3d5046);
    _messageL.textColor = [RCTheme noteTextColor];
    _titleL.shadowColor = _messageL.shadowColor = [RCTheme engravedShadowColor];
    _titleL.shadowOffset = _messageL.shadowOffset = [RCTheme engravedShadowOffset];
    [self setNeedsLayout];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    BOOL dark = [RCTheme isDark];
    CGFloat y = 36, tw = w - 56;
    if (_glyph.length) {
        if (apply) { _icon.frame = CGRectMake(floor((w - 64) / 2), y, 64, 64); _shadow.frame = CGRectOffset(_icon.frame, 0, dark ? -1 : 1); }
        y += 64 + 16;
    }
    CGFloat th = _titleL.text.length ? RCMeasureText(_titleL.text, _titleL.font, tw).height : 0;
    if (apply) _titleL.frame = CGRectMake(28, y, tw, th);
    if (th) y += th + 8;
    CGFloat mh = _messageL.text.length ? RCMeasureText(_messageL.text, _messageL.font, tw).height : 0;
    if (apply) _messageL.frame = CGRectMake(28, y, tw, mh);
    y += mh;
    for (RCButton *b in [NSArray arrayWithObjects:(_primary ? (id)_primary : [NSNull null]), (_secondary ? (id)_secondary : [NSNull null]), nil]) {
        if ((id)b == [NSNull null] || b.hidden) continue;
        y += 14;
        if (apply) b.frame = CGRectMake(28, y, w - 56, 44);
        y += 44;
    }
    return y + 24;
}
- (CGFloat)heightForWidth:(CGFloat)w { return [self layoutForWidth:w apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)s { return CGSizeMake(s.width, [self heightForWidth:s.width]); }
- (void)layoutSubviews { [super layoutSubviews]; [self layoutForWidth:self.bounds.size.width apply:YES]; }
@end
