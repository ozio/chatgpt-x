#import "CGXImageExport.h"
#import "../attachments/CGXAssetRevalidator.h"
#import "../common/CGXOperationAccess.h"
#import "../common/CGXRequestOutcome.h"
#import "../common/CGXUnresolvedIntents.h"
#import "../../api/CGXAPISchema.h"

@interface CGXImageExport () { CGXAPICore *_core; CGXAssetRevalidator *_gate; id<CGXAPITask> _task; NSUInteger _life; NSString *_phase, *_token, *_refusal, *_pendingKey, *_photosKey; NSError *_error; NSMutableDictionary *_assets; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXImageExport
@synthesize delegate = _delegate, phase = _phase, token = _token, refusal = _refusal, error = _error;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _gate = [[CGXAssetRevalidator alloc] initWithCore:core]; _phase = [@"idle" copy]; _assets = [NSMutableDictionary new]; } return self; }
- (BOOL)busy { return [_phase isEqual:@"downloading"] || [_phase isEqual:@"checking"] || [_phase isEqual:@"exporting"]; }
- (void)phase:(NSString *)p { [_phase release]; _phase = [p copy]; [[self retain] autorelease]; [_delegate chatModelDidChange:self]; }
- (BOOL)refuse:(NSString *)why { [_refusal release]; _refusal = [why copy]; return NO; }
- (void)fail:(NSError *)e { [_error release]; _error = [e retain]; [self phase:@"failed"]; }
// life AND the Core generation of the request: an owner/credential change drops the callback even without -invalidate.
- (void)export:(NSString *)assetId destination:(NSString *)dest fileId:(NSString *)fileId life:(NSUInteger)life generation:(NSUInteger)gen {
    if (life != _life || gen != CGXOperationContextGeneration(_core) || ![assetId isKindOfClass:NSString.class] || ![dest isKindOfClass:NSString.class]) return;
    if ([dest isEqual:@"photos"]) { [_photosKey release]; _photosKey = [[@"photos:" stringByAppendingString:fileId] copy]; CGXMarkIntentUnresolved(_photosKey); } // before the write
    [self phase:@"exporting"]; __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:@"images.export" parameters:@{@"assetIds": @[assetId], @"destination": dest} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (life != _life) return; [_task release]; _task = nil;
        if (gen != CGXOperationContextGeneration(_core)) { [_photosKey release]; _photosKey = nil; [self fail:CGXAPIError(@"stale_context", @"possible")]; return; } // owner changed: a started Photos save keeps its latch
        [_error release]; _error = [e retain];
        NSString *photos = [[_photosKey retain] autorelease]; [_photosKey release]; _photosKey = nil;
        BOOL none = e && [e.userInfo[@"dispatch"] isEqual:@"none"] && ![e.userInfo[@"code"] isEqual:@"cancelled"];
        if (photos && (none || (!e && [r[@"completed"] isEqual:@YES] && [r[@"saved"] integerValue] > 0))) CGXForgetUnresolvedIntent(photos);
        if (e) { [self phase:none ? @"failed" : @"uncertain"]; return; }
        if ([r[@"token"] isKindOfClass:NSString.class]) { [_token release]; _token = [r[@"token"] copy]; [self phase:@"shared"]; return; }
        [self phase:([r[@"completed"] isEqual:@YES] && [r[@"saved"] integerValue] > 0) ? @"saved" : @"uncertain"];
    }];
    if (!finished && life == _life) _task = [t retain];
}
- (BOOL)begin:(NSString *)key destination:(NSString *)dest {
    if ([self busy]) return [self refuse:@"busy"];
    if (![key isKindOfClass:NSString.class] || ![@[@"photos", @"share"] containsObject:dest ?: @""] || !CGXCanPerformOperation(_core, @"images.export")) return [self refuse:@"invalid"];
    if ([dest isEqual:@"photos"] && CGXIntentIsUnresolved([@"photos:" stringByAppendingString:key])) return [self refuse:@"unresolved"];
    [_token release]; _token = nil; [_error release]; _error = nil; [_refusal release]; _refusal = nil; return YES;
}
// A known vault asset (cached download, saved file): revalidated through assets.status first, so
// a G binding cleared by deactivate is rebound only for this owner; another owner fails closed.
- (BOOL)exportAsset:(NSString *)assetId key:(NSString *)key destination:(NSString *)dest {
    if (![self begin:key destination:dest]) return NO;
    NSUInteger life = _life, gen = CGXOperationContextGeneration(_core);
    [self phase:@"checking"]; // before dispatch: a synchronous reply may already finish the export
    if (![_gate revalidate:assetId completion:^(NSDictionary *status, NSError *e) {
        if (life != _life) return;
        if (e) { [self fail:e]; return; } // a read: wrong owner, missing or unavailable asset fails closed
        (void)status; [self export:assetId destination:dest fileId:key life:life generation:gen];
    }]) { [_phase release]; _phase = [@"idle" copy]; return [self refuse:@"invalid"]; }
    return YES;
}
- (BOOL)exportFile:(NSString *)fileId message:(NSString *)messageId conversation:(NSString *)cid destination:(NSString *)dest {
    if (![messageId isKindOfClass:NSString.class] || ![cid isKindOfClass:NSString.class]) return [self refuse:@"invalid"];
    NSString *asset = [fileId isKindOfClass:NSString.class] ? _assets[fileId] : nil;
    if (asset) return [self exportAsset:asset key:fileId destination:dest];
    if (![self begin:fileId destination:dest]) return NO;
    NSString *key = [NSString stringWithFormat:@"download:%@:%@", messageId, fileId];
    if (CGXIntentIsUnresolved(key)) return [self refuse:@"unresolved"];
    NSUInteger life = _life, gen = CGXOperationContextGeneration(_core);
    [_pendingKey release]; _pendingKey = [key copy];
    [self phase:@"downloading"]; __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:@"assets.download" parameters:@{@"operationId": CGXNewOperationID(), @"conversationId": cid, @"messageId": messageId, @"fileId": fileId} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (life != _life) return; // invalidated: no Photos, no share, no callback
        [_task release]; _task = nil; [_pendingKey release]; _pendingKey = nil;
        if (gen != CGXOperationContextGeneration(_core)) { CGXMarkIntentUnresolved(key); [self fail:CGXAPIError(@"stale_context", @"possible")]; return; } // owner changed: the asset is not used, not repeated
        if (e || ![r[@"assetId"] isKindOfClass:NSString.class]) { if (![e.userInfo[@"dispatch"] isEqual:@"none"]) CGXMarkIntentUnresolved(key); [self fail:e]; return; }
        _assets[fileId] = r[@"assetId"]; [self export:r[@"assetId"] destination:dest fileId:fileId life:life generation:gen]; // just validated by the download in this context
    }];
    if (!finished && life == _life) _task = [t retain];
    return YES;
}
- (void)invalidate {
    _life++; [_gate invalidate];
    if ([_phase isEqual:@"downloading"]) CGXMarkIntentUnresolved(_pendingKey); // never repeated, like attachment downloads
    [_task cancel]; [_task release]; _task = nil; [_pendingKey release]; _pendingKey = nil; [_photosKey release]; _photosKey = nil; // a started Photos save keeps its latch
    [_phase release]; _phase = [@"idle" copy];
}
- (NSDictionary *)diagnostics { return @{@"phase": _phase, @"assets": @(_assets.count), @"life": @(_life)}; }
- (void)dealloc { _delegate = nil; [self invalidate]; [_gate release]; [_core release]; [_phase release]; [_token release]; [_refusal release]; [_error release]; [_assets release]; [super dealloc]; }
@end
