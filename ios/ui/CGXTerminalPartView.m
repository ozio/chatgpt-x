#import "CGXTerminalPartView.h"
#import "CGXCodeBlockView.h"
#import "CGXTextStackView.h"
#import "CGXLampView.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

#define CGX_TERM_HEAD 27
#define CGX_TERM_MAX 200
// Collapsed, the panel is one line: «$ command…» cut to the characters that fit the
// width of the monospaced font; the exit status stays in the header.
@interface CGXTerminalPartView () { UIImageView *_box, *_head; UILabel *_title, *_status; CGXLampView *_lamp; UIButton *_stop, *_body; CGXTextStackView *_text; BOOL _dying; NSUInteger _lineChars; }
@end

@implementation CGXTerminalPartView
@synthesize command = _command, outputLines = _outputLines, state = _state, exitCode = _exitCode, duration = _duration, stopped = _stopped, stopAvailable = _stopAvailable, expanded = _expanded, delegate = _delegate;

static UIImage *CGXStopImage(BOOL pressed) {
    return [CGXTheme imageForKey:(pressed ? @"cx-stop-p" : @"cx-stop") size:CGSizeMake(14, 19) capInsets:UIEdgeInsetsMake(6, 6, 6, 6) drawing:^(CGContextRef ctx, CGRect r) {
        CGRect box = CGRectInset(r, .5, .5);
        CGPathRef p = CGXCreateRoundedRectPath(box, 4);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, box, [NSArray arrayWithObjects:CGXHex(pressed ? 0x8e1105 : 0xef8378), CGXHex(pressed ? 0xb81506 : 0xc51c0b), nil], nil);
        CGContextRestoreGState(ctx);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, CGXHex(0x5c0b03).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
        CGPathRelease(p);
    }];
}

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 300, 80);
    if ((self = [super initWithFrame:frame])) {
        _duration = -1; _lineChars = 36;
        // Rounded box as stretchable images (CGXCodeBlockView's code-box), not cornerRadius +
        // clipsToBounds: a masked layer is rendered offscreen on every frame while the chat scrolls.
        // The 7-pt corners and the 1-pt #10241b border lie on top, as the layer border did.
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        _box = [[UIImageView alloc] initWithImage:[CGXTheme imageForKey:@"code-box" size:CGSizeMake(17, 17) capInsets:UIEdgeInsetsMake(8, 8, 8, 8) drawing:^(CGContextRef ctx, CGRect r) {
            CGPathRef p = CGXCreateRoundedRectPath(CGRectInset(r, .5, .5), 6.5);
            CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, CGXHex(0x1b2b24).CGColor); CGContextFillPath(ctx);
            CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, CGXHex(0x10241b).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
            CGPathRelease(p);
        }]];
        [self addSubview:_box];
        // The header with the box's top corners and border; its top highlight stays under the
        // border (row 0), where the clipped layer kept it.
        _head = [[UIImageView alloc] initWithImage:[CGXTheme imageForKey:@"term-head-rounded" size:CGSizeMake(17, 27) capInsets:UIEdgeInsetsMake(0, 8, 0, 8) drawing:^(CGContextRef ctx, CGRect r) {
            CGPathRef outline = CGXCreateRoundedRectPath(CGRectMake(.5, .5, r.size.width - 1, r.size.height + 10), 6.5);
            CGPathRef clip = CGXCreateRoundedRectPath(CGRectMake(0, 0, r.size.width, r.size.height + 10), 7);
            CGContextSaveGState(ctx);
            CGContextAddPath(ctx, clip); CGContextClip(ctx);
            CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, r.size.width, 26), [NSArray arrayWithObjects:CGXHex(0x3a5045), CGXHex(0x26392f), nil], nil);
            CGContextSetFillColorWithColor(ctx, CGXHex(0x0c1a13).CGColor); CGContextFillRect(ctx, CGRectMake(0, 26, r.size.width, 1));
            CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .08).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, r.size.width, 1));
            CGContextRestoreGState(ctx);
            CGContextAddPath(ctx, outline); CGContextSetStrokeColorWithColor(ctx, CGXHex(0x10241b).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
            CGPathRelease(outline); CGPathRelease(clip);
        }]];
        [self addSubview:_head];
        _title = [[UILabel alloc] initWithFrame:CGRectZero]; _title.backgroundColor = [UIColor clearColor];
        _title.attributedText = [[[NSAttributedString alloc] initWithString:[CGXKitL(@"Terminal") uppercaseString] attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:11], NSFontAttributeName, CGXHex(0xa9c4b6), NSForegroundColorAttributeName, [NSNumber numberWithFloat:.5], NSKernAttributeName, nil]] autorelease];
        _title.shadowColor = [UIColor blackColor]; _title.shadowOffset = CGSizeMake(0, -1);
        _title.isAccessibilityElement = NO;
        [self addSubview:_title];
        _status = [[UILabel alloc] initWithFrame:CGRectZero]; _status.backgroundColor = [UIColor clearColor];
        _status.font = [UIFont boldSystemFontOfSize:11]; _status.textColor = CGXHex(0xcfe3d8); _status.textAlignment = NSTextAlignmentRight;
        _status.shadowColor = [UIColor blackColor]; _status.shadowOffset = CGSizeMake(0, -1);
        _status.isAccessibilityElement = NO;
        [self addSubview:_status];
        _lamp = [[CGXLampView alloc] initWithDiameter:7]; [self addSubview:_lamp];
        _stop = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        [_stop setBackgroundImage:CGXStopImage(NO) forState:UIControlStateNormal];
        [_stop setBackgroundImage:CGXStopImage(YES) forState:UIControlStateHighlighted];
        [_stop setTitle:CGXKitL(@"Stop") forState:UIControlStateNormal];
        _stop.titleLabel.font = [UIFont boldSystemFontOfSize:11];
        _stop.titleLabel.shadowOffset = CGSizeMake(0, -1); [_stop setTitleShadowColor:CGXHexA(0x000000, .4) forState:UIControlStateNormal];
        _stop.accessibilityLabel = CGXKitL(@"Stop the command");
        [_stop addTarget:self action:@selector(tapStop) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_stop];
        _body = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        // The body sits inside the 1-pt border; its highlight keeps the box's inner bottom corners (6 pt).
        [_body setBackgroundImage:[CGXTheme imageForKey:@"cx-term-hl-rounded" size:CGSizeMake(15, 15) capInsets:UIEdgeInsetsMake(7, 7, 7, 7) drawing:^(CGContextRef ctx, CGRect r) {
            CGPathRef p = CGXCreateRoundedRectPath(CGRectMake(0, -10, r.size.width, r.size.height + 10), 6);
            CGContextAddPath(ctx, p); CGContextSetFillColorWithColor(ctx, CGXHex(0x23382e).CGColor); CGContextFillPath(ctx);
            CGPathRelease(p);
        }] forState:UIControlStateHighlighted];
        [_body addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
        _body.isAccessibilityElement = YES; _body.accessibilityTraits = UIAccessibilityTraitButton | UIAccessibilityTraitStaticText;
        [self addSubview:_body];
        _text = [[CGXTextStackView alloc] initWithFrame:CGRectZero]; _text.userInteractionEnabled = NO;
        [_body addSubview:_text];
        [self refresh];
    }
    return self;
}
- (void)dealloc { _dying = YES; [_command release]; [_outputLines release]; [_box release]; [_head release]; [_title release]; [_status release]; [_lamp release]; [_stop release]; [_body release]; [_text release]; [super dealloc]; }

