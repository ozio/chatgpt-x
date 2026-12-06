// CGXTaskCell — a Codex task in a plain list, in the iOS 6 Mail inbox layout:
// a status mark in the left gutter, bold title with the time on the right, the
// project · branch line with the +/− counts, and up to two lines of the last event.
//   Idle       no mark (finished and seen)
//   Attention  blue dot; the last event is blue ("Needs permission: npm install")
//   Running    amber pulsing lamp
//   Failed     red lamp; the last event is red
// `archived` dims the row. White rows (dark: card colour), chevron, green selection,
// light/dark, VoiceOver (title, state, project, event and counts in one label).
#import <UIKit/UIKit.h>

typedef enum { CGXTaskIdle = 0, CGXTaskAttention, CGXTaskRunning, CGXTaskFailed } CGXTaskState;

@interface CGXTaskCell : UITableViewCell
+ (NSString *)reuseIdentifier;
+ (CGFloat)heightForSummary:(NSString *)summary width:(CGFloat)width; // table width; 1–2 event lines
@property (nonatomic, copy) NSString *taskTitle;
@property (nonatomic, copy) NSString *time;     // "01:04", "yesterday", "Mon"
@property (nonatomic, copy) NSString *project;  // «chatgpt-x · main»
@property (nonatomic, copy) NSString *summary;  // last event, up to two lines
@property (nonatomic, assign) NSInteger added, removed; // < 0 hides the counts
@property (nonatomic, assign) CGXTaskState state;
@property (nonatomic, assign) BOOL archived;
@end
