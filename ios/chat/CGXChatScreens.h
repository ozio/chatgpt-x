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
@class CGXSourceItem;
// A message's source row (title, host, url, site, snippet, published) as a kit item.
CGXSourceItem *CGXChatSourceItem(NSDictionary *row);
// "Select Text": readable text with native selection; Copy goes through content.copy/content.select.
UIViewController *CGXChatCreateSelectController(CGXAPICore *core, NSDictionary *message, NSString *readableText);
// Saved look (text size, appearance): applied at launch, stored on change.
void CGXChatApplySavedLook(void);
void CGXChatSetAppearance(BOOL dark);
void CGXChatSetTextSize(int size);       // CGXTextSize 0…4
NSString *CGXTextSizeName(int size);     // "Normal"…
// "Text size". With a Core the step goes through content.scale and
// the returned scale sets the kit text size (accessibility.large_text).
UIViewController *CGXChatCreateTextSizeController(void);
UIViewController *CGXChatCreateTextSizeControllerWithCore(CGXAPICore *core);
// "Log in": e-mail/password or Google (auth.begin through the host) when the host and
// Core offer them; otherwise the host's ordinary -chatSignIn.
void CGXChatSignIn(id<CGXChatUIHost> host, CGXAPICore *core, UIView *view);
// "Sources": the answer's citations; `open` receives the chosen {title,url,host}.
void CGXChatPresentSources(UIViewController *host, NSArray *sources, void (^open)(NSDictionary *source));
// The same; when the sheet closes with Done, VoiceOver returns to focus (the pill's text) if it is still on screen.
void CGXChatPresentSourcesReturning(UIViewController *host, NSArray *sources, UIView *focus, void (^open)(NSDictionary *source));
#ifdef __cplusplus
}
#endif

// Grouped checklist (appearance, stage): `choose` runs on a tap, the check moves.
@interface CGXChatChoiceController : UITableViewController
- (id)initWithTitle:(NSString *)title options:(NSArray *)options selected:(NSUInteger)selected footer:(NSString *)footer choose:(void (^)(NSUInteger index))choose;
@end

// Full-screen composer editor: Cancel / Done; completion(nil) on cancel.
@interface CGXChatTextEditorController : UIViewController
- (id)initWithTitle:(NSString *)title text:(NSString *)text completion:(void (^)(NSString *text))completion;
@property (nonatomic, assign) NSRange selection; // UTF-16 range; applied when shown, kept after Done/Cancel by composer.editor.*
@end