- (NSArray *)shownLines {
    if (!_expanded) return [NSArray array];
    NSUInteger n = _outputLines.count;
    return n > CGX_TERM_MAX ? [_outputLines subarrayWithRange:NSMakeRange(n - CGX_TERM_MAX, CGX_TERM_MAX)] : (_outputLines ? _outputLines : [NSArray array]);
}
- (NSUInteger)hiddenCount { NSUInteger n = _outputLines.count; return _expanded && n > CGX_TERM_MAX ? n - CGX_TERM_MAX : 0; }
- (NSString *)shownCommand {
    NSString *c = _command ? _command : @"";
    if (_expanded) return c;
    NSString *line = [[[c componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
    NSUInteger fit = _lineChars > 3 ? _lineChars - 3 : 1; // «$ » and «…»
    if (line.length <= fit + 1 && line.length == c.length) return line;
    if (line.length <= fit + 1) return [line stringByAppendingString:@"…"];
    NSRange r = [line rangeOfComposedCharacterSequenceAtIndex:fit];
    return [[line substringToIndex:r.location] stringByAppendingString:@"…"];
}
- (BOOL)expandable { return _expanded || _outputLines.count || ![[self shownCommand] isEqualToString:(_command ? _command : @"")]; }
// Characters of the code font per body line at this width; a change re-cuts the line.
- (void)fitWidth:(CGFloat)width {
    CGFloat advance = [@"M" sizeWithFont:[CGXCodeBlockView codeFont]].width;
    NSUInteger n = advance > 0 ? (NSUInteger)floor(MAX(0, width - 20) / advance) : 36;
    if (n && n != _lineChars) { _lineChars = n; if (!_expanded) [self refresh]; }
}

- (NSAttributedString *)bodyText {
    UIFont *font = [CGXCodeBlockView codeFont];
    NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
    ps.minimumLineHeight = 16; ps.maximumLineHeight = 16; ps.lineBreakMode = NSLineBreakByCharWrapping;
    NSDictionary *base = [NSDictionary dictionaryWithObjectsAndKeys:font, NSFontAttributeName, CGXHex(0xd8efe2), NSForegroundColorAttributeName, ps, NSParagraphStyleAttributeName, nil];
    NSMutableParagraphStyle *single = [[ps mutableCopy] autorelease]; single.lineBreakMode = NSLineBreakByClipping;
    NSMutableDictionary *oneLine = [[base mutableCopy] autorelease]; [oneLine setObject:single forKey:NSParagraphStyleAttributeName];
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
    NSMutableDictionary *prompt = [[base mutableCopy] autorelease]; [prompt setObject:CGXHex(0x7fdcab) forKey:NSForegroundColorAttributeName];
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:@"$ " attributes:prompt] autorelease]];
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[self shownCommand] attributes:(_expanded ? base : oneLine)] autorelease]];
    NSUInteger hidden = [self hiddenCount];
    if (hidden && _expanded) {
        NSMutableDictionary *dim = [[base mutableCopy] autorelease]; [dim setObject:CGXHex(0x7c958a) forKey:NSForegroundColorAttributeName];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:[NSString stringWithFormat:CGXKitL(@"… %lu earlier lines"), (unsigned long)hidden]] attributes:dim] autorelease]];
    }
    NSArray *shown = [self shownLines];
    if (shown.count) [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:[shown componentsJoinedByString:@"\n"]] attributes:base] autorelease]];
    if (hidden && !_expanded) {
        NSMutableDictionary *dim = [[base mutableCopy] autorelease]; [dim setObject:CGXHex(0x7c958a) forKey:NSForegroundColorAttributeName];
        [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[@"\n" stringByAppendingString:[NSString stringWithFormat:CGXKitL(@"… %lu more lines"), (unsigned long)hidden]] attributes:dim] autorelease]];
    }
    return s;
}

