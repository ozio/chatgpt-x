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
#import "CGXChatUIState.h"
@class CGXChatCoordinator;
void CGXPerfProbeStart(CGXChatCoordinator *coordinator);
BOOL CGXPerfProbeHandleURL(NSURL *url);
void CGXPerfProbeMark(NSString *name); // launch milestones; the first occurrence wins
void CGXPerfProbeSample(NSString *key, double seconds); // timed samples, kept only while a stream run records

@interface CGXChatConversationState (CGXPerfProbe)
- (void)perfSetLastMessage:(NSDictionary *)message append:(BOOL)append;
@end

@interface CGXChatRootController (CGXPerfProbe)
- (UIScrollView *)perfDrawerTable;
- (UIScrollView *)perfConversationTable;
- (void)perfSetDrawerOpen:(BOOL)open;
- (double)perfRenderDrawerMs;
- (NSDictionary *)perfOpenSynthetic:(NSUInteger)count;
- (void)perfSetSyntheticHistory:(NSUInteger)count;
- (NSDictionary *)perfInfo;
- (void)perfShowAllEarlier;
- (BOOL)perfStreamText:(NSString *)text phase:(int)phase;
@end

@interface CGXChatConversationController (CGXPerfProbe)
- (UIScrollView *)perfTable;
- (void)perfShowAllEarlier;
- (NSDictionary *)perfInfo;
- (BOOL)perfInject:(NSDictionary *)conversation;
- (void)perfStreamText:(NSString *)text phase:(int)phase; // 0 start (following the end), 4 start (reader scrolled away), 1 grow, 2 finish
@end
#endif
