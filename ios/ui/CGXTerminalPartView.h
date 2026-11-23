// CGXTerminalPartView — a command the agent runs, inside a task history (prototype
// css/codex.css .cx-term, Codex capability «codex.commands»). The dark-green code panel
// of CGXCodeBlockView with «TERMINAL» in the header and the observed state on the
// right: running (amber pulsing lamp, «running», red «Stop» capsule when the app can
// stop it), finished (green lamp for exit 0, red otherwise, «exit N · 1.6 s»,
// «stopped» when the user stopped it). The body is «$ command» and the output tail:
// collapsed, one line «$ command…» cut to the width (the status stays in the header);
// expanded, the whole command and the last 200 output lines.
// Tapping the body toggles expansion (the delegate relayouts). Text wraps; long
// output is a label stack (CGXTextStackView), never one layer above 2048 pt.
#import <UIKit/UIKit.h>

typedef enum { CGXTerminalRunning = 0, CGXTerminalFinished } CGXTerminalState;

@class CGXTerminalPartView;
@protocol CGXTerminalPartViewDelegate <NSObject>
@optional
- (void)terminalPartDidTapStop:(CGXTerminalPartView *)part;           // app stops it, then sets state
- (void)terminalPartDidChangeHeight:(CGXTerminalPartView *)part;      // expanded / output grew
@end

@interface CGXTerminalPartView : UIView
@property (nonatomic, copy) NSString *command;
@property (nonatomic, copy) NSArray *outputLines;       // NSString, oldest first
@property (nonatomic, assign) CGXTerminalState state;
@property (nonatomic, assign) NSInteger exitCode;       // Finished
@property (nonatomic, assign) NSTimeInterval duration;  // Finished, seconds; < 0 hides it
@property (nonatomic, assign) BOOL stopped;             // Finished because the user stopped it
@property (nonatomic, assign) BOOL stopAvailable;       // Running: shows «Stop»
@property (nonatomic, assign) BOOL expanded;
@property (nonatomic, assign) id<CGXTerminalPartViewDelegate> delegate;
- (CGFloat)heightForWidth:(CGFloat)width;
@end
