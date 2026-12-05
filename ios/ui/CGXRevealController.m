#import "CGXRevealController.h"
#import "CGXTheme.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

@interface CGXRevealController () <UIGestureRecognizerDelegate> {
    UIViewController *_front, *_drawer;
    UIView *_frontContainer, *_catcher, *_divider;
    UIPanGestureRecognizer *_barPan;
    CGFloat _panStart;
    BOOL _open, _lastPinned;
}
@end

NSString *const CGXRevealControllerWillOpenDrawerNotification = @"CGXRevealControllerWillOpenDrawer";
NSString *const CGXRevealControllerLayoutDidChangeNotification = @"CGXRevealControllerLayoutDidChange";

@implementation CGXRevealController
@synthesize frontViewController = _front, drawerViewController = _drawer, drawerWidth = _drawerWidth;

- (id)initWithFrontViewController:(UIViewController *)front drawerViewController:(UIViewController *)drawer {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _front = [front retain];
        _drawer = [drawer retain];
        _drawerWidth = CGXIsPad() ? 320 : 270;
    }
    return self;
}

- (void)dealloc {
    [_front release]; [_drawer release]; [_frontContainer release]; [_catcher release]; [_divider release]; [_barPan release];
    [super dealloc];
}

- (BOOL)isMasterPinned {
    if (!CGXIsPad()) return NO;
    CGSize sz = self.isViewLoaded ? self.view.bounds.size : [UIScreen mainScreen].bounds.size;
    return sz.width > sz.height;
}

- (void)loadView {
    UIView *v = [[[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame] autorelease];
    v.backgroundColor = [UIColor blackColor];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _frontContainer = [[UIView alloc] initWithFrame:self.view.bounds];
    _frontContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _frontContainer.backgroundColor = [UIColor blackColor];
    if (!CGXIsPad()) {
        // iPhone: box-shadow: -3px 0 10px rgba(0,0,0,.55)
        _frontContainer.layer.shadowColor = [UIColor blackColor].CGColor;
        _frontContainer.layer.shadowOpacity = .55;
        _frontContainer.layer.shadowOffset = CGSizeMake(-3, 0);
        _frontContainer.layer.shadowRadius = 5;
    }

    _catcher = [[UIView alloc] initWithFrame:_frontContainer.bounds];
    _catcher.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _catcher.hidden = YES;
    [_catcher addGestureRecognizer:[[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(closeTap)] autorelease]];
    [_catcher addGestureRecognizer:[[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)] autorelease]];
    _catcher.isAccessibilityElement = YES;
    _catcher.accessibilityLabel = CGXKitL(@"Close menu");
    _catcher.accessibilityTraits = UIAccessibilityTraitButton;

    [self addChildViewController:_drawer];
    _drawer.view.frame = CGRectMake(0, 0, _drawerWidth, self.view.bounds.size.height);
    _drawer.view.autoresizingMask = UIViewAutoresizingFlexibleHeight;

    if (CGXIsPad()) {
        // iPad: master sits ABOVE detail (portrait slide-over like iOS 5.1+ UISplitViewController),
        // with a 1-pt black split divider in landscape.
        [self.view addSubview:_frontContainer];
        _divider = [[UIView alloc] initWithFrame:CGRectMake(_drawerWidth, 0, 1, self.view.bounds.size.height)];
        _divider.backgroundColor = [UIColor blackColor];
        _divider.autoresizingMask = UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:_divider];
        [self.view addSubview:_drawer.view];
        _drawer.view.layer.shadowColor = [UIColor blackColor].CGColor;
        _drawer.view.layer.shadowOffset = CGSizeMake(2, 0);
        _drawer.view.layer.shadowRadius = 7;
    } else {
        [self.view addSubview:_drawer.view];
        [self.view addSubview:_frontContainer];
    }
    [_drawer didMoveToParentViewController:self];

    [self installFront:_front];
    _lastPinned = [self isMasterPinned];
    [self layoutForSplitState:NO];
    if (!CGXIsPad()) [self setUnderlayVisible:NO];
}

- (void)setUnderlayVisible:(BOOL)visible {
    if (CGXIsPad()) return;
    _drawer.view.hidden = !visible;
    _frontContainer.layer.shadowOpacity = visible ? .55 : 0;
}