- (NSString *)statusText {
    if (_state == CGXTerminalRunning) return CGXKitL(@"running");
    NSString *s = [NSString stringWithFormat:CGXKitL(@"exit %ld"), (long)_exitCode];
    if (_duration >= 0) s = [s stringByAppendingFormat:@" · %@", [NSString stringWithFormat:CGXKitL(@"%@ s"), [NSString localizedStringWithFormat:@"%.1f", _duration]]];
    if (_stopped) s = [s stringByAppendingFormat:@" · %@", CGXKitL(@"stopped")];
    return s;
}

- (void)refresh {
    _status.text = [self statusText];
    _lamp.state = _state == CGXTerminalRunning ? CGXLampBusy : (_exitCode == 0 ? CGXLampOK : CGXLampError);
    _stop.hidden = !(_state == CGXTerminalRunning && _stopAvailable);
    _text.attributedText = [self bodyText];
    NSString *out = [[self shownLines] componentsJoinedByString:@"\n"];
    _body.accessibilityLabel = [NSString stringWithFormat:@"%@: %@. %@", CGXKitL(@"Command"), _command ? _command : @"", [self statusText]];
    _body.accessibilityValue = out;
    _body.accessibilityHint = [self expandable] ? (_expanded ? CGXKitL(@"Shows only the last lines") : CGXKitL(@"Shows more output")) : nil;
    [self setNeedsLayout];
}
- (void)changed { [self refresh]; if ([_delegate respondsToSelector:@selector(terminalPartDidChangeHeight:)]) [_delegate terminalPartDidChangeHeight:self]; }

