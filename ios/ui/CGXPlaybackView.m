#import "CGXPlaybackView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXProgressView.h"
#import "CGXSegmentedControl.h"

static const double kRCRates[4] = { .5, 1, 1.5, 2 };

@interface CGXPlaybackView () { UIImageView *_tile; UILabel *_name, *_time, *_note; CGXProgressView *_bar; CGXButton *_play, *_stop; CGXSegmentedControl *_rates; NSString *_title, *_failure; }
@end

@implementation CGXPlaybackView
@synthesize state = _state, position = _position, duration = _duration, rate = _rate, rateAvailable = _rateAvailable, busy = _busy, playButton = _play, stopButton = _stop;

+ (NSString *)timeText:(NSTimeInterval)s {
    if (!(s >= 0) || s > 359999) s = 0;
    NSUInteger t = (NSUInteger)floor(s);
    return [NSString stringWithFormat:@"%lu:%02lu", (unsigned long)(t / 60), (unsigned long)(t % 60)];
}
- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.fillTop = 0xffffff; self.fillBottom = 0xf1f5f3; _rate = 1; _rateAvailable = YES;
        _tile = [[UIImageView alloc] initWithFrame:CGRectMake(10, 10, 29, 31)];
        [self addSubview:_tile];
        _name = [[self labelWithRole:CGXPartTextTitle font:[UIFont boldSystemFontOfSize:14]] retain];
        _name.lineBreakMode = NSLineBreakByTruncatingMiddle;
        _time = [[self labelWithRole:CGXPartTextSecondary font:[UIFont systemFontOfSize:12]] retain];
        _note = [[self labelWithRole:CGXPartTextSecondary font:[UIFont systemFontOfSize:12]] retain];
        _note.numberOfLines = 0;
        _bar = [[CGXProgressView alloc] initWithFrame:CGRectMake(0, 0, 100, 6)];
        [self addSubview:_bar];
        _play = [[CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Listen")] retain];
        _stop = [[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Stop")] retain];
        [_play addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
        [_stop addTarget:self action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_play]; [self addSubview:_stop];
        _rates = [[CGXSegmentedControl alloc] initWithItems:[NSArray arrayWithObjects:CGXKitL(@"0.5×"), CGXKitL(@"1×"), CGXKitL(@"1.5×"), CGXKitL(@"2×"), nil] style:CGXSegmentedLight];
        [_rates addTarget:self action:@selector(rateChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_rates];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [_tile release]; [_name release]; [_time release]; [_note release]; [_bar release]; [_play release]; [_stop release]; [_rates release]; [_title release]; [_failure release]; [super dealloc]; }

- (NSString *)title { return _title; }
- (void)setTitle:(NSString *)t { [_title release]; _title = [t copy]; [self refresh]; }
- (NSString *)failureText { return _failure; }
- (void)setFailureText:(NSString *)t { [_failure release]; _failure = [t copy]; [self refresh]; }
- (void)setState:(CGXPlaybackState)s { _state = s; [self refresh]; }
- (void)setPosition:(NSTimeInterval)p { _position = p; [self refresh]; }
- (void)setDuration:(NSTimeInterval)d { _duration = d; [self refresh]; }
- (void)setRate:(double)r { _rate = r; [self refresh]; }
- (void)setRateAvailable:(BOOL)v { _rateAvailable = v; [self refresh]; [self notifyHeightChange]; }
- (void)setBusy:(BOOL)b { _busy = b; [self refresh]; }

- (void)refresh {
    BOOL failed = _state == CGXPlaybackFailed, playing = _state == CGXPlaybackPlaying;
    _tile.image = [CGXGlyph tileNamed:@"speaker" color:(failed ? CGXTileGray : CGXTileGreen) size:29];
    _name.text = _title.length ? _title : CGXKitL(@"Audio");
    NSString *state = playing ? CGXKitL(@"Playing") : _state == CGXPlaybackPaused ? CGXKitL(@"Pause") : _state == CGXPlaybackStopped ? CGXKitL(@"Stopped") : failed ? CGXKitL(@"Error") : CGXKitL(@"Ready to play");
    _time.text = [NSString stringWithFormat:@"%@ / %@ · %@", [CGXPlaybackView timeText:_position], [CGXPlaybackView timeText:_duration], state];
    [_bar setProgress:(_duration > 0 ? MAX(0, MIN(1, _position / _duration)) : 0) animated:NO];
    if (failed) { _play.style = CGXButtonStylePillGo; [_play setTitle:CGXKitL(@"Retry") forState:UIControlStateNormal]; }
    else if (playing) { _play.style = CGXButtonStylePill; [_play setTitle:CGXKitL(@"Pause") forState:UIControlStateNormal]; }
    else { _play.style = CGXButtonStylePillGo; [_play setTitle:(_state == CGXPlaybackPaused ? CGXKitL(@"Resume") : CGXKitL(@"Listen")) forState:UIControlStateNormal]; }
    [_play sizeToFit]; [_stop sizeToFit];
    _play.enabled = !_busy; _stop.enabled = !_busy && (playing || _state == CGXPlaybackPaused);
    _stop.hidden = failed;
    NSInteger sel = -1; for (NSInteger i = 0; i < 4; i++) if (fabs(kRCRates[i] - _rate) < .01) sel = i;
    _rates.selectedSegmentIndex = sel; _rates.hidden = !_rateAvailable || failed; _rates.userInteractionEnabled = !_busy;
    _note.text = failed ? (_failure.length ? _failure : CGXKitL(@"Could not play.")) : nil; _note.hidden = !failed;
    _note.textColor = failed ? [CGXTheme errorInkColor] : _note.textColor;
    _play.accessibilityHint = playing ? nil : CGXKitL(@"Plays the file saved on this iPhone");
    _time.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"Position %@ of %@"), [CGXPlaybackView timeText:_position], [CGXPlaybackView timeText:_duration]];
    _bar.isAccessibilityElement = NO;
    [self setNeedsLayout]; [self setNeedsDisplay];
}
- (void)playTapped {
    id d = self.delegate;
    if (_state == CGXPlaybackFailed) { if ([d respondsToSelector:@selector(playbackViewDidTapRetry:)]) [d playbackViewDidTapRetry:self]; }
    else if (_state == CGXPlaybackPlaying) { if ([d respondsToSelector:@selector(playbackViewDidTapPause:)]) [d playbackViewDidTapPause:self]; }
    else if ([d respondsToSelector:@selector(playbackViewDidTapPlay:)]) [d playbackViewDidTapPlay:self];
}
- (void)stopTapped { id d = self.delegate; if ([d respondsToSelector:@selector(playbackViewDidTapStop:)]) [d playbackViewDidTapStop:self]; }
- (void)rateChanged {
    NSInteger i = _rates.selectedSegmentIndex; if (i < 0 || i > 3) return;
    id d = self.delegate; if ([d respondsToSelector:@selector(playbackView:didChooseRate:)]) [d playbackView:self didChooseRate:kRCRates[i]];
    [self refresh]; // the check follows the caller's reported rate
}
- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 9;
    if (apply) { _name.frame = CGRectMake(48, y, w - 58, 18); _time.frame = CGRectMake(48, y + 18, w - 58, 15); }
    y = 27 + 15 + 6;
    if (apply) _bar.frame = CGRectMake(48, y, w - 58, 6);
    y += 6 + 8;
    if (!_note.hidden) { CGFloat h = CGXMeasureText(_note.text, _note.font, w - 58).height; if (apply) _note.frame = CGRectMake(48, y, w - 58, h); y += h + 6; }
    if (apply) {
        CGFloat x = 48;
        _play.frame = CGRectMake(x, y, MAX(70, _play.frame.size.width), 26); x += _play.frame.size.width + 6;
        _stop.frame = CGRectMake(x, y, MAX(52, _stop.frame.size.width), 26);
    }
    y += 26 + 8;
    if (!_rates.hidden) { if (apply) _rates.frame = CGRectMake(48, y, w - 58, [CGXSegmentedControl height]); y += [CGXSegmentedControl height] + 9; }
    return y;
}
@end
