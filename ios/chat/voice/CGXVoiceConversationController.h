#import "../../ui/CGXVoiceViewController.h"
#import "../../api/CGXAPICore.h"
extern NSString *const CGXVoiceAccountDidChangeNotification;
BOOL CGXVoiceConversationAvailable(CGXAPICore *core);
@class CGXVoiceConversationController;
@protocol CGXVoiceConversationHost<NSObject>
- (void)voiceConversation:(CGXVoiceConversationController *)voice endedInConversation:(NSString *)conversation;
@end
@interface CGXVoiceConversationController : CGXVoiceViewController<CGXVoiceViewControllerDelegate>
- (id)initWithCore:(CGXAPICore *)core;
@property(nonatomic,assign)id<CGXVoiceConversationHost> host;
- (void)beginInConversation:(NSString *)conversation model:(NSString *)model effort:(NSString *)effort;
- (void)invalidate;
- (NSDictionary *)diagnostics;
@end
