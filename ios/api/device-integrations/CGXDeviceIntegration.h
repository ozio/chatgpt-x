#import "../CGXAPICore.h"
#import "../dictation/CGXDictationRecorder.h"
#import "../media/CGXLocalMediaPlatform.h"
@class CGXFiles,CGXAttachmentProvider;
NSDictionary *CGXDeviceIntegrationRegistry(NSDictionary *base,NSError **error);
NSDictionary *CGXDeviceIntegrationOperations(void);
NSDictionary *CGXDeviceIntegrationTiers(void);
BOOL CGXDeviceIntegrationMutation(NSString *operation);
// Native-only interface. Media callbacks carry bounded NSData, never a public
// path or library URL. EventKit write callbacks return their original local ID,
// even when readback fails; the provider durably retains that ID for reconcile.
@protocol CGXDeviceIntegrationPlatform <NSObject>
- (NSString *)authorizationForDomain:(NSString *)domain;
- (BOOL)consentForScope:(NSString *)scope domain:(NSString *)domain access:(NSString *)access;
- (BOOL)setConsent:(BOOL)granted scope:(NSString *)scope domain:(NSString *)domain access:(NSString *)access error:(NSError **)error;
- (id<CGXAPITask>)perform:(NSString *)operation parameters:(NSDictionary *)parameters completion:(CGXAPIReply)completion;
- (NSDictionary *)inspectVideo:(NSURL *)URL error:(NSError **)error;
- (NSDictionary *)video:(NSString *)command URL:(NSURL *)URL assetId:(NSString *)assetId position:(NSNumber *)position error:(NSError **)error;
- (void)stopVideo;
- (void)suspend;
@end
@interface CGXDeviceIntegrationProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next registry:(NSDictionary *)registry vault:(CGXFiles *)vault media:(CGXAttachmentProvider *)media inboxDirectory:(NSString *)inbox platform:(id<CGXDeviceIntegrationPlatform>)platform recorder:(id<CGXDictationRecorder>)recorder playback:(id<CGXLocalMediaPlatform>)playback journalDirectory:(NSString *)directory error:(NSError **)error;
- (BOOL)bindIdentity:(NSDictionary *)identity context:(NSDictionary *)context;
// Host-issued exact descriptors of current-owner loaded files only. An API
// asset ID, extension or MIME claim cannot establish that a file is a movie.
- (BOOL)bindAssets:(NSArray *)assets context:(NSDictionary *)context;
// Stop own video/capture before another feature starts shared audio. No shared
// recorder/player is stopped by suspend; only explicit video start stops audio.
- (void)stopVideo;
- (void)suspend;
- (void)deactivate;
- (NSDictionary *)diagnostics;
@end
