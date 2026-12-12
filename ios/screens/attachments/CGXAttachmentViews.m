#import "CGXAttachmentViews.h"
#import "CGXFilePresentation.h"
#import "../../api/CGXAPISchema.h"
#import "../images/CGXImagePreview.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"
#import "CGXComposerView.h"
#import "CGXUserMessageView.h"

// Cached per resolver (CGXImagePreviewCachedLocalThumbnail): the tray, the library and file cards
// decode a picture once, here, as before; later calls reuse it.
UIImage *CGXAttachmentLocalThumbnail(NSString *identifier) {
 CGImageRef cg=CGXImagePreviewCachedLocalThumbnail(identifier,NO,NULL);if(!cg)return nil;
 UIImage*image=[UIImage imageWithCGImage:cg];CGImageRelease(cg);return image;
}
// Sent bubbles are configured and measured on every scroll step: a picture that is not decoded yet
// is decoded on a worker and the attachment is marked pending (CGXUserMessageView shows the empty
// print, then the picture through CGXAttachmentThumbnailDidLoadNotification).
static UIImage *BubbleThumbnail(NSString *identifier, BOOL *pending) {
 static id observer;
 if(!observer)observer=[[[NSNotificationCenter defaultCenter]addObserverForName:CGXImagePreviewLocalThumbnailDidLoadNotification object:nil queue:nil usingBlock:^(NSNotification*n){
  CGImageRef cg=(CGImageRef)n.userInfo[@"image"];
  [[NSNotificationCenter defaultCenter]postNotificationName:CGXAttachmentThumbnailDidLoadNotification object:n.object userInfo:cg?@{@"image":[UIImage imageWithCGImage:cg]}:nil];
 }]retain];
 CGImageRef cg=CGXImagePreviewCachedLocalThumbnail(identifier,YES,pending);if(!cg)return nil;
 UIImage*image=[UIImage imageWithCGImage:cg];CGImageRelease(cg);return image;
}
static CGXComposerAttachment *BubbleImageAttachment(NSString *title, NSString *identifier, UIImage *(^remote)(NSString *fileId)) {
 BOOL pending=NO;UIImage*local=BubbleThumbnail(identifier,&pending);
 if(!local&&!pending&&remote&&[identifier isKindOfClass:NSString.class])local=remote(identifier); // no local copy: the sent image from the service, as before
 CGXComposerAttachment*a=[CGXComposerAttachment attachmentWithTitle:title glyph:@"photo" image:local];
 if(pending)CGXAttachmentSetPendingThumbnail(a,identifier);
 return a;
}
NSArray *CGXDraftTrayAttachments(NSArray *items) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *i in items) {
        BOOL image = [i[@"image"] boolValue];
        NSString *name = [i[@"name"] length] ? i[@"name"] : (image ? CGXL(@"Image") : CGXL(@"File"));
        CGXComposerAttachment *a = [CGXComposerAttachment attachmentWithTitle:name glyph:(image ? @"photo" : @"file") image:(image?CGXAttachmentLocalThumbnail(i[@"assetId"]):nil)];
        NSString *phase = i[@"phase"];
        a.progress = [@[@"acquiring", @"uploading", @"processing", @"attaching"] containsObject:phase] ? MAX(0.02, MIN(0.98, [i[@"progress"] doubleValue])) : 1;
        a.failed = [@[@"failed", @"uncertain", @"expired", @"unavailable"] containsObject:phase] || ([phase isEqual:@"ready"] && ![i[@"attached"] boolValue]);
        a.detail = CGXDraftAttachmentStatus(i);
        [out addObject:a];
    }
    return out;
}

NSString *CGXDraftAttachmentStatus(NSDictionary *i) {
    NSString *phase = i[@"phase"], *size = [i[@"bytes"] unsignedLongLongValue] ? CGXFormatByteCount([i[@"bytes"] unsignedLongLongValue]) : nil;
    if ([phase isEqual:@"acquiring"]) return CGXL(@"Choosing the file…");
    if ([phase isEqual:@"uploading"]) return [NSString stringWithFormat:CGXL(@"Uploading · %lu%%"), (unsigned long)MIN(99.0, [i[@"progress"] doubleValue] * 100)];
    if ([phase isEqual:@"processing"]) return CGXL(@"The service is processing the file…");
    if ([phase isEqual:@"attaching"]) return CGXL(@"Adding to the message…");
    if ([phase isEqual:@"failed"]) return [NSString stringWithFormat:CGXL(@"Not uploaded: %@"), CGXChatErrorText(CGXAPIError(i[@"issue"] ?: @"unknown", @"none"))];
    if ([phase isEqual:@"uncertain"]) return CGXL(@"The upload result is unknown. It is not repeated automatically: remove the file or replace it with a new copy.");
    if ([phase isEqual:@"expired"]) return CGXL(@"The uploaded file has expired. Replace it with a new copy.");
    if ([phase isEqual:@"unavailable"]) return CGXL(@"The file is no longer available on this iPhone or on the service.");
    if ([phase isEqual:@"ready"] && ![i[@"attached"] boolValue]) return CGXL(@"Uploaded but not added to the message.");
    return size ? [NSString stringWithFormat:CGXL(@"Ready to send · %@"), size] : CGXL(@"Ready to send");
}

