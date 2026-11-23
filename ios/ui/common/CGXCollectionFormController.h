#import <UIKit/UIKit.h>
#import "../common/CGXChatNavigator.h"
@class CGXAPICore;

#import "CGXFormViewController.h"
#import "CGXScopedOperation.h"
@interface CGXCollectionFormController : CGXFormViewController <CGXFormDelegate, CGXChatModelDelegate, UIActionSheetDelegate> {
@protected CGXAPICore *_core; id<CGXChatNavigator> _nav; CGXScopedOperation *_read; BOOL _loaded; NSDictionary *_sheetItem;
}
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title;
- (void)load;
- (void)render;
- (CGXFormRow *)note:(NSString *)text;
- (CGXFormRow *)button:(NSString *)title info:(id)info identifier:(NSString *)identifier;
@end
