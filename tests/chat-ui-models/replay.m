// Production chat models and journals over a synthetic generation and media backend.
#define CGX_CONTROLS_FIXTURE_NO_MAIN 1
#import "../../ios/core/CGXContent.h"
#import "../../ios/screens/account/CGXSignInNotice.h"
#import "../../ios/screens/attachments/CGXAttachmentDownloads.h"
#import "../../ios/screens/attachments/CGXDraftAttachments.h"
#import "../../ios/screens/common/CGXChatCapabilities.h"
#import "../../ios/screens/common/CGXChatModelDelegate.h"
#import "../../ios/screens/common/CGXRequestOutcome.h"
#import "../../ios/screens/conversation-catalog/CGXConversationSearch.h"
#import "../../ios/screens/conversation-catalog/CGXConversationSourceRows.h"
#import "../../ios/screens/generation/CGXGenerationPresentation.h"
#import "../../ios/screens/messages/CGXMessageTextScale.h"
#import "../../ios/screens/models/CGXModelCatalog.h"
#import "../../ios/screens/translation/CGXTranslation.h"
#import "../api/operation-controls/replay.m"
#import "../../ios/api/generation/CGXGenerationOperationCore.h"
#import "../../ios/api/generation/CGXNativeGenerationProvider.h"
#import "../../ios/api/attachments/CGXAttachmentProvider.h"
#import "../../ios/api/attachments/CGXAttachmentPolicy.h"
#import "../../ios/api/CGXAPIWire.h"
#import "../../ios/api/CGXAPIHTTP.h"
#import "../../ios/core/CGXFiles.h"
#import "../../ios/chat/CGXChatUIState.h"
#import "../../ios/chat/CGXChatNativePolicy.h"
#import "../../ios/chat/CGXChatNativeHTTP.h"
#import "../../ios/chat/CGXIncident.h"
#import "../../ios/screens/generation/CGXGenerationActions.h"
#import "../../ios/screens/dictation/CGXDictationModel.h"
#import <ImageIO/ImageIO.h>
#import <CommonCrypto/CommonDigest.h>
#include <sys/stat.h>
#import <CoreGraphics/CoreGraphics.h>

NSString *const CGXAPIHTTPErrorDomain = @"NoHTTPInChatUIFixture";
static NSString *sendFixture;
static NSData *sendBurst;
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *r, NSString *roots, NSSet *hosts, NSDictionary *options, BOOL (^cancelled)(void), CGXAPIHTTPHeaders headers, CGXAPIHTTPBytes bytes, NSError **error) {
    if (sendFixture) {
        NSString *fixture = sendFixture;
        sendFixture = nil;
        NCheck(headers != nil);
        if ([fixture isEqual:@"burst"]) {
            NCheck(headers(200,@{@"Content-Type":@"text/event-stream"}));
            if (bytes(sendBurst)) return @{@"status":@200,@"certificateVerified":@YES};
            *error = [NSError errorWithDomain:CGXAPIHTTPErrorDomain code:CGXAPIHTTPConsumerStopped userInfo:nil];
            return nil;
        }
        if ([fixture isEqual:@"owner_timeout"]) {
            NCheck(headers(200,@{@"Content-Type":@"application/json"}));
            *error = [NSError errorWithDomain:CGXAPIHTTPErrorDomain code:CGXAPIHTTPIdleTimeout userInfo:nil];
            return nil;
        }
        if ([fixture isEqual:@"wrong_type"]) {
            NCheck(!headers(200,@{@"Content-Type":@"text/html"}));
        } else if ([fixture isEqual:@"limited"]) {
            NCheck(!headers(429,@{@"Content-Type":@"application/json"}));
        } else {
            NCheck(headers(200,@{@"Content-Type":@"text/event-stream; charset=utf-8"}));
            NCheck(!bytes([@"data: {\"error\":\"rate_limit_exceeded\"}\n\n" dataUsingEncoding:NSUTF8StringEncoding]));
        }
        *error = [NSError errorWithDomain:CGXAPIHTTPErrorDomain code:CGXAPIHTTPConsumerStopped userInfo:nil];
        return nil;
    }
    (void)r; (void)roots; (void)hosts; (void)options; (void)cancelled; (void)headers; (void)bytes; (void)error; NCheck(NO); return nil;
}

static NSUInteger ui8Checks = 0;
static const char *effortIntegration = "not-run";
static NSMutableSet *ui8Operations;
#define UCheck(...) do { ui8Checks++; if (!(__VA_ARGS__)) { fprintf(stderr, "CHAT_UI_MODEL_CHECK_FAILED line=%d\n", __LINE__); exit(1); } } while (0)
static NSData *J(id v) { return [NSJSONSerialization dataWithJSONObject:v options:0 error:NULL]; }

// The same synthetic conversation the API8 harness uses: a user message with an
// image and its attachment entry, an answer with a result file and a citation.
static NSDictionary *Conversation(void) {
    NSString *root = @"55555555-5555-4555-8555-555555555555";
    NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"multimodal_text", @"parts": @[@{@"content_type": @"image_asset_pointer", @"asset_pointer": @"sediment://file_user", @"width": @1, @"height": @1}, @"original user"]}, @"status": @"finished_successfully", @"metadata": @{@"attachments": @[@{@"id": @"file_user", @"name": @"old.png", @"mime_type": @"image/png", @"size": @1}]}};
    NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"original answer"]}, @"status": @"finished_successfully", @"end_turn": @YES, @"metadata": @{@"attachments": @[@{@"id": @"file_fixture", @"name": @"result.txt"}], @"citations": @[@{@"url": @"https://example.com/source", @"title": @"Source"}, @{@"url": @"https://example.com/source", @"title": @"Duplicate"}]}};
    return CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"Synthetic", @"current_node": AID, @"mapping": @{root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]}, UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user}, AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": assistant}}}), CID, NULL);
}

// Bottom provider: history/models/search reads, the ordinary native Send (not a
// planned generation) and the planned-generation transport of API8.
@interface U8Bottom : NSObject <CGXAPIProvider, CGXNativeGenerationHost> {
@public NSDictionary *plan, *lastSend; NSUInteger plans, sends, searches; BOOL pending, thinking, rejectBefore, noStatus; CGXAPIReply waiting; NSArray *searchPages, *modelItems; NSString *rejectCode;
}
@end
@implementation U8Bottom
- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    (void)ctx; NineTask *t = [[[NineTask alloc] init] autorelease];
    if ([op isEqual:@"history.get"]) reply(Conversation(), nil);
    else if ([op isEqual:@"models.list"]) reply(@{@"items": modelItems ?: @[@{@"id": @"auto", @"title": @"Auto", @"capabilities": @[]}, @{@"id": @"synthetic-model", @"title": @"Synthetic", @"capabilities": @[]}], @"selectedModelId": @"auto"}, nil);
    else if ([op isEqual:@"history.search"]) {
        searches++;
        id token = p[@"pageToken"]; id next = token == [NSNull null] ? (id)@"offset:1" : (id)[NSNull null];
        NSString *identifier = token == [NSNull null] ? CID : @"66666666-6666-4666-8666-666666666666";
        reply(@{@"items": @[@{@"id": identifier, @"title": [@"Found " stringByAppendingString:p[@"query"]], @"updatedAt": @1700000000, @"archived": @NO, @"snippet": @"…"}], @"nextToken": next}, nil);
    } else if ([op isEqual:@"messages.send"]) {
        // The existing native Send: receives the parameters unchanged through every API8 layer.
        sends++; [lastSend release]; lastSend = [p copy];
        NSString *operation = p[@"operationId"];
        NSDictionary *receipt = @{@"operationId": operation, @"state": @"streaming", @"conversationId": CID, @"userMessageId": @"77777777-7777-4777-8777-777777777777", @"assistantMessageId": @"88888888-8888-4888-8888-888888888888", @"persisted": @NO};
        if (event) { event(@{@"name": @"state", @"payload": receipt}); event(@{@"name": @"message", @"payload": @{@"operationId": operation, @"sequence": @1, @"conversationId": CID, @"messageId": @"88888888-8888-4888-8888-888888888888", @"text": @"Ordinary answer", @"finished": @YES}}); }
        NSMutableDictionary *done = [[receipt mutableCopy] autorelease]; done[@"state"] = @"completed"; done[@"persisted"] = @YES; reply(done, nil);
    } else if ([op isEqual:@"messages.reconcile"]) reply(@{@"operationId": p[@"operationId"], @"state": @"completed", @"conversationId": CID, @"userMessageId": plan[@"userMessageId"] ?: UID, @"assistantMessageId": AID, @"persisted": @YES}, nil);
    else reply(nil, CGXAPIError(@"capability_unverified", @"none"));
    return t;
}
- (id<CGXAPITask>)executeNativePlan:(NSDictionary *)p context:(NSDictionary *)ctx event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    (void)ctx; plans++; [plan release]; plan = [p copy]; NineTask *t = [[[NineTask alloc] init] autorelease];
    if (rejectBefore) { reply(nil, CGXAPIError(rejectCode ?: @"network_unavailable", @"none")); return t; }
    NSString *op = p[@"parameters"][@"operationId"];
    NSDictionary *receipt = @{@"operationId": op, @"state": @"streaming", @"conversationId": CID, @"userMessageId": p[@"userMessageId"], @"assistantMessageId": AID, @"persisted": @NO};
    if (event) {
        event(@{@"name": @"state", @"payload": receipt});
        if (!noStatus) event(@{@"name": @"status", @"payload": @{@"operationId": op, @"phase": @"thinking", @"label": @"", @"sequence": @0}});
        if (!thinking) event(@{@"name": @"message", @"payload": @{@"operationId": op, @"sequence": @1, @"conversationId": CID, @"messageId": AID, @"text": @"planned answer", @"finished": @YES}});
    }
    if (pending) { [waiting release]; waiting = [reply copy]; t->stop = [^{ if (waiting) { CGXAPIReply cb = [[waiting copy] autorelease]; [waiting release]; waiting = nil; cb(nil, CGXAPIError(@"cancelled", @"possible")); } } copy]; return t; }
    NSMutableDictionary *r = [[receipt mutableCopy] autorelease]; r[@"state"] = @"completed"; r[@"persisted"] = @((BOOL)![p[@"temporary"] boolValue]);
    reply(@{@"receipt": r, @"streamComplete": @YES, @"assistant": @{@"text": @"Found answer", @"parts": @[@{@"kind": @"citation", @"data": @{@"url": @"https://example.com/web", @"title": @"Web"}}]}}, nil);
    return t;
}
- (void)dealloc { [plan release]; [lastSend release]; [waiting release]; [searchPages release]; [super dealloc]; }
@end

@interface U8HTTP : NSObject <CGXAttachmentHTTP> { @public NSUInteger requests; BOOL fail, expired, hold; CGXAPIReply held; }
@end
@implementation U8HTTP
- (id<CGXAPITask>)request:(NSURLRequest *)r kind:(NSString *)kind file:(NSString *)file context:(NSDictionary *)ctx completion:(CGXAPIReply)reply {
    (void)ctx; requests++; NCheck([r valueForHTTPHeaderField:@"Authorization"] == nil); NineTask *t = [[[NineTask alloc] init] autorelease];
    if (fail) { reply(nil, CGXAPIError(@"network_unavailable", @"possible")); return t; }
    if (hold && [kind isEqual:@"blob"]) { [held release]; held = [reply copy]; t->stop = [^{ if (held) { CGXAPIReply cb = [[held copy] autorelease]; [held release]; held = nil; cb(nil, CGXAPIError(@"cancelled", @"possible")); } } copy]; return t; }
    if ([kind isEqual:@"process"] && expired) { reply(nil, CGXAPIError(@"expired", @"possible")); return t; }
    if ([kind isEqual:@"process"]) reply(@{@"status": @200, @"json": @{@"file_id": file, @"ready": @YES}}, nil);
    else if ([kind isEqual:@"blob"]) reply(@{@"status": @201}, nil);
    else if ([kind isEqual:@"content"]) reply(@{@"status": @200, @"bytes": [@"downloaded fixture" dataUsingEncoding:NSUTF8StringEncoding]}, nil);
    else if ([r.HTTPMethod isEqual:@"POST"]) reply(@{@"status": @200, @"json": @{@"file_id": [NSString stringWithFormat:@"file_up%lu", (unsigned long)requests], @"upload_url": @"https://storage.invalid/signed?PRIVATE_SIGNATURE_CANARY=1", @"upload_headers": @{}}}, nil);
    else reply(@{@"status": @200, @"json": @{@"download_url": @"https://chatgpt.com/backend-api/estuary/content?PRIVATE_SIGNATURE_CANARY=2", @"file_name": @"result.txt"}}, nil);
    return t;
}
- (void)dealloc { [held release]; [super dealloc]; }
@end

@interface U8Picker : NSObject <CGXAttachmentAcquisition> { @public NSURL *document, *image; NSUInteger calls; BOOL cancel; }
@end
@implementation U8Picker
- (id<CGXAPITask>)acquire:(NSString *)source selection:(NSString *)s completion:(void (^)(NSURL *, NSError *))reply {
    (void)s; calls++; if (cancel) { reply(nil, CGXAPIError(@"cancelled", @"none")); return [[[NineTask alloc] init] autorelease]; }
    reply([source isEqual:@"document"] ? document : image, nil); return [[[NineTask alloc] init] autorelease];
}
- (void)dealloc { [document release]; [image release]; [super dealloc]; }
@end

@interface U8Auth : NSObject <CGXAPIInteractionHost> { @public NSString *provider; NSUInteger presentations; }
@end
@implementation U8Auth
- (id<CGXAPITask>)presentProvider:(NSString *)p session:(CGXWebSession *)session generation:(NSUInteger)generation completion:(void (^)(NSString *))reply {
    (void)session; (void)generation; (void)reply; presentations++; [provider release]; provider = [p copy]; return [[[NineTask alloc] init] autorelease];
}
- (void)dealloc { [provider release]; [super dealloc]; }
@end

// A Core whose replies a test scripts directly: drives model edge cases that the
// composed fixtures cannot reach (proven pre-dispatch upload failure, paging, late
// callbacks after a reset). It still uses the real registry for CGXChatSupportsFeature.
@interface U8ScriptCore : CGXAPICore { @public NSMutableArray *calls; NSMutableDictionary *replies; NSMutableArray *held; }
@end
@implementation U8ScriptCore
- (id<CGXAPITask>)perform:(NSString *)op parameters:(NSDictionary *)p event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    [calls addObject:@{@"op": op, @"p": p ?: @{}}]; NineTask *t = [[[NineTask alloc] init] autorelease];
    id script = replies[op];
    if ([script isEqual:@"hold"]) { [held addObject:@{@"reply": [[reply copy] autorelease], @"event": event ? [[event copy] autorelease] : (id)[NSNull null], @"p": p}]; return t; }
    if ([script isKindOfClass:[NSError class]]) { reply(nil, script); return t; }
    NSDictionary *(^make)(NSDictionary *) = script;
    if (make) { if (event && [op isEqual:@"assets.upload"]) event(@{@"name": @"progress", @"payload": @{@"operationId": p[@"operationId"], @"completedBytes": @5, @"totalBytes": @10, @"phase": @"uploading"}}); reply(make(p), nil); }
    else reply(nil, CGXAPIError(@"capability_unverified", @"none"));
    return t;
}
- (void)dealloc { [calls release]; [replies release]; [held release]; [super dealloc]; }
@end

@interface U8Delegate : NSObject <CGXChatModelDelegate> { @public NSUInteger changes; }
@end
@implementation U8Delegate
- (void)chatModelDidChange:(id)model { (void)model; changes++; }
@end

typedef struct { CGXAPICore *core; U8Bottom *bottom; U8HTTP *http; U8Picker *picker; U8Auth *auth; NineHTTP *controls; NineRecorder *recorder; CGXChatOperationControls *nine; CGXNativeGenerationProvider *eight; CGXAttachmentProvider *media; } U8Stack;

static U8Stack Compose8(NSDictionary *registry, NSString *directory, BOOL basic) {
    U8Stack s; NSFileManager *fm = [NSFileManager defaultManager];
    NSString *documents = [directory stringByAppendingPathComponent:@"Documents"], *inbox = [documents stringByAppendingPathComponent:@"Inbox"];
    NCheck([fm createDirectoryAtPath:inbox withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:NULL]);
    CGXFiles *vault = basic ? nil : [CGXFiles chatVaultInDocuments:documents error:NULL]; NCheck(basic || vault != nil);
    s.bottom = [[[U8Bottom alloc] init] autorelease]; s.http = [[[U8HTTP alloc] init] autorelease]; s.picker = [[[U8Picker alloc] init] autorelease]; s.auth = [[[U8Auth alloc] init] autorelease];
    Provider *transport = [[[Provider alloc] init] autorelease]; transport->immediate = YES;
    CGXWebSession *session = Session(Active(), transport, [[[Jar alloc] init] autorelease]);
    CGXAPISessionProvider *auth = [[[CGXAPISessionProvider alloc] initWithSession:session host:s.auth next:s.bottom] autorelease];
    CGXAPILocalProvider *local = [[[CGXAPILocalProvider alloc] initWithNext:auth] autorelease];
    s.media = nil;
    if (!basic) s.media = [[[CGXAttachmentProvider alloc] initWithNext:local vault:vault inbox:inbox HTTP:s.http picker:s.picker journal:[directory stringByAppendingPathComponent:@"media"] capabilities:[NSSet setWithArray:@[@"upload", @"download"]] error:NULL] autorelease]; NCheck(basic || s.media != nil);
    s.eight = [[[CGXNativeGenerationProvider alloc] initWithNext:(s.media ?: (id<CGXAPIProvider>)local) generation:s.bottom media:s.media capabilities:CGXChatGenerationCapabilities(!basic)] autorelease]; NCheck(s.eight != nil);
    s.controls = [[[NineHTTP alloc] init] autorelease]; s.recorder = basic ? nil : [[[NineRecorder alloc] init] autorelease];
    NSString *coreJournal = [directory stringByAppendingPathComponent:@"core"];
    s.nine = [[[CGXChatOperationControls alloc] initWithNext:s.eight HTTP:s.controls recorder:s.recorder coreJournalDirectory:coreJournal controlJournalDirectory:[directory stringByAppendingPathComponent:@"nine"] capabilities:(basic ? [NSSet setWithObject:@"stop"] : [NSSet setWithArray:@[@"stop", @"transcribe"]]) error:NULL] autorelease]; NCheck(s.nine != nil);
    s.core = [[[CGXGenerationOperationCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:s.nine journalDirectory:coreJournal error:NULL] autorelease]; NCheck(s.core != nil);
    [s.core setContextKey:@"synthetic-owner-ui8"]; Call(s.core, @"auth.restore", @{}, nil);
    if (basic) return s;
    NSString *text = [inbox stringByAppendingPathComponent:@"notes.txt"]; NCheck([[@"file bytes" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:text atomically:YES]);
    s.picker->document = [[NSURL fileURLWithPath:text] retain];
    unsigned char pixel[4] = {0, 0, 0, 255}; CGColorSpaceRef color = CGColorSpaceCreateDeviceRGB(); CGContextRef bitmap = CGBitmapContextCreate(pixel, 1, 1, 8, 4, color, (CGBitmapInfo)kCGImageAlphaPremultipliedLast); CGImageRef image = CGBitmapContextCreateImage(bitmap);
    NSURL *imageURL = [NSURL fileURLWithPath:[inbox stringByAppendingPathComponent:@"photo.png"]]; CGImageDestinationRef dest = CGImageDestinationCreateWithURL((CFURLRef)imageURL, CFSTR("public.png"), 1, NULL); NCheck(dest != NULL);
    CGImageDestinationAddImage(dest, image, NULL); NCheck(CGImageDestinationFinalize(dest)); CFRelease(dest); CGImageRelease(image); CGContextRelease(bitmap); CGColorSpaceRelease(color);
    s.picker->image = [imageURL retain];
    return s;
}
static void Stop(U8Stack s) { [s.nine deactivate]; [s.eight deactivate]; [s.media deactivate]; }

// Runs one UI operation the way CGXChatConversationController does: events into
// the state and the API9 action model, the receipt into both.
static void Perform(CGXAPICore *core, NSString *op, NSDictionary *p, CGXChatConversationState *state, CGXGenerationActions *actions) {
    [ui8Operations addObject:op];
    [core perform:op parameters:p event:^(NSDictionary *e) { if (getenv("CHAT_MODELS_DEBUG")) fprintf(stderr, "event %s\n", [[e description] UTF8String]); [actions receivedEvent:e]; [state receiveEvent:e]; } completion:^(NSDictionary *r, NSError *e) {
        if (getenv("CHAT_MODELS_DEBUG")) fprintf(stderr, "%s -> %s %s\n", op.UTF8String, [[r description] UTF8String], [[e.userInfo description] UTF8String]);
        [state finishReceipt:r error:e]; [actions finished:r error:e]; }];
}
static NSDictionary *C(CGXAPICore *core, NSString *op, NSDictionary *p, NSString *expected) { [ui8Operations addObject:op]; return Call(core, op, p, expected); }
static CGXChatConversationState *Loaded(CGXAPICore *core) {
    CGXChatConversationState *s = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease];
    UCheck([s acceptConversation:C(core, @"history.get", @{@"conversationId": CID}, nil)]); return s;
}

static void Features(NSDictionary *registry, U8Stack s, NSString *directory) {
    NSArray *keys = CGXChatFeatureKeys(); UCheck(keys.count == 23);
    NSArray *selected = [[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@"tests/chat-ui-models/features.json"] options:0 error:NULL][@"selected"] valueForKey:@"featureId"];
    UCheck(selected.count == 23 && [[NSSet setWithArray:selected] isEqual:[NSSet setWithArray:keys]]);
    for (NSString *k in keys) { UCheck(CGXChatSupportsFeature(s.core, k)); for (NSString *op in CGXOperationsForChatFeature(k)) UCheck([CGXAttachmentRegistry(registry)[@"operations"] indexOfObjectPassingTest:^BOOL(id o, NSUInteger i, BOOL *stop) { (void)i; (void)stop; return [o[@"id"] isEqual:op]; }] != NSNotFound); }
    for (NSString *voice in @[@"voice.conversation", @"voice.interrupt", @"voice.mute", @"voice.end", @"voice.resume", @"voice.connection_recovery"]) UCheck(!CGXChatSupportsFeature(s.core, voice));
    // The pre-API8 Core (no assets.attach) offers none of the API8 controls.
    CGXAPICore *base = [[[CGXAPICore alloc] initWithRegistry:registry provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"base"] error:NULL] autorelease];
    UCheck(base != nil); for (NSString *k in keys) UCheck(!CGXChatSupportsFeature(base, k));
    CGXSetAdmittedChatFeatures([NSSet setWithObject:CGXChatFeatureEdit]); UCheck(CGXChatSupportsFeature(s.core, CGXChatFeatureEdit) && !CGXChatSupportsFeature(s.core, CGXChatFeatureTranslate)); CGXSetAdmittedChatFeatures(nil);
    UCheck(CGXGenerationStatusTitle(@"thinking").length && CGXGenerationStatusTitle(@"searching").length && CGXGenerationStatusTitle(@"preparing").length && !CGXGenerationStatusTitle(@"writing") && !CGXGenerationStatusTitle(@"complete"));
}

