// Open In attachments listed in the app Inbox on iOS 6.
#import "CGXAttachmentPicker.h"

@interface CGXInboxController : UITableViewController <CGXInboxScreen> {
    NSArray *_files;
    void (^_chosen)(NSString *);
}
@end