NSArray *CGXMessageBubbleAttachments(NSDictionary *row) { return CGXMessageBubbleAttachmentsWithImages(row, nil); }
NSArray *CGXMessageBubbleAttachmentsWithImages(NSDictionary *row, UIImage *(^image)(NSString *fileId)) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *a in row[@"attachments"]) [out addObject:[a[@"image"] boolValue] ? BubbleImageAttachment([a[@"name"] length] ? a[@"name"] : CGXL(@"Image"), a[@"assetId"], nil) : [CGXComposerAttachment attachmentWithTitle:([a[@"name"] length] ? a[@"name"] : CGXL(@"File")) glyph:@"file" image:nil]];
    if (out.count) return out;
    for (NSDictionary *i in row[@"images"]) [out addObject:BubbleImageAttachment(CGXL(@"Image"), i[@"fileId"], image)];
    for (NSDictionary *f in row[@"files"]) [out addObject:[CGXComposerAttachment attachmentWithTitle:([f[@"name"] length] ? f[@"name"] : CGXL(@"File")) glyph:@"file" image:nil]];
    return out;
}

static NSData *(^gFileResolver)(NSString *);
void CGXAttachmentSetFileResolver(NSData *(^r)(NSString *)) { [gFileResolver release]; gFileResolver = [r copy]; }
NSData *CGXAttachmentFileData(NSString *assetId) { return gFileResolver && [assetId isKindOfClass:NSString.class] ? gFileResolver(assetId) : nil; }

CGXFilePartView *CGXAttachmentFileView(NSDictionary *file, NSDictionary *download) {
    CGXFilePartView *v = [[[CGXFilePartView alloc] initWithFrame:CGRectZero] autorelease];
    NSString *state = download[@"state"];v.thumbnail=CGXAttachmentLocalThumbnail(download[@"assetId"]?:file[@"fileId"]);
    unsigned long long bytes = [download[@"bytes"] unsignedLongLongValue] ?: [file[@"bytes"] unsignedLongLongValue];
    v.fileName = [download[@"name"] length] ? download[@"name"] : ([file[@"name"] length] ? file[@"name"] : CGXL(@"File"));
    if ([state isEqual:@"downloading"]) { v.state = CGXFileDownloading; v.progress = [download[@"progress"] floatValue]; v.detail = CGXL(@"Downloading…"); }
    else if ([state isEqual:@"saved"]) { v.detail = UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone ? CGXFormatByteCount(bytes) : [NSString stringWithFormat:CGXL(@"%@ · on this iPhone"), CGXFormatByteCount(bytes)]; v.state = CGXFileSaved; } // "Open in…": a copy of the verified bytes goes to the system preview, never a vault URL
    else if ([state isEqual:@"unavailable"]) { v.state = CGXFileUnavailable; }
    // Unknown outcome or a service stop signal: no second request, the reason is shown.
    else if ([state isEqual:@"uncertain"]) { v.state = CGXFileReady; v.detail = CGXL(@"The download result is unknown. It is not repeated."); v.actionButton.hidden = YES; }
    else if ([state isEqual:@"blocked"]) { v.state = CGXFileReady; v.detail = CGXChatErrorText(CGXAPIError(download[@"issue"] ?: @"service_challenge", @"none")); v.actionButton.hidden = YES; }
    else { v.state = CGXFileReady; v.detail = [state isEqual:@"failed"] ? [NSString stringWithFormat:CGXL(@"Not downloaded: %@"), CGXChatErrorText(CGXAPIError(download[@"issue"] ?: @"unknown", @"none"))] : (bytes ? CGXFormatByteCount(bytes) : nil); }
    v.isAccessibilityElement = NO;
    BOOL saved = [state isEqual:@"saved"];
    v.actionButton.accessibilityLabel = [NSString stringWithFormat:saved ? CGXL(@"Open %@") : CGXL(@"Download %@"), v.fileName];
    v.actionButton.accessibilityIdentifier = saved ? @"chat.file.open" : @"chat.file.download";
    return v;
}