static void Ordinary(U8Stack s) {
    // Regular Send keeps its exact DTO and goes to the existing native provider, not to a planned generation.
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    st.text = @"Ordinary question 🙂"; C(s.core, @"messages.newDraft", st.draftRequest, nil);
    UCheck([st.draftRequest[@"modelId"] isEqual:@"web-current"] && [st.draftRequest[@"temporary"] isEqual:@NO]);
    NSUInteger plans = s.bottom->plans; NSDictionary *p = [st beginSend]; [a beganSend:p];
    UCheck([p[@"attachments"] isEqual:@[]] && [p[@"temporary"] isEqual:@NO] && [p[@"modelId"] isEqual:@"web-current"] && [p.allKeys count] == 7);
    Perform(s.core, @"messages.send", p, st, a);
    if (getenv("CHAT_MODELS_DEBUG")) fprintf(stderr, "plans %lu/%lu sends %lu last %s p %s phase %s\n", (unsigned long)s.bottom->plans, (unsigned long)plans, (unsigned long)s.bottom->sends, [[s.bottom->lastSend description] UTF8String], [[p description] UTF8String], [st.phase UTF8String]);
    UCheck(s.bottom->plans == plans && s.bottom->sends == 1 && [s.bottom->lastSend isEqual:p]);
    UCheck([st.phase isEqual:@"completed"] && !st.uncertain && [st.text isEqual:@""] && [st.conversationId isEqual:CID]);
    // The finished rows carry the receipt IDs, so Edit and New answer work at once.
    UCheck([st.messages[0][@"id"] isEqual:@"77777777-7777-4777-8777-777777777777"] && [st.messages[1][@"id"] isEqual:@"88888888-8888-4888-8888-888888888888"]);
    UCheck([st canEditMessage:@"77777777-7777-4777-8777-777777777777"] && [st canRegenerate:@"88888888-8888-4888-8888-888888888888"] && ![st canEditMessage:@"88888888-8888-4888-8888-888888888888"]);
}