- (void)layoutForSplitState:(BOOL)notify {
    CGSize sz = self.view.bounds.size;
    if (!CGXIsPad()) {
        _drawer.view.frame = CGRectMake(0, 0, _drawerWidth, sz.height);
        _frontContainer.frame = CGRectMake(_open ? _drawerWidth : 0, 0, sz.width, sz.height);
        _frontContainer.layer.shadowPath = [UIBezierPath bezierPathWithRect:_frontContainer.bounds].CGPath;
        return;
    }
    BOOL pinned = sz.width > sz.height;
    if (pinned) {
        _open = NO;
        _divider.alpha = 1;
        _divider.frame = CGRectMake(_drawerWidth, 0, 1, sz.height);
        _drawer.view.hidden = NO;
        _drawer.view.frame = CGRectMake(0, 0, _drawerWidth, sz.height);
        _drawer.view.layer.shadowOpacity = 0;
        _drawer.view.accessibilityElementsHidden = NO;
        _frontContainer.frame = CGRectMake(_drawerWidth + 1, 0, MAX(0, sz.width - _drawerWidth - 1), sz.height);
        _catcher.hidden = YES;
        _front.view.userInteractionEnabled = YES;
        _front.view.accessibilityElementsHidden = NO;
    } else {
        _frontContainer.frame = CGRectMake(0, 0, sz.width, sz.height);
        _drawer.view.hidden = !_open;
        _drawer.view.frame = CGRectMake(_open ? 0 : -_drawerWidth - 12, 0, _drawerWidth, sz.height);
        // The divider rides the column's edge and fades (alpha, not hidden, so a
        // rotation animates it with the column instead of leaving it in place).
        _divider.frame = CGRectMake(CGRectGetMaxX(_drawer.view.frame), 0, 1, sz.height);
        _divider.alpha = 0;
        _drawer.view.layer.shadowOpacity = _open ? .65 : 0;
        _drawer.view.layer.shadowPath = [UIBezierPath bezierPathWithRect:_drawer.view.bounds].CGPath;
        _drawer.view.accessibilityElementsHidden = !_open;
        _catcher.hidden = !_open;
        _front.view.userInteractionEnabled = !_open;
        _front.view.accessibilityElementsHidden = _open;
    }
    if (notify && pinned != _lastPinned) {
        _lastPinned = pinned;
        if (pinned) [[NSNotificationCenter defaultCenter] postNotificationName:CGXRevealControllerWillOpenDrawerNotification object:self];
        [[NSNotificationCenter defaultCenter] postNotificationName:CGXRevealControllerLayoutDidChangeNotification object:self];
    } else {
        _lastPinned = pinned;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutForSplitState:YES];
}

- (void)installFront:(UIViewController *)front {
    [self addChildViewController:front];
    front.view.frame = _frontContainer.bounds;
    front.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_frontContainer addSubview:front.view];
    [_frontContainer addSubview:_catcher];
    [front didMoveToParentViewController:self];
    [_barPan.view removeGestureRecognizer:_barPan];
    [_barPan release];
    _barPan = nil;
    if (!CGXIsPad()) {
        _barPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
        UIView *target = [front isKindOfClass:[UINavigationController class]] ? [(UINavigationController *)front navigationBar] : front.view;
        [target addGestureRecognizer:_barPan];
    }
}

- (void)setFrontViewController:(UIViewController *)front closeDrawer:(BOOL)close {
    if (front != _front) {
        [_front willMoveToParentViewController:nil];
        [_front.view removeFromSuperview];
        [_front removeFromParentViewController];
        [_front release];
        _front = [front retain];
        if (self.isViewLoaded) [self installFront:_front];
    }
    if (close) [self setDrawerOpen:NO animated:YES];
}

- (BOOL)isDrawerOpen { return CGXIsPad() ? ([self isMasterPinned] || _open) : _open; }

- (void)placeFront:(CGFloat)x { CGRect f = _frontContainer.frame; f.origin.x = x; _frontContainer.frame = f; }

