#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// Answer image → private vault (assets.download, owned and cancellable) → images.export.
// One request at a time; -invalidate (background, owner change, screen teardown) cancels and
// drops every late callback, so a delayed download can never start Photos or a share sheet.
// Photos is latched as unresolved before its write and released only by a confirmed save or a
// proven unsent refusal: an unknown/cancelled save is never submitted again.
// Callbacks also require the Core generation of the request (owner/credential change drops them).
// phase: idle | downloading | checking | exporting | saved | shared (token ready) | failed | uncertain
@interface CGXImageExport : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSString *phase, *token, *refusal; // refusal: busy | unresolved | invalid
@property (nonatomic, readonly) NSError *error;
@property (nonatomic, readonly) BOOL busy;
- (BOOL)exportFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)conversationId destination:(NSString *)destination;
// A known vault asset: assets.status first (phase checking), then images.export. key: the Photos latch key.
- (BOOL)exportAsset:(NSString *)assetId key:(NSString *)key destination:(NSString *)destination;
- (void)invalidate;
- (NSDictionary *)diagnostics;
@end
