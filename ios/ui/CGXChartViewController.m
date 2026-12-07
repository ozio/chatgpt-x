#import "CGXChartViewController.h"
#import "CGXChartView.h"
#import <QuartzCore/QuartzCore.h>
#import "CGXTheme.h"

NSString *const CGXChartViewStateDidChangeNotification = @"CGXChartViewStateDidChangeNotification";
NSString *const CGXChartTokenKey = @"cgxChartToken";

@implementation CGXChartViewController {
    NSDictionary *_chart;
    UIScrollView *_scroll;
    UIView *_card;
    CGXChartView *_view;
}
@synthesize chart = _chart;

+ (UINavigationController *)navigationControllerWithChart:(NSDictionary *)chart title:(NSString *)title {
    CGXChartViewController *c = [[[self alloc] initWithChart:chart title:title] autorelease];
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:c] autorelease];
    [CGXTheme styleNavigationBar:nav.navigationBar variant:CGXBarVariantJade];
    return nav;
}
- (id)initWithChart:(NSDictionary *)chart title:(NSString *)title {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _chart = [chart copy];
        self.title = title.length ? title : CGXKitL(@"Chart");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_chart release]; [_scroll release]; [_card release]; [_view release];
    [super dealloc];
}
- (void)loadView {
    _scroll = [[UIScrollView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    _scroll.alwaysBounceVertical = YES;
    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius = 8; _card.layer.borderWidth = 1;
    _view = [[CGXChartView alloc] initWithFrame:CGRectZero];
    _view.chart = _chart;
    [_card addSubview:_view]; [_scroll addSubview:_card];
    self.view = _scroll;
    [self themeChanged];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXKitL(@"Done") style:UIBarButtonItemStyleDone target:self action:@selector(done)] autorelease];
}
- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    NSString *token = [_chart[CGXChartTokenKey] isKindOfClass:[NSString class]] ? _chart[CGXChartTokenKey] : nil;
    if (token) [[NSNotificationCenter defaultCenter] postNotificationName:CGXChartViewStateDidChangeNotification object:self userInfo:@{CGXChartTokenKey: token, @"viewState": _view.viewState ?: @{}}];
}
- (void)themeChanged {
    _scroll.backgroundColor = [CGXTheme contentBackgroundColor];
    _card.backgroundColor = [CGXTheme cardColor]; _card.layer.borderColor = [CGXTheme cardStrokeColor].CGColor;
    [_view setNeedsDisplay];
}
// The chart takes the whole width (in landscape too), so its labels and points spread out
// more than in the answer.
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat m = 12, w = _scroll.bounds.size.width - 2 * m, inner = w - 2 * m;
    CGFloat h = [_view heightForWidth:inner];
    _view.frame = CGRectMake(m, m, inner, h);
    _card.frame = CGRectMake(m, m, w, h + 2 * m);
    _scroll.contentSize = CGSizeMake(_scroll.bounds.size.width, CGRectGetMaxY(_card.frame) + m);
}
- (NSUInteger)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAllButUpsideDown; }
- (BOOL)shouldAutorotate { return YES; }
@end