- (void)setDrawerOpen:(BOOL)open animated:(BOOL)animated {
    if (CGXIsPad()) {
        if ([self isMasterPinned]) { _open = NO; return; }
        if (open && !_open) [[NSNotificationCenter defaultCenter] postNotificationName:CGXRevealControllerWillOpenDrawerNotification object:self];
        _open = open;
        _catcher.hidden = !open;
        _front.view.userInteractionEnabled = !open;
        _front.view.accessibilityElementsHidden = open;
        _drawer.view.accessibilityElementsHidden = !open;
        CGFloat h = self.view.bounds.size.height;
        if (open) {
            _drawer.view.hidden = NO;
            _drawer.view.layer.shadowOpacity = .65;
            _drawer.view.layer.shadowPath = [UIBezierPath bezierPathWithRect:CGRectMake(0, 0, _drawerWidth, h)].CGPath;
            [_front.view endEditing:YES];
        }
        void (^move)(void) = ^{
            _drawer.view.frame = CGRectMake(open ? 0 : -_drawerWidth - 12, 0, _drawerWidth, h);
        };
        if (animated) {
            [UIView animateWithDuration:.3 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:move completion:^(BOOL done) {
                (void)done;
                if (!_open && ![self isMasterPinned]) { _drawer.view.hidden = YES; _drawer.view.layer.shadowOpacity = 0; }
            }];
        } else {
            move();
            if (!open) { _drawer.view.hidden = YES; _drawer.view.layer.shadowOpacity = 0; }
        }
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
        return;
    }
    if (open && !_open && _frontContainer.frame.origin.x == 0) [[NSNotificationCenter defaultCenter] postNotificationName:CGXRevealControllerWillOpenDrawerNotification object:self];
    _open = open;
    _catcher.hidden = !open;
    _front.view.userInteractionEnabled = !open;
    _front.view.accessibilityElementsHidden = open;
    _drawer.view.accessibilityElementsHidden = !open;
    void (^move)(void) = ^{ [self placeFront:open ? _drawerWidth : 0]; };
    if (open) [self setUnderlayVisible:YES];
    if (animated) [UIView animateWithDuration:.3 delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState animations:move completion:^(BOOL done) { (void)done; if (!_open && _frontContainer.frame.origin.x == 0) [self setUnderlayVisible:NO]; }];
    else { move(); if (!open) [self setUnderlayVisible:NO]; }
    if (open) [_front.view endEditing:YES];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
}

- (IBAction)toggleDrawer:(id)sender { [self setDrawerOpen:!_open animated:YES]; }
- (void)closeTap { [self setDrawerOpen:NO animated:YES]; }

- (void)pan:(UIPanGestureRecognizer *)g {
    if (CGXIsPad()) {
        if ([self isMasterPinned]) return;
        CGFloat tx = [g translationInView:self.view].x;
        CGFloat h = self.view.bounds.size.height;
        switch (g.state) {
            case UIGestureRecognizerStateBegan: _panStart = _drawer.view.frame.origin.x; break;
            case UIGestureRecognizerStateChanged:
                _drawer.view.frame = CGRectMake(MIN(0, MAX(-_drawerWidth, _panStart + tx)), 0, _drawerWidth, h);
                break;
            case UIGestureRecognizerStateEnded:
            case UIGestureRecognizerStateCancelled: {
                CGFloat vx = [g velocityInView:self.view].x, x = _drawer.view.frame.origin.x;
                BOOL open = fabs(vx) > 300 ? vx > 0 : x > -_drawerWidth / 2;
                [self setDrawerOpen:open animated:YES];
                break;
            }
            default: break;
        }
        return;
    }
    CGFloat tx = [g translationInView:self.view].x;
    switch (g.state) {
        case UIGestureRecognizerStateBegan:
            _panStart = _frontContainer.frame.origin.x;
            [self setUnderlayVisible:YES];
            if (!_open) { [_front.view endEditing:YES]; [[NSNotificationCenter defaultCenter] postNotificationName:CGXRevealControllerWillOpenDrawerNotification object:self]; }
            break;
        case UIGestureRecognizerStateChanged: [self placeFront:MIN(_drawerWidth, MAX(0, _panStart + tx))]; break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat vx = [g velocityInView:self.view].x, x = _frontContainer.frame.origin.x;
            BOOL open = fabs(vx) > 300 ? vx > 0 : x > _drawerWidth / 2;
            [self setDrawerOpen:open animated:YES];
            break;
        }
        default: break;
    }
}

- (BOOL)shouldAutorotate { return CGXIsPad(); }
- (NSUInteger)supportedInterfaceOrientations { return CGXIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait; }
@end

@implementation UIViewController (CGXReveal)
- (CGXRevealController *)rc_revealController {
    UIViewController *vc = self.parentViewController;
    while (vc && ![vc isKindOfClass:[CGXRevealController class]]) vc = vc.parentViewController;
    return (CGXRevealController *)vc;
}
@end
