#import "../common/CGXChatModelDelegate.h"
#import "CGXDraftAttachments.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"
#import "../common/CGXModelValidation.h"
#import "../common/CGXRequestOutcome.h"
#import "../../api/attachments/CGXAttachmentPolicy.h"
#import "CGXFilePresentation.h"

@interface CGXDraftAttachments () {
    CGXAPICore *_core; NSMutableArray *_items, *_order; NSMutableDictionary *_tasks;
    NSUInteger _epoch; NSDictionary *_limits; NSString *_notice, *_draftId; id<CGXChatModelDelegate> _delegate; BOOL _locked, _halted;
}
@end

@implementation CGXDraftAttachments
@synthesize delegate = _delegate, limits = _limits, notice = _notice, locked = _locked, halted = _halted;
- (BOOL)refuseLocked {
    if (_halted) { [self setNotice:CGXChatErrorText(CGXAPIError(@"service_challenge", @"none"))]; [self changed]; return YES; }
    if (!_locked) return NO;
    [self setNotice:CGXL(@"The unsent message keeps its files until you send it again or send a new message.")]; [self changed]; return YES;
}
- (id)initWithCore:(CGXAPICore *)core {
    if ((self = [super init])) { _core = [core retain]; _items = [NSMutableArray new]; _order = [NSMutableArray new]; _tasks = [NSMutableDictionary new]; }
    return self;
}
- (void)dealloc {
    _delegate = nil; _epoch++;
    for (id<CGXAPITask> t in _tasks.allValues) [t cancel];
    [_tasks release]; [_items release]; [_order release]; [_core release]; [_limits release]; [_notice release]; [_draftId release];
    [super dealloc];
}
- (NSArray *)items { NSMutableArray *out = [NSMutableArray array]; for (NSDictionary *i in _items) [out addObject:[[i copy] autorelease]]; return out; }
- (NSMutableDictionary *)item:(NSString *)key { for (NSMutableDictionary *i in _items) if ([i[@"key"] isEqual:key]) return i; return nil; }
- (void)changed { [_delegate chatModelDidChange:self]; }
- (void)setNotice:(NSString *)n { if (n == _notice || [n isEqual:_notice]) return; [_notice release]; _notice = [n copy]; }
- (NSUInteger)maxCount { NSUInteger n = [_limits[@"maxCount"] unsignedIntegerValue]; return n ? n : 4; }
- (unsigned long long)maxBytes { unsigned long long n = [_limits[@"maxBytes"] unsignedLongLongValue]; return n ? n : 8 * 1024 * 1024; }
- (void)loadLimits {
    if (_limits) return;
    NSUInteger epoch = _epoch;
    [_core perform:@"assets.limits" parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (epoch != _epoch || e || ![r isKindOfClass:[NSDictionary class]]) return;
        [_limits release]; _limits = [r copy]; [self changed];
    }];
}
- (NSString *)limitText {
    return [NSString stringWithFormat:CGXL(@"Up to %lu files, %@ each. These are this app's limits; the service may set its own."), (unsigned long)[self maxCount], CGXFormatByteCount([self maxBytes])];
}
- (BOOL)canAdd {
    NSUInteger live = 0; for (NSDictionary *i in _items) if (!i[@"replaces"]) live++;
    return live < [self maxCount];
}
- (BOOL)acquiring { for (NSDictionary *i in _items) if ([i[@"phase"] isEqual:@"acquiring"]) return YES; return NO; }
- (void)track:(id<CGXAPITask>)task key:(NSString *)key finished:(BOOL)finished { if (!finished && task) _tasks[key] = task; }
- (BOOL)acquireFrom:(NSString *)source replacing:(NSString *)replaced {
    if (![@[@"camera", @"photo_library", @"document"] containsObject:source] || [self acquiring] || [self refuseLocked]) return NO;
    NSMutableDictionary *old = replaced ? [self item:replaced] : nil;
    if (replaced && !old) return NO;
    if (!old && ![self canAdd]) { [self setNotice:[self limitText]]; [self changed]; return NO; }
    NSString *key = CGXChatUUID();
    NSMutableDictionary *item = [NSMutableDictionary dictionaryWithDictionary:@{@"key": key, @"phase": @"acquiring", @"name": @"", @"progress": @0, @"attached": @NO, @"retryable": @NO, @"image": @([source isEqual:@"camera"] || [source isEqual:@"photo_library"])}];
    if (old) item[@"replaces"] = replaced;
    [_items addObject:item]; [self setNotice:nil]; [self changed];
    NSUInteger epoch = _epoch; __block BOOL finished = NO;
    id<CGXAPITask> task = [_core perform:@"assets.acquire" parameters:@{@"source": source, @"selectionId": CGXChatUUID()} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return; [_tasks removeObjectForKey:key];
        NSMutableDictionary *i = [self item:key]; if (!i) return;
        if (e || !CGXModelStringWithinLimit(r[@"assetId"], 128)) {
            NSString *code = e ? CGXRequestIssueCode(e) : @"invalid_response";
            [_items removeObject:i];
            if ([code isEqual:@"size_limit"]) [self setNotice:[NSString stringWithFormat:CGXL(@"The file is larger than %@ and was not attached."), CGXFormatByteCount([self maxBytes])]];
            else if ([code isEqual:@"unsupported_media"]) [self setNotice:CGXL(@"This file cannot be attached.")];
            else if ([code isEqual:@"capability_unavailable"]) [self setNotice:CGXL(@"This source is not available on this iPhone.")];
            else if (![code isEqual:@"cancelled"]) [self setNotice:CGXChatErrorText(e ?: CGXAPIError(code, @"none"))];
            [self changed]; return;
        }
        if ([r[@"bytes"] unsignedLongLongValue] > [self maxBytes]) { [_items removeObject:i]; [self setNotice:[NSString stringWithFormat:CGXL(@"The file is larger than %@ and was not attached."), CGXFormatByteCount([self maxBytes])]]; [self changed]; return; }
        for (NSString *k in @[@"assetId", @"name", @"mediaType", @"bytes"]) if (r[k]) i[k] = r[k];
        i[@"image"] = @([r[@"mediaType"] hasPrefix:@"image/"]);
        [self upload:i];
    }];
    [self track:task key:key finished:finished];
    return YES;
}
- (void)upload:(NSMutableDictionary *)i { [self upload:i resuming:NO]; }
- (void)upload:(NSMutableDictionary *)i resuming:(BOOL)resuming {
    NSString *key = [[i[@"key"] copy] autorelease], *op = resuming ? i[@"operationId"] : CGXChatUUID();
    i[@"operationId"] = op; i[@"phase"] = @"uploading"; i[@"progress"] = @0; i[@"retryable"] = @NO; [i removeObjectForKey:@"issue"];
    [self changed];
    NSUInteger epoch = _epoch; __block BOOL finished = NO;
    id<CGXAPITask> task = [_core perform:resuming ? @"assets.processing.resume" : @"assets.upload" parameters:@{@"operationId": op, @"assetId": i[@"assetId"]} event:^(NSDictionary *event) {
        if (epoch != _epoch || finished) return;
        NSMutableDictionary *x = [self item:key]; NSDictionary *p = event[@"payload"];
        if (!x || ![event[@"name"] isEqual:@"progress"] || ![p[@"operationId"] isEqual:op]) return;
        double total = MAX(1, [p[@"totalBytes"] doubleValue]), done = MIN(total, [p[@"completedBytes"] doubleValue]);
        BOOL processing = [p[@"phase"] isEqual:@"processing"];
        x[@"phase"] = processing ? @"processing" : @"uploading"; x[@"progress"] = @(processing ? .95 : .9 * done / total);
        [self changed];
    } completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return; [_tasks removeObjectForKey:key];
        NSMutableDictionary *x = [self item:key]; if (!x) return;
        if (e || ![r[@"state"] isEqual:@"ready"]) {
            NSString *code = e ? CGXRequestIssueCode(e) : @"invalid_response"; x[@"issue"] = code; x[@"progress"] = @1;
            if ([code isEqual:@"expired"]) x[@"phase"] = @"expired";
            // A service stop signal is never retried and stops new uploads until the session changes.
            else if (CGXIsServiceStopSignal(code)) { x[@"phase"] = @"failed"; x[@"retryable"] = @NO; _halted = YES; [self setNotice:CGXChatErrorText(e)]; }
            else if (!resuming && e && !CGXRequestMayHaveDispatched(e) && ![code isEqual:@"invalid_operation_state"]) { x[@"phase"] = @"failed"; x[@"retryable"] = @YES; }
            else x[@"phase"] = @"uncertain";
            [self changed]; return;
        }
        x[@"phase"] = @"ready"; x[@"progress"] = @1; if (r[@"remoteId"] != [NSNull null] && r[@"remoteId"]) x[@"remoteId"] = r[@"remoteId"];
        [self attach:x];
    }];
    [self track:task key:key finished:finished];
}
- (void)attach:(NSMutableDictionary *)x {
    if (!_draftId || [x[@"attached"] boolValue] || ![x[@"phase"] isEqual:@"ready"]) { [self changed]; return; }
    NSString *key = [[x[@"key"] copy] autorelease], *asset = [[x[@"assetId"] copy] autorelease], *draft = [[_draftId copy] autorelease];
    NSMutableDictionary *old = x[@"replaces"] ? [self item:x[@"replaces"]] : nil;
    NSString *replaced = [old[@"attached"] boolValue] ? old[@"assetId"] : nil;
    x[@"phase"] = @"attaching"; [self changed];
    NSUInteger epoch = _epoch; __block BOOL finished = NO;
    id<CGXAPITask> task = [_core perform:@"assets.attach" parameters:@{@"draftId": draft, @"assetId": asset, @"replaceAssetId": replaced ?: (id)[NSNull null]} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return; [_tasks removeObjectForKey:key];
        NSMutableDictionary *i = [self item:key]; if (!i) return;
        i[@"phase"] = @"ready";
        if (e || ![r[@"draftId"] isEqual:draft] || ![r[@"attachments"] containsObject:asset]) {
            i[@"issue"] = e ? CGXRequestIssueCode(e) : @"invalid_response";
            [self setNotice:[i[@"issue"] isEqual:@"size_limit"] ? [self limitText] : CGXL(@"The file is ready but was not added to the message. Tap it to try again.")];
            [self changed]; return;
        }
        // The draft's order is the order Send must repeat exactly.
        [_order setArray:r[@"attachments"]]; i[@"attached"] = @YES; [i removeObjectForKey:@"issue"];
        NSMutableDictionary *previous = i[@"replaces"] ? [self item:i[@"replaces"]] : nil;
        [i removeObjectForKey:@"replaces"];
        if (previous) { NSString *pk = previous[@"key"]; [(id<CGXAPITask>)_tasks[pk] cancel]; [_tasks removeObjectForKey:pk]; [_items removeObject:previous]; }
        [self changed];
    }];
    [self track:task key:key finished:finished];
}
- (NSString *)draftId { return _draftId; }
- (void)setDraftId:(NSString *)draftId {
    if (draftId == _draftId || [draftId isEqual:_draftId]) return;
    [_draftId release]; _draftId = [draftId copy];
    if (!draftId) return;
    for (NSMutableDictionary *i in [[_items copy] autorelease]) if ([i[@"phase"] isEqual:@"ready"] && ![i[@"attached"] boolValue] && [self item:i[@"key"]]) [self attach:i];
}
- (BOOL)checkUpload:(NSString *)key {
    NSMutableDictionary *i = [self item:key];
    if (!i || _halted || [self refuseLocked] || ![i[@"phase"] isEqual:@"uncertain"] || !i[@"assetId"] || !i[@"operationId"] || _tasks[key]) return NO;
    NSUInteger epoch = _epoch; NSString *asset = [[i[@"assetId"] copy] autorelease]; __block BOOL finished = NO;
    i[@"phase"] = @"processing"; [self changed];
    id<CGXAPITask> t = [_core perform:@"assets.status" parameters:@{@"assetId":asset} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (epoch != _epoch) return; [_tasks removeObjectForKey:key];
        NSMutableDictionary *x = [self item:key]; if (!x || ![x[@"assetId"] isEqual:asset]) return;
        if (!e && [r[@"state"] isEqual:@"ready"] && [r[@"available"] isEqual:@YES]) { x[@"phase"] = @"ready"; [self attach:x]; return; }
        if (!e && [r[@"processingResumable"] isEqual:@YES]) { [self upload:x resuming:YES]; return; }
        x[@"phase"] = @"uncertain";
        if (e) { x[@"issue"] = CGXRequestIssueCode(e); if (CGXIsServiceStopSignal(CGXRequestIssueCode(e))) _halted = YES; }
        [self setNotice:e ? CGXChatErrorText(e) : CGXL(@"The upload is still unconfirmed. Its bytes were not sent again.")]; [self changed];
    }];
    [self track:t key:key finished:finished]; return YES;
}
- (BOOL)retry:(NSString *)key {
    NSMutableDictionary *i = [self item:key]; if (!i || [self refuseLocked]) return NO;
    if ([i[@"phase"] isEqual:@"failed"] && [i[@"retryable"] boolValue] && i[@"assetId"]) { [self upload:i]; return YES; }
    if ([i[@"phase"] isEqual:@"ready"] && ![i[@"attached"] boolValue] && _draftId) { [self attach:i]; return YES; }
    return NO;
}
- (void)remove:(NSString *)key {
    NSMutableDictionary *i = [self item:key]; if (!i) return;
    if (_locked && [i[@"attached"] boolValue] && [self refuseLocked]) return; // the reserved draft's selection is immutable
    id<CGXAPITask> t = [[_tasks[key] retain] autorelease]; [_tasks removeObjectForKey:key];
    for (NSMutableDictionary *other in _items) if ([other[@"replaces"] isEqual:key]) [other removeObjectForKey:@"replaces"];
    BOOL attached = [i[@"attached"] boolValue]; NSString *asset = [[i[@"assetId"] copy] autorelease], *draft = [[_draftId copy] autorelease];
    [[i retain] autorelease]; [_items removeObject:i]; [t cancel];
    if (!attached || !draft) { [self changed]; return; }
    NSUInteger epoch = _epoch;
    // Detach changes only the draft's selection; the uploaded file stays on the service.
    // A Library selection (library.attach) is released with library.detach; the remote file stays.
    NSString *detach = [i[@"library"] boolValue] ? @"library.detach" : @"assets.detach";
    [_core perform:detach parameters:@{@"draftId": draft, @"assetId": asset} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (epoch != _epoch) return;
        if (!e && [r[@"detached"] boolValue]) [_order removeObject:asset];
        else if ([e.userInfo[@"code"] isEqual:@"not_found"]) [_order removeObject:asset];
        else { [i setObject:CGXRequestIssueCode(e) forKey:@"issue"]; [_items addObject:i]; [self setNotice:CGXL(@"The file could not be removed from the message.")]; }
        [self changed];
    }];
    [self changed];
}
- (void)checkStatus {
    NSUInteger epoch = _epoch;
    for (NSDictionary *i in [[_items copy] autorelease]) {
        if (!i[@"assetId"] || ![i[@"phase"] isEqual:@"ready"] || [i[@"library"] boolValue]) continue; // Library handles are re-read before every Send by the resolver
        NSString *key = i[@"key"];
        [_core perform:@"assets.status" parameters:@{@"assetId": i[@"assetId"]} event:nil completion:^(NSDictionary *r, NSError *e) {
            if (epoch != _epoch) return;
            NSMutableDictionary *x = [self item:key]; if (!x || ![x[@"phase"] isEqual:@"ready"]) return;
            NSString *state = r[@"state"];
            if (e) { x[@"phase"] = @"unavailable"; x[@"issue"] = CGXRequestIssueCode(e); }
            else if ([state isEqual:@"expired"]) x[@"phase"] = @"expired";
            else if (![r[@"available"] boolValue]) { x[@"phase"] = @"unavailable"; x[@"issue"] = state ?: @"unknown"; }
            else return;
            [self setNotice:CGXL(@"A file is no longer available. Remove it or replace it with a new copy.")];
            [self changed];
        }];
    }
}
- (NSArray *)attachedAssetIds { return [[_order copy] autorelease]; }
- (BOOL)adoptLibraryDraft:(NSDictionary *)draft item:(NSDictionary *)item {
    NSArray *ids = draft[@"attachments"];
    if (_locked || !_draftId || ![draft[@"draftId"] isEqual:_draftId] || ![ids isKindOfClass:NSArray.class] || ids.count > 4) return NO;
    for (NSString *a in _order) if (![ids containsObject:a]) return NO; // the returned Draft must keep every current attachment
    NSMutableArray *added = [NSMutableArray array]; for (NSString *a in ids) if (![_order containsObject:a]) [added addObject:a];
    if (added.count != 1) return NO;
    NSString *handle = added[0];
    [_items addObject:[NSMutableDictionary dictionaryWithObjectsAndKeys:handle, @"key", handle, @"assetId", (item[@"name"] ?: @""), @"name", ([item[@"mediaType"] isKindOfClass:NSString.class] ? item[@"mediaType"] : @"application/octet-stream"), @"mediaType",
        ([item[@"bytes"] isKindOfClass:NSNumber.class] ? item[@"bytes"] : @0), @"bytes", @NO, @"image", @"ready", @"phase", @1, @"progress", @YES, @"attached", @YES, @"library", @NO, @"retryable", nil]];
    [_order release]; _order = [ids mutableCopy];
    [self setNotice:nil]; [self changed]; return YES;
}
- (NSArray *)sentItems {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *i in _items) if ([i[@"attached"] boolValue]) [out addObject:@{@"name": i[@"name"] ?: @"", @"image": i[@"image"] ?: @NO, @"assetId":i[@"assetId"]?:@""}];
    return out;
}
- (BOOL)busy { for (NSDictionary *i in _items) if ([@[@"acquiring", @"uploading", @"processing", @"attaching"] containsObject:i[@"phase"]]) return YES; return NO; }
- (BOOL)blocksSend {
    if ([self busy]) return YES;
    for (NSDictionary *i in _items) if (![i[@"phase"] isEqual:@"ready"] || ![i[@"attached"] boolValue]) return YES;
    return NO;
}
- (void)clearAfterSend { _epoch++; for (id<CGXAPITask> t in _tasks.allValues) [t cancel]; [_tasks removeAllObjects]; [_items removeAllObjects]; [_order removeAllObjects]; [_draftId release]; _draftId = nil; [self setNotice:nil]; [self changed]; }
- (void)reset { _locked = NO; _halted = NO; [self clearAfterSend]; [_limits release]; _limits = nil; }
- (void)setLocked:(BOOL)locked { if (locked == _locked) return; _locked = locked; if (!locked && [_notice isEqual:CGXL(@"The unsent message keeps its files until you send it again or send a new message.")]) [self setNotice:nil]; [self changed]; }
- (void)prepareForBackground {
    // Cancel through Core: a started upload reports dispatch "possible" and becomes uncertain.
    for (id<CGXAPITask> t in [[_tasks.allValues copy] autorelease]) [t cancel];
}
- (NSDictionary *)diagnostics {
    NSMutableArray *phases = [NSMutableArray array]; for (NSDictionary *i in _items) [phases addObject:i[@"phase"]];
    return @{@"items": @(_items.count), @"phases": phases, @"attached": @(_order.count), @"hasDraft": @(_draftId != nil), @"busy": @([self busy]), @"blocksSend": @([self blocksSend])};
}
@end
