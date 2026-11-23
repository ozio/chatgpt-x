// CGXTranslateViewController — «Перевод» (prototype S.translate): a jade toolbar with the language pair (pills + swap, or a
// fixed «Определить → English»), the source box with «Перевести», the result card
// (spinner while busy, then text, «Копировать» / «Поделиться»), and the note that
// translations are not kept in the chat history. The caller translates.
#import <UIKit/UIKit.h>

@class CGXTranslateViewController;
@protocol CGXTranslateViewControllerDelegate <NSObject>
- (void)translate:(CGXTranslateViewController *)controller translateText:(NSString *)text;
@optional
- (void)translateDidTapSourceLanguage:(CGXTranslateViewController *)controller; // caller shows a picker
- (void)translateDidTapTargetLanguage:(CGXTranslateViewController *)controller;
- (void)translateDidSwapLanguages:(CGXTranslateViewController *)controller;    // after the swap
- (void)translate:(CGXTranslateViewController *)controller copyResult:(NSString *)text; // default: pasteboard + HUD
- (void)translate:(CGXTranslateViewController *)controller shareResult:(NSString *)text;
@end

@interface CGXTranslateViewController : UIViewController <UITextViewDelegate>
@property (nonatomic, copy) NSString *sourceLanguage, *targetLanguage; // «Определить», «English»
@property (nonatomic, assign) BOOL languagesEditable;  // pills + swap; NO: fixed pair with →
@property (nonatomic, copy) NSString *sourceText;
@property (nonatomic, copy) NSString *detectedText;    // «Определён: русский» under the source
@property (nonatomic, copy) NSString *resultText;      // nil hides the result card (unless busy)
@property (nonatomic, assign) BOOL busy;               // spinner in the result card
@property (nonatomic, copy) NSString *errorText;       // red line in the result card
@property (nonatomic, assign) BOOL shareAvailable;     // «Копировать» / «Поделиться»
@property (nonatomic, assign) id<CGXTranslateViewControllerDelegate> delegate;
@end
