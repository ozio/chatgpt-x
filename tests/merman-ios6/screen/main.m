#import <UIKit/UIKit.h>
#import <QuartzCore/CADisplayLink.h>
#import "CGXButton.h"
#import "CGXFlowchart.h"
#import "CGXImageViewerController.h"
#import "CGXTheme.h"
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <stdlib.h>
#include <sys/resource.h>

static double CGXMainStart;

static double CGXNow(void)
{
    static mach_timebase_info_data_t timebase;
    if (!timebase.denom) mach_timebase_info(&timebase);
    return (double)mach_absolute_time() * timebase.numer / timebase.denom / 1e6;
}

static NSDictionary *CGXMemory(void)
{
    mach_task_basic_info_data_t task;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&task, &count) == KERN_SUCCESS) {
        return @{@"rssBytes": @(task.resident_size), @"peakRssBytes": @(task.resident_size_max)};
    }
    struct task_basic_info current;
    count = TASK_BASIC_INFO_COUNT;
    struct rusage usage;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&current, &count) == KERN_SUCCESS
        && getrusage(RUSAGE_SELF, &usage) == 0) {
        return @{@"rssBytes": @(current.resident_size), @"peakRssBytes": @(usage.ru_maxrss)};
    }
    return nil;
}

static NSArray *CGXCases(void)
{
    return @[@"decision", @"unicode", @"large"];
}

@interface CGXDrawListBenchmark : NSObject <UIApplicationDelegate, CGXImageViewerControllerDelegate> {
    UIWindow *_window;
    CGXImageViewerController *_viewer;
    CADisplayLink *_link;
    NSDictionary *_before;
    NSString *_tag;
    NSUInteger _index, _generation, _ticksRemaining, _renders;
    double _start, _bitmapReady, _imageAssigned;
    CGXFlowchartSpans _spans;
    CGSize _pixels;
}
@end

@implementation CGXDrawListBenchmark

- (NSArray *)fixtures
{
    return @[@{@"title": CGXKitL(@"Branching flowchart")},
             @{@"title": CGXKitL(@"Japanese labels")},
             @{@"title": CGXKitL(@"80-node flowchart")}];
}

- (void)cancelFrame
{
    [_link invalidate];
    [_link release];
    _link = nil;
}

- (void)writeResult:(NSDictionary *)result
{
    if (!_tag) return;
    NSString *directory = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)[0];
    NSData *bytes = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
    [bytes writeToFile:[directory stringByAppendingPathComponent:[_tag stringByAppendingPathExtension:@"json"]]
           atomically:YES];
}

- (void)frame:(CADisplayLink *)link
{
    if ([UIApplication sharedApplication].applicationState != UIApplicationStateActive || !_viewer.view.window) return;
    if (--_ticksRemaining) return;
    double observed = CGXNow();
    double period = link.duration * 1000;
    [self cancelFrame];
    NSDictionary *after = CGXMemory();
    [self writeResult:@{
        @"case": CGXCases()[_index], @"ordinal": @(_renders),
        @"firstFrameMs": @(observed - _start), @"mainToFrameMs": @(observed - CGXMainStart),
        @"bitmapReadyMs": @(_bitmapReady - _start), @"imageAssignedMs": @(_imageAssigned - _start),
        @"postAssignmentMs": @(observed - _imageAssigned), @"refreshPeriodMs": @(period),
        @"engineMs": @(_spans.engineMs), @"decodeMs": @(_spans.decodeMs), @"paintMs": @(_spans.paintMs),
        @"jsonBytes": @(_spans.jsonBytes), @"pixelWidth": @(_pixels.width), @"pixelHeight": @(_pixels.height),
        @"before": _before ?: @{}, @"frame": after ?: @{}
    }];
}

- (void)loadFixtureAtIndex:(NSUInteger)index
{
    NSUInteger generation = ++_generation;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (_generation != generation || !_viewer) return;
        @autoreleasepool {
            NSString *fixture = CGXCases()[index];
            NSString *path = [[NSBundle mainBundle] pathForResource:fixture ofType:@"mmd"];
            NSData *source = [NSData dataWithContentsOfFile:path];
            UIImage *image = CGXFlowchartImage(source, [UIScreen mainScreen].scale, 1536, &_spans);
            _renders++;
            BOOL measuring = _tag && index == _index;
            if (measuring) _bitmapReady = CGXNow();
            [_viewer setImage:image forItemAtIndex:index];
            if (!measuring) return;
            if (!image) {
                [self writeResult:@{@"error": @"DrawList could not be painted", @"case": fixture}];
                return;
            }
            _imageAssigned = CGXNow();
            _pixels = CGSizeMake(CGImageGetWidth(image.CGImage), CGImageGetHeight(image.CGImage));
            [self cancelFrame];
            // Let at least one full display-link interval pass after assigning
            // the image, so UIKit has had a commit and a presentation opportunity.
            _ticksRemaining = 2;
            _link = [[CADisplayLink displayLinkWithTarget:self selector:@selector(frame:)] retain];
            [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
    });
}

