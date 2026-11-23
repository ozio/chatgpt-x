// CGXImagePartView — generated image in an answer (app.css .imgcard): 230 pt art,
// "Создаю изображение…" with progress while making, Save/Send pills when done
//. artButton opens the viewer.
// previewState: an image that stays on the account until the user asks for it.
// Offer "Нажмите, чтобы показать" (art is the button) → Loading (barber pole) → Shown (the
// real picture; the art is no longer a button) or Failed (tap retries), Unknown (the
// download result is not known; nothing is repeated), Unavailable (no preview here).
// The app owns the download; the view only reports artButton taps.
#import "CGXPartView.h"
#import "CGXButton.h"
#import "CGXProgressView.h"

typedef enum {
    CGXImagePreviewNone = 0,     // plain art/placeholder; artButton = viewer
    CGXImagePreviewOffer,        // placeholder + "Нажмите, чтобы показать"
    CGXImagePreviewLoading,      // "Загружаю изображение…", indeterminate bar, art not tappable
    CGXImagePreviewShown,        // the downloaded picture, optional viewer tap
    CGXImagePreviewFailed,       // "Не удалось показать изображение", tap retries
    CGXImagePreviewUnknown,      // "Результат загрузки неизвестен", not tappable
    CGXImagePreviewUnavailable   // "Предпросмотр недоступен", not tappable
} CGXImagePreviewState;

@interface CGXImagePartView : CGXPartView
@property (nonatomic, retain) UIImage *image;          // nil: neutral placeholder art
@property (nonatomic, assign) BOOL making;
@property (nonatomic, assign) CGFloat progress;
@property (nonatomic, assign) BOOL viewerAvailable;    // Shown art opens the existing viewer when the app supplies a target
@property (nonatomic, assign) BOOL actionsEnabled;     // Сохранить / Отправить
@property (nonatomic, assign) CGXImagePreviewState previewState; // ignored while making
@property (nonatomic, readonly) CGXButton *saveButton, *sendButton;
@property (nonatomic, readonly) UIButton *artButton;
@end