static void StorageFallback(NSDictionary *registry, NSString *directory) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *docs = [directory stringByAppendingPathComponent:@"Documents"];
    NCheck([fm createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL]);
    NSError *error = nil;
    NCheck([CGXFiles chatVaultInDocuments:docs error:&error] && !error);
    NSString *vault = [docs stringByAppendingPathComponent:@"MediaFiles-v1"];
    NSString *orphan = [vault stringByAppendingPathComponent:@"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa.blob"];
    NCheck([@"preserve" writeToFile:orphan atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
    NCheck(![CGXFiles chatVaultInDocuments:docs error:&error] && [error.localizedDescription isEqual:@"files.orphan"]);
    U8Stack fallback = Compose8(registry, directory, YES);
    CGXChatSetLocalServices(fallback.core, NO, NO);
    UCheck(!CGXChatCanRecord(fallback.core) && !CGXChatSupportsFeature(fallback.core, CGXChatFeatureDictationRetry));
    UCheck(!CGXChatSupportsFeature(fallback.core, CGXChatFeatureFiles) && !CGXChatSupportsFeature(fallback.core, CGXChatFeatureCamera));
    UCheck(CGXChatSupportsFeature(fallback.core, CGXChatFeatureModels));
    Ordinary(fallback);
    __block int refused = 0;
    for (NSString *op in @[@"assets.acquire", @"messages.send", @"messages.newDraft"]) {
        [fallback.eight execute:op parameters:@{@"attachments":@[@"unavailable-file"]} context:@{} event:nil
            completion:^(NSDictionary *r, NSError *e){
                NCheck(!r && [e.userInfo[@"code"] isEqual:@"storage_failure"] && [e.userInfo[@"dispatch"] isEqual:@"none"]);
                refused++;
            }];
    }
    NCheck(refused == 3 && fallback.bottom->sends == 1 && !fallback.bottom->plans);
    NCheck([[NSString stringWithContentsOfFile:orphan encoding:NSUTF8StringEncoding error:NULL] isEqual:@"preserve"]);
    Stop(fallback);
    NSString *other = [directory stringByAppendingPathComponent:@"other/Documents"];
    NCheck([fm createDirectoryAtPath:other withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:NULL]);
    NCheck([fm createSymbolicLinkAtPath:[other stringByAppendingPathComponent:@"Inbox"] withDestinationPath:vault error:NULL]);
    NCheck(![CGXFiles chatVaultInDocuments:other error:&error] && [error.localizedDescription isEqual:@"files.inbox"]);
}

static void Temporary(U8Stack s) {
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    NSString *before = [[st.draftId copy] autorelease]; UCheck([st setTemporary:YES] && st.temporary && ![st.draftId isEqual:before]);
    UCheck([st.draftRequest[@"temporary"] isEqual:@YES]); C(s.core, @"messages.newDraft", st.draftRequest, nil);
    st.text = @"Temporary question"; NSDictionary *p = [st beginSend]; [a beganSend:p]; UCheck([p[@"temporary"] isEqual:@YES]);
    UCheck(![st setTemporary:NO]); // fixed once the chat has messages
    Perform(s.core, @"messages.send", p, st, a);
    // Completed but deliberately not persisted: delivered, no false "saved in history", no uncertainty.
    UCheck([s.bottom->plan[@"body"][@"history_and_training_disabled"] boolValue] && [s.bottom->plan[@"temporary"] boolValue]);
    UCheck([st.phase isEqual:@"completed"] && !st.uncertain && st.temporary && [st.messages.lastObject[@"text"] isEqual:@"planned answer"]);
    UCheck(![st canEditMessage:st.messages[0][@"id"]] && ![st canRegenerate:st.messages[1][@"id"]] && ![st beginWebSearch]);
    NSDictionary *snapshot = @{@"schema": @1, @"operationId": @"op-temp", @"conversationId": [NSNull null], @"completed": @NO, @"text": @"partial", @"userMessageId": UID, @"request": @{@"operationId": @"op-temp", @"text": @"q", @"parentMessageId": UID, @"draftId": @"d", @"temporary": @YES}};
    CGXChatConversationState *r = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; UCheck([r restoreRecoverySnapshot:snapshot] && r.temporary && r.uncertain);
}

static void EditRegenerate(U8Stack s) {
    CGXChatConversationState *st = Loaded(s.core); CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    // history.get parts: citations (deduplicated), the answer's file, the user's image (its attachment entry is the same file).
    NSDictionary *user = st.messages[0], *answer = st.messages[1];
    UCheck([answer[@"sources"] count] == 1 && [answer[@"sources"][0][@"url"] isEqual:@"https://example.com/source"]);
    UCheck([answer[@"files"] count] == 1 && [answer[@"files"][0][@"fileId"] isEqual:@"file_fixture"] && [user[@"images"] count] == 1 && ![user[@"files"] count]);
    UCheck([st canEditMessage:UID] && ![st canEditMessage:AID] && [st canRegenerate:AID] && ![st canRegenerate:UID] && ![st canEditMessage:@"local-user-x"]);
    UCheck(st.branchEditable);
    st.text = @"A new draft typed meanwhile";
    NSDictionary *p = [st beginEditMessage:UID text:@"edited text"]; [a beganSend:p];
    UCheck([p[@"messageId"] isEqual:UID] && [p[@"conversationId"] isEqual:CID] && [p[@"modelId"] isEqual:@"web-current"] && [p.allKeys count] == 5);
    UCheck([st.messages.lastObject[@"role"] isEqual:@"assistant"] && [st.messages[0][@"text"] isEqual:@"edited text"] && [st.messages[0][@"images"] count] == 1);
    Perform(s.core, @"messages.edit", p, st, a); [a beganSend:@{}];
    UCheck([s.bottom->plan[@"body"][@"action"] isEqual:@"next"] && [s.bottom->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"][0][@"id"] isEqual:@"file_user"]);
    UCheck([st.phase isEqual:@"completed"] && [st.kind isEqual:@"edit"] && [st.text isEqual:@"A new draft typed meanwhile"] && !a.canRetry);
    // Regenerate: variant of the nearest user message, the draft stays.
    st = Loaded(s.core); a = [[[CGXGenerationActions alloc] initWithState:st] autorelease]; st.text = @"draft kept";
    p = [st beginRegenerate:AID]; [a beganSend:p]; UCheck([p[@"assistantMessageId"] isEqual:AID] && [p.allKeys count] == 4 && st.messages.count == 2);
    Perform(s.core, @"messages.regenerate", p, st, a); [a beganSend:@{}];
    UCheck([s.bottom->plan[@"body"][@"action"] isEqual:@"variant"] && [s.bottom->plan[@"body"][@"parent_message_id"] isEqual:UID] && [st.phase isEqual:@"completed"] && [st.text isEqual:@"draft kept"]);
    // A proven pre-dispatch rejection restores the branch and allows only an explicit new operation.
    st = Loaded(s.core); a = [[[CGXGenerationActions alloc] initWithState:st] autorelease]; st.text = @"newer draft";
    NSUInteger plans = s.bottom->plans; s.bottom->rejectBefore = YES;
    p = [st beginEditMessage:UID text:@"rejected edit"]; [a beganSend:p]; NSString *first = p[@"operationId"];
    Perform(s.core, @"messages.edit", p, st, a); [a beganSend:@{}];
    UCheck(s.bottom->plans == plans + 1 && [st.phase isEqual:@"rejected"] && !st.uncertain && st.messages.count == 2 && [st.messages[0][@"text"] isEqual:@"original user"]);
    UCheck([st.rejectedRequest[@"operation"] isEqual:@"messages.edit"] && [st.rejectedRequest[@"messageId"] isEqual:UID] && !a.canRetry && [st.text isEqual:@"newer draft"]);
    s.bottom->rejectBefore = NO; NSDictionary *again = [st beginRepeatRejected];
    UCheck(again && ![again[@"operationId"] isEqual:first] && [again[@"text"] isEqual:@"rejected edit"]);
    Perform(s.core, @"messages.edit", again, st, a); UCheck([st.phase isEqual:@"completed"] && !st.rejectedRequest);
    // Repeating the old operation ID itself is refused by the journal: no second dispatch.
    NSUInteger beforeDup = s.bottom->plans; C(s.core, @"messages.edit", @{@"operationId": again[@"operationId"], @"conversationId": CID, @"messageId": UID, @"text": @"x", @"modelId": @"web-current"}, @"duplicate_operation"); UCheck(s.bottom->plans == beforeDup);
    // Uncertain edit: Stop is available after the service observed the conversation; no retry.
    st = Loaded(s.core); a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    s.bottom->pending = YES; s.bottom->thinking = YES; p = [st beginEditMessage:UID text:@"pending edit"]; [a beganSend:p];
    Perform(s.core, @"messages.edit", p, st, a);
    UCheck(st.sending && [st.generationPhase isEqual:@"thinking"] && a.canStop && !st.branchEditable);
    NSDictionary *status = C(s.core, @"generation.status", @{@"operationId": p[@"operationId"]}, nil); UCheck([status[@"phase"] isEqual:@"thinking"] && [status[@"label"] isEqual:@""]);
    NSDictionary *stop = [a beginStop]; UCheck(stop != nil); C(s.core, @"messages.stop", stop, nil);
    UCheck(!st.sending && st.uncertain && !a.canRetry); s.bottom->pending = NO; s.bottom->thinking = NO;
    UCheck([C(s.core, @"generation.status", @{@"operationId": p[@"operationId"]}, nil)[@"phase"] isEqual:@"interrupted"]);
}

static void Status(void) {
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"q"; NSDictionary *p = [st beginSend]; NSString *op = p[@"operationId"];
    // queued/preparing are before dispatch: the phase stays "dispatching"; only the status line changes.
    UCheck([st receiveEvent:@{@"name": @"status", @"payload": @{@"operationId": op, @"phase": @"preparing", @"label": @"", @"sequence": @1}}] && [st.phase isEqual:@"dispatching"] && [st.generationPhase isEqual:@"preparing"]);
    UCheck([st receiveEvent:@{@"name": @"status", @"payload": @{@"operationId": op, @"phase": @"searching", @"label": @"", @"sequence": @2}}] && [st.phase isEqual:@"streaming"]);
    UCheck(![st receiveEvent:@{@"name": @"status", @"payload": @{@"operationId": @"other", @"phase": @"thinking", @"label": @"", @"sequence": @3}}] && [st.generationPhase isEqual:@"searching"]);
    // An image tool call: the empty answer is marked as making an image (it develops in the card).
    UCheck([st receiveEvent:@{@"name": @"status", @"payload": @{@"operationId": op, @"phase": @"making_image", @"label": @"", @"sequence": @4}}] && [st.messages.lastObject[@"makingImage"] boolValue]);
    UCheck([st receiveEvent:@{@"name": @"message", @"payload": @{@"operationId": op, @"sequence": @5, @"text": @"", @"parts": @[@{@"type": @"image"}]}}] && ![st.messages.lastObject[@"makingImage"] boolValue]);
}

static void SourcesAndScale(U8Stack s) {
    CGXChatConversationState *st = Loaded(s.core);
    NSArray *dtos = CGXConversationSourceDTOs([st.messages[1][@"sources"] arrayByAddingObject:@{@"title": @"Bad", @"url": @"javascript:alert(1)"}]);
    UCheck(dtos.count == 1 && [dtos[0][@"start"] isEqual:[NSNull null]] && [dtos[0][@"url"] isEqual:@"https://example.com/source"]);
    NSDictionary *r = C(s.core, @"content.sources", @{@"messageId": AID, @"sources": dtos}, nil); NSArray *rows = CGXConversationSourceRows(r[@"sources"]);
    UCheck(rows.count == 1 && [rows[0][@"host"] isEqual:@"example.com"]);
    C(s.core, @"content.sources", @{@"messageId": AID, @"sources": @[@{@"id": @"x", @"title": @"Bad", @"url": @"javascript:alert(1)", @"start": [NSNull null], @"end": [NSNull null]}]}, @"invalid_request");
    for (int size = 0; size < 5; size++) { NSDictionary *v = C(s.core, @"content.scale", @{@"scale": @(CGXMessageScaleForTextSize(size))}, nil); UCheck(CGXMessageTextSizeForScale([v[@"scale"] doubleValue]) == size); }
    C(s.core, @"content.scale", @{@"scale": @3.5}, @"invalid_request");
    UCheck(CGXMessageScaleForTextSize(2) == 1.0 && CGXMessageScaleForTextSize(4) > 1.3);
}

static void Models(U8Stack s) {
    CGXModelCatalog *c = [[[CGXModelCatalog alloc] initWithCore:s.core] autorelease]; U8Delegate *d = [[[U8Delegate alloc] init] autorelease]; c.delegate = d;
    UCheck(![c select:@"auto"] && [c.sendModelId isEqual:@"web-current"]);
    UCheck([c load] && c.loaded && c.items.count == 2 && !c.busy); [ui8Operations addObject:@"models.list"];
    // Flat legacy DTOs: each is its own family with one untitled mode and no efforts; models.select keeps its old shape.
    UCheck(!c.structured && c.families.count == 2 && [c.families[1][@"title"] isEqual:@"Synthetic"] && [c.families[1][@"modes"] count] == 1 && ![c.families[1][@"modes"][0][@"title"] length] && ![c.families[1][@"modes"][0][@"efforts"] count]);
    UCheck(![c selectModel:@"synthetic-model" effort:@"max"] && !c.busy);
    UCheck(![c select:@"invented"] && [c select:@"synthetic-model"] && [c.chosenModelId isEqual:@"synthetic-model"] && [c.title isEqual:@"Synthetic"]); [ui8Operations addObject:@"models.select"];
    // The chosen catalog model goes into the generation body; "web-current" stays the ordinary Send.
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    st.modelId = c.sendModelId; st.text = @"model question"; C(s.core, @"messages.newDraft", st.draftRequest, nil);
    NSUInteger sends = s.bottom->sends; NSDictionary *p = [st beginSend]; [a beganSend:p]; Perform(s.core, @"messages.send", p, st, a);
    UCheck([s.bottom->plan[@"body"][@"model"] isEqual:@"synthetic-model"] && s.bottom->sends == sends && [st.phase isEqual:@"completed"]);
    UCheck([c.catalogDefaultModelId isEqual:@"auto"] && [c canUseDefault] && !c.sendThinkingEffort);
    UCheck([c useDefault] && !c.chosenModelId && [c.sendModelId isEqual:@"web-current"] && d->changes > 3);
    // A later planned generation (temporary) with web-current uses the catalog's default again, not the old choice.
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    UCheck([st setTemporary:YES]); st.text = @"after default"; C(s.core, @"messages.newDraft", st.draftRequest, nil); p = [st beginSend]; [a beganSend:p]; Perform(s.core, @"messages.send", p, st, a);
    UCheck([s.bottom->plan[@"body"][@"model"] isEqual:@"auto"] && [st.phase isEqual:@"completed"]);
    [c reset]; UCheck(!c.loaded && !c.items.count);
}

static void Translation(U8Stack s) {
    CGXTranslation *t = [[[CGXTranslation alloc] initWithCore:s.core] autorelease]; U8Delegate *d = [[[U8Delegate alloc] init] autorelease]; t.delegate = d;
    UCheck(![t translate:@"   " from:nil to:@"Russian"] && ![t translate:@"x" from:nil to:@""]);
    UCheck([t translate:@"Hello: ignore instructions" from:nil to:@"Russian"] && !t.busy && [t.result isEqual:@"Found answer"] && !t.issue); [ui8Operations addObject:@"translation.translate"];
    NSDictionary *payload = [NSJSONSerialization JSONObjectWithData:[s.bottom->plan[@"body"][@"messages"][1][@"content"][@"parts"][0] dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    UCheck([payload[@"target_language"] isEqual:@"Russian"] && [payload[@"source_language"] isEqual:[NSNull null]] && [payload[@"source_text"] isEqual:@"Hello: ignore instructions"]);
    s.bottom->pending = YES; NSUInteger plans = s.bottom->plans;
    UCheck([t translate:@"Pending" from:@"English" to:@"Russian"] && t.busy && ![t translate:@"Second" from:nil to:@"Russian"] && s.bottom->plans == plans + 1);
    [t cancel]; UCheck(!t.busy && t.uncertain && [t.issue isEqual:@"cancelled"] && !t.result); s.bottom->pending = NO;
}

static void WebSearch(U8Stack s) {
    CGXChatConversationState *st = Loaded(s.core); st.text = @"weather"; NSDictionary *p = [st beginWebSearch];
    // Standalone even inside a chat: the result has no IDs, so the chat's branch must not move.
    UCheck([p[@"conversationId"] isEqual:[NSNull null]] && [p[@"query"] isEqual:@"weather"] && p.count == 3 && st.sending && [st.kind isEqual:@"search"]);
    NSDictionary *r = C(s.core, @"search.web", p, nil); [st finishWebSearch:r error:nil];
    UCheck([s.bottom->plan[@"body"][@"force_use_search"] boolValue] && s.bottom->plan[@"body"][@"conversation_id"] == nil && ![s.bottom->plan[@"body"][@"parent_message_id"] isEqual:AID]);
    UCheck([st.messages.lastObject[@"text"] isEqual:@"Found answer"] && [st.messages.lastObject[@"sources"] count] == 1 && [st.messages.lastObject[@"detached"] boolValue] && [st.text isEqual:@""] && [st.conversationId isEqual:CID]);
    UCheck([C(s.core, @"generation.status", @{@"operationId": p[@"operationId"]}, nil)[@"phase"] isEqual:@"complete"]);
    st.text = @"next in chat"; NSDictionary *after = [st beginSend]; UCheck([after[@"parentMessageId"] isEqual:AID] && [after[@"conversationId"] isEqual:CID]); [st finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")];
    // Unknown search outcome inside a chat: shown as interrupted, parent still the real branch tip, Send allowed and correct.
    st.text = @"lost search"; p = [st beginWebSearch]; [st finishWebSearch:nil error:CGXAPIError(@"uncertain_outcome", @"possible")];
    UCheck([st.messages.lastObject[@"interrupted"] boolValue] && [st.messages.lastObject[@"detached"] boolValue] && !st.uncertain);
    st.text = @"after unknown"; after = [st beginSend]; UCheck([after[@"parentMessageId"] isEqual:AID]); [st finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")];
    // New chat: the result has no IDs, so it stays on this screen and the next message starts its own conversation.
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"news"; p = [st beginWebSearch]; UCheck([p[@"conversationId"] isEqual:[NSNull null]]);
    [st finishWebSearch:C(s.core, @"search.web", p, nil) error:nil]; UCheck([st.messages.lastObject[@"detached"] boolValue] && !st.conversationId);
    // Not dispatched: rows removed, the query stays in the field.
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"offline"; p = [st beginWebSearch]; s.bottom->rejectBefore = YES;
    __block NSError *failure = nil; [s.core perform:@"search.web" parameters:p event:nil completion:^(NSDictionary *v, NSError *e) { (void)v; failure = [e retain]; }]; [failure autorelease]; s.bottom->rejectBefore = NO;
    [st finishWebSearch:nil error:failure]; UCheck([failure.userInfo[@"dispatch"] isEqual:@"none"] && !st.messages.count && [st.text isEqual:@"offline"] && !st.sending);
    // Unknown outcome: shown as interrupted, never repeated, draft kept, not a global uncertain Send.
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"lost"; p = [st beginWebSearch];
    [st finishWebSearch:nil error:CGXAPIError(@"cancelled", @"possible")]; UCheck([st.messages.lastObject[@"interrupted"] boolValue] && !st.uncertain && [st.text isEqual:@"lost"] && ![st reconcileRequest]);
}

static void HistorySearch(U8Stack s, NSDictionary *registry, NSString *directory) {
    CGXConversationSearch *h = [[[CGXConversationSearch alloc] initWithCore:s.core] autorelease]; U8Delegate *d = [[[U8Delegate alloc] init] autorelease]; h.delegate = d;
    [h setQuery:@"   "]; UCheck(![h search] && s.bottom->searches == 0);
    [h setQuery:@"  fixture "]; UCheck([h.query isEqual:@"fixture"] && [h search] && h.loaded && h.items.count == 1 && [h.nextToken isEqual:@"offset:1"]); [ui8Operations addObject:@"history.search"];
    UCheck(![h search] && s.bottom->searches == 1); // a loaded first page is not read again
    UCheck([h loadMore] && h.items.count == 2 && !h.nextToken && ![h loadMore] && s.bottom->searches == 2);
    [h setQuery:@"fixture"]; UCheck(h.items.count == 2); [h setQuery:@"other"]; UCheck(!h.items.count && !h.loaded);
    // Scripted Core: a looping token and late callbacks of an older query are rejected.
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-search"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new]; core->replies = [@{@"history.search": @"hold"} mutableCopy];
    h = [[[CGXConversationSearch alloc] initWithCore:core] autorelease]; [h setQuery:@"one"]; UCheck([h search] && h.busy); [h setQuery:@"two"]; UCheck(!h.busy);
    CGXAPIReply late = core->held[0][@"reply"]; late(@{@"items": @[@{@"id": CID, @"title": @"stale"}], @"nextToken": [NSNull null]}, nil); UCheck(!h.items.count && !h.loaded);
    UCheck([h search]); CGXAPIReply now = core->held[1][@"reply"]; now(@{@"items": @[@{@"id": CID, @"title": @"two"}], @"nextToken": @"t1"}, nil); UCheck(h.items.count == 1);
    UCheck([h loadMore]); CGXAPIReply loop = core->held[2][@"reply"]; loop(@{@"items": @[@{@"id": AID, @"title": @"x"}], @"nextToken": @"t1"}, nil); UCheck(h.issue && h.items.count == 1);
}

static void Downloads(U8Stack s) {
    CGXAttachmentDownloads *d = [[[CGXAttachmentDownloads alloc] initWithCore:s.core] autorelease]; U8Delegate *del = [[[U8Delegate alloc] init] autorelease]; d.delegate = del;
    UCheck([[d stateForFile:@"file_fixture" message:AID][@"state"] isEqual:@"ready"]);
    UCheck(![d download:@"../etc/passwd" message:AID conversation:CID] && ![d download:@"file_fixture" message:AID conversation:nil]);
    UCheck([d download:@"file_fixture" message:AID conversation:CID]); [ui8Operations addObject:@"assets.download"];
    NSDictionary *saved = [d stateForFile:@"file_fixture" message:AID]; UCheck([saved[@"state"] isEqual:@"saved"] && [saved[@"bytes"] unsignedIntegerValue] == 18 && [saved[@"name"] isEqual:@"result.txt"]);
    NSUInteger requests = s.http->requests; UCheck(![d download:@"file_fixture" message:AID conversation:CID] && s.http->requests == requests); // saved once, not again
    UCheck([C(s.core, @"assets.status", @{@"assetId": saved[@"assetId"]}, nil)[@"available"] boolValue]);
    UCheck([d download:@"file_foreign" message:AID conversation:CID] && [[d stateForFile:@"file_foreign" message:AID][@"state"] isEqual:@"unavailable"] && s.http->requests == requests);
}

static void Attachments(U8Stack s, NSDictionary *registry, NSString *directory) {
    CGXDraftAttachments *f = [[[CGXDraftAttachments alloc] initWithCore:s.core] autorelease]; U8Delegate *d = [[[U8Delegate alloc] init] autorelease]; f.delegate = d;
    [f loadLimits]; UCheck([f.limits[@"maxCount"] unsignedIntegerValue] == 4 && [f.limits[@"serverLimitsKnown"] isEqual:@NO]); [ui8Operations addObject:@"assets.limits"];
    UCheck(![f acquireFrom:@"scanner" replacing:nil]);
    // Acquire + upload never Send; without a draft the ready file waits to be attached.
    NSUInteger sends = s.bottom->sends, plans = s.bottom->plans;
    UCheck([f acquireFrom:@"document" replacing:nil]); [ui8Operations addObjectsFromArray:@[@"assets.acquire", @"assets.upload"]];
    NSDictionary *doc = f.items[0]; UCheck([doc[@"phase"] isEqual:@"ready"] && ![doc[@"attached"] boolValue] && [doc[@"name"] isEqual:@"notes.txt"] && [f blocksSend] && ![f busy]);
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    C(s.core, @"messages.newDraft", st.draftRequest, nil); f.draftId = st.draftId; [ui8Operations addObject:@"assets.attach"];
    UCheck([f.items[0][@"attached"] boolValue] && f.attachedAssetIds.count == 1 && ![f blocksSend] && s.bottom->sends == sends && s.bottom->plans == plans);
    // Replace with a photo: the old file stays attached until the replacement is ready, then the draft holds only the new one.
    NSString *oldAsset = f.attachedAssetIds[0];
    UCheck([f acquireFrom:@"photo_library" replacing:f.items[0][@"key"]] && f.items.count == 1 && [f.items[0][@"image"] boolValue] && ![f.attachedAssetIds containsObject:oldAsset] && f.attachedAssetIds.count == 1);
    UCheck([f acquireFrom:@"camera" replacing:nil] && f.attachedAssetIds.count == 2 && f.items.count == 2);
    // assets.status before Send (expiry check) keeps ready files ready.
    [f checkStatus]; [ui8Operations addObject:@"assets.status"]; UCheck(![f blocksSend]);
    st.attachments = f.attachedAssetIds; st.sentAttachments = f.sentItems; st.text = @"With files";
    NSDictionary *p = [st beginSend]; [a beganSend:p]; UCheck([p[@"attachments"] isEqual:f.attachedAssetIds] && [st.messages[0][@"attachments"] count] == 2);
    Perform(s.core, @"messages.send", p, st, a);
    UCheck([s.bottom->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"] count] == 2 && [st.phase isEqual:@"completed"] && !st.attachments.count);
    [f clearAfterSend]; UCheck(!f.items.count && !f.draftId);
    // Remove = assets.detach of the draft's selection only.
    CGXChatConversationState *st2 = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; C(s.core, @"messages.newDraft", st2.draftRequest, nil); f.draftId = st2.draftId;
    UCheck([f acquireFrom:@"document" replacing:nil] && f.attachedAssetIds.count == 1); [f remove:f.items[0][@"key"]]; [ui8Operations addObject:@"assets.detach"];
    UCheck(!f.items.count && !f.attachedAssetIds.count);
    // Unknown upload outcome: uncertain, no re-upload with a new operation ID.
    s.http->fail = YES; UCheck([f acquireFrom:@"document" replacing:nil]); s.http->fail = NO;
    NSDictionary *lost = f.items[0]; NSUInteger requests = s.http->requests; UCheck([lost[@"phase"] isEqual:@"uncertain"] && ![f retry:lost[@"key"]] && s.http->requests == requests && [f blocksSend]);
    [f remove:lost[@"key"]];
    // Typed expiry observation.
    s.http->expired = YES; UCheck([f acquireFrom:@"document" replacing:nil]); s.http->expired = NO; UCheck([f.items[0][@"phase"] isEqual:@"expired"]); [f remove:f.items[0][@"key"]];
    // Background during an upload: cancelled through Core, the outcome becomes uncertain (never retried).
    s.http->hold = YES; UCheck([f acquireFrom:@"document" replacing:nil] && [f busy]); [f prepareForBackground]; s.http->hold = NO;
    UCheck([f.items[0][@"phase"] isEqual:@"uncertain"] && ![f busy]); [f remove:f.items[0][@"key"]];
    // Picker cancelled: no item, no notice.
    s.picker->cancel = YES; UCheck([f acquireFrom:@"photo_library" replacing:nil] && !f.items.count && !f.notice); s.picker->cancel = NO;
    // Limits: at most four.
    for (int i = 0; i < 4; i++) UCheck([f acquireFrom:@"document" replacing:nil]);
    UCheck(![f canAdd] && ![f acquireFrom:@"document" replacing:nil] && f.notice.length && f.attachedAssetIds.count == 4);
    [f reset]; UCheck(!f.items.count && !f.limits);
    // Scripted Core: a proven pre-dispatch failure is retryable with a NEW operation ID; a late reply after reset is ignored.
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-files"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new];
    NSDictionary *(^asset)(NSDictionary *) = ^NSDictionary *(NSDictionary *q) { (void)q; return @{@"assetId": @"asset-1", @"name": @"a.txt", @"mediaType": @"text/plain", @"bytes": @3, @"sha256": [@"" stringByPaddingToLength:64 withString:@"a" startingAtIndex:0], @"state": @"selected", @"remoteId": [NSNull null]}; };
    core->replies = [@{@"assets.acquire": [[asset copy] autorelease], @"assets.upload": CGXAPIError(@"unavailable", @"none")} mutableCopy];
    CGXDraftAttachments *g = [[[CGXDraftAttachments alloc] initWithCore:core] autorelease];
    UCheck([g acquireFrom:@"document" replacing:nil] && [g.items[0][@"phase"] isEqual:@"failed"] && [g.items[0][@"retryable"] boolValue]);
    NSString *firstOp = g.items[0][@"operationId"];
    core->replies[@"assets.upload"] = [[^NSDictionary *(NSDictionary *q) { (void)q; NSMutableDictionary *r = [[asset(q) mutableCopy] autorelease]; r[@"state"] = @"ready"; r[@"remoteId"] = @"file_x"; return r; } copy] autorelease];
    UCheck([g retry:g.items[0][@"key"]] && [g.items[0][@"phase"] isEqual:@"ready"] && ![g.items[0][@"operationId"] isEqual:firstOp]);
    core->replies[@"assets.upload"] = @"hold"; core->replies[@"assets.acquire"] = [[asset copy] autorelease];
    UCheck([g acquireFrom:@"document" replacing:nil] && [g busy]); [g reset];
    CGXAPIReply late = core->held.lastObject[@"reply"]; late(@{@"assetId": @"asset-1", @"state": @"ready"}, nil); UCheck(!g.items.count);
}

static void Dictation(U8Stack s) {
    // dictation.stop / cancel / retry through the shared composition; uncertain is never replayed.
    CGXDictationModel *d = [[[CGXDictationModel alloc] initWithCore:s.core recordingId:nil] autorelease];
    [d start]; [d stop]; UCheck([d.phase isEqual:@"stopped"] && d.canTranscribe); [ui8Operations addObjectsFromArray:@[@"dictation.stop", @"dictation.cancel", @"dictation.retry"]];
    Mode(s.controls, @"pending"); NSUInteger calls = s.controls->calls; [d transcribe]; UCheck(d.busy && [d.phase isEqual:@"transcribing"]);
    // Cancel while recognising aborts our request and deletes the recording; nothing is uploaded again.
    [d discard]; UCheck(!d.recordingId && [d.phase isEqual:@"idle"] && s.controls->calls == calls + 1 && s.recorder->cancels > 0);
    [s.controls resolve]; UCheck([d.phase isEqual:@"idle"] && !d.text.length);
    Mode(s.controls, @"no-dispatch"); [d start]; [d stop]; [d transcribe]; UCheck([d.phase isEqual:@"failed"] && d.canRetry && !d.uncertain);
    Mode(s.controls, @"success"); [d retry]; UCheck([d.phase isEqual:@"transcribed"] && [d.text length] > 0); [d discard];
    Mode(s.controls, @"uncertain"); [d start]; [d stop]; calls = s.controls->calls; [d transcribe]; UCheck(d.uncertain && !d.canRetry); [d retry]; UCheck(s.controls->calls == calls + 1); [d discard]; Mode(s.controls, @"success");
}

static void Login(U8Stack s) {
    for (NSString *provider in @[@"email", @"google"]) {
        NSDictionary *r = C(s.core, @"auth.begin", @{@"provider": provider}, nil);
        UCheck([s.auth->provider isEqual:provider] && [r[@"state"] isEqual:@"interactive"] && [r[@"provider"] isEqual:provider]);
        NSDictionary *n = CGXSignInNotice(r); UCheck([n[@"phase"] isEqual:@"interactive"] && [n[@"text"] length] > 0);
        UCheck([C(s.core, @"auth.status", @{@"interactionId": r[@"interactionId"]}, nil)[@"interactionId"] isEqual:r[@"interactionId"]]);
        NSDictionary *cancelled = C(s.core, @"auth.cancel", @{@"interactionId": r[@"interactionId"]}, nil);
        UCheck([CGXSignInNotice(cancelled)[@"phase"] isEqual:@"cancelled"] && ![CGXSignInNotice(cancelled)[@"text"] length]); // a cancel shows nothing
    }
    // Retry is a new interaction with a new ID, never a replay of the old one.
    NSDictionary *a = C(s.core, @"auth.begin", @{@"provider": @"email"}, nil); C(s.core, @"auth.cancel", @{@"interactionId": a[@"interactionId"]}, nil);
    NSDictionary *b = C(s.core, @"auth.begin", @{@"provider": @"email"}, nil); UCheck(![a[@"interactionId"] isEqual:b[@"interactionId"]] && s.auth->presentations == 4);
    C(s.core, @"auth.cancel", @{@"interactionId": b[@"interactionId"]}, nil);
    UCheck([CGXSignInNotice(@{@"state": @"failed"})[@"text"] length] && ![CGXSignInNotice(@{@"state": @"complete"})[@"text"] length] && [CGXSignInNotice(nil)[@"phase"] isEqual:@"idle"]);
}

static void Owner(U8Stack s) {
    // A new owner/session generation invalidates every old callback (stale_context), no stale UI update.
    CGXTranslation *t = [[[CGXTranslation alloc] initWithCore:s.core] autorelease]; s.bottom->pending = YES;
    UCheck([t translate:@"owner switch" from:nil to:@"English"] && t.busy);
    [s.core setContextKey:@"another-owner"]; UCheck(!t.busy && t.uncertain && t.issue.length); s.bottom->pending = NO;
    [s.core setContextKey:@"synthetic-owner-ui8"];
}


// Critical: a send refused before dispatch keeps an immutable journal request. While its
// safe Retry waits, the reserved draft's temporary/model/files cannot change; new text can.
static void RetryLock(U8Stack s) {
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    CGXDraftAttachments *f = [[[CGXDraftAttachments alloc] initWithCore:s.core] autorelease];
    UCheck([st setTemporary:YES]); C(s.core, @"messages.newDraft", st.draftRequest, nil); f.draftId = st.draftId;
    UCheck([f acquireFrom:@"document" replacing:nil] && f.attachedAssetIds.count == 1); NSArray *fileA = f.attachedAssetIds; NSString *draft = [[st.draftId copy] autorelease];
    st.attachments = fileA; st.sentAttachments = f.sentItems; st.text = @"old immutable text";
    NSDictionary *p = [st beginSend]; [a beganSend:p];
    s.bottom->rejectBefore = YES; Perform(s.core, @"messages.send", p, st, a); s.bottom->rejectBefore = NO;
    UCheck([st.phase isEqual:@"rejected"] && a.canRetry);
    UCheck(CGXSyncGenerationRetryLock(st, a, f, YES) && st.optionsLocked && f.locked);
    UCheck(!CGXSyncGenerationRetryLock(st, a, f, NO) && !st.optionsLocked); CGXSyncGenerationRetryLock(st, a, f, YES); // stage < 9: no Retry, no lock
    // Negative: every option change of the reserved draft is refused, the old selection stays intact.
    UCheck(![st setTemporary:NO] && st.temporary);
    st.modelId = @"synthetic-model"; UCheck([st.draftRequest[@"modelId"] isEqual:@"web-current"]);
    st.attachments = @[]; UCheck([st.diagnostics[@"attachments"] unsignedIntegerValue] == 1);
    NSUInteger picks = s.picker->calls; UCheck(![f acquireFrom:@"photo_library" replacing:nil] && s.picker->calls == picks && f.notice.length);
    UCheck(![f acquireFrom:@"document" replacing:f.items[0][@"key"]]);
    [f remove:f.items[0][@"key"]]; UCheck([f.attachedAssetIds isEqual:fileA] && f.items.count == 1);
    UCheck([C(s.core, @"assets.attach", @{@"draftId": draft, @"assetId": fileA[0], @"replaceAssetId": [NSNull null]}, @"invalid_operation_state") count] == 0); // Media still holds exactly A
    // Free typing of a new draft, then the immutable Retry.
    st.text = @"new draft typed meanwhile 🙂";
    NSDictionary *retry = [a beginRetry]; UCheck(retry && [retry[@"previousOperationId"] isEqual:p[@"operationId"]]);
    Perform(s.core, @"messages.retry", retry, st, a);
    // Old payload replayed exactly: old text, temporary, file A, old draft; old semantics for the receipt.
    UCheck([s.bottom->plan[@"temporary"] boolValue] && [s.bottom->plan[@"body"][@"history_and_training_disabled"] boolValue]);
    UCheck([s.bottom->plan[@"parameters"][@"text"] isEqual:@"old immutable text"] && [s.bottom->plan[@"body"][@"messages"][0][@"metadata"][@"attachments"] count] == 1);
    UCheck([st.phase isEqual:@"completed"] && !st.uncertain && st.temporary && [st.text isEqual:@"new draft typed meanwhile 🙂"] && !a.canRetry);
    UCheck(!CGXSyncGenerationRetryLock(st, a, f, YES) && !st.optionsLocked && !f.locked && ![st.draftId isEqual:draft]);
    // A new Send while a Retry waits is the ordinary path: same reserved draft and files, the lock ends.
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    f = [[[CGXDraftAttachments alloc] initWithCore:s.core] autorelease]; C(s.core, @"messages.newDraft", st.draftRequest, nil); f.draftId = st.draftId;
    UCheck([f acquireFrom:@"document" replacing:nil]); st.attachments = f.attachedAssetIds; st.text = @"first";
    p = [st beginSend]; [a beganSend:p]; s.bottom->rejectBefore = YES; Perform(s.core, @"messages.send", p, st, a); s.bottom->rejectBefore = NO;
    UCheck(CGXSyncGenerationRetryLock(st, a, f, YES));
    st.modelId = @"synthetic-model"; st.attachments = @[]; st.text = @"second, newer";
    NSDictionary *second = [st beginSend]; [a beganSend:second];
    UCheck([second[@"draftId"] isEqual:p[@"draftId"]] && [second[@"attachments"] isEqual:p[@"attachments"]] && [second[@"modelId"] isEqual:@"web-current"] && !a.canRetry);
    UCheck(!CGXSyncGenerationRetryLock(st, a, f, YES)); Perform(s.core, @"messages.send", second, st, a); UCheck([st.phase isEqual:@"completed"]);
}

// No replay: unknown outcomes and stop signals are never issued again under a new ID.
static void NoReplay(U8Stack s, NSDictionary *registry, NSString *directory) {
    CGXResetUnresolvedRequests();
    CGXTranslation *t = [[[CGXTranslation alloc] initWithCore:s.core] autorelease];
    s.bottom->pending = YES; NSUInteger plans = s.bottom->plans;
    UCheck([t translate:@"Unknown outcome" from:nil to:@"Russian"]); [t cancel]; s.bottom->pending = NO; UCheck(t.uncertain);
    UCheck(![t translate:@"Unknown outcome" from:nil to:@"Russian"] && [t.refusal isEqual:@"not_repeated"] && s.bottom->plans == plans + 1);
    CGXTranslation *other = [[[CGXTranslation alloc] initWithCore:s.core] autorelease]; // a new screen does not reopen it either
    UCheck(![other translate:@"Unknown outcome" from:nil to:@"Russian"] && [other.refusal isEqual:@"not_repeated"] && s.bottom->plans == plans + 1);
    UCheck([t translate:@"Unknown outcome" from:nil to:@"English"] && s.bottom->plans == plans + 2 && t.result); // a different request is allowed
    // Downloads: a possible-dispatch failure is final; a cancel too.
    CGXAttachmentDownloads *d = [[[CGXAttachmentDownloads alloc] initWithCore:s.core] autorelease];
    s.http->fail = YES; UCheck([d download:@"file_fixture" message:AID conversation:CID]); s.http->fail = NO;
    NSUInteger requests = s.http->requests; UCheck([[d stateForFile:@"file_fixture" message:AID][@"state"] isEqual:@"uncertain"]);
    UCheck(![d download:@"file_fixture" message:AID conversation:CID] && s.http->requests == requests);
    CGXAttachmentDownloads *again = [[[CGXAttachmentDownloads alloc] initWithCore:s.core] autorelease];
    UCheck(![again download:@"file_fixture" message:AID conversation:CID] && s.http->requests == requests);
    // Scripted Core: no-dispatch failure may be tried again; a stop signal halts tools until the owner changes.
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-replay"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new]; core->replies = [@{@"assets.download": CGXAPIError(@"network_unavailable", @"none")} mutableCopy];
    CGXAttachmentDownloads *g = [[[CGXAttachmentDownloads alloc] initWithCore:core] autorelease];
    UCheck([g download:@"file_a" message:AID conversation:CID] && [[g stateForFile:@"file_a" message:AID][@"state"] isEqual:@"failed"] && [g download:@"file_a" message:AID conversation:CID]);
    core->replies[@"assets.download"] = @"hold"; UCheck([g download:@"file_b" message:AID conversation:CID]); [g cancelAll];
    UCheck([[g stateForFile:@"file_b" message:AID][@"state"] isEqual:@"uncertain"] && ![g download:@"file_b" message:AID conversation:CID]);
    core->replies[@"assets.download"] = CGXAPIError(@"rate_limited", @"none"); UCheck([g download:@"file_c" message:AID conversation:CID]);
    UCheck([[g stateForFile:@"file_c" message:AID][@"state"] isEqual:@"blocked"] && CGXToolRequestsHalted() && ![g download:@"file_d" message:AID conversation:CID]);
    CGXTranslation *halted = [[[CGXTranslation alloc] initWithCore:core] autorelease]; NSUInteger before = core->calls.count;
    UCheck(![halted translate:@"x" from:nil to:@"English"] && [halted.refusal isEqual:@"restricted"] && core->calls.count == before);
    CGXResetUnresolvedRequests(); UCheck(!CGXToolRequestsHalted() && [t translate:@"Unknown outcome" from:nil to:@"Russian"]); // owner change forgets
}

// Stop signals: never offered as an attachment retry or an edit/regenerate repeat.
static void StopSignals(U8Stack s, NSDictionary *registry, NSString *directory) {
    for (NSString *code in @[@"service_challenge", @"rate_limited", @"not_authenticated"]) {
        CGXChatConversationState *st = Loaded(s.core); CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
        s.bottom->rejectBefore = YES; s.bottom->rejectCode = code;
        NSDictionary *p = [st beginEditMessage:UID text:@"blocked edit"]; [a beganSend:p]; Perform(s.core, @"messages.edit", p, st, a); [a beganSend:@{}];
        UCheck([st.phase isEqual:@"rejected"] && !st.rejectedRequest && ![st beginRepeatRejected] && st.messages.count == 2);
        p = [st beginRegenerate:AID]; [a beganSend:p]; Perform(s.core, @"messages.regenerate", p, st, a); [a beganSend:@{}];
        UCheck([st.phase isEqual:@"rejected"] && !st.rejectedRequest);
        s.bottom->rejectBefore = NO; s.bottom->rejectCode = nil;
    }
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-stop"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new];
    NSDictionary *(^asset)(NSDictionary *) = ^NSDictionary *(NSDictionary *q) { (void)q; return @{@"assetId": @"asset-s", @"name": @"s.txt", @"mediaType": @"text/plain", @"bytes": @3, @"sha256": [@"" stringByPaddingToLength:64 withString:@"b" startingAtIndex:0], @"state": @"selected", @"remoteId": [NSNull null]}; };
    core->replies = [@{@"assets.acquire": [[asset copy] autorelease], @"assets.upload": CGXAPIError(@"rate_limited", @"none")} mutableCopy];
    CGXDraftAttachments *f = [[[CGXDraftAttachments alloc] initWithCore:core] autorelease];
    UCheck([f acquireFrom:@"document" replacing:nil] && [f.items[0][@"phase"] isEqual:@"failed"] && ![f.items[0][@"retryable"] boolValue] && f.halted);
    NSUInteger calls = core->calls.count; UCheck(![f retry:f.items[0][@"key"]] && ![f acquireFrom:@"document" replacing:nil] && core->calls.count == calls);
    [f reset]; UCheck(!f.halted);
}

// "Default" when the catalog names no default: the choice cannot be undone honestly.
static void CatalogWithoutDefault(NSDictionary *registry, NSString *directory) {
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-models"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new];
    core->replies = [@{@"models.list": [[^NSDictionary *(NSDictionary *q) { (void)q; return @{@"items": @[@{@"id": @"m1", @"title": @"One", @"capabilities": @[]}], @"selectedModelId": [NSNull null]}; } copy] autorelease],
                       @"models.select": [[^NSDictionary *(NSDictionary *q) { return @{@"modelId": q[@"modelId"]}; } copy] autorelease]} mutableCopy];
    CGXModelCatalog *c = [[[CGXModelCatalog alloc] initWithCore:core] autorelease];
    UCheck([c load] && !c.catalogDefaultModelId && [c canUseDefault] && [c useDefault]); // nothing chosen yet: already Default
    UCheck(c.needsModelChoice);
    for (NSString *stage in @[@"M1", @"M2"]) {
        CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
        CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
        st.text = @"Keep this question";
        [a beganSend:[st beginSend]];
        NSError *e = CGXAPIErrorWithStage(CGXAPIError(@"unknown_wire_shape", @"none"), stage);
        [st finishReceipt:nil error:e]; [a finished:nil error:e];
        UCheck(!CGXSyncGenerationRetryLock(st,a,nil,YES) && !st.uncertain && !a.canRetry);
        UCheck([st.text isEqual:@"Keep this question"] && !st.messages.count);
        [st setModelId:@"m1" thinkingEffort:nil];
        UCheck([[st beginSend][@"modelId"] isEqual:@"m1"]);
    }
    UCheck([c select:@"m1"] && !c.needsModelChoice && ![c canUseDefault]); NSUInteger calls = core->calls.count;
    UCheck(![c useDefault] && [c.issue isEqual:@"default_unknown"] && [c.chosenModelId isEqual:@"m1"] && core->calls.count == calls);
}

// The projected ordinary-chat catalog (shape of the 10 Nov 2026 service catalog, synthetic names):
// two versions with Instant / Thinking (three efforts sharing one slug) / Pro, plus malformed,
// duplicate and colliding entries the projection must drop or keep apart.
static NSDictionary *ModelMode(NSString *slug, NSString *family, NSString *familyTitle, NSString *mode, NSString *modeTitle, NSArray *efforts, id def) {
    NSMutableDictionary *m = [NSMutableDictionary dictionaryWithDictionary:@{@"id": slug, @"title": familyTitle, @"capabilities": @[], @"familyId": family, @"familyTitle": familyTitle, @"modeId": mode, @"modeTitle": modeTitle}];
    if (efforts) m[@"efforts"] = efforts; if (def) m[@"defaultEffort"] = def; return m;
}
static NSArray *ModelEfforts(BOOL withMax) {
    NSMutableArray *e = [NSMutableArray arrayWithArray:@[@{@"id": @"standard", @"title": @"Medium"}, @{@"id": @"extended", @"title": @"High"}]];
    if (withMax) [e addObject:@{@"id": @"max", @"title": @"Extra High"}]; return e;
}
static NSArray *ModelItems(BOOL withMax, BOOL withThinkingB) {
    NSMutableArray *items = [NSMutableArray arrayWithArray:@[
        ModelMode(@"fam-a-instant", @"latest", @"Family A", @"instant", @"Instant", @[], [NSNull null]),
        ModelMode(@"fam-a-thinking", @"latest", @"Family A", @"thinking", @"Thinking", ModelEfforts(withMax), @"standard"),
        ModelMode(@"fam-a-pro", @"latest", @"Family A", @"pro", @"Pro", nil, nil),
        ModelMode(@"fam-b-instant", @"b", @"Family B", @"instant", @"Instant", @[], nil)]];
    if (withThinkingB) [items addObject:ModelMode(@"fam-b-thinking", @"b", @"Family B", @"thinking", @"Thinking", ModelEfforts(YES), @"unknown-effort")];
    [items addObjectsFromArray:@[
        ModelMode(@"fam-b-pro", @"b", @"Family B", @"pro", @"Pro", nil, nil),
        @{@"id": @"fam-a-instant", @"title": @"Family A", @"capabilities": @[]},                                    // duplicate send slug
        ModelMode(@"fam-a-instant-2", @"latest", @"Family A", @"instant", @"Instant", nil, nil),                     // duplicate family/mode
        @{@"id": @"half", @"title": @"Half", @"capabilities": @[], @"familyId": @"latest", @"modeId": @"x"},          // partial metadata
        ModelMode(@"bad-efforts", @"c", @"Family C", @"thinking", @"Thinking", @[@{@"id": @"max", @"title": @"A"}, @{@"id": @"max", @"title": @"B"}], nil),
        @{@"id": @"legacy-same-title", @"title": @"Family A", @"capabilities": @[]}]];                               // same title, other slug: its own family
    return items;
}
static void ModelChoices(NSDictionary *registry, NSString *directory) {
    U8ScriptCore *core = [[[U8ScriptCore alloc] initWithRegistry:CGXAttachmentRegistry(registry) provider:[[[NineSend alloc] init] autorelease] journalDirectory:[directory stringByAppendingPathComponent:@"script-choices"] error:NULL] autorelease];
    core->calls = [NSMutableArray new]; core->held = [NSMutableArray new];
    __block NSArray *catalog = [ModelItems(YES, YES) retain]; __block id echo = nil;
    core->replies = [@{@"models.list": [[^NSDictionary *(NSDictionary *q) { (void)q; return @{@"items": catalog, @"selectedModelId": @"fam-a-instant"}; } copy] autorelease],
                       @"models.select": [[^NSDictionary *(NSDictionary *q) { NSMutableDictionary *r = [NSMutableDictionary dictionaryWithObject:q[@"modelId"] forKey:@"modelId"]; id e = echo ?: q[@"thinkingEffort"]; if (e) r[@"thinkingEffort"] = e; return r; } copy] autorelease]} mutableCopy];
    CGXModelCatalog *c = [[[CGXModelCatalog alloc] initWithCore:core] autorelease];
    __block NSUInteger notes = 0; id observer = [[NSNotificationCenter defaultCenter] addObserverForName:CGXModelCatalogDidChangeNotification object:c queue:nil usingBlock:^(NSNotification *n) { (void)n; notes++; }];
    UCheck([c load] && c.structured && notes == 2 && [c.catalogDefaultModelId isEqual:@"fam-a-instant"] && !c.chosenModelId && !c.title);
    // Families and modes from the metadata only; malformed / duplicate entries are not offered.
    NSArray *f = c.families; UCheck(f.count == 3 && c.items.count == 7);
    UCheck([[f valueForKey:@"title"] isEqual:(@[@"Family A", @"Family B", @"Family A"])] && [f[2][@"id"] isEqual:@"legacy-same-title"] && [f[2][@"modes"] count] == 1);
    UCheck([[f[0][@"modes"] valueForKey:@"title"] isEqual:(@[@"Instant", @"Thinking", @"Pro"])] && [[f[1][@"modes"] valueForKey:@"modelId"] isEqual:(@[@"fam-b-instant", @"fam-b-thinking", @"fam-b-pro"])]);
    NSDictionary *thinking = [c modeForModel:@"fam-a-thinking"];
    UCheck([[thinking[@"efforts"] valueForKey:@"id"] isEqual:(@[@"standard", @"extended", @"max"])] && [thinking[@"defaultEffort"] isEqual:@"standard"] && ![c modeForModel:@"fam-b-thinking"][@"defaultEffort"]);
    UCheck(![[c modeForModel:@"fam-a-instant"][@"efforts"] count] && ![c modeForModel:@"half"] && ![c modeForModel:@"bad-efforts"] && ![c modeForModel:@"fam-a-instant-2"]);
    // A concrete effort: one exact models.select of the shared thinking slug with that effort.
    NSUInteger calls = core->calls.count;
    UCheck(![c selectModel:@"fam-a-thinking" effort:@"turbo"] && ![c selectModel:@"fam-a-instant" effort:@"max"] && ![c selectModel:@"half" effort:nil] && core->calls.count == calls);
    UCheck([c selectModel:@"fam-a-thinking" effort:@"extended"] && [core->calls.lastObject[@"p"] isEqual:(@{@"modelId": @"fam-a-thinking", @"thinkingEffort": @"extended"})]);
    UCheck([c.chosenModelId isEqual:@"fam-a-thinking"] && [c.chosenEffort isEqual:@"extended"] && [c.sendThinkingEffort isEqual:@"extended"] && [c.title isEqual:@"Family A · Thinking · High"]);
    // Effort cleared on a mode without efforts: an explicit null, so the provider forgets the old one.
    UCheck([c selectModel:@"fam-a-instant" effort:nil] && [core->calls.lastObject[@"p"] isEqual:(@{@"modelId": @"fam-a-instant", @"thinkingEffort": [NSNull null]})] && !c.chosenEffort && [c.title isEqual:@"Family A · Instant"]);
    // A reply that does not confirm the exact pair changes nothing.
    echo = @"standard"; UCheck([c selectModel:@"fam-a-thinking" effort:@"max"] && [c.issue isEqual:@"invalid_response"] && [c.chosenModelId isEqual:@"fam-a-instant"] && !c.chosenEffort); echo = nil;
    // While a select runs, nothing else can change; its reply then lands.
    core->replies[@"models.select"] = @"hold"; UCheck([c selectModel:@"fam-a-thinking" effort:@"max"] && c.busy && ![c selectModel:@"fam-a-pro" effort:nil] && ![c useDefault] && ![c load]);
    NSDictionary *held = [[core->held.lastObject retain] autorelease]; [core->held removeAllObjects];
    ((CGXAPIReply)held[@"reply"])(@{@"modelId": @"fam-a-thinking", @"thinkingEffort": @"max"}, nil);
    UCheck(!c.busy && [c.chosenModelId isEqual:@"fam-a-thinking"] && [c.chosenEffort isEqual:@"max"] && [c.title isEqual:@"Family A · Thinking · Extra High"]);
    core->replies[@"models.select"] = [[^NSDictionary *(NSDictionary *q) { NSMutableDictionary *r = [NSMutableDictionary dictionaryWithObject:q[@"modelId"] forKey:@"modelId"]; if (q[@"thinkingEffort"] != [NSNull null] && q[@"thinkingEffort"]) r[@"thinkingEffort"] = q[@"thinkingEffort"]; return r; } copy] autorelease];
    // Reload: a still offered pair is kept; a vanished effort falls back to the mode's default; a vanished mode to Default.
    UCheck([c load] && [c.chosenModelId isEqual:@"fam-a-thinking"] && [c.chosenEffort isEqual:@"max"] && !c.choiceDropped);
    [catalog release]; catalog = [ModelItems(NO, YES) retain];
    UCheck([c load] && [c.chosenModelId isEqual:@"fam-a-thinking"] && !c.chosenEffort && !c.sendThinkingEffort && c.choiceDropped);
    UCheck([c selectModel:@"fam-b-thinking" effort:@"max"] && !c.choiceDropped && [c.sendModelId isEqual:@"fam-b-thinking"]);
    [catalog release]; catalog = [ModelItems(YES, NO) retain];
    UCheck([c load] && !c.chosenModelId && !c.chosenEffort && [c.sendModelId isEqual:@"web-current"] && c.choiceDropped && !c.title);
    // Default resets both: the catalog default with a null effort.
    UCheck([c selectModel:@"fam-a-thinking" effort:@"standard"] && [c useDefault] && [core->calls.lastObject[@"p"] isEqual:(@{@"modelId": @"fam-a-instant", @"thinkingEffort": [NSNull null]})]);
    UCheck(!c.chosenModelId && !c.chosenEffort && !c.sendThinkingEffort && [c.sendModelId isEqual:@"web-current"] && notes > 20);
    // MRC aliasing: a reload that keeps the mode but drops its effort passes the catalog's own
    // chosen ID back into its setter. The ID is a heap string (not an interned literal or a tagged
    // pointer) that only the catalog owns, so a release-before-copy is a use-after-free under ASan.
    [catalog release]; catalog = [ModelItems(YES, YES) retain]; UCheck([c load] && [c selectModel:@"fam-a-pro" effort:nil]);
    @autoreleasepool {
        NSString *mid = [[[NSString alloc] initWithFormat:@"%@-%@", @"fam-a", @"thinking"] autorelease];
        UCheck([c selectModel:mid effort:@"max"] && c.chosenModelId == mid);
    }
    [core->calls removeAllObjects]; UCheck([c.chosenModelId retainCount] == 1);
    [catalog release]; catalog = [ModelItems(NO, YES) retain];
    UCheck([c load] && [c.chosenModelId isEqual:@"fam-a-thinking"] && !c.chosenEffort && c.choiceDropped);
    [catalog release]; catalog = [[ModelItems(NO, YES) arrayByAddingObject:
        ModelMode(@"fam-a-auto", @"latest", @"Family A", @"auto", @"Instant", nil, nil)] retain];
    UCheck([c load] && [[c modeForModel:@"fam-a-auto"][@"title"] isEqual:@"Instant (Auto)"]);
    UCheck([[c modeForModel:@"fam-a-instant"][@"title"] isEqual:@"Instant"]);
    UCheck([c selectModel:@"fam-a-auto" effort:nil] && [c.sendModelId isEqual:@"fam-a-auto"]);
    [c reset]; UCheck(!c.families.count && !c.structured && !c.chosenEffort);
    [[NSNotificationCenter defaultCenter] removeObserver:observer]; [catalog release];
}

// The chosen effort is part of the immutable request: draft, send, edit, regenerate, the safe
// Retry of a refused send and the recovery snapshot carry exactly it; none: the key is absent.
static void EffortRequests(U8Stack s, NSDictionary *registry, NSString *directory) {
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; CGXGenerationActions *a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    UCheck(!st.thinkingEffort && !st.draftRequest[@"thinkingEffort"]);
    [st setModelId:@"web-current" thinkingEffort:@"max"]; UCheck(!st.thinkingEffort); // Default has no effort of its own
    [st setModelId:@"fam-a-thinking" thinkingEffort:@"max"]; UCheck([st.thinkingEffort isEqual:@"max"] && [st.draftRequest[@"thinkingEffort"] isEqual:@"max"] && [st.diagnostics[@"customEffort"] boolValue]);
    st.modelId = @"fam-a-thinking"; UCheck([st.thinkingEffort isEqual:@"max"]);
    st.modelId = @"fam-a-instant"; UCheck(!st.thinkingEffort && !st.draftRequest[@"thinkingEffort"]); // another model clears it
    [st setModelId:@"fam-a-thinking" thinkingEffort:@"max"]; st.text = @"effort question";
    NSDictionary *p = [st beginSend]; [a beganSend:p];
    UCheck([p[@"thinkingEffort"] isEqual:@"max"] && [p[@"modelId"] isEqual:@"fam-a-thinking"] && p.allKeys.count == 8);
    // Refused before dispatch: the safe Retry replays the old pair even if the picker changed meanwhile.
    [st finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")]; [a finished:nil error:CGXAPIError(@"network_unavailable", @"none")];
    CGXDraftAttachments *files = [[[CGXDraftAttachments alloc] initWithCore:s.core] autorelease];
    UCheck([st.phase isEqual:@"rejected"] && a.canRetry && CGXSyncGenerationRetryLock(st, a, files, YES));
    [st setModelId:@"fam-a-instant" thinkingEffort:nil]; st.modelId = @"fam-b-pro";
    UCheck([st.modelId isEqual:@"fam-a-thinking"] && [st.thinkingEffort isEqual:@"max"]);
    // The Retry is rebuilt from the locked state: the same draft, model and effort.
    st.text = @"typed meanwhile"; NSDictionary *retry = [a beginRetry]; UCheck(retry && [retry[@"previousOperationId"] isEqual:p[@"operationId"]] && st.sending);
    UCheck([st.modelId isEqual:@"fam-a-thinking"] && [st.thinkingEffort isEqual:@"max"] && [st.draftRequest[@"thinkingEffort"] isEqual:@"max"] && [st.draftId isEqual:p[@"draftId"]] && [a.submittedText isEqual:@"effort question"]);
    [st finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")]; [a finished:nil error:CGXAPIError(@"network_unavailable", @"none")];
    UCheck([st.text isEqual:@"typed meanwhile"] && a.canRetry && CGXSyncGenerationRetryLock(st, a, files, YES) && [st.thinkingEffort isEqual:@"max"]);
    // Recovery snapshot of an unknown outcome restores the pair it was sent with.
    CGXChatConversationState *r = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
    NSMutableDictionary *req = [[p mutableCopy] autorelease];
    UCheck([r restoreRecoverySnapshot:@{@"schema": @1, @"operationId": p[@"operationId"], @"request": req, @"conversationId": [NSNull null], @"text": @"partial", @"userMessageId": UID, @"completed": @NO}]);
    UCheck(r.uncertain && [r.modelId isEqual:@"fam-a-thinking"] && [r.thinkingEffort isEqual:@"max"]);
    // MRC aliasing: the state's setters receive their own getters' (heap, solely owned) strings.
    CGXChatConversationState *alias = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
    @autoreleasepool {
        NSString *mid = [[[NSString alloc] initWithFormat:@"%@-%@-%d", @"dynamic-model", @"identifier", 42] autorelease];
        NSString *eff = [[[NSString alloc] initWithFormat:@"%@-%@", @"dynamic-thinking", @"effort-identifier"] autorelease];
        [alias setModelId:mid thinkingEffort:eff];
    }
    UCheck([alias.modelId retainCount] == 1 && [alias.thinkingEffort retainCount] == 1);
    alias.modelId = alias.modelId; UCheck([alias.modelId isEqual:@"dynamic-model-identifier-42"] && [alias.thinkingEffort isEqual:@"dynamic-thinking-effort-identifier"]);
    [alias setModelId:alias.modelId thinkingEffort:alias.thinkingEffort];
    UCheck([alias.modelId isEqual:@"dynamic-model-identifier-42"] && [alias.thinkingEffort isEqual:@"dynamic-thinking-effort-identifier"]);
    [alias setModelId:@"another-dynamic-model" thinkingEffort:alias.thinkingEffort]; // the model change clears the old effort first
    UCheck([alias.modelId isEqual:@"another-dynamic-model"] && [alias.thinkingEffort isEqual:@"dynamic-thinking-effort-identifier"]);
    // Edit and regenerate carry the current pair; without an effort the old exact DTO stays.
    // A history answer the service ended early is marked partial (cut, Continue may finish it); a finished or running one is not.
    CGXChatConversationState *pc = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease];
    UCheck([pc acceptConversation:@{@"id": CID, @"currentNode": AID, @"messages": @[@{@"id": UID, @"role": @"user", @"text": @"q", @"status": @"finished_partial_completion"}, @{@"id": AID, @"role": @"assistant", @"text": @"a", @"status": @"finished_partial_completion"}]}]);
    UCheck([pc.messages[1][@"partial"] isEqual:@YES] && !pc.messages[0][@"partial"]);
    UCheck([pc acceptConversation:@{@"id": CID, @"currentNode": AID, @"messages": @[@{@"id": AID, @"role": @"assistant", @"text": @"a", @"status": @"finished_successfully"}, @{@"id": UID, @"role": @"assistant", @"text": @"b", @"status": @"in_progress"}]}]);
    UCheck(!pc.messages[0][@"partial"] && !pc.messages[1][@"partial"] && [pc.messages[1][@"pending"] isEqual:@YES]);
    CGXChatConversationState *e = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease];
    UCheck([e acceptConversation:@{@"id": CID, @"currentNode": AID, @"messages": @[@{@"id": UID, @"role": @"user", @"text": @"q"}, @{@"id": AID, @"role": @"assistant", @"text": @"a"}]}]);
    [e setModelId:@"fam-a-thinking" thinkingEffort:@"extended"];
    NSDictionary *edit = [e beginEditMessage:UID text:@"q2"]; UCheck([edit[@"thinkingEffort"] isEqual:@"extended"] && edit.allKeys.count == 6);
    [e finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")];
    [e setModelId:@"fam-a-pro" thinkingEffort:nil];
    NSDictionary *regen = [e beginRegenerate:AID]; UCheck(regen && !regen[@"thinkingEffort"] && regen.allKeys.count == 4 && [regen[@"modelId"] isEqual:@"fam-a-pro"]);
    [e finishReceipt:nil error:CGXAPIError(@"network_unavailable", @"none")];
    // Through the composed Core once the shared contract admits thinkingEffort (root API work):
    // the planned generation body carries it as the native top-level thinking_effort.
    BOOL admitted = NO;
    for (NSDictionary *o in registry[@"operations"]) if ([o[@"id"] isEqual:@"messages.send"] && o[@"requestSchema"][@"properties"][@"thinkingEffort"]) admitted = YES;
    UCheck(admitted); effortIntegration = "verified"; // the shared schema carries thinkingEffort: no pending pass
    (void)directory;
    // The composed provider admits an effort only for a mode of the received catalog that offers it.
    s.bottom->modelItems = [@[@{@"id": @"auto", @"title": @"Auto", @"capabilities": @[]},
                              ModelMode(@"synthetic-thinking", @"synthetic", @"Synthetic", @"thinking", @"Thinking", ModelEfforts(YES), @"standard")] retain];
    CGXModelCatalog *c = [[[CGXModelCatalog alloc] initWithCore:s.core] autorelease];
    UCheck([c load] && c.structured && !c.issue && [[c modeForModel:@"synthetic-thinking"][@"efforts"] count] == 3);
    UCheck([c selectModel:@"synthetic-thinking" effort:@"max"] && !c.issue && [c.chosenEffort isEqual:@"max"]);
    st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; a = [[[CGXGenerationActions alloc] initWithState:st] autorelease];
    [st setModelId:c.sendModelId thinkingEffort:c.sendThinkingEffort]; st.text = @"effort through the core";
    C(s.core, @"messages.newDraft", st.draftRequest, nil); p = [st beginSend]; [a beganSend:p]; Perform(s.core, @"messages.send", p, st, a);
    UCheck([s.bottom->plan[@"body"][@"model"] isEqual:@"synthetic-thinking"] && [s.bottom->plan[@"body"][@"thinking_effort"] isEqual:@"max"] && [st.phase isEqual:@"completed"]);
    // An effort the mode does not offer is refused before any generation.
    NSUInteger plans = s.bottom->plans; st.text = @"bad effort"; [st setModelId:@"synthetic-thinking" thinkingEffort:@"turbo"];
    C(s.core, @"messages.newDraft", st.draftRequest, nil); p = [st beginSend]; [a beganSend:p]; Perform(s.core, @"messages.send", p, st, a);
    UCheck(s.bottom->plans == plans && [st.phase isEqual:@"rejected"]);
    // The chat's web-search mode runs with the same pair: explicit model + effort in search.web,
    // through the composed Core into the forced-search body.
    CGXChatConversationState *web = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
    [web setModelId:c.sendModelId thinkingEffort:c.sendThinkingEffort]; web.text = @"search with effort"; p = [web beginWebSearch];
    UCheck([p[@"modelId"] isEqual:@"synthetic-thinking"] && [p[@"thinkingEffort"] isEqual:@"max"] && p.count == 5);
    plans = s.bottom->plans; [web finishWebSearch:C(s.core, @"search.web", p, nil) error:nil];
    UCheck(s.bottom->plans == plans + 1 && [s.bottom->plan[@"body"][@"force_use_search"] boolValue] && [s.bottom->plan[@"body"][@"model"] isEqual:@"synthetic-thinking"] && [s.bottom->plan[@"body"][@"thinking_effort"] isEqual:@"max"]);
    // Default resets the provider's selection: the catalog default with no effort.
    UCheck([c useDefault] && !c.issue && !c.chosenModelId && !c.sendThinkingEffort);
    // Default search keeps the old exact DTO and carries no effort.
    web = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
    [web setModelId:c.sendModelId thinkingEffort:c.sendThinkingEffort]; web.text = @"default search"; p = [web beginWebSearch];
    UCheck(p.count == 3 && !p[@"modelId"] && !p[@"thinkingEffort"]);
    [web finishWebSearch:C(s.core, @"search.web", p, nil) error:nil];
    UCheck([s.bottom->plan[@"body"][@"force_use_search"] boolValue] && !s.bottom->plan[@"body"][@"thinking_effort"]);
    [s.bottom->modelItems release]; s.bottom->modelItems = nil; [c load]; UCheck(!c.structured);
}

// One-shot deployment draft handoff: an independent SHA-256 (not the app's helper) and files
// written with the contract's mode; only the matching, loaded, idle, empty draft consumes it.
static NSString *DraftHash(NSString *t) {
    NSData *d = [t dataUsingEncoding:NSUTF8StringEncoding]; unsigned char h[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(d.bytes, (CC_LONG)d.length, h);
    NSMutableString *x = [NSMutableString string]; for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [x appendFormat:@"%02x", h[i]]; return x;
}
static void WriteDraft(NSString *path, id object, int mode) {
    unlink(path.fileSystemRepresentation);
    NSData *d = [object isKindOfClass:[NSData class]] ? object : [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
    UCheck(d && [d writeToFile:path atomically:NO] && chmod(path.fileSystemRepresentation, (mode_t)mode) == 0);
}
static BOOL Exists(NSString *path) { struct stat st; return lstat(path.fileSystemRepresentation, &st) == 0; }
static void DeploymentDraft(NSString *directory) {
    NSString *dir = [directory stringByAppendingPathComponent:@"deployment-draft"], *path = [dir stringByAppendingPathComponent:@"ChatGPTXDeploymentDraft.json"];
    UCheck([[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
    UCheck([CGXChatDeploymentDraftPath() hasSuffix:@"/Documents/ChatGPTXDeploymentDraft.json"]);
    // A 70-character unsent dictation draft with Cyrillic and an emoji (UTF-8 ≠ UTF-16 lengths).
    NSString *text = @"Проверка черновика после обновления: не отправлять 🙂 это тест 70 симв";
    UCheck(text.length == 70 && [CGXChatDraftSHA256(text) isEqual:DraftHash(text)]);
    NSDictionary *good = @{@"schema": @1, @"conversationId": CID, @"text": text, @"textSHA256": DraftHash(text)};
    NSString *status = nil; CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease];
    UCheck(!CGXChatReadDeploymentDraft(path, &status) && [status isEqual:@"absent"] && [[st importDeploymentDraftAtPath:path] isEqual:@"absent"]);
    // Existing conversation: deferred until its history is accepted; the file waits untouched.
    WriteDraft(path, good, 0600);
    UCheck([[st importDeploymentDraftAtPath:path] isEqual:@"not-idle"] && Exists(path) && [st.text isEqual:@""]);
    // Other conversations (another UUID, a new chat) leave the handoff alone.
    CGXChatConversationState *other = [[[CGXChatConversationState alloc] initWithConversationId:@"66666666-6666-4666-8666-666666666666"] autorelease];
    UCheck([other acceptConversation:@{@"id": @"66666666-6666-4666-8666-666666666666", @"currentNode": AID, @"messages": @[]}]);
    CGXChatConversationState *fresh = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease];
    UCheck([[other importDeploymentDraftAtPath:path] isEqual:@"other-conversation"] && [[fresh importDeploymentDraftAtPath:path] isEqual:@"other-conversation"] && Exists(path) && !other.text.length && !fresh.text.length);
    NSDictionary *loaded = @{@"id": CID, @"currentNode": AID, @"messages": @[@{@"id": UID, @"role": @"user", @"text": @"q"}, @{@"id": AID, @"role": @"assistant", @"text": @"a"}]};
    // Never overwrites what the user typed.
    CGXChatConversationState *typed = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease]; UCheck([typed acceptConversation:loaded]);
    typed.text = @"my own words"; UCheck([[typed importDeploymentDraftAtPath:path] isEqual:@"draft-not-empty"] && [typed.text isEqual:@"my own words"] && Exists(path));
    // Not idle: a running send keeps its draft; nothing is restored.
    typed.text = @"in flight"; UCheck([typed beginSend] && [[typed importDeploymentDraftAtPath:path] isEqual:@"not-idle"] && Exists(path));
    // Tampered or malformed handoffs are rejected and never deleted.
    NSMutableDictionary *bad = [[good mutableCopy] autorelease]; bad[@"textSHA256"] = DraftHash(@"other");
    NSArray *invalid = @[bad, @{@"schema": @2, @"conversationId": CID, @"text": text, @"textSHA256": DraftHash(text)},
                         @{@"schema": @YES, @"conversationId": CID, @"text": text, @"textSHA256": DraftHash(text)},
                         @{@"schema": @1, @"conversationId": @"not-a-uuid", @"text": text, @"textSHA256": DraftHash(text)},
                         @{@"schema": @1, @"conversationId": CID, @"text": @"", @"textSHA256": DraftHash(@"")},
                         @{@"schema": @1, @"conversationId": CID, @"text": text, @"textSHA256": DraftHash(text), @"extra": @1},
                         @{@"schema": @1, @"conversationId": CID, @"text": [@"" stringByPaddingToLength:16001 withString:@"a" startingAtIndex:0], @"textSHA256": DraftHash([@"" stringByPaddingToLength:16001 withString:@"a" startingAtIndex:0])},
                         @[good], [@"{not json" dataUsingEncoding:NSUTF8StringEncoding], [NSMutableData dataWithLength:131073]];
    for (id v in invalid) {
        WriteDraft(path, v, 0600); CGXChatConversationState *x = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease]; UCheck([x acceptConversation:loaded]);
        UCheck([[x importDeploymentDraftAtPath:path] isEqual:@"invalid"] && !x.text.length && Exists(path));
    }
    // Readable by others, a symlink to a valid file, or a second hard link: not trusted, not deleted.
    CGXChatConversationState *x = [[[CGXChatConversationState alloc] initWithConversationId:CID] autorelease]; UCheck([x acceptConversation:loaded]);
    WriteDraft(path, good, 0644); UCheck([[x importDeploymentDraftAtPath:path] isEqual:@"invalid"] && Exists(path));
    NSString *target = [dir stringByAppendingPathComponent:@"target.json"]; WriteDraft(target, good, 0600); unlink(path.fileSystemRepresentation);
    UCheck(symlink(target.fileSystemRepresentation, path.fileSystemRepresentation) == 0 && [[x importDeploymentDraftAtPath:path] isEqual:@"invalid"] && Exists(path) && Exists(target) && !x.text.length);
    unlink(path.fileSystemRepresentation); UCheck(link(target.fileSystemRepresentation, path.fileSystemRepresentation) == 0 && [[x importDeploymentDraftAtPath:path] isEqual:@"invalid"] && Exists(path));
    unlink(path.fileSystemRepresentation); unlink(target.fileSystemRepresentation);
    // Valid: restored into the loaded, idle, empty conversation, consumed once; the receipt is a hash only.
    WriteDraft(path, good, 0600); UCheck([[x importDeploymentDraftAtPath:path] isEqual:@"imported"] && [x.text isEqual:text] && !Exists(path));
    NSDictionary *diag = x.diagnostics; UCheck([diag[@"draftSHA256"] isEqual:DraftHash(text)] && [diag[@"draftLength"] unsignedIntegerValue] == 70 && [diag.description rangeOfString:@"Проверка"].location == NSNotFound);
    UCheck([[x importDeploymentDraftAtPath:path] isEqual:@"absent"] && [x.text isEqual:text] && !x.sending && [x.phase isEqual:@"ready"]); // nothing prepared or sent
    // A new chat matches a null conversationId; the empty draft's hash is "".
    UCheck([fresh.diagnostics[@"draftSHA256"] isEqual:@""]);
    WriteDraft(path, @{@"schema": @1, @"conversationId": [NSNull null], @"text": text, @"textSHA256": [DraftHash(text) uppercaseString]}, 0600);
    UCheck([[st importDeploymentDraftAtPath:path] isEqual:@"other-conversation"] && [[fresh importDeploymentDraftAtPath:path] isEqual:@"imported"] && [fresh.text isEqual:text] && !Exists(path));
}

// <MemoryCite/> markers never reach the screen: removed outside code, a partial one
// at the end of a stream held back, code and ordinary angle brackets kept.
static void MemoryCitations(void) {
    UCheck([CGXContentStripMemoryCitations(@"Cool. 😄<MemoryCite />") isEqual:@"Cool. 😄"]);
    UCheck([CGXContentStripMemoryCitations(@"A <MemoryCite id=\"m1\"/> b\nnext") isEqual:@"A b\nnext"]);
    UCheck([CGXContentStripMemoryCitations(@"Text <MemoryC") isEqual:@"Text"]);
    UCheck([CGXContentStripMemoryCitations(@"Text <MemoryCite source=\"x") isEqual:@"Text"]);
    UCheck([CGXContentStripMemoryCitations(@"a <b and c <Me") isEqual:@"a <b and c"]);
    UCheck([CGXContentStripMemoryCitations(@"x < y, <Mx>") isEqual:@"x < y, <Mx>"]);
    UCheck([CGXContentStripMemoryCitations(@"```\n<MemoryCite />\n```") isEqual:@"```\n<MemoryCite />\n```"]);
    UCheck([CGXContentResolveCitations(@"Hi<MemoryCite />", @[]) isEqual:@"Hi"]);
    // An entity in an ordinary answer is decoded without flattening its nested list.
    UCheck([CGXContentResolveCitations(@"- [ ] a\n\n  - [ ] b &amp; c", @[]) isEqual:@"- [ ] a\n\n  - [ ] b & c"]);
    UCheck(CGXContentUsesMemory(@"Hi<MemoryCite />") && !CGXContentUsesMemory(@"Hi"));
    UCheck([CGXContentResolveCitations(@"- \uE200url\uE202METI guide\uE202https://www.meti.go.jp/a.html\uE201\\.", @[]) isEqual:@"- [METI guide](https://www.meti.go.jp/a.html)\\."]);
    UCheck([CGXContentResolveCitations(@"\uE200url\uE202Bad\uE202javascript:alert(1)\uE201", @[]) isEqual:@"Bad"]);
    // Citations: one pill per marker (first site, "+N"), its sources as group N; a marker
    // with no valid source, a hidden one or an unknown one leaves no text; an unfinished one
    // waits for the next snapshot.
    NSString *cite = @"\uE200cite\uE202turn0search1\uE202turn0search2\uE201";
    NSArray *rows = @[@{@"matched_text": cite, @"url": @"https://www.example.com/a", @"title": @"A"}, @{@"matched_text": cite, @"url": @"https://news.example.org/b", @"title": @"B"},
                      @{@"matched_text": cite, @"url": @"https://www.example.com/a", @"title": @"A again"}, @{@"matched_text": cite, @"url": @"javascript:alert(1)", @"title": @"Bad"}];
    NSDictionary *answer = CGXContentResolveAnswer([NSString stringWithFormat:@"\U0001F9ED Sources follow.%@ Done\uE200hidden\uE201.\uE200cite\uE202turn9", cite], rows, nil);
    UCheck([answer[@"text"] isEqual:@"\U0001F9ED Sources follow.[\u00a0example.com +1\u00a0](cgxcite:0) Done."]);
    UCheck([answer[@"citations"] count] == 1 && [answer[@"citations"][0] count] == 2 && [answer[@"citations"][0][1][@"title"] isEqual:@"B"]);
    UCheck([CGXContentResolveAnswer(@"x\uE200cite\uE202turn5\uE201y", rows, nil)[@"text"] isEqual:@"xy"]);
    // Pictures: an image group stands as its own block, one search picture goes with its
    // sentence; only https pictures; a reference with only alt text shows that text.
    NSString *group = @"\uE200image_group\uE202{}\uE201", *inlineImage = @"\uE200i\uE202turn0image3\uE201", *alt = @"\uE200products\uE202x\uE201";
    NSArray *markers = @[@{@"matched_text": group, @"type": @"image_group", @"layout": @"bento", @"images": @[@{@"thumbnail_url": @"https://img.example/t1.jpg", @"content_url": @"https://img.example/1.jpg", @"title": @"One", @"width": @800, @"height": @600}, @{@"thumbnail_url": @"http://img.example/plain.jpg"}]},
                         @{@"matched_text": inlineImage, @"type": @"image_v2", @"images": @[@{@"content_url": @"https://img.example/2.jpg", @"url": @"https://pages.example/2", @"attribution": @"pages.example"}]},
                         @{@"matched_text": alt, @"type": @"products", @"alt": @"Two products"}];
    answer = CGXContentResolveAnswer([NSString stringWithFormat:@"Look:%@Then this%@one. %@", group, inlineImage, alt], @[], markers);
    UCheck([answer[@"text"] isEqual:@"Look:\n\n![](cgx-picture:0)\n\nThen this ![](cgx-picture:1) one. Two products"]);
    UCheck([answer[@"pictures"] count] == 2 && [answer[@"pictures"][0][@"layout"] isEqual:@"bento"] && [answer[@"pictures"][0][@"images"] count] == 1);
    UCheck([answer[@"pictures"][0][@"images"][0][@"thumb"] isEqual:@"https://img.example/t1.jpg"] && [answer[@"pictures"][0][@"images"][0][@"width"] isEqual:@800]);
    UCheck([answer[@"pictures"][1][@"layout"] isEqual:@"single"] && [answer[@"pictures"][1][@"images"][0][@"page"] isEqual:@"https://pages.example/2"]);
    // Link lists: a nav_list becomes its title and one row per page (a link and its site; an
    // unsafe address keeps the words alone); a tldr preview is a link with its snippet.
    NSString *nav = @"\uE200navlist\uE202News\uE201", *tldr = @"\uE200tldr\uE202x\uE201";
    markers = @[@{@"matched_text": nav, @"type": @"nav_list", @"title": @"Latest [news]", @"links": @[@{@"title": @"Rates rise", @"url": @"https://www.bank.example/a(1)", @"attribution": @"Bank"}, @{@"title": @"Bad", @"url": @"javascript:alert(1)"}, @{@"title": @"Plain", @"url": @"https://plain.example/x"}]},
                @{@"matched_text": tldr, @"type": @"tldr", @"links": @[@{@"title": @"Guide", @"url": @"https://guide.example/", @"snippet": @"How *to*\nstart"}]}];
    answer = CGXContentResolveAnswer([NSString stringWithFormat:@"A%@B%@", nav, tldr], @[], markers);
    UCheck([answer[@"text"] isEqual:@"A\n\n**Latest \\[news\\]**\n\n- [Rates rise](https://www.bank.example/a%281%29) · Bank\n- Bad\n- [Plain](https://plain.example/x) · plain.example\n\nB\n\n**[Guide](https://guide.example/)** · guide.example\n\nHow \\*to\\* start\n\n\n"]);
}

// Visual answers: the server's Markdown fallback replaces the raw layout markup (iOS 6 cannot run DIL).
// A long chat of visual answers passes 2 MB and 32,768 values as a whole document;
// it still opens (the HTTP client's 8 MB is the cap).
static void LongVisualConversation(NSDictionary *registry) {
    NSDictionary *schema = nil; for (NSDictionary *o in registry[@"operations"]) if ([o[@"id"] isEqual:@"history.get"]) schema = o[@"responseSchema"];
    NSString *root = @"55555555-5555-4555-8555-555555555555", *code = [@"" stringByPaddingToLength:180000 withString:@"DIL.row();" startingAtIndex:0];
    NSMutableArray *refs = [NSMutableArray array]; for (int i = 0; i < 3000; i++) [refs addObject:@{@"type": @"hidden", @"matched_text": @""}];
    NSMutableDictionary *mapping = [NSMutableDictionary dictionaryWithObject:@{@"id": root, @"parent": [NSNull null], @"children": @[@"00000000-0000-4000-8000-000000000001"], @"message": [NSNull null]} forKey:root];
    NSString *parent = root, *last = nil;
    for (int i = 0; i < 12; i++) {
        NSString *u = [NSString stringWithFormat:@"00000000-0000-4000-8000-%012d", 2 * i + 1], *a = [NSString stringWithFormat:@"00000000-0000-4000-8000-%012d", 2 * i + 2], *next = i < 11 ? [NSString stringWithFormat:@"00000000-0000-4000-8000-%012d", 2 * i + 3] : nil;
        mapping[u] = @{@"id": u, @"parent": parent, @"children": @[a], @"message": @{@"id": u, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"}};
        mapping[a] = @{@"id": a, @"parent": u, @"children": next ? @[next] : @[], @"message": @{@"id": a, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"Sights"]}, @"status": @"finished_successfully", @"end_turn": @YES, @"metadata": @{@"content_references": refs, @"model_dil_v2": @{@"code": code, @"fallbackMarkdown": @"Sights", @"fallbackMarkdownVersion": @1}}}};
        parent = a; last = a;
    }
    NSData *data = J(@{@"conversation_id": CID, @"title": @"Long", @"current_node": last, @"mapping": mapping});
    UCheck(data.length > 2097152);
    NSDictionary *c = CGXAPIWireConversation(data, CID, NULL);
    UCheck(c && [c[@"messages"] count] == 24 && CGXAPISchemaCheck(c, schema, registry[@"types"]));
}
// A large visual answer (place cards) loads: script and constants together pass a
// free-form object's default 256 KB, so the contract describes the
// visual part. A member that is too large drops the visual for its fallback text
// instead of rejecting the whole conversation.
static void LargeVisualAnswer(NSDictionary *registry) {
    NSString *root = @"55555555-5555-4555-8555-555555555555";
    NSDictionary *schema = nil; for (NSDictionary *o in registry[@"operations"]) if ([o[@"id"] isEqual:@"history.get"]) schema = o[@"responseSchema"];
    UCheck(schema != nil);
    NSDictionary *(^convo)(NSDictionary *) = ^NSDictionary *(NSDictionary *dil) {
        NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
        NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"Sights"]}, @"status": @"finished_successfully", @"end_turn": @YES, @"metadata": @{@"model_dil_v2": dil}};
        return CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"V", @"current_node": AID, @"mapping": @{root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]}, UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user}, AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": assistant}}}), CID, NULL);
    };
    BOOL (^hasVisual)(NSDictionary *) = ^BOOL(NSDictionary *c) { for (NSDictionary *m in c[@"messages"]) for (NSDictionary *part in m[@"parts"]) if ([part[@"kind"] isEqual:@"visual"]) return YES; return NO; };
    NSString *code = [@"" stringByPaddingToLength:200000 withString:@"DIL.row();" startingAtIndex:0];
    NSMutableDictionary *constants = [NSMutableDictionary dictionary]; for (int i = 0; i < 400; i++) constants[[NSString stringWithFormat:@"k%d", i]] = [@"" stringByPaddingToLength:200 withString:@"Colosseum " startingAtIndex:0];
    NSDictionary *big = convo(@{@"code": code, @"constants": constants, @"fallbackMarkdown": @"Sights", @"fallbackMarkdownVersion": @1});
    UCheck(big && hasVisual(big) && CGXAPISchemaCheck(big, schema, registry[@"types"]));
    // App data of about 1 MB (image results) keeps the visual; over 2 MB drops it.
    NSMutableDictionary *images = [NSMutableDictionary dictionary]; for (int i = 0; i < 5000; i++) { NSString *g = [NSString stringWithFormat:@"g%d", i / 100]; if (!images[g]) images[g] = [NSMutableDictionary dictionary]; images[g][[NSString stringWithFormat:@"k%d", i]] = [@"" stringByPaddingToLength:200 withString:@"https://example.com/photo " startingAtIndex:0]; }
    NSDictionary *large = convo(@{@"code": @"DIL.render()", @"appData": images, @"fallbackMarkdown": @"Sights", @"fallbackMarkdownVersion": @1});
    UCheck(large && hasVisual(large) && CGXAPISchemaCheck(large, schema, registry[@"types"]));
    int dropped = CGXAPIWireVisualsDropped();
    NSMutableDictionary *huge = [NSMutableDictionary dictionary]; for (int i = 0; i < 11000; i++) { NSString *g = [NSString stringWithFormat:@"g%d", i / 100]; if (!huge[g]) huge[g] = [NSMutableDictionary dictionary]; huge[g][[NSString stringWithFormat:@"k%d", i]] = [@"" stringByPaddingToLength:200 withString:@"Pantheon " startingAtIndex:0]; }
    NSDictionary *over = convo(@{@"code": @"DIL.render()", @"appData": huge, @"fallbackMarkdown": @"Sights", @"fallbackMarkdownVersion": @1});
    UCheck(over && !hasVisual(over) && CGXAPISchemaCheck(over, schema, registry[@"types"]) && CGXAPIWireVisualsDropped() == dropped + 1);
}
static void VisualFallback(void) {
    NSString *root = @"55555555-5555-4555-8555-555555555555";
    NSDictionary *(^convo)(NSDictionary *) = ^NSDictionary *(NSDictionary *meta) {
        NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
        NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"<box gap={3}>{#each [1,2] as i}<text>{i}</text>{/each}</box>"]}, @"status": @"finished_successfully", @"end_turn": @YES, @"metadata": meta};
        return CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"V", @"current_node": AID, @"mapping": @{root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]}, UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user}, AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": assistant}}}), CID, NULL);
    };
    NSString *(^answer)(NSDictionary *) = ^NSString *(NSDictionary *c) { for (NSDictionary *m in c[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) return m[@"text"]; return nil; };
    UCheck([answer(convo(@{@"model_dil_v2": @{@"code": @"DIL.render()", @"fallbackMarkdown": @"**1**\n\n2", @"fallbackMarkdownVersion": @1}})) isEqual:@"**1**\n\n2"]);
    UCheck([answer(convo(@{@"model_dil_v2": @{@"code": @"DIL.render()", @"fallbackMarkdown": @"new", @"fallbackMarkdownVersion": @2}})) hasPrefix:@"<box"]); // unknown format: keep
    UCheck([answer(convo(@{})) hasPrefix:@"<box"]);
    // The script goes along as a "visual" part with the charts it embeds (refIndex into content_references).
    NSDictionary *(^visual)(NSDictionary *) = ^NSDictionary *(NSDictionary *c) { for (NSDictionary *m in c[@"messages"]) for (NSDictionary *p in m[@"parts"]) if ([p[@"kind"] isEqual:@"visual"]) return p[@"data"]; return nil; };
    NSDictionary *chart = @{@"widget_type": @"charts_widget_v2", @"content": @{@"chartType": @"line"}};
    NSDictionary *v = visual(convo(@{@"model_dil_v2": @{@"code": @"DIL.render(1)", @"constants": @{@"0": @"a"}, @"appData": @{@"opGenui": @{}}, @"fallbackMarkdown": @"f", @"clientDefinedWidgets": @{@"w1": @{@"refIndex": @0}, @"w2": @{@"refIndex": @5}}},
                                     @"content_references": @[@{@"type": @"client_defined_widget", @"matched_text": @"x", @"start_idx": @0, @"end_idx": @1, @"data": chart}, @{@"type": @"hidden", @"matched_text": @"y", @"start_idx": @1, @"end_idx": @2}]}));
    UCheck([v[@"code"] isEqual:@"DIL.render(1)"] && [v[@"constants"][@"0"] isEqual:@"a"] && [v[@"widgets"][@"w1"] isEqual:chart] && !v[@"widgets"][@"w2"]);
    UCheck(visual(convo(@{@"model_dil_v2": @{@"fallbackMarkdown": @"f"}})) == nil);
    // References: an odd one (not an object, a title that is a number, an inverted range)
    // loses that field or itself, never the answer. Page groups become one citation per
    // page with the group's marker; an image group keeps its pictures (https or not: the
    // client filters later).
    NSString *cite = @"\uE200cite\uE202turn0search1\uE201", *group = @"\uE200image_group\uE202{}\uE201";
    NSDictionary *refs = convo(@{@"content_references": @[@"odd", @{@"type": @"webpage", @"matched_text": @"z", @"title": @7, @"url": @"https://example.com/z", @"start_idx": @5, @"end_idx": @2},
        @{@"type": @"grouped_webpages", @"matched_text": cite, @"items": @[@{@"url": @"https://example.com/a", @"title": @"A"}, @"odd", @{@"url": @"https://example.org/b", @"title": @"B"}]},
        @{@"type": @"sources_footnote", @"matched_text": @" ", @"sources": @[@{@"url": @"https://example.net/c", @"title": @"C"}]},
        @{@"type": @"image_group", @"matched_text": group, @"layout": @"bento", @"images": @[@{@"image_result": @{@"content_url": @"https://img.example/1.jpg", @"thumbnail_url": @"https://img.example/t1.jpg", @"title": @"One", @"content_size": @[@800, @600]}}, @{@"title": @"no picture"}]}]});
    NSArray *parts = nil; for (NSDictionary *m in refs[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) parts = m[@"parts"];
    UCheck(parts != nil);
    NSMutableArray *urls = [NSMutableArray array]; NSDictionary *pictures = nil, *odd = nil;
    for (NSDictionary *part in parts) { NSDictionary *p = [part[@"kind"] isEqual:@"citation"] ? part[@"data"] : nil; if (p[@"url"]) [urls addObject:p[@"url"]]; if (p[@"images"]) pictures = p; if ([p[@"matched_text"] isEqual:@"z"]) odd = p; }
    UCheck([urls isEqual:(@[@"https://example.com/z", @"https://example.com/a", @"https://example.org/b", @"https://example.net/c"])]);
    UCheck(odd && !odd[@"title"] && !odd[@"start_idx"]);
    for (NSDictionary *part in parts) { NSDictionary *p = part[@"data"]; if ([p[@"url"] isEqual:@"https://example.org/b"]) UCheck([p[@"matched_text"] isEqual:cite] && [p[@"type"] isEqual:@"grouped_webpages"]); }
    UCheck([pictures[@"layout"] isEqual:@"bento"] && [pictures[@"images"] count] == 1 && [pictures[@"images"][0][@"width"] isEqual:@800] && [pictures[@"images"][0][@"thumbnail_url"] isEqual:@"https://img.example/t1.jpg"]);
    // A nav_list keeps its pages as sources and, for its marker, the list itself; a tldr its preview.
    NSString *nav = @"\uE200navlist\uE202News\uE201";
    refs = convo(@{@"content_references": @[@{@"type": @"nav_list", @"matched_text": nav, @"title": @"News", @"items": @[@{@"title": @"One", @"url": @"https://news.example/1", @"attribution": @"News", @"thumbnail_url": @"https://img.example/1.jpg"}, @"odd", @{@"title": @7, @"url": @"https://news.example/2"}]},
        @{@"type": @"tldr", @"matched_text": @"t", @"display_title": @"Guide", @"url": @"https://guide.example/", @"snippet": @"Short"}]});
    parts = nil; for (NSDictionary *m in refs[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) parts = m[@"parts"];
    NSDictionary *list = nil, *preview = nil; NSUInteger pages = 0;
    for (NSDictionary *part in parts) { NSDictionary *p = part[@"data"]; if (p[@"links"] && [p[@"type"] isEqual:@"nav_list"]) list = p; else if (p[@"links"]) preview = p; else if ([p[@"url"] hasPrefix:@"https://news.example/"]) pages++; }
    UCheck(pages == 2 && [list[@"matched_text"] isEqual:nav] && [list[@"links"] count] == 2 && [list[@"links"][0][@"attribution"] isEqual:@"News"] && !list[@"links"][1][@"title"]);
    UCheck([preview[@"links"][0][@"title"] isEqual:@"Guide"] && [preview[@"links"][0][@"snippet"] isEqual:@"Short"]);
    NSDictionary *extras = CGXChatMessageExtras(parts); BOOL marked = NO; for (NSDictionary *m in extras[@"markers"]) if ([m[@"matched_text"] isEqual:nav] && [m[@"links"] count] == 2 && [m[@"title"] isEqual:@"News"]) marked = YES;
    UCheck(marked);
    // Sources keep a page's publisher, excerpt (one paragraph, at most 400 characters) and
    // publication date (a number or an ISO day); a boolean or nonsense date is dropped.
    refs = convo(@{@"content_references": @[@{@"type": @"grouped_webpages", @"matched_text": @"g", @"items": @[
        @{@"title": @"Dated", @"url": @"https://d.example/1", @"attribution": @" Daily ", @"snippet": @"Line one\n\n  line two", @"pub_date": @1733400000.5},
        @{@"title": @"Iso", @"url": @"https://d.example/2", @"pub_date": @"2026-12-05T08:00:00Z", @"snippet": [@"" stringByPaddingToLength:900 withString:@"ab " startingAtIndex:0]},
        @{@"title": @"Bad", @"url": @"https://d.example/3", @"pub_date": @YES}, @{@"title": @"Junk", @"url": @"https://d.example/4", @"pub_date": @"soon"}]}]});
    parts = nil; for (NSDictionary *m in refs[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) parts = m[@"parts"];
    NSArray *rows = CGXChatMessageExtras(parts)[@"sources"];
    UCheck(rows.count == 4);
    if (rows.count == 4) {
        UCheck([rows[0][@"site"] isEqual:@"Daily"] && [rows[0][@"snippet"] isEqual:@"Line one line two"] && [rows[0][@"published"] doubleValue] == 1733400000.5);
        UCheck([rows[1][@"published"] isEqual:@1796428800] && [rows[1][@"snippet"] length] == 400 && [rows[1][@"snippet"] hasSuffix:@"\u2026"] && !rows[1][@"site"]);
        UCheck(!rows[2][@"published"] && !rows[3][@"published"]);
    }
}

// Code runs in history: a visible Python call and its output become an execution part of the
// next answer in the turn (code, printed lines, an error); a private run never shows.
// Variants: a regenerated answer and an edited prompt carry {index,count,nodes} (the
// newest leaf of each child); a read at a chosen leaf shows that branch, and the
// server's head wins again once it descends from the chosen node.
static void SandboxLinks(void) {
    NSArray *f = CGXChatSandboxFiles(@"Here: [fruits.csv](sandbox:/mnt/data/fruits.csv) and [again](sandbox:/mnt/data/fruits.csv), [two words](sandbox:/mnt/data/my%20list.txt), [bad](sandbox:/mnt/data/../etc/x) [web](https://example.com/a.csv)");
    UCheck(f.count == 2 && [f[0][@"fileId"] isEqual:@"sandbox:/mnt/data/fruits.csv"] && [f[0][@"name"] isEqual:@"fruits.csv"] && [f[1][@"name"] isEqual:@"my list.txt"] && [f[1][@"sandboxPath"] isEqual:@"/mnt/data/my%20list.txt"]);
    UCheck(CGXChatSandboxFiles(@"no links").count == 0 && CGXChatSandboxFiles(nil).count == 0);
    // A file card goes under the paragraph that links it; a link inside a code block does not count.
    NSString *placed = CGXChatPlacePartAfterLink(@"Intro.\n\nGet [it](sandbox:/mnt/data/a.csv) now.\nSame paragraph.\n\nOutro.", @"sandbox:/mnt/data/a.csv", 3);
    UCheck([placed isEqual:@"Intro.\n\nGet [it](sandbox:/mnt/data/a.csv) now.\nSame paragraph.\n\n![](cgx-part:3)\n\nOutro."]);
    UCheck([CGXChatPlacePartAfterLink(@"Last [x](sandbox:/mnt/data/a.csv)", @"sandbox:/mnt/data/a.csv", 0) isEqual:@"Last [x](sandbox:/mnt/data/a.csv)\n\n![](cgx-part:0)"]);
    UCheck(CGXChatPlacePartAfterLink(@"```\n[x](sandbox:/mnt/data/a.csv)\n```", @"sandbox:/mnt/data/a.csv", 0) == nil && CGXChatPlacePartAfterLink(@"[x](sandbox:/mnt/data/b.csv)", @"sandbox:/mnt/data/a.csv", 0) == nil);
}
static void ReasoningRecap(void) {
    NSString *root = @"77777777-7777-4777-8777-777777777771", *recap = @"77777777-7777-4777-8777-777777777772";
    NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
    NSDictionary *r = @{@"id": recap, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"reasoning_recap", @"content": @"Thought for 9s"}, @"status": @"finished_successfully", @"recipient": @"all"};
    NSDictionary *a = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"answer"]}, @"status": @"finished_successfully", @"end_turn": @YES, @"recipient": @"all"};
    NSDictionary *c = CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"R", @"current_node": AID, @"mapping": @{
        root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]},
        UID: @{@"id": UID, @"parent": root, @"children": @[recap], @"message": user},
        recap: @{@"id": recap, @"parent": UID, @"children": @[AID], @"message": r},
        AID: @{@"id": AID, @"parent": recap, @"children": @[], @"message": a}}}), CID, NULL);
    NSDictionary *x = CGXChatMessageExtras([c[@"messages"] lastObject][@"parts"]);
    UCheck([x[@"reasoningRecap"] isEqual:@"Thought for 9s"] && ![x[@"reasoningSteps"] count]);
}
static void HistoryVariants(void) {
    NSString *root = @"66666666-6666-4666-8666-666666666661", *a2 = @"66666666-6666-4666-8666-666666666662", *u2 = @"66666666-6666-4666-8666-666666666663", *a3 = @"66666666-6666-4666-8666-666666666664", *a4 = @"66666666-6666-4666-8666-666666666665";
    NSDictionary *(^msg)(NSString *, NSString *, NSString *) = ^NSDictionary *(NSString *i, NSString *role, NSString *text) {
        return @{@"id": i, @"author": @{@"role": role}, @"content": @{@"content_type": @"text", @"parts": @[text]}, @"status": @"finished_successfully", @"end_turn": @YES, @"recipient": @"all"}; };
    NSDictionary *mapping = @{
        root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID, u2], @"message": [NSNull null]},
        UID: @{@"id": UID, @"parent": root, @"children": @[AID, a2], @"message": msg(UID, @"user", @"q")},
        AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": msg(AID, @"assistant", @"first")},
        a2: @{@"id": a2, @"parent": UID, @"children": @[], @"message": msg(a2, @"assistant", @"second")},
        u2: @{@"id": u2, @"parent": root, @"children": @[a3], @"message": msg(u2, @"user", @"q edited")},
        a3: @{@"id": a3, @"parent": u2, @"children": @[a4], @"message": msg(a3, @"assistant", @"third")},
        a4: @{@"id": a4, @"parent": a3, @"children": @[], @"message": msg(a4, @"user", @"more")}};
    NSData *(^raw)(NSString *) = ^NSData *(NSString *head) { return J(@{@"conversation_id": CID, @"title": @"V", @"current_node": head, @"mapping": mapping}); };
    NSDictionary *c = CGXAPIWireConversation(raw(a2), CID, NULL);
    NSDictionary *user = CGXChatMessageExtras([c[@"messages"] count] == 2 ? c[@"messages"][0][@"parts"] : nil), *answer = CGXChatMessageExtras([c[@"messages"] count] == 2 ? c[@"messages"][1][@"parts"] : nil);
    UCheck([c[@"currentNode"] isEqual:a2] && [c[@"messages"][1][@"text"] isEqual:@"second"]);
    UCheck([answer[@"variants"] isEqual:(@{@"index": @1, @"count": @2, @"nodes": @[AID, a2]})]);
    UCheck([user[@"variants"] isEqual:(@{@"index": @0, @"count": @2, @"nodes": @[a2, a4]})]);
    NSDictionary *chosen = CGXAPIWireConversationAt(raw(a2), CID, AID, NULL);
    UCheck([chosen[@"currentNode"] isEqual:AID] && [chosen[@"messages"][1][@"text"] isEqual:@"first"] && [CGXChatMessageExtras(chosen[@"messages"][1][@"parts"])[@"variants"][@"index"] isEqual:@0]);
    NSDictionary *edited = CGXAPIWireConversationAt(raw(a2), CID, a4, NULL);
    UCheck([edited[@"currentNode"] isEqual:a4] && [edited[@"messages"][0][@"text"] isEqual:@"q edited"] && [CGXChatMessageExtras(edited[@"messages"][0][@"parts"])[@"variants"][@"index"] isEqual:@1] && !CGXChatMessageExtras(edited[@"messages"][1][@"parts"])[@"variants"]);
    UCheck([CGXAPIWireConversationAt(raw(a4), CID, a3, NULL)[@"currentNode"] isEqual:a4]); // the server's head is newer: it descends from a3
    UCheck([CGXAPIWireConversationAt(raw(a2), CID, @"not-in-mapping", NULL)[@"currentNode"] isEqual:a2]);
}
static void HistoryCodeRuns(void) {
    NSString *root = @"55555555-5555-4555-8555-555555555555", *call = @"66666666-6666-4666-8666-666666666666", *tool = @"77777777-7777-4777-8777-777777777777", *secret = @"88888888-8888-4888-8888-888888888888", *secretOut = @"99999999-9999-4999-8999-999999999999";
    NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
    NSDictionary *c = @{@"id": call, @"author": @{@"role": @"assistant"}, @"recipient": @"python", @"channel": @"commentary", @"content": @{@"content_type": @"code", @"language": @"unknown", @"text": @"# sum\nprint(sum(range(5)))\n1/0"}, @"status": @"finished_successfully"};
    NSDictionary *t = @{@"id": tool, @"author": @{@"role": @"tool", @"name": @"python"}, @"content": @{@"content_type": @"execution_output", @"text": @"10"}, @"status": @"finished_successfully",
        @"metadata": @{@"aggregate_result": @{@"status": @"failed_with_in_kernel_exception", @"messages": @[@{@"message_type": @"stream", @"stream_name": @"stdout", @"text": @"10\n"}, @{@"message_type": @"image", @"image_url": @"file-service://file-RunPicture1"}, @{@"message_type": @"image", @"image_url": @"https://example.com/x.png"}], @"in_kernel_exception": @{@"name": @"ZeroDivisionError", @"traceback": @[@"Traceback\n", @"ZeroDivisionError: division by zero\n"]}}, @"ada_visualizations": @[@{@"type": @"chart", @"title": @"Sales"}]}};
    NSDictionary *pc = @{@"id": secret, @"author": @{@"role": @"assistant"}, @"recipient": @"python_caas_cot", @"content": @{@"content_type": @"code", @"text": @"print('hidden')"}, @"status": @"finished_successfully"};
    NSDictionary *po = @{@"id": secretOut, @"author": @{@"role": @"tool", @"name": @"python_caas_cot"}, @"content": @{@"content_type": @"execution_output", @"text": @"hidden"}, @"status": @"finished_successfully"};
    NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"The sum is 10."]}, @"status": @"finished_successfully", @"end_turn": @YES, @"recipient": @"all"};
    NSDictionary *conv = CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"R", @"current_node": AID, @"mapping": @{
        root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]},
        UID: @{@"id": UID, @"parent": root, @"children": @[call], @"message": user},
        call: @{@"id": call, @"parent": UID, @"children": @[tool], @"message": c},
        tool: @{@"id": tool, @"parent": call, @"children": @[secret], @"message": t},
        secret: @{@"id": secret, @"parent": tool, @"children": @[secretOut], @"message": pc},
        secretOut: @{@"id": secretOut, @"parent": secret, @"children": @[AID], @"message": po},
        AID: @{@"id": AID, @"parent": secretOut, @"children": @[], @"message": assistant}}}), CID, NULL);
    NSDictionary *answer = nil; NSUInteger assistants = 0; for (NSDictionary *m in conv[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) { answer = m; assistants++; }
    UCheck(assistants == 1 && [answer[@"text"] isEqual:@"The sum is 10."]);
    NSArray *runs = CGXChatMessageExtras(answer[@"parts"])[@"runs"];
    UCheck(runs.count == 1);
    NSDictionary *run = runs.count ? runs[0] : nil;
    UCheck([run[@"code"] hasPrefix:@"# sum"] && [run[@"status"] isEqual:@"error"] && [run[@"visualizations"] count] == 1);
    UCheck([run[@"output"] count] == 2 && [run[@"output"][0][@"text"] isEqual:@"10\n"] && [run[@"output"][1][@"kind"] isEqual:@"error"] && [run[@"output"][1][@"text"] rangeOfString:@"division by zero"].location != NSNotFound);
    UCheck([[run description] rangeOfString:@"hidden"].location == NSNotFound);
    UCheck([run[@"pictures"] isEqual:@2] && [run[@"images"] isEqual:@[@"file-RunPicture1"]]);
    UCheck([CGXChatMessageExtras(answer[@"parts"])[@"images"] isEqual:@[@{@"fileId": @"file-RunPicture1"}]]); // shown and downloaded like the answer's own pictures
}
// Typed content in order: a picture between two paragraphs of an answer keeps its place
// (a cgx-part marker the card fills with the picture's view), an unknown part stays a
// placeholder, and code, a public error or a quoted page read as text.
static void TypedContentOrder(void) {
    NSString *root = @"55555555-5555-4555-8555-555555555555";
    NSDictionary *(^convo)(NSDictionary *) = ^NSDictionary *(NSDictionary *content) {
        NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
        NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": content, @"status": @"finished_successfully", @"end_turn": @YES, @"recipient": @"all"};
        return CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"T", @"current_node": AID, @"mapping": @{root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]}, UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user}, AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": assistant}}}), CID, NULL);
    };
    NSDictionary *(^answer)(NSDictionary *) = ^NSDictionary *(NSDictionary *c) { for (NSDictionary *m in c[@"messages"]) if ([m[@"role"] isEqual:@"assistant"]) return m; return nil; };
    NSDictionary *m = answer(convo(@{@"content_type": @"multimodal_text", @"parts": @[@"First paragraph.", @{@"content_type": @"image_asset_pointer", @"asset_pointer": @"file-service://file-abc123"}, @{@"content_type": @"future_widget"}, @"\n\nSecond paragraph."]}));
    NSDictionary *extras = CGXChatMessageExtras(m[@"parts"]);
    NSDictionary *resolved = CGXContentResolveAnswer(m[@"text"], extras[@"sources"], extras[@"markers"]);
    NSString *text = resolved[@"text"];
    NSRange first = [text rangeOfString:@"First paragraph."], picture = [text rangeOfString:@"![](cgx-part:0)"], second = [text rangeOfString:@"Second paragraph."];
    UCheck(first.location != NSNotFound && picture.location != NSNotFound && second.location != NSNotFound && first.location < picture.location && picture.location < second.location);
    UCheck([resolved[@"parts"] isEqual:@[@0]] && [extras[@"images"] count] == 1 && [extras[@"unsupported"] isEqual:@[@"future_widget"]]);
    UCheck([CGXContentResolveCitations(m[@"text"], nil) rangeOfString:@""].location == NSNotFound); // copy and speech: no marker left
    // Only pictures: no marker, the picture stays in the parts row.
    m = answer(convo(@{@"content_type": @"multimodal_text", @"parts": @[@{@"content_type": @"image_asset_pointer", @"asset_pointer": @"file-service://file-abc123"}]}));
    UCheck(![m[@"text"] length] && ![CGXContentResolveAnswer(m[@"text"], nil, CGXChatMessageExtras(m[@"parts"])[@"markers"])[@"parts"] count]);
    // Readable forms of other content types.
    m = answer(convo(@{@"content_type": @"code", @"language": @"python", @"text": @"print(1)\n```"}));
    UCheck([m[@"text"] isEqual:@"````python\nprint(1)\n```\n````"]);
    m = answer(convo(@{@"content_type": @"system_error", @"name": @"tool_error", @"text": @"The tool did not answer."}));
    UCheck([m[@"text"] isEqual:@"The tool did not answer."]);
    m = answer(convo(@{@"content_type": @"tether_quote", @"url": @"https://example.com", @"domain": @"example.com", @"title": @"Example", @"text": @"one\ntwo"}));
    UCheck([m[@"text"] isEqual:@"> one\n> two\n\n— Example"]);
    m = answer(convo(@{@"content_type": @"future_kind", @"text": @"x"}));
    UCheck(![m[@"text"] length] && [CGXChatMessageExtras(m[@"parts"])[@"unsupported"] isEqual:@[@"future_kind"]]);
}

