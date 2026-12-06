// Automatic preview of a generated answer image. Foundation/ImageIO only (no UIKit).
// Render never requests anything itself: -autoShowFile:… (the conversation's live, non-measuring
// row configuration) only queues an offer-state image with a visibility probe and returns the state
// to show (queued = loading). A later run-loop turn starts at most one queued image that is on
// screen now, through the same -showFile:… path as a tap; the next one starts when it settles.
// Gone parts leave the queue; an image is auto-started at most a few times per screen (an evicted
// thumbnail is re-decoded from its cached asset, never downloaded again); failed, unknown and
// unavailable images are never started automatically (a tap on Failed retries).
// The validated asset ID and a bounded ImageIO thumbnail are cached per Core (owner/credential
// generation): a repeated render or an in-session history reload uses the cache; a cached asset
// is revalidated (assets.status, current Core context) before its bytes are read again.
// The bytes come only from the trusted in-process resolver (the composition's exact current
// binding); no path or bytes travel through Core JSON.
// Unknown or cancelled downloads latch "download:<message>:<file>" (shared with
// CGXImageExport) and are never replayed. -invalidate (background, owner change, teardown)
// cancels the request and drops every late reply and decode.
// state: offer | loading (also queued) | shown | failed (tap retries) | unknown | unavailable
#import "CGXImageExport.h"
#import "../common/CGXChatModelDelegate.h"
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "../../core/CGXFiles.h"

@class CGXAPICore;
@protocol CGXChatModelDelegate;

// Automatic display probe of one rendered image part: < 0 gone (the part left its window),
// 0 not on screen now, > 0 on screen. Runs on the main thread only while the image is queued.
typedef NSInteger (^CGXImagePreviewVisibility)(void);

#ifdef __cplusplus
extern "C" {
#endif
// Trusted composition host only (coordinator): exact current asset binding → bounded PNG/JPEG
// bytes, or nil. nil clears it (teardown).
// Resolve the current binding on the main thread. The returned reader owns
// that immutable binding, so it can verify and read on a worker.
void CGXImagePreviewSetResolver(CGXAssetDataReader (^resolver)(NSString *assetId));
BOOL CGXImagePreviewCanResolve(void);
#ifdef CGX_CHAT_ACCEPTANCE
// Own the copied resolver until the fixture restores it.
CGXAssetDataReader (^CGXImagePreviewCopyResolverForFixture(void))(NSString *assetId);
#endif
// Trusted app-only bytes for a currently bound vault image; never a Core DTO.
NSData *CGXImagePreviewReadData(NSString *assetId);
// Pure local cache read; caller owns the bounded image. Never downloads.
CGImageRef CGXImagePreviewLocalThumbnail(NSString *identifier) CF_RETURNS_RETAINED;
// Main thread. CGXImagePreviewLocalThumbnail with a memory cache: the current resolver must bind
// the identifier on every call (no binding → NULL, cached or not); the cache only spares the read,
// SHA-256 check and decode of bytes already verified for this resolver (dropped when it changes).
// wait NO: a miss is read and decoded here. wait YES: a miss with a bound copy returns NULL,
// sets *pending and decodes on a worker; CGXImagePreviewLocalThumbnailDidLoadNotification
// (object: the identifier; userInfo @"image": the CGImage, absent when the read failed) follows on
// the main thread. A failed read is not tried again for 30 s.
CGImageRef CGXImagePreviewCachedLocalThumbnail(NSString *identifier, BOOL wait, BOOL *pending) CF_RETURNS_RETAINED;
extern NSString *const CGXImagePreviewLocalThumbnailDidLoadNotification;
// Bounded decode: PNG/JPEG only, at most 8 MB and 24 Mpx in, longest side <= maxPixels out.
CGImageRef CGXImagePreviewCreateThumbnail(NSData *data, NSUInteger maxPixels) CF_RETURNS_RETAINED;
#ifdef __cplusplus
}
#endif

@interface CGXImagePreview : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) BOOL busy;
@property (nonatomic, readonly) NSString *refusal; // busy | unresolved | invalid
@property (nonatomic, readonly) NSError *error;
// Pure reads (render and measuring): no request, no cache change.
- (NSString *)stateForFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId;
- (CGImageRef)imageForFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId;
- (NSString *)assetForFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId;
// Live render of one image part: queues an offer-state image (no request now) and returns the state
// the part shows. The same image again only replaces its probe; nothing is queued for failed/unknown.
- (NSString *)autoShowFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId visibility:(CGXImagePreviewVisibility)visibility;
// Explicit tap (and the automatic start): shown → nothing; cached asset → assets.status + resolver
// + decode; else one download.
- (BOOL)showFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId;
- (void)invalidate; // also empties the automatic queue
- (NSDictionary *)diagnostics;
@end