- (void)setCommand:(NSString *)c { if ([c isEqualToString:_command]) return; [_command release]; _command = [c copy]; [self changed]; }
- (void)setOutputLines:(NSArray *)l { if ([l isEqualToArray:_outputLines]) return; [_outputLines release]; _outputLines = [l copy]; [self changed]; }
- (void)setState:(CGXTerminalState)s { _state = s; [self refresh]; }
- (void)setExitCode:(NSInteger)c { _exitCode = c; [self refresh]; }
- (void)setDuration:(NSTimeInterval)d { _duration = d; [self refresh]; }
- (void)setStopped:(BOOL)s { _stopped = s; [self refresh]; }
- (void)setStopAvailable:(BOOL)s { _stopAvailable = s; [self refresh]; }
- (void)setExpanded:(BOOL)e { if (e == _expanded) return; _expanded = e; [self changed]; }

- (CGFloat)heightForWidth:(CGFloat)width { [self fitWidth:width]; return CGX_TERM_HEAD + 8 + ceil([_text heightForWidth:width - 20]) + 8; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_dying) return;
    CGFloat w = self.bounds.size.width, sx = w - 8;
    [self fitWidth:w];
    _box.frame = self.bounds;
    _head.frame = CGRectMake(0, 0, w, CGX_TERM_HEAD);
    if (!_stop.hidden) { CGFloat bw = MAX(44, [_stop.currentTitle sizeWithFont:_stop.titleLabel.font].width + 16); _stop.frame = CGRectMake(w - 6 - bw, 4, bw, 19); sx = w - 6 - bw - 8; }
    CGFloat stw = [_status.text sizeWithFont:_status.font].width;
    _status.frame = CGRectMake(sx - stw, 0, stw, 26);
    _lamp.center = CGPointMake(sx - stw - 8, 13.5);
    _title.frame = CGRectMake(8, 0, MAX(0, sx - stw - 20 - 8), 26);
    _body.frame = CGRectMake(1, CGX_TERM_HEAD, MAX(0, w - 2), MAX(0, self.bounds.size.height - CGX_TERM_HEAD - 1)); // inside the border
    _text.frame = CGRectMake(9, 8, w - 20, ceil([_text heightForWidth:w - 20]));
}

- (void)tapStop { if ([_delegate respondsToSelector:@selector(terminalPartDidTapStop:)]) [_delegate terminalPartDidTapStop:self]; }
- (void)toggle { if ([self expandable]) self.expanded = !_expanded; }
@end