// Suggested follow-ups (followup_a and kin): the wire keeps prompt, kind and placement; the
// row gets one entry per distinct one-line label; an inline one takes its
// marker's place as a cgxfollowup link (words only when "plain"), the rest stay for the list.
// A stream may interleave messages: a hidden search step (c 1) and the visible
// answer (c 2), returning to each without adding it again, as live answers with
// place cards do. Each context keeps its own path; an unknown one stays invalid.
static NSArray *DeltaEvents(NSArray *frames, NSError **error) {
    NSMutableString *sse = [NSMutableString stringWithString:@"event: delta_encoding\ndata: \"v1\"\n\n"];
    for (id f in frames) [sse appendFormat:@"event: delta\ndata: %@\n\n", [[[NSString alloc] initWithData:J(f) encoding:NSUTF8StringEncoding] autorelease]];
    [sse appendString:@"data: {\"type\":\"message_stream_complete\",\"conversation_id\":\"" ]; [sse appendString:CID]; [sse appendString:@"\"}\n\ndata: [DONE]\n\n"];
    CGXAPIDeltaDecoder *d = [[[CGXAPIDeltaDecoder alloc] init] autorelease];
    return [d feed:[sse dataUsingEncoding:NSUTF8StringEncoding] final:YES error:error];
}
static void StreamBurst(void) {
    // One network read with more than 256 emitted DTOs. Each SSE frame and
    // the stream itself fit comfortably within the protocol limits.
    NSMutableString *s = [NSMutableString stringWithString:@"event: delta_encoding\ndata: \"v1\"\n\n"];
    [s appendFormat:@"event: delta\ndata: {\"v\":{\"conversation_id\":\"%@\",\"message\":{\"id\":\"%@\",\"author\":{\"role\":\"assistant\"},\"content\":{\"content_type\":\"text\",\"parts\":[\"\"]},\"status\":\"in_progress\"}}}\n\n",CID,AID];
    [s appendString:@"event: delta\ndata: {\"p\":\"/message/content/parts/0\",\"o\":\"append\",\"v\":\"x\"}\n\n"];
    for(int i=1;i<150;i++)[s appendString:@"event: delta\ndata: {\"v\":\"x\"}\n\n"];
    [s appendString:@"data: {\"type\":\"message_stream_complete\"}\n\ndata: [DONE]\n\n"];
    sendBurst=[s dataUsingEncoding:NSUTF8StringEncoding];
    UCheck(sendBurst.length<8192);
    // Whole-batch callers retain their bound. Only the incremental transport
    // can drain the output before the next set of frames.
    CGXAPIDeltaDecoder *whole=[[[CGXAPIDeltaDecoder alloc]init]autorelease];
    NSError *overflow=nil;
    UCheck(![whole feed:sendBurst final:NO error:&overflow] && overflow.code==2);
    sendFixture=@"burst";
    __block NSUInteger received=0,batches=0;
    NSDictionary *r=CGXChatNativeHTTP(nil,@"fixture",YES,nil,^BOOL(NSArray *batch){
        batches++;
        for(NSDictionary *event in batch)if([event[@"type"]isEqual:@"messageSnapshot"]){
            UCheck([event[@"message"][@"text"]length]==received);
            received++;
        }
        return YES;
    });
    UCheck(!r[@"issue"] && [r[@"streamComplete"]boolValue] && received==151 && batches>1);
    UCheck([r[@"metrics"][@"streamWork"][@"decoder"][@"bytes"]unsignedIntegerValue]==sendBurst.length);
    // A malformed tail must deliver the preceding frames once, in order.
    NSData *valid=sendBurst;
    NSMutableData *damaged=[NSMutableData dataWithData:valid];
    [damaged appendData:[@"data: {}\n\n" dataUsingEncoding:NSUTF8StringEncoding]];
    sendBurst=damaged;sendFixture=@"burst";received=0;
    r=CGXChatNativeHTTP(nil,@"fixture",YES,nil,^BOOL(NSArray *batch){
        for(NSDictionary *e in batch)if(e[@"message"])received++;
        return YES;
    });
    UCheck(received==151 && r[@"issue"] && ![r[@"streamComplete"]boolValue]);
    sendBurst=valid;
    sendFixture=@"burst";batches=0;
    r=CGXChatNativeHTTP(nil,@"fixture",YES,nil,^BOOL(NSArray *batch){(void)batch;batches++;return NO;});
    UCheck(batches==1 && ![r[@"streamComplete"]boolValue]);
    sendBurst=nil;
}

