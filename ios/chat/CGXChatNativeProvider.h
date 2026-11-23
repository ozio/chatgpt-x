#import <UIKit/UIKit.h>
#import "../api/CGXAPICore.h"
@class CGXAPIWebAdapter;
@protocol CGXChatPreparation;
// One real minimal WebPort document; native authenticated HTTPS and SSE.
@interface CGXChatNativeProvider:NSObject<CGXAPIProvider>
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter hostView:(UIView*)view roots:(NSString*)roots;
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter hostView:(UIView*)view roots:(NSString*)roots recoveryDirectory:(NSString*)directory;
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter preparation:(id<CGXChatPreparation>)preparation roots:(NSString*)roots recoveryDirectory:(NSString*)directory;
- (NSDictionary*)recoverySnapshotForConversation:(NSString*)identifier;
- (void)clearRecoveryForCurrentAccount;
// Trusted API composition only. Plan is inert, prevalidated request data;
// ordinary UI Send keeps its existing policy when this method is unused.
- (id<CGXAPITask>)executeNativePlan:(NSDictionary*)plan context:(NSDictionary*)context event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (void)prepareConversation:(NSString*)identifier;
// Trusted composition: models.list shares the Core's read epoch, not the credential generation.
// Preparation itself remains bound to the adapter's credential generation.
- (void)setReadContextSource:(NSDictionary*(^)(void))source;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
