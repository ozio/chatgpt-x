#import "../CGXAPICore.h"
#import "../dictation/CGXDictationRecorder.h"
#import "../media/CGXLocalMediaPlatform.h"
@class CGXFiles,CGXAttachmentProvider;
NSDictionary *CGXDeviceConversationMediaRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXDeviceConversationMediaOperations(void);
NSDictionary *CGXDeviceConversationMediaResponseSchema(NSString *op);
NSDictionary *CGXDeviceConversationMediaTiers(void);
BOOL CGXDeviceConversationMediaMutation(NSString *op);
// Native-only bytes/URLs; never represented in the public JSON interface.
@protocol CGXDeviceConversationMediaPlatform <NSObject>
- (id<CGXAPITask>)capturePage:(void(^)(NSData *,NSError *))completion;
- (id<CGXAPITask>)locate:(CGXAPIReply)completion;
- (NSData *)PDFForPages:(NSArray *)pages error:(NSError **)error; // {URL, crop:[x,y,w,h], rotation}
- (NSDictionary *)notificationPreferences:(NSString *)scope enabled:(NSNumber *)enabled error:(NSError **)error;
- (BOOL)scheduleNotice:(NSString *)identifier scope:(NSString *)scope title:(NSString *)title date:(NSDate *)date error:(NSError **)error;
- (void)cancelNotices:(NSString *)scope;
// Reconcile OS-persisted notices from prior launches; cancel only other account scopes.
- (void)activateNotificationScope:(NSString *)scope;
- (void)suspend;
@end
@interface CGXDeviceConversationMediaProvider : NSObject <CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next registry:(NSDictionary *)registry vault:(CGXFiles *)vault inboxDirectory:(NSString *)inbox recorder:(id<CGXDictationRecorder>)recorder playback:(id<CGXLocalMediaPlatform>)playback platform:(id<CGXDeviceConversationMediaPlatform>)platform;
// Trusted current Media chain; imports must register there before success.
- (void)setMedia:(CGXAttachmentProvider*)media;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Trusted current composer only. No draft can be supplied through public parameters.
- (BOOL)bindDraft:(NSString *)draftId context:(NSDictionary *)context;
// Only current-owner loaded media can become playable or scan page input.
- (BOOL)bindAssets:(NSArray *)assets context:(NSDictionary *)context;
// Minted only after host observes a completed response, never on Send or stream failure.
- (NSString *)bindCompletedResponse:(NSString *)responseId context:(NSDictionary *)context;
// Background teardown keeps staged pages/assets/notices for the same trusted owner.
- (void)suspend;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
