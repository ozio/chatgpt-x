// Development performance probe: frame times, main-thread work and memory on
// the phone. Compiled only into builds made with OR6_PERF_PROBE=1
// (docs/performance.md); ordinary and release builds contain none of it.
// Driven by chatgpt://x-perf/<command>?… links (scripts/perf.py); everything is
// local: it scrolls, opens synthetic content and writes JSON into
// Library/Caches/x-perf/. It never sends, reads the account or changes drafts.
#ifdef OR6_PERF_PROBE
#import <UIKit/UIKit.h>
#import "OR6ChatRootController.h"
#import "OR6ChatConversationController.h"
@class OR6ChatCoordinator;
void OR6PerfProbeStart(OR6ChatCoordinator *coordinator);
BOOL OR6PerfProbeHandleURL(NSURL *url);
void OR6PerfProbeMark(NSString *name); // launch milestones; the first occurrence wins

@interface OR6ChatRootController (OR6PerfProbe)
- (UIScrollView *)perfDrawerTable;
- (UIScrollView *)perfConversationTable;
- (void)perfSetDrawerOpen:(BOOL)open;
- (double)perfRenderDrawerMs;
- (NSDictionary *)perfOpenSynthetic:(NSUInteger)count;
- (void)perfSetSyntheticHistory:(NSUInteger)count;
- (NSDictionary *)perfInfo;
- (void)perfShowAllEarlier;
@end

@interface OR6ChatConversationController (OR6PerfProbe)
- (UIScrollView *)perfTable;
- (void)perfShowAllEarlier;
- (NSDictionary *)perfInfo;
- (BOOL)perfInject:(NSDictionary *)conversation;
@end
#endif
