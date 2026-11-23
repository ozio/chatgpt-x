// Development performance probe: frame times, main-thread work and memory on
// the phone. Compiled only into builds made with CGX_PERF_PROBE=1
// (docs/performance.md); ordinary and release builds contain none of it.
// Driven by chatgpt://x-perf/<command>?… links (scripts/perf.py); everything is
// local: it scrolls, opens synthetic content and writes JSON into
// Library/Caches/x-perf/. It never sends, reads the account or changes drafts.
#ifdef CGX_PERF_PROBE
#import <UIKit/UIKit.h>
#import "CGXChatRootController.h"
#import "CGXChatConversationController.h"
@class CGXChatCoordinator;
void CGXPerfProbeStart(CGXChatCoordinator *coordinator);
BOOL CGXPerfProbeHandleURL(NSURL *url);
void CGXPerfProbeMark(NSString *name); // launch milestones; the first occurrence wins

@interface CGXChatRootController (CGXPerfProbe)
- (UIScrollView *)perfDrawerTable;
- (UIScrollView *)perfConversationTable;
- (void)perfSetDrawerOpen:(BOOL)open;
- (double)perfRenderDrawerMs;
- (NSDictionary *)perfOpenSynthetic:(NSUInteger)count;
- (void)perfSetSyntheticHistory:(NSUInteger)count;
- (NSDictionary *)perfInfo;
- (void)perfShowAllEarlier;
@end

@interface CGXChatConversationController (CGXPerfProbe)
- (UIScrollView *)perfTable;
- (void)perfShowAllEarlier;
- (NSDictionary *)perfInfo;
- (BOOL)perfInject:(NSDictionary *)conversation;
@end
#endif
