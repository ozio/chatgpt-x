#import "CGXBottomRefreshView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

static const CGFloat CGXBottomRefreshHeight = 52, CGXBottomRefreshTrigger = 60;

@interface CGXBottomRefreshView () {
    UIScrollView *_scroll; // not retained: the owner keeps both
    UILabel *_label;
    UIImageView *_arrow;
    UIActivityIndicatorView *_spinner;
    BOOL _armed, _refreshing;
    CGFloat _baseBottomInset;
}
@end

@implementation CGXBottomRefreshView
@synthesize refreshing = _refreshing;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.hidden = YES;
        _arrow = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 16, 16)];
        [self addSubview:_arrow];
        _label = [[UILabel alloc] initWithFrame:CGRectZero];
        _label.backgroundColor = [UIColor clearColor];
        _label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_label];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
        _spinner.hidesWhenStopped = YES;
        [self addSubview:_spinner];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = CGXKitL(@"Refreshes this conversation and its title");
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(refreshLook) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(refreshLook) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [self refreshLook];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_label release]; [_arrow release]; [_spinner release]; [super dealloc]; }

- (void)refreshLook {
    UIFont *body = [CGXTheme bodyFont];
    _label.font = [UIFont boldSystemFontOfSize:MAX(12, body.pointSize - 3)];
    _label.textColor = [CGXTheme engravedTextColor];
    _label.shadowColor = [CGXTheme engravedShadowColor];
    _label.shadowOffset = [CGXTheme engravedShadowOffset];
    _arrow.image = [CGXGlyph imageNamed:@"up" size:16 color:[CGXTheme engravedTextColor]];
    _spinner.activityIndicatorViewStyle = [CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray;
    [self updateTitle];
}

- (void)updateTitle {
    NSString *t = _refreshing ? CGXKitL(@"Refreshing…") : _armed ? CGXKitL(@"Release to refresh") : CGXKitL(@"Pull up to refresh");
    if (![_label.text isEqualToString:t]) { _label.text = t; [self setNeedsLayout]; }
    self.accessibilityLabel = _refreshing ? t : CGXKitL(@"Refresh");
    self.accessibilityTraits = UIAccessibilityTraitButton | (self.enabled && !_refreshing ? 0 : UIAccessibilityTraitNotEnabled);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize ts = [_label.text sizeWithFont:_label.font];
    CGFloat w = self.bounds.size.width, iconW = 16 + 8, total = ceil(ts.width) + iconW, x = floor((w - total) / 2), mid = 26;
    _arrow.center = CGPointMake(x + 8, mid);
    _spinner.center = _arrow.center;
    _label.frame = CGRectMake(x + iconW, floor(mid - ts.height / 2), ceil(ts.width), ceil(ts.height));
}

#pragma mark Scroll view

- (void)attachToScrollView:(UIScrollView *)scrollView {
    if (_scroll == scrollView) return;
    [self removeFromSuperview];
    _scroll = scrollView;
    if (scrollView) [scrollView addSubview:self];
}

// The end of the content without our refreshing room: where a pull starts.
- (CGFloat)contentEnd:(UIScrollView *)s {
    CGFloat bottomInset = _refreshing ? _baseBottomInset : s.contentInset.bottom;
    return MAX(s.contentSize.height, s.bounds.size.height - s.contentInset.top - bottomInset);
}
- (CGFloat)pullDistance:(UIScrollView *)s {
    CGFloat bottomInset = _refreshing ? _baseBottomInset : s.contentInset.bottom;
    return s.contentOffset.y + s.bounds.size.height - bottomInset - [self contentEnd:s];
}

- (void)setArmed:(BOOL)armed {
    if (armed == _armed) return;
    _armed = armed;
    [UIView animateWithDuration:.2 animations:^{ _arrow.transform = armed ? CGAffineTransformMakeRotation(M_PI) : CGAffineTransformIdentity; }];
    [self updateTitle];
}

- (void)scrollViewDidScroll:(UIScrollView *)s {
    if (s != _scroll) return;
    CGFloat pull = [self pullDistance:s];
    BOOL visible = _refreshing || (self.enabled && pull > 0);
    if (self.hidden == visible) self.hidden = !visible;
    if (!visible) return;
    CGRect f = CGRectMake(0, [self contentEnd:s], s.bounds.size.width, CGXBottomRefreshHeight);
    if (!CGRectEqualToRect(self.frame, f)) self.frame = f;
    if (_refreshing) return;
    self.alpha = MIN(1, pull / 40);
    if (s.isDragging) [self setArmed:pull >= CGXBottomRefreshTrigger];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)s {
    if (s != _scroll || _refreshing) return;
    BOOL go = self.enabled && [self pullDistance:s] >= CGXBottomRefreshTrigger;
    [self setArmed:NO];
    if (go) { [self beginRefreshing]; [self sendActionsForControlEvents:UIControlEventValueChanged]; }
}

- (void)beginRefreshing {
    if (_refreshing || !_scroll) return;
    _refreshing = YES;
    _baseBottomInset = _scroll.contentInset.bottom;
    _arrow.hidden = YES; [_spinner startAnimating];
    self.alpha = 1; self.hidden = NO;
    [self updateTitle];
    UIScrollView *s = _scroll;
    UIEdgeInsets inset = s.contentInset; inset.bottom = _baseBottomInset + CGXBottomRefreshHeight;
    CGPoint offset = s.contentOffset;
    [UIView animateWithDuration:.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ s.contentInset = inset; s.contentOffset = offset; } completion:nil];
    [self scrollViewDidScroll:s];
}

- (void)endRefreshing {
    if (!_refreshing) return;
    _refreshing = NO;
    [_spinner stopAnimating]; _arrow.hidden = NO; _arrow.transform = CGAffineTransformIdentity;
    [self updateTitle];
    UIScrollView *s = _scroll;
    if (!s) { self.hidden = YES; return; }
    UIEdgeInsets inset = s.contentInset; inset.bottom = _baseBottomInset;
    [UIView animateWithDuration:.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ s.contentInset = inset; self.alpha = 0; } completion:^(BOOL done) { (void)done; if (!_refreshing) { self.hidden = YES; self.alpha = 1; } }];
}

- (void)setEnabled:(BOOL)enabled { if (enabled == self.enabled) return; [super setEnabled:enabled]; if (!enabled) [self setArmed:NO]; [self updateTitle]; }

- (BOOL)accessibilityActivate {
    if (!self.enabled || _refreshing) return NO;
    [self beginRefreshing]; [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}
@end
