// CGXFilePartView — file produced in an answer (app.css .filecard): tile, name,
// size/status line, and one pill: Скачать (go) → progress → Открыть в…;
// expired files are dashed with Загрузить or plain "Недоступен".
#import "CGXPartView.h"
#import "CGXButton.h"

typedef enum { CGXFileReady = 0, CGXFileDownloading, CGXFileSaved, CGXFileExpired, CGXFileUnavailable } CGXFileState;

@interface CGXFilePartView : CGXPartView
@property (nonatomic, copy) NSString *fileName, *detail; // detail: "820 КБ", "Нет сети — загрузка прервана"…
@property (nonatomic, retain) UIImage *thumbnail; // local, already validated by the app
@property (nonatomic, assign) CGXFileState state;
@property (nonatomic, assign) CGFloat progress;           // CGXFileDownloading
@property (nonatomic, readonly) CGXButton *actionButton;
@end
