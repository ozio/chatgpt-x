#import <UIKit/UIKit.h>

@class CGXAPICore;

NSArray *CGXSignInHandoffs(CGXAPICore *core);
void CGXOpenSignInHandoff(UIView *view, CGXAPICore *core, NSString *operation);
void CGXChooseSignInHandoff(UIView *view, CGXAPICore *core);
