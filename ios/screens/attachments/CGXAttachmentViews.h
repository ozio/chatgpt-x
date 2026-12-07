#import <UIKit/UIKit.h>
#import "CGXFilePartView.h"

// Draft tray items (draft attachment items) → CGXComposerAttachment.
NSArray *CGXDraftTrayAttachments(NSArray *items);
UIImage *CGXAttachmentLocalThumbnail(NSString *identifier);
// Honest one-line status of a tray item for its action sheet.
NSString *CGXDraftAttachmentStatus(NSDictionary *item);
// Sent-bubble attachments (row "attachments"/"files"/"images") → CGXComposerAttachment.
NSArray *CGXMessageBubbleAttachments(NSDictionary *row);
// The same, with a source for sent images that have no local copy (sent from another
// device, or before a reinstall): it returns the image when it is ready, else nil.
NSArray *CGXMessageBubbleAttachmentsWithImages(NSDictionary *row, UIImage *(^image)(NSString *fileId));
// CGXFilePartView for an answer file and its download state.
CGXFilePartView *CGXAttachmentFileView(NSDictionary *file, NSDictionary *download);
// Trusted host only: the verified bytes of a downloaded answer file, by its vault asset ID.
void CGXAttachmentSetFileResolver(NSData *(^resolver)(NSString *assetId));
NSData *CGXAttachmentFileData(NSString *assetId);
