#import "CGXAttachmentViews.h"
#import "CGXFilePresentation.h"
#import "../../api/CGXAPISchema.h"
#import "../images/CGXImagePreview.h"
#import "../../chat/CGXChatUIState.h"
#import "../../localization/CGXLocalization.h"
#import "CGXComposerView.h"

UIImage *CGXAttachmentLocalThumbnail(NSString *identifier) {
 CGImageRef cg=CGXImagePreviewLocalThumbnail(identifier);if(!cg)return nil;
 UIImage*image=[UIImage imageWithCGImage:cg];CGImageRelease(cg);return image;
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

NSArray *CGXMessageBubbleAttachments(NSDictionary *row) {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *a in row[@"attachments"]) [out addObject:[CGXComposerAttachment attachmentWithTitle:([a[@"name"] length] ? a[@"name"] : ([a[@"image"] boolValue] ? CGXL(@"Image") : CGXL(@"File"))) glyph:([a[@"image"] boolValue] ? @"photo" : @"file") image:([a[@"image"]boolValue]?CGXAttachmentLocalThumbnail(a[@"assetId"]):nil)]];
    if (out.count) return out;
    for (NSDictionary *i in row[@"images"]) [out addObject:[CGXComposerAttachment attachmentWithTitle:CGXL(@"Image") glyph:@"photo" image:CGXAttachmentLocalThumbnail(i[@"fileId"])]];
    for (NSDictionary *f in row[@"files"]) [out addObject:[CGXComposerAttachment attachmentWithTitle:([f[@"name"] length] ? f[@"name"] : CGXL(@"File")) glyph:@"file" image:nil]];
    return out;
}

CGXFilePartView *CGXAttachmentFileView(NSDictionary *file, NSDictionary *download) {
    CGXFilePartView *v = [[[CGXFilePartView alloc] initWithFrame:CGRectZero] autorelease];
    NSString *state = download[@"state"];v.thumbnail=CGXAttachmentLocalThumbnail(download[@"assetId"]?:file[@"fileId"]);
    unsigned long long bytes = [download[@"bytes"] unsignedLongLongValue] ?: [file[@"bytes"] unsignedLongLongValue];
    v.fileName = [download[@"name"] length] ? download[@"name"] : ([file[@"name"] length] ? file[@"name"] : CGXL(@"File"));
    if ([state isEqual:@"downloading"]) { v.state = CGXFileDownloading; v.progress = [download[@"progress"] floatValue]; v.detail = CGXL(@"Downloading…"); }
    else if ([state isEqual:@"saved"]) { v.detail = [NSString stringWithFormat:CGXL(@"%@ · on this iPhone"), CGXFormatByteCount(bytes)]; v.state = CGXFileSaved; v.actionButton.hidden = YES; } // no file URL leaves the vault: nothing to "Open in…"
    else if ([state isEqual:@"unavailable"]) { v.state = CGXFileUnavailable; }
    // Unknown outcome or a service stop signal: no second request, the reason is shown.
    else if ([state isEqual:@"uncertain"]) { v.state = CGXFileReady; v.detail = CGXL(@"The download result is unknown. It is not repeated."); v.actionButton.hidden = YES; }
    else if ([state isEqual:@"blocked"]) { v.state = CGXFileReady; v.detail = CGXChatErrorText(CGXAPIError(download[@"issue"] ?: @"service_challenge", @"none")); v.actionButton.hidden = YES; }
    else { v.state = CGXFileReady; v.detail = [state isEqual:@"failed"] ? [NSString stringWithFormat:CGXL(@"Not downloaded: %@"), CGXChatErrorText(CGXAPIError(download[@"issue"] ?: @"unknown", @"none"))] : (bytes ? CGXFormatByteCount(bytes) : nil); }
    v.isAccessibilityElement = NO;
    v.actionButton.accessibilityLabel = [NSString stringWithFormat:CGXL(@"Download %@"), v.fileName];
    v.actionButton.accessibilityIdentifier = @"chat.file.download";
    return v;
}
