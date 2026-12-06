// CGXMailPartView — editable e-mail draft in an answer (app.css .mailcard):
// To / Cc / Subject fields, body, footer with Copy and Send….
#import "CGXPartView.h"
#import "CGXButton.h"

@interface CGXMailPartView : CGXPartView <UITextFieldDelegate>
@property (nonatomic, copy) NSString *to, *cc, *subject, *body;
@property (nonatomic, assign) BOOL sendEnabled;
@property (nonatomic, readonly) CGXButton *clipboardButton, *sendButton; // Copy, Send…
@end