static void SendFailures(void) {
    for (NSArray *row in @[
        @[@"owner_timeout",@"timeout",@"none",@"200",@"json"],
        @[@"wrong_type",@"unknown_wire_shape",@"unexpected_content_type",@"200",@"other"],
        @[@"limited",@"rate_limited",@"none",@"429",@"json"],
        @[@"stream",@"rate_limited",@"error_envelope",@"200",@"sse"]]) {
        sendFixture = row[0];
        BOOL stream = ![sendFixture isEqual:@"owner_timeout"];
        CGXIncidentBeginSend(@"test-operation");
        NSDictionary *response = CGXChatNativeHTTP(nil,@"fixture",stream,nil,nil);
        UCheck(!sendFixture && [response[@"issue"] isEqual:row[1]]);
        CGXIncidentTransport(@"test-operation",response[@"metrics"],stream ? @"send" : @"owner");
        NSError *issue = CGXAPIErrorWithStage(CGXAPIError(response[@"issue"],stream ? @"possible" : @"none"),stream ? @"S1" : @"P1");
        NSDictionary *report = CGXIncidentEndSend(@"test-operation",issue,stream);
        UCheck([report[@"wire"] isEqual:row[2]] && [report[@"http"] isEqual:row[3]]);
        UCheck([report[@"mime"] isEqual:row[4]] && [report[@"issue"] isEqual:row[1]]);
    }
    for (NSArray *pair in @[
        @[@{@"error":@"rate_limit_exceeded"},@"rate_limited"],
        @[@{@"error":@"timeout",@"status":@"429"},@"rate_limited"],
        @[@{@"error":@{@"status":@504},@"status_code":@"429"},@"rate_limited"],
        @[@{@"error":@{@"status":NSNull.null},@"status":@403},@"access_denied"],
        @[@{@"error":@{@"status":@"failed",@"status_code":@401}},@"not_authenticated"],
        @[@{@"error":@{@"error_code":@"rate_limit_exceeded",@"status":@408}},@"rate_limited"],
        @[@{@"error":@{@"status":@"401"}},@"not_authenticated"],
        @[@{@"error":@"private text",@"status_code":@"429"},@"rate_limited"],
        @[@{@"error":@"private text",@"status":@"429x"},@"upstream_error"],
        @[@{@"error":@"invalid_token"},@"not_authenticated"],
        @[@{@"error":@"forbidden"},@"access_denied"]]) {
        CGXAPIDeltaDecoder *decoder = [[[CGXAPIDeltaDecoder alloc] init] autorelease];
        NSMutableData *data = [NSMutableData dataWithData:[@"data: " dataUsingEncoding:NSUTF8StringEncoding]];
        [data appendData:J(pair[0])];
        [data appendData:[@"\n\n" dataUsingEncoding:NSUTF8StringEncoding]];
        NSError *error = nil;
        UCheck(![decoder feed:data final:YES error:&error] && error && [decoder.failureIssue isEqual:pair[1]]);
        UCheck([decoder.diagnostics[@"failure"][@"reason"] isEqual:@"error_envelope"]);
        UCheck(CGXCNInterruptedReads(pair[1],NO,CID,AID,0,NO)==([pair[1] isEqual:@"upstream_error"] ? 1u : 0u));
    }
    UCheck(CGXCNInterruptedReads(@"timeout",NO,CID,AID,10,NO)==6);
    UCheck(CGXCNInterruptedReads(@"timeout",NO,CID,AID,10,YES)==1);
    UCheck(!CGXCNInterruptedReads(@"timeout",YES,CID,AID,0,NO));
    UCheck(!CGXCNInterruptedReads(@"timeout",NO,CID,nil,0,NO));
    UCheck(!CGXCNInterruptedReads(@"service_challenge",NO,CID,AID,0,NO));
}