- (void)showFixture:(NSUInteger)index tag:(NSString *)tag
{
    if (tag && [tag isEqualToString:_tag]) return;
    [self cancelFrame];
    [_tag release];
    _tag = [tag copy];
    _index = index;
    _start = CGXNow();
    [_before release];
    _before = [CGXMemory() retain];
    if (_viewer) {
        _viewer.loadItem = nil;
        _viewer.items = nil;
        _viewer.image = nil;
    } else {
        UINavigationController *nav = [CGXImageViewerController navigationControllerWithImage:nil caption:nil delegate:self];
        _viewer = [(CGXImageViewerController *)nav.topViewController retain];
        _viewer.saveAvailable = _viewer.shareAvailable = NO;
        [_window.rootViewController presentViewController:nav animated:NO completion:nil];
    }
    _viewer.index = index;
    __block CGXDrawListBenchmark *owner = self;
    _viewer.loadItem = ^(CGXImageViewerController *viewer, NSUInteger item) {
        [owner loadFixtureAtIndex:item];
    };
    _viewer.items = [self fixtures];
}

- (BOOL)openBenchmark:(NSURL *)url
{
    if (![url.scheme isEqual:@"chatgptx-drawlist"] || ![url.host isEqual:@"bench"]) return NO;
    NSString *command = [url.path lastPathComponent];
    NSString *query = url.query;
    if (![query hasPrefix:@"tag="]) return NO;
    NSString *tag = [query substringFromIndex:4];
    if ([tag rangeOfString:@"^[a-z0-9-]{1,40}$" options:NSRegularExpressionSearch].location == NSNotFound) return NO;
    if ([command isEqual:@"quit"]) {
        [_tag release];
        _tag = [tag copy];
        [self writeResult:@{@"quitting": @YES}];
        exit(EXIT_SUCCESS);
    }
    NSUInteger index = [CGXCases() indexOfObject:command];
    if (index == NSNotFound) return NO;
    [self showFixture:index tag:tag];
    return YES;
}

- (void)openDiagrams
{
    [self showFixture:0 tag:nil];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options
{
    _window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *root = [[[UIViewController alloc] init] autorelease];
    root.view.backgroundColor = [CGXTheme contentBackgroundColor];
    CGXButton *button = [CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:CGXKitL(@"Open diagrams")];
    CGSize size = root.view.bounds.size;
    button.frame = CGRectMake((size.width - 220) / 2, (size.height - 44) / 2, 220, 44);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin |
                              UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [button addTarget:self action:@selector(openDiagrams) forControlEvents:UIControlEventTouchUpInside];
    [root.view addSubview:button];
    _window.rootViewController = root;
    [_window makeKeyAndVisible];
    NSURL *url = options[UIApplicationLaunchOptionsURLKey];
    // Some iOS 6 URL launches deliver the same request again after this call.
    if (url) [self openBenchmark:url];
    else [self performSelector:@selector(openDefaultFixture) withObject:nil afterDelay:0];
    return YES;
}

- (void)openDefaultFixture
{
    if (!_viewer) [self openDiagrams];
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url sourceApplication:(NSString *)source annotation:(id)annotation
{
    return [self openBenchmark:url];
}

- (void)imageViewerDidFinish:(CGXImageViewerController *)viewer
{
    ++_generation;
    [self cancelFrame];
    [_tag release];
    _tag = nil;
    [_window.rootViewController dismissViewControllerAnimated:YES completion:nil];
    [_viewer release];
    _viewer = nil;
}

- (void)dealloc
{
    [self cancelFrame];
    [_before release];
    [_tag release];
    [_viewer release];
    [_window release];
    [super dealloc];
}
@end

int main(int argc, char **argv)
{
    CGXMainStart = CGXNow();
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([CGXDrawListBenchmark class]));
    }
}
