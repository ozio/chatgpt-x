#import <UIKit/UIKit.h>
#import "CGXFilePartView.h"

// Draft tray items (draft attachment items) → CGXComposerAttachment.
NSArray *CGXDraftTrayAttachments(NSArray *items);
UIImage *CGXAttachmentLocalThumbnail(NSString *identifier);
// Honest one-line status of a tray item for its action sheet.
NSString *CGXDraftAttachmentStatus(NSDictionary *item);
// Sent-bubble attachments (row "attachments"/"files"/"images") → CGXComposerAttachment.
NSArray *CGXMessageBubbleAttachments(NSDictionary *row);
// CGXFilePartView for an answer file and its download state.
CGXFilePartView *CGXAttachmentFileView(NSDictionary *file, NSDictionary *download);