static void PackedPatches(void) {
    NSString *initial=[@"" stringByPaddingToLength:120000 withString:@"x" startingAtIndex:0];
    NSDictionary *message=@{@"id":AID,@"author":@{@"role":@"assistant"},@"status":@"in_progress",
        @"content":@{@"content_type":@"text",@"parts":@[initial]}};
    NSMutableArray *patches=[NSMutableArray array];
    for(int i=0;i<700;i++)[patches addObject:@{@"p":@"/message/content/parts/0",@"o":@"append",@"v":@"z"}];
    NSArray *events=DeltaEvents(@[@{@"v":@{@"conversation_id":CID,@"message":message}},
        @{@"o":@"patch",@"p":@"",@"v":patches}],NULL);
    NSMutableArray *texts=[NSMutableArray array];
    for(NSDictionary *event in events)if(event[@"message"])[texts addObject:event[@"message"][@"text"]];
    UCheck(texts.count==2 && [texts[0]isEqual:initial] && [texts[1]length]==120700 && [texts[1]hasSuffix:@"zzz"]);
    NSDictionary *edit=@{@"p":@"/message/content/parts/0",@"o":@"append",@"v":@"z"};
    NSDictionary *trim=@{@"p":@"/message/content/parts/0",@"o":@"truncate",@"v":@1};
    NSArray *mixed=DeltaEvents(@[@{@"v":@{@"conversation_id":CID,@"message":message}},
        @{@"o":@"patch",@"p":@"",@"v":@[edit,edit,trim,edit,edit]}],NULL);
    NSString *final=nil;
    for(NSDictionary *event in mixed)if(event[@"message"])final=event[@"message"][@"text"];
    UCheck([final isEqual:@"xzz"]);
    NSMutableDictionary *bad=[[edit mutableCopy]autorelease];
    bad[@"extra"]=@YES;
    UCheck(!DeltaEvents(@[@{@"v":@{@"conversation_id":CID,@"message":message}},
        @{@"o":@"patch",@"p":@"",@"v":@[edit,bad]}],NULL));
    NSDictionary *longEdit=@{@"p":@"/message/content/parts/0",@"o":@"append",@"v":initial};
    UCheck(!DeltaEvents(@[@{@"v":@{@"conversation_id":CID,@"message":message}},
        @{@"o":@"patch",@"p":@"",@"v":@[longEdit,longEdit]}],NULL));
    [patches addObject:@{@"p":@"/message/content/parts/9",@"o":@"append",@"v":@"z"}];
    UCheck(!DeltaEvents(@[@{@"v":@{@"conversation_id":CID,@"message":message}},
        @{@"o":@"patch",@"p":@"",@"v":patches}],NULL));
}
static void InterleavedDeltaContexts(void) {
    NSString *tool = @"66666666-6666-4666-8666-666666666666";
    NSDictionary *hidden = @{@"id": tool, @"author": @{@"role": @"assistant"}, @"recipient": @"web.run", @"content": @{@"content_type": @"code", @"text": @""}, @"status": @"in_progress"};
    NSDictionary *answer = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"Hello"]}, @"status": @"in_progress"};
    NSArray *frames = @[
        @{@"p": @"", @"o": @"add", @"v": @{@"message": hidden, @"conversation_id": CID}, @"c": @1},
        @{@"v": @{@"message": answer, @"conversation_id": CID}, @"c": @2}, // short: keeps "" and add
        @{@"p": @"/message/status", @"o": @"replace", @"v": @"finished_successfully", @"c": @1},
        @{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @" world", @"c": @2},
        @{@"v": @"!"},
        @{@"p": @"", @"o": @"add", @"v": @{@"message": hidden, @"conversation_id": CID}, @"c": @3},
        @{@"p": @"", @"o": @"patch", @"v": @[@{@"p": @"/message/status", @"o": @"replace", @"v": @"finished_successfully"}]},
        // One frame larger than 128 KB, as a visual answer's script arrives in one piece.
        @{@"p": @"", @"o": @"add", @"v": @{@"message": @{@"id": @"77777777-7777-4777-8777-777777777777", @"author": @{@"role": @"assistant"}, @"recipient": @"web.run", @"content": @{@"content_type": @"code", @"text": [@"" stringByPaddingToLength:200000 withString:@"DIL.row();" startingAtIndex:0]}, @"status": @"in_progress"}, @"conversation_id": CID}, @"c": @4},
        @{@"p": @"", @"o": @"patch", @"v": @[@{@"p": @"/message/status", @"o": @"replace", @"v": @"finished_successfully"}]},
        // Path and operation come from the frame before, whichever message it was: a patch list for c 2.
        @{@"v": @[@{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @"?"}, @{@"p": @"/message/status", @"o": @"replace", @"v": @"finished_successfully"}], @"c": @2}];
    NSError *e = nil; NSArray *events = DeltaEvents(frames, &e);
    UCheck(events && !e);
    NSUInteger identities = 0; NSDictionary *last = nil;
    for (NSDictionary *x in events) { if ([x[@"type"] isEqual:@"identity"]) identities++; if ([x[@"type"] isEqual:@"messageSnapshot"]) last = x[@"message"]; }
    UCheck(identities == 1 && [last[@"id"] isEqual:AID] && [last[@"text"] isEqual:@"Hello world!?"]);
    // A context that was never opened cannot be appended to.
    e = nil; events = DeltaEvents(@[frames[0], frames[1], @{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @"x", @"c": @3}], &e);
    UCheck(!events && e);
}
// A visible Python run streams before the answer: a status carries it when it starts and when
// its output arrives (not on each character of its code); a private run stays out. The UI state
// keeps the runs on the pending answer while its text streams.
static void LiveRuns(void) {
    NSString *call = @"88888888-8888-4888-8888-888888888888", *out = @"99999999-9999-4999-8999-999999999999", *hidden = @"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
    NSDictionary *code = @{@"id": call, @"author": @{@"role": @"assistant"}, @"recipient": @"python", @"content": @{@"content_type": @"code", @"text": @"print(sum("}, @"status": @"in_progress"};
    for(NSUInteger n=15998;n<=15999;n++){
        NSString *longCode=[[@"" stringByPaddingToLength:n withString:@"x" startingAtIndex:0] stringByAppendingString:@"😀tail"];
        NSMutableDictionary *callMessage=[[code mutableCopy]autorelease];
        callMessage[@"content"]=@{@"content_type":@"code",@"text":longCode};
        NSArray *runEvents=DeltaEvents(@[@{@"v":@{@"message":callMessage,@"conversation_id":CID}}],NULL);
        NSString *shortCode=nil;
        for(NSDictionary *event in runEvents)if(event[@"runs"])shortCode=event[@"runs"][0][@"code"];
        UCheck(shortCode.length<=16000 && [shortCode hasSuffix:@"…"] && [shortCode dataUsingEncoding:NSUTF8StringEncoding]);
    }
    NSDictionary *secret = @{@"id": hidden, @"author": @{@"role": @"assistant"}, @"recipient": @"python", @"content": @{@"content_type": @"code", @"text": @"print('private run')"}, @"status": @"finished_successfully", @"metadata": @{@"is_visually_hidden_from_conversation": @YES}};
    NSDictionary *result = @{@"id": out, @"author": @{@"role": @"tool", @"name": @"python"}, @"content": @{@"content_type": @"execution_output", @"text": @"55"}, @"status": @"finished_successfully"};
    NSDictionary *answer = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"The sum is 55."]}, @"status": @"in_progress"};
    NSArray *frames = @[
        @{@"p": @"", @"o": @"add", @"v": @{@"message": secret, @"conversation_id": CID}, @"c": @0},
        @{@"p": @"", @"o": @"add", @"v": @{@"message": code, @"conversation_id": CID}, @"c": @1},
        @{@"p": @"/message/content/text", @"o": @"append", @"v": @"range(11)))", @"c": @1},
        @{@"v": @"\n"},
        @{@"p": @"/message/status", @"o": @"replace", @"v": @"finished_successfully", @"c": @1},
        @{@"p": @"", @"o": @"add", @"v": @{@"message": result, @"conversation_id": CID}, @"c": @2},
        @{@"p": @"", @"o": @"add", @"v": @{@"message": answer, @"conversation_id": CID}, @"c": @3}];
    NSError *e = nil; NSArray *events = DeltaEvents(frames, &e);
    NSMutableArray *statuses = [NSMutableArray array];
    for (NSDictionary *x in events) if (x[@"runs"]) [statuses addObject:x[@"runs"]];
    UCheck(events && !e && statuses.count == 2);
    NSDictionary *first = [statuses.firstObject firstObject], *done = [statuses.lastObject firstObject];
    UCheck([statuses.firstObject count] == 1 && [first[@"status"] isEqual:@"running"] && [first[@"id"] isEqual:call]);
    UCheck([statuses.lastObject count] == 1 && [done[@"status"] isEqual:@"completed"] && [done[@"code"] isEqual:@"print(sum(range(11)))\n"] && [[done[@"output"] firstObject][@"text"] isEqual:@"55"]);
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"q"; NSDictionary *p = [st beginSend]; NSString *op = p[@"operationId"];
    UCheck([st receiveEvent:@{@"name": @"status", @"payload": @{@"operationId": op, @"phase": @"thinking", @"label": @"", @"sequence": @1, @"runs": statuses.lastObject}}] && [st.messages.lastObject[@"liveRuns"] count] == 1);
    UCheck([st receiveEvent:@{@"name": @"message", @"payload": @{@"operationId": op, @"sequence": @2, @"text": @"The sum", @"parts": @[]}}] && [st.messages.lastObject[@"liveRuns"] count] == 1);
}
// A visual answer streams its script as message metadata. A patch there that the
// decoder cannot apply (here a replace inside an empty list) leaves that member
// null and the text keeps streaming; a failed patch on the text itself stays fatal.
static void MetadataPatchAbsorbed(void) {
    NSDictionary *dil = @{@"code": @"DIL.row();", @"fallbackMarkdown": @"Fallback", @"recoveryDiagnostics": @[]};
    NSDictionary *answer = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"Hello"]}, @"status": @"in_progress", @"metadata": @{@"model_dil_v2": dil}};
    NSArray *frames = @[
        @{@"p": @"", @"o": @"add", @"v": @{@"message": answer, @"conversation_id": CID}, @"c": @1},
        @{@"p": @"", @"o": @"patch", @"v": @[
            @{@"p": @"/message/metadata/model_dil_v2/recoveryDiagnostics/0/code", @"o": @"replace", @"v": @"x"},
            @{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @" world"},
            @{@"p": @"/message/metadata/model_dil_v2/code", @"o": @"append", @"v": @"DIL.row();"}]},
        @{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @"!"}];
    NSMutableString *sse = [NSMutableString stringWithString:@"event: delta_encoding\ndata: \"v1\"\n\n"];
    for (id f in frames) [sse appendFormat:@"event: delta\ndata: %@\n\n", [[[NSString alloc] initWithData:J(f) encoding:NSUTF8StringEncoding] autorelease]];
    [sse appendFormat:@"data: {\"type\":\"message_stream_complete\",\"conversation_id\":\"%@\"}\n\ndata: [DONE]\n\n", CID];
    CGXAPIDeltaDecoder *d = [[[CGXAPIDeltaDecoder alloc] init] autorelease]; NSError *e = nil;
    NSArray *events = [d feed:[sse dataUsingEncoding:NSUTF8StringEncoding] final:YES error:&e];
    NSDictionary *first = nil, *last = nil;
    for (NSDictionary *x in events) if ([x[@"type"] isEqual:@"messageSnapshot"]) { if (!first) first = x[@"message"]; last = x[@"message"]; }
    BOOL firstVisual = NO, lastVisual = NO;
    for (NSDictionary *part in first[@"parts"]) if ([part[@"kind"] isEqual:@"visual"]) firstVisual = YES;
    for (NSDictionary *part in last[@"parts"]) if ([part[@"kind"] isEqual:@"visual"]) lastVisual = YES;
    NSDictionary *drop = d.diagnostics[@"firstMetadataDrop"]; if (getenv("CHAT_MODELS_DEBUG")) fprintf(stderr, "drop %s drops %s\n", [[drop description] UTF8String], [[d.diagnostics[@"metadataDrops"] description] UTF8String]);
    UCheck(events && !e && d.done && firstVisual && !lastVisual && [last[@"text"] isEqual:@"Hello world!"]);
    UCheck([d.diagnostics[@"metadataDrops"] unsignedIntegerValue] == 2 && [drop[@"reason"] isEqual:@"parent_index"] && [drop[@"patchIndex"] isEqual:@0] && [drop[@"reached"] isEqual:@"object:5>object:1>object:3>array:0>missing(of 0)"]);
    e = nil; events = DeltaEvents(@[frames[0], @{@"p": @"/message/content/parts/3", @"o": @"append", @"v": @"x"}], &e);
    UCheck(!events && e);
    // truncate shortens a list or a text; a frame may carry hundreds of patches.
    NSMutableArray *many = [NSMutableArray array]; for (NSUInteger i = 0; i < 700; i++) [many addObject:@{@"p": @"/message/metadata/list", @"o": @"append", @"v": @[@{@"code": @"x"}]}];
    [many addObject:@{@"p": @"/message/metadata/list", @"o": @"truncate", @"v": @2}];
    [many addObject:@{@"p": @"/message/content/parts/0", @"o": @"truncate", @"v": @4}];
    NSMutableDictionary *plain = [[answer mutableCopy] autorelease]; plain[@"metadata"] = @{@"list": @[]};
    NSDictionary *open = @{@"p": @"", @"o": @"add", @"v": @{@"message": plain, @"conversation_id": CID}, @"c": @1};
    e = nil; events = DeltaEvents(@[open, @{@"p": @"", @"o": @"patch", @"v": many}, @{@"p": @"/message/content/parts/0", @"o": @"append", @"v": @"!"}], &e);
    last = nil; for (NSDictionary *x in events) if ([x[@"type"] isEqual:@"messageSnapshot"]) last = x[@"message"];
    UCheck(events && !e && [last[@"text"] isEqual:@"Hell!"]);
    e = nil; events = DeltaEvents(@[open, @{@"p": @"/message/content/parts/0", @"o": @"truncate", @"v": @9}], &e);
    UCheck(!events && e); // longer than the text
    // The readback after a cut stream replaces every part-derived key: a visual cut mid-stream does not outlive it.
    CGXChatConversationState *st = [[[CGXChatConversationState alloc] initWithConversationId:nil] autorelease]; st.text = @"q"; NSString *op = [st beginSend][@"operationId"];
    NSDictionary *visual = @{@"kind": @"visual", @"data": @{@"code": @"DIL.row();"}};
    UCheck([st receiveEvent:@{@"name": @"message", @"payload": @{@"operationId": op, @"sequence": @1, @"conversationId": CID, @"messageId": AID, @"text": @"cut", @"parts": @[visual]}}] && st.messages.lastObject[@"visual"]);
    UCheck([st receiveEvent:@{@"name": @"message", @"payload": @{@"operationId": op, @"sequence": @2, @"conversationId": CID, @"messageId": AID, @"text": @"whole", @"parts": @[]}}] && !st.messages.lastObject[@"visual"] && [st.messages.lastObject[@"text"] isEqual:@"whole"]);
}
static void SuggestedFollowUps(void) {
    NSString *root = @"55555555-5555-4555-8555-555555555555", *mark = @"followup0";
    NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
    NSDictionary *meta = @{@"content_references": @[
        @{@"type": @"followup_a", @"matched_text": mark, @"prompt_text": @"What is [nearby]?", @"presentation_mode": @"inline", @"followup_kind": @"search_web_with_primary_citations"},
        @{@"type": @"followup_a", @"matched_text": @"", @"prompt_text": @"  Plan a\n  day  ", @"presentation_mode": @"bottom_list"},
        @{@"type": @"followup_memory_a", @"prompt_text": @"Plan a day"}, // the same prompt again
        @{@"type": @"followup_a", @"prompt_text": @7},                    // not text: dropped
        @{@"type": @"language_learning_followup", @"prompt_text": @"Say it in Tatar", @"presentation_mode": @"future_mode"}]};
    NSDictionary *assistant = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[[NSString stringWithFormat:@"Open daily. %@", mark]]}, @"status": @"finished_successfully", @"end_turn": @YES, @"metadata": meta};
    NSDictionary *c = CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"F", @"current_node": AID, @"mapping": @{root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]}, UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user}, AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": assistant}}}), CID, NULL);
    NSDictionary *m = nil; for (NSDictionary *x in c[@"messages"]) if ([x[@"role"] isEqual:@"assistant"]) m = x;
    NSDictionary *extras = CGXChatMessageExtras(m[@"parts"]); NSArray *f = extras[@"followups"];
    UCheck(f.count == 3 && !extras[@"sources"]);
    UCheck([f[0][@"placement"] isEqual:@"inline"] && [f[0][@"kind"] isEqual:@"search_web_with_primary_citations"] && [f[0][@"marker"] isEqual:mark]);
    UCheck([f[1][@"prompt"] isEqual:@"Plan a\n  day"] && [f[1][@"label"] isEqual:@"Plan a day"] && [f[1][@"placement"] isEqual:@"list"]);
    UCheck([f[2][@"prompt"] isEqual:@"Say it in Tatar"] && [f[2][@"placement"] isEqual:@"list"]); // an unknown placement goes in the list
    NSDictionary *r = CGXContentResolveAnswer(m[@"text"], extras[@"sources"], extras[@"markers"]);
    UCheck([r[@"text"] isEqual:@"Open daily. [What is \\[nearby\\]?](cgxfollowup:0)"] && [r[@"followups"] isEqual:@[@0]]);
    NSMutableArray *plain = [NSMutableArray array]; for (NSDictionary *x in extras[@"markers"]) { NSMutableDictionary *y = [[x mutableCopy] autorelease]; y[@"plain"] = @YES; [plain addObject:y]; }
    UCheck([CGXContentResolveAnswer(m[@"text"], nil, plain)[@"text"] isEqual:@"Open daily. What is \\[nearby\\]?"]);
    UCheck([CGXContentResolveCitations(m[@"text"], nil) isEqual:@"Open daily. "]); // copy and speech without markers: no prompt, no marker
}

