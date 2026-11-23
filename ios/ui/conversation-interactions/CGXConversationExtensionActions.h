#import "CGXReadAloudBar.h"
#import "CGXConversationInteractions.h"
void CGXSetReadAloudPlaybackHold(BOOL hold);
@interface CGXConversationExtensionActions : NSObject
- (id)initWithCore:(CGXAPICore *)core host:(id<CGXConversationInteractionHost>)host;
- (void)addPlusItems:(NSMutableArray *)items actions:(NSMutableArray *)actions;
- (BOOL)handlePlusAction:(NSString *)action;
- (void)copyMarkdownRow:(NSDictionary *)row;
- (BOOL)performMore:(NSString *)title row:(NSDictionary *)row;
- (BOOL)isSpeakingRow:(NSDictionary *)row;
- (BOOL)canReadRow:(NSDictionary *)row;
- (CGXReadAloudBar *)readAloudBar; // one shared strip below the navbar, from S.player
- (NSString *)answerRevisionForRow:(NSDictionary *)row;
- (void)stopPlayback;
// While the app-background hold is on (the coordinator sets it only around its
// own resign-active teardown), a playing or paused read-aloud keeps its strip and
// player; status resynchronises after activation. Otherwise playback stops.
- (void)prepareForBackground;
- (void)detach;
@end
