#import "CGXCodeEntryView.h"
#import "CGXTheme.h"

@interface CGXCodeEntryView () { NSString *_code; NSMutableArray *_boxes, *_chars; UILabel *_dash; }
@end

@implementation CGXCodeEntryView
@synthesize length = _length, groupSize = _groupSize, failed = _failed, autocapitalizationType, autocorrectionType, keyboardType, returnKeyType;

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 300, 52);
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _length = 8; _groupSize = 4; _code = @"";
        _boxes = [NSMutableArray new]; _chars = [NSMutableArray new];
        _dash = [[UILabel alloc] initWithFrame:CGRectZero]; _dash.backgroundColor = [UIColor clearColor]; _dash.text = @"–"; _dash.font = [UIFont boldSystemFontOfSize:24]; _dash.textAlignment = NSTextAlignmentCenter; [self addSubview:_dash];
        self.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        self.autocorrectionType = UITextAutocorrectionTypeNo;
        self.keyboardType = UIKeyboardTypeASCIICapable;
        self.returnKeyType = UIReturnKeyDone;
        self.isAccessibilityElement = YES;
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self rebuild];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_code release]; [_boxes release]; [_chars release]; [_dash release]; [super dealloc]; }

- (void)tapped { if (!self.isFirstResponder) [self becomeFirstResponder]; }
- (BOOL)canBecomeFirstResponder { return YES; }
- (BOOL)becomeFirstResponder { BOOL ok = [super becomeFirstResponder]; [self refresh]; return ok; }
- (BOOL)resignFirstResponder { BOOL ok = [super resignFirstResponder]; [self refresh]; return ok; }

- (void)setLength:(NSUInteger)l { _length = MAX(1, MIN(12, l)); [self rebuild]; }
- (void)setGroupSize:(NSUInteger)g { _groupSize = g; [self rebuild]; }
- (NSString *)code { return _code; }
- (void)setCode:(NSString *)c { [self applyCode:c report:NO]; }
- (void)setFailed:(BOOL)f { _failed = f; [self refresh]; }
- (BOOL)isComplete { return _code.length == _length; }

- (void)applyCode:(NSString *)c report:(BOOL)report {
    NSMutableString *clean = [NSMutableString string];
    NSString *up = [c ? c : @"" uppercaseString];
    for (NSUInteger i = 0; i < up.length && clean.length < _length; i++) {
        unichar ch = [up characterAtIndex:i];
        if ((ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')) [clean appendFormat:@"%C", ch];
    }
    if ([clean isEqualToString:_code]) return;
    [_code release]; _code = [clean copy];
    _failed = NO; [self refresh];
    if (report) [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (BOOL)hasText { return _code.length > 0; }
- (void)insertText:(NSString *)t {
    if ([t isEqualToString:@"\n"]) { [self resignFirstResponder]; return; }
    [self applyCode:[_code stringByAppendingString:t] report:YES];
}
- (void)deleteBackward { if (_code.length) [self applyCode:[_code substringToIndex:_code.length - 1] report:YES]; }

- (void)rebuild {
    for (UIView *v in _boxes) [v removeFromSuperview];
    for (UIView *v in _chars) [v removeFromSuperview];
    [_boxes removeAllObjects]; [_chars removeAllObjects];
    for (NSUInteger i = 0; i < _length; i++) {
        UIImageView *b = [[[UIImageView alloc] initWithFrame:CGRectZero] autorelease]; [self addSubview:b]; [_boxes addObject:b];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease]; l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter; l.font = [UIFont boldSystemFontOfSize:24]; [self addSubview:l]; [_chars addObject:l];
    }
    [self refresh];
}

- (UIImage *)boxImage:(int)ring {
    BOOL dark = [CGXTheme isDark];
    return [CGXTheme imageForKey:[NSString stringWithFormat:@"rc-code-box-%d%d", dark, ring] size:CGSizeMake(24, 24) capInsets:UIEdgeInsetsMake(10, 10, 10, 10) drawing:^(CGContextRef ctx, CGRect r) {
        CGRect b = CGRectInset(r, 1.5, 1.5); CGPathRef p = CGXCreateRoundedRectPath(b, 7);
        CGContextSaveGState(ctx); CGContextSetShadowWithColor(ctx, CGSizeMake(0, 1), 0, (dark ? CGXHex(0x2c4a3c) : [UIColor colorWithWhite:1 alpha:.9]).CGColor);
        CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, (dark ? [CGXTheme cardColor] : [UIColor whiteColor]).CGColor); CGContextFillPath(ctx); CGContextRestoreGState(ctx);
        UIColor *stroke = ring == 1 ? CGXHex(0x2ea96a) : ring == 2 ? CGXHex(0xc0392b) : CGXHex(dark ? 0x3a5246 : 0x9fb0a7);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, stroke.CGColor); CGContextSetLineWidth(ctx, ring ? 2 : 1); CGContextStrokePath(ctx); CGPathRelease(p);
    }];
}

- (void)refresh {
    BOOL editing = self.isFirstResponder;
    for (NSUInteger i = 0; i < _boxes.count; i++) {
        int ring = _failed ? 2 : (editing && (i == _code.length || (i == _length - 1 && _code.length == _length))) ? 1 : 0;
        ((UIImageView *)[_boxes objectAtIndex:i]).image = [self boxImage:ring];
        UILabel *l = [_chars objectAtIndex:i];
        l.text = i < _code.length ? [_code substringWithRange:NSMakeRange(i, 1)] : nil;
        l.textColor = [CGXTheme answerTextColor];
    }
    _dash.textColor = [CGXTheme noteTextColor];
    _dash.hidden = !(_groupSize > 0 && _groupSize < _length);
    NSMutableArray *spelled = [NSMutableArray array];
    for (NSUInteger i = 0; i < _code.length; i++) [spelled addObject:[_code substringWithRange:NSMakeRange(i, 1)]];
    self.accessibilityLabel = CGXKitL(@"Pairing code");
    self.accessibilityValue = spelled.count ? [spelled componentsJoinedByString:@" "] : CGXKitL(@"empty");
    self.accessibilityHint = CGXKitL(@"Double-tap to type the code shown on the computer.");
    [self setNeedsLayout];
}

- (CGFloat)heightForWidth:(CGFloat)w { (void)w; return 52; }
- (CGSize)sizeThatFits:(CGSize)s { return CGSizeMake(s.width, 52); }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, gap = 5, dashW = _dash.hidden ? 0 : 18;
    CGFloat bw = MIN(34, floor((w - dashW - gap * (_length - 1)) / _length)), bh = 46;
    CGFloat total = bw * _length + gap * (_length - 1) + dashW, x = floor((w - total) / 2), y = floor((self.bounds.size.height - bh) / 2);
    for (NSUInteger i = 0; i < _length; i++) {
        if (!_dash.hidden && i == _groupSize) { _dash.frame = CGRectMake(x - gap, y, dashW + gap, bh); x += dashW; }
        CGRect f = CGRectMake(x, y, bw, bh);
        ((UIView *)[_boxes objectAtIndex:i]).frame = f; ((UIView *)[_chars objectAtIndex:i]).frame = f;
        x += bw + gap;
    }
}
@end