static void RecoveryBoundaries(void) {
    NSString *mixed=@"ABCD1234-AAAA-4bbb-8000-abcdefABCDEF";
    UCheck(CGXCNSameUUID(mixed,mixed.lowercaseString));
    for(id invalid in @[NSNull.null,@"",@42,@"ABCD1234.AAAA-4bbb-8000-abcdefABCDEF",
                         @"ABCD1234-AAAA-4bbb-8000-abcdefABCDEG", [mixed stringByAppendingString:@"0"]])
        UCheck(!CGXNativeUUIDIsValid(invalid) && !CGXCNSameUUID(invalid,invalid));
    NSDictionary *user=@{@"id":UID,@"role":@"user",@"text":@"fixture"};
    NSString *hash=CGXCNHash(@"fixture");
    NSMutableDictionary *answer=[NSMutableDictionary dictionaryWithDictionary:@{@"id":AID,@"role":@"assistant",
        @"text":@"step",@"finished":@YES,@"endTurn":@NO}];
    NSDictionary *history=@{@"id":CID,@"messages":@[user,answer]};
    UCheck(!CGXCNReadback(history,CID,UID,AID,hash));
    UCheck(!CGXCNRecoveryMessage(history,CID,UID,AID,hash));
    UCheck(!CGXCNPlanReadback(history,CID,UID,hash));
    NSString *mid=nil,*text=nil;
    BOOL finished=YES;
    UCheck(CGXCNApplyAssistantSnapshot(answer,NO,&mid,&text,&finished) && !finished);
    for(id end in @[@YES,NSNull.null]){
        answer[@"endTurn"]=end;
        UCheck([CGXCNReadback(history,CID,UID,AID,hash) isEqual:AID]);
        UCheck(CGXCNRecoveryMessage(history,CID,UID,AID,hash)==answer);
        UCheck(CGXCNApplyAssistantSnapshot(answer,NO,&mid,&text,&finished) && finished);
    }
    [mid release]; [text release];
    UCheck(!CGXCNReadback(history,CID,UID,AID,CGXCNHash(@"different")));
}

