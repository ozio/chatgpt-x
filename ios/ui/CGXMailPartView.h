// CGXMailPartView — editable e-mail draft in an answer (app.css .mailcard):
// Кому / Копия / Тема fields, body, footer with Скопировать and Отправить….
#import "CGXPartView.h"
#import "CGXButton.h"

@interface CGXMailPartView : CGXPartView <UITextFieldDelegate>
@property (nonatomic, copy) NSString *to, *cc, *subject, *body;
@property (nonatomic, assign) BOOL sendEnabled;
@property (nonatomic, readonly) CGXButton *clipboardButton, *sendButton; // Скопировать, Отправить…
@end
