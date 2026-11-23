#import "CGXAPICore.h"
#import "../auth/CGXWebSession.h"
@protocol CGXAPIInteractionHost <NSObject>
// UIKit/WebPort host uses the ordinary page. No email/password/OTP crosses this
// interface. The host accepts the callback credential directly into session.
- (id<CGXAPITask>)presentProvider:(NSString *)provider session:(CGXWebSession *)session
 generation:(NSUInteger)generation completion:(void(^)(NSString *state))completion;
@end
@protocol CGXAPISessionObserver <NSObject>
- (void)apiSessionDidChange;
@end
// Requires a session with no delegate; owns its delegate while alive. Existing
// UI must be composed with this adapter, never have its delegate stolen.
@interface CGXAPISessionProvider:NSObject<CGXAPIProvider,CGXWebSessionDelegate>{
 CGXWebSession *_session;id<CGXAPIInteractionHost> _host;id<CGXAPIProvider> _next;
 NSString *_interactionId,*_interactionProvider,*_interactionState;
 id<CGXAPITask> _interactionTask;
 id _interactionObserver;
 CGXAPIReply _pending;id _pendingTask;
 id<CGXAPISessionObserver> _observer;
}
@property(nonatomic,assign)id<CGXAPISessionObserver> observer;
- (id)initWithSession:(CGXWebSession *)session host:(id<CGXAPIInteractionHost>)host next:(id<CGXAPIProvider>)next;
@end