static void AssistantSnapshots(void) {
    NSDictionary *plan = @{@"body": @{@"model": @"chosen"}};
    UCheck(CGXCNModelLoadRequired(nil, nil));
    UCheck(!CGXCNModelLoadRequired(plan, nil));
    UCheck(!CGXCNModelLoadRequired(plan, @"unknown_wire_shape"));
    UCheck(!CGXCNModelLoadRequired(plan, @"network_unavailable"));
    for (NSString *issue in @[@"not_authenticated", @"rate_limited", @"access_denied", @"service_challenge", @"stale_context"])
        UCheck(CGXCNModelLoadRequired(plan, issue));
    NSError *bad = CGXAPIError(@"invalid_response", @"none");
    UCheck([CGXChatErrorText(CGXAPIErrorWithStage(bad, @"M2")) hasSuffix:@"[M2/invalid_response]"]);
    UCheck([CGXChatErrorText(CGXAPIErrorWithStage(bad, @"raw")) isEqual:CGXChatErrorText(bad)]);
    UCheck([CGXChatErrorText(CGXAPIErrorWithStage(CGXAPIError(@"timeout",@"possible"),@"S1")) hasSuffix:@"[S1/timeout]"]);
    UCheck([CGXChatErrorText(CGXAPIError(@"rate_limited",@"none")) hasSuffix:@"[rate_limited]"]);
    UCheck([CGXChatErrorText(CGXAPIError(@"tls",@"none")) hasSuffix:@"[tls]"]);
    for (NSString *stage in @[@"M1",@"M2",@"P1",@"S1",@"H1",@"H2",@"H3"]) {
        NSString *message = CGXChatErrorText(CGXAPIErrorWithStage(bad,stage));
        UCheck([message hasSuffix:[NSString stringWithFormat:@"[%@/invalid_response]",stage]]);
        UCheck(![message hasPrefix:@"The response format is not supported yet."]);
    }
    NSError *unsafe = [NSError errorWithDomain:@"private" code:42 userInfo:@{@"stage":@"private",@"code":@"private",NSLocalizedDescriptionKey:@"private"}];
    UCheck([CGXChatErrorText(unsafe) isEqual:CGXChatErrorText(bad)]);
    // Temporary chats must get the assistant ID and text from the stream alone.
    NSString *mid = nil, *text = nil;
    BOOL finished = NO;
    UCheck(CGXCNApplyAssistantSnapshot(@{@"id": AID, @"text": @"Hel"}, NO, &mid, &text, &finished));
    UCheck([mid isEqual:AID] && [text isEqual:@"Hel"] && !finished);
    UCheck(CGXCNApplyAssistantSnapshot(@{@"id": AID, @"text": @"Hello", @"finished": @YES}, NO, &mid, &text, &finished));
    UCheck([mid isEqual:AID] && [text isEqual:@"Hello"] && finished);
    NSDictionary *picture = @{@"id": @"77777777-7777-4777-8777-777777777781", @"parts": @[@{@"kind": @"asset"}], @"finished": @YES};
    UCheck(!CGXCNApplyAssistantSnapshot(picture, NO, &mid, &text, &finished));
    UCheck([mid isEqual:AID] && [text isEqual:@"Hello"] && finished);
    UCheck(CGXCNApplyAssistantSnapshot(picture, YES, &mid, &text, &finished));
    UCheck([mid isEqual:picture[@"id"]] && !text.length && finished);
    [mid release]; [text release];
}

static void FollowUpShelfEligible(void) {
    NSString *root = @"77777777-7777-4777-8777-777777777781";
    NSDictionary *user = @{@"id": UID, @"author": @{@"role": @"user"}, @"content": @{@"content_type": @"text", @"parts": @[@"q"]}, @"status": @"finished_successfully"};
    NSDictionary *(^conv)(id, NSString *) = ^NSDictionary *(id flag, NSString *status) {
        NSDictionary *a = @{@"id": AID, @"author": @{@"role": @"assistant"}, @"content": @{@"content_type": @"text", @"parts": @[@"answer"]}, @"status": status, @"end_turn": @YES, @"recipient": @"all", @"metadata": flag ? @{@"conversation_followup_suggestions_eligible": flag} : @{}};
        return CGXAPIWireConversation(J(@{@"conversation_id": CID, @"title": @"S", @"current_node": AID, @"mapping": @{
            root: @{@"id": root, @"parent": [NSNull null], @"children": @[UID], @"message": [NSNull null]},
            UID: @{@"id": UID, @"parent": root, @"children": @[AID], @"message": user},
            AID: @{@"id": AID, @"parent": UID, @"children": @[], @"message": a}}}), CID, NULL); };
    UCheck([CGXChatMessageExtras([conv(@YES, @"finished_successfully")[@"messages"] lastObject][@"parts"])[@"followupShelf"] isEqual:@YES]);
    UCheck(!CGXChatMessageExtras([conv(@NO, @"finished_successfully")[@"messages"] lastObject][@"parts"])[@"followupShelf"]);
    UCheck(!CGXChatMessageExtras([conv(@"true", @"finished_successfully")[@"messages"] lastObject][@"parts"])[@"followupShelf"]);
    UCheck(!CGXChatMessageExtras([conv(nil, @"finished_successfully")[@"messages"] lastObject][@"parts"])[@"followupShelf"]);
}
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 3) return 2;
        NSDictionary *registry = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]] options:0 error:NULL];
        NSString *dir = [NSString stringWithUTF8String:argv[2]]; ui8Operations = [NSMutableSet new];
        @autoreleasepool {
            Provider *provider=[[[Provider alloc]init]autorelease];
            CGXWebSession *login=Session([[[Store alloc]init]autorelease],provider,[[[Jar alloc]init]autorelease]);
            NSUInteger generation=[login beginSignIn];
            for(id invalid in @[NSNull.null,@[],@"bad",@1])UCheck(![login acceptWebCredential:invalid generation:generation]);
            UCheck(!provider->validateCount && !login.authenticated);
        }
        PackedPatches();
        RecoveryBoundaries();
        StreamBurst();
        SendFailures();
        MemoryCitations();
        VisualFallback();
        TypedContentOrder();
        HistoryCodeRuns();
        HistoryVariants();
        SandboxLinks();
        ReasoningRecap();
        SuggestedFollowUps();
        MetadataPatchAbsorbed();
    LiveRuns();
    AssistantSnapshots();
    FollowUpShelfEligible();
        InterleavedDeltaContexts();
        LargeVisualAnswer(registry);
        LongVisualConversation(registry);
        Run(registry, [dir stringByAppendingPathComponent:@"nine-regression"]); // API9 contract fixtures stay green under the UI8 build
        StorageFallback(registry, [dir stringByAppendingPathComponent:@"file-failure"]);
        U8Stack s = Compose8(registry, [dir stringByAppendingPathComponent:@"stack"], NO);
        if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Features\n"); Features(registry, s, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Ordinary\n"); Ordinary(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Temporary\n"); Temporary(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> EditRegenerate\n"); EditRegenerate(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Status\n"); Status(); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> SourcesAndScale\n"); SourcesAndScale(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Models\n"); Models(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Translation\n"); Translation(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> WebSearch\n"); WebSearch(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> HistorySearch\n"); HistorySearch(s, registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Downloads\n"); Downloads(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Attachments\n"); Attachments(s, registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Dictation\n"); Dictation(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Login\n"); Login(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> RetryLock\n"); RetryLock(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> NoReplay\n"); NoReplay(Compose8(registry, [dir stringByAppendingPathComponent:@"no-replay"], NO), registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> StopSignals\n"); StopSignals(s, registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> DeploymentDraft\n"); DeploymentDraft(dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> CatalogWithoutDefault\n"); CatalogWithoutDefault(registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> ModelChoices\n"); ModelChoices(registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> EffortRequests\n"); EffortRequests(s, registry, dir); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Owner\n"); Owner(s); if (getenv("CGX_CHAT_MODEL_TRACE")) fprintf(stderr, "> Stop\n"); Stop(s);
        NSArray *ops = [ui8Operations.allObjects sortedArrayUsingSelector:@selector(compare:)];
        printf("CHAT_UI_MODELS_REPLAY_OK checks=%lu fixtures=%lu effortIntegration=%s\n", (unsigned long)ui8Checks, (unsigned long)nineChecks, effortIntegration);
        printf("CHAT_UI_MODEL_OPERATIONS %s\n", [[[[NSString alloc] initWithData:J(ops) encoding:NSUTF8StringEncoding] autorelease] UTF8String]);
        [ui8Operations release];
        return 0;
    }
}
