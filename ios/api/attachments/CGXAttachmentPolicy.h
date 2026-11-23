#import <Foundation/Foundation.h>

BOOL CGXIsRemoteFileID(id value);
NSDictionary *CGXAttachmentProcessingResult(NSData *bytes, NSString *file, BOOL final, NSError **error);
// Acknowledge only an OS-delivered regular file already in this app's Inbox.
// Selection, import, upload and Send remain separate explicit UI actions.
BOOL CGXInboxContainsDeliveredFile(NSURL *url, NSString *documents);

BOOL CGXConversationMessageHasAttachment(NSDictionary *conversation, NSString *messageID, NSString *fileID);
NSDictionary *CGXAttachmentRegistry(NSDictionary *base);
