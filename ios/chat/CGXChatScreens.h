// Small screens and adapters shared by the ChatGPT X controllers. They put the
// UI kit's screens (ios/ui) in front of the app's existing Core contract.
#import <UIKit/UIKit.h>
#import "../api/CGXAPICore.h"
#import "CGXChatRootController.h"

#ifdef __cplusplus
extern "C" {
#endif
// ☰: open or close the reveal drawer that contains `controller`.
void CGXChatToggleDrawer(UIViewController *controller);
// «Выделить»: readable text with native selection; Copy goes through content.copy/content.select.
UIViewController *CGXChatCreateSelectController(CGXAPICore *core, NSDictionary *message, NSString *readableText);
// Saved look (text size, appearance): applied at launch, stored on change.
void CGXChatApplySavedLook(void);
void CGXChatSetAppearance(BOOL dark);
void CGXChatSetTextSize(int size);       // CGXTextSize 0…4
NSString *CGXTextSizeName(int size);     // "Обычный"…
// «Размер текста». With a Core the step goes through content.scale and
// the returned scale sets the kit text size (accessibility.large_text).
UIViewController *CGXChatCreateTextSizeController(void);
UIViewController *CGXChatCreateTextSizeControllerWithCore(CGXAPICore *core);
// «Войти»: e-mail/password or Google (auth.begin through the host) when the host and
// Core offer them; otherwise the host's ordinary -chatSignIn.
void CGXChatSignIn(id<CGXChatUIHost> host, CGXAPICore *core, UIView *view);
// «Источники»: the answer's citations; `open` receives the chosen {title,url,host}.
void CGXChatPresentSources(UIViewController *host, NSArray *sources, void (^open)(NSDictionary *source));
#ifdef __cplusplus
}
#endif

// Grouped checklist (appearance, stage): `choose` runs on a tap, the check moves.
@interface CGXChatChoiceController : UITableViewController
- (id)initWithTitle:(NSString *)title options:(NSArray *)options selected:(NSUInteger)selected footer:(NSString *)footer choose:(void (^)(NSUInteger index))choose;
@end

// Full-screen composer editor: Отмена / Готово; completion(nil) on cancel.
@interface CGXChatTextEditorController : UIViewController
- (id)initWithTitle:(NSString *)title text:(NSString *)text completion:(void (^)(NSString *text))completion;
@property (nonatomic, assign) NSRange selection; // UTF-16 range; applied when shown, kept after Done/Cancel by composer.editor.*
@end
