#import <UIKit/UIKit.h>
#import "../../api/attachments/CGXAttachmentProvider.h"
// The app supplies the optional Inbox screen for the "document" source.
// files contains only names and byte counts. chosen(nil) cancels the picker.
@protocol CGXInboxScreen <NSObject>
+ (UIViewController *)inboxScreenWithFiles:(NSArray *)files chosen:(void (^)(NSString *name))chosen;
@end
@interface CGXAttachmentPicker:NSObject<CGXAttachmentAcquisition>
- (id)initWithPresenter:(UIViewController *)presenter inbox:(NSString *)inbox screenClass:(Class<CGXInboxScreen>)screenClass;
// Set once after the app's Core/root are composed. The host owns the presenter.
- (void)setPresenter:(UIViewController*)presenter;
@end
