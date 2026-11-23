#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// Draft attachments: assets.acquire → assets.upload → assets.attach (replace
// keeps the old one until the replacement is ready), assets.detach, assets.status,
// assets.limits. Items are NSDictionary snapshots:
// {key, assetId?, name, mediaType, bytes, image, phase, progress, issue, attached,
//  replaces?, retryable, operationId?}; phase: acquiring | uploading | processing |
// attaching | ready | failed (proven not dispatched; retry allowed unless a stop
// signal) | uncertain (no re-upload) | expired | unavailable.
@interface CGXDraftAttachments : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, copy) NSString *draftId;   // set once messages.newDraft succeeded; ready items attach then
@property (nonatomic, readonly) NSArray *items;
@property (nonatomic, readonly) NSDictionary *limits; // AssetLimits DTO once read
@property (nonatomic, readonly) NSString *notice;     // localized constraint/failure note for the tray, or nil
@property (nonatomic, assign) BOOL locked;            // a safe Retry waits: no acquire/replace/retry/detach of attached files
@property (nonatomic, readonly) BOOL halted;          // a stop signal arrived: no new uploads until -reset
- (void)loadLimits;
- (BOOL)canAdd;
- (BOOL)acquireFrom:(NSString *)source replacing:(NSString *)key; // camera | photo_library | document
- (BOOL)checkUpload:(NSString *)key; // uncertain upload: inspect local receipt, processing-only resume with original ID; never resend bytes
- (BOOL)retry:(NSString *)key;   // only a proven no-dispatch failure, new operation ID
- (void)remove:(NSString *)key;  // cancels its task; detaches when attached
- (void)checkStatus;             // assets.status for every attached asset (expiry/unavailable)
- (NSArray *)attachedAssetIds;   // exactly the draft's attachments, in order
// When library.attach returned this Draft (same draftId): its one new opaque Library handle joins
// the tray as ready/attached ("library": YES); removing it uses library.detach.
- (BOOL)adoptLibraryDraft:(NSDictionary *)draft item:(NSDictionary *)item;
- (NSArray *)sentItems;          // display copies for the sent bubble
- (BOOL)busy;
- (BOOL)blocksSend;              // something is in flight or not ready
- (void)clearAfterSend;          // the draft was consumed by a completed send
- (void)reset;                   // owner/session change: forget everything (no network)
- (void)prepareForBackground;    // cancel in-flight work; uploads become uncertain
- (NSDictionary *)diagnostics;
@end
