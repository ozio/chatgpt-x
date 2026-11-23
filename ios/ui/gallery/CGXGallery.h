// Component gallery entry point. Compiled only with CGX_UI_GALLERY=1 (CGXKit.mk);
// production builds contain none of this code.
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif
// Applies CGXTheme appearance and returns an autoreleased navigation controller
// rooted at the gallery list. Offline only: no network, no account, no session.
UIViewController *CGXGalleryCreateRootController(void);
// Development route: chatgptxkit://page/<Name>[?scenario=core|text|media|tools|full][&size=0…4][&open=1|2][&y=pt][&dark=0|1]
// pushes CGXGallery<Name>Page on the root returned above (open=1 also opens the
// page's sheet/drawer demo, open=2 with the drawer slid out, open=3…9 a page's variant (shell pages); y scrolls the page). Used for on-device screenshots without touch input.
// Old links stay valid: stage=10…6 maps to core…full (scenario= wins when both are
// given), and the page names Priority8, Priority7, CodexTwo, CodexThree open
// ComposerStates, Playback, CodexPlan, CodexGoal.
BOOL CGXGalleryOpenURL(UIViewController *root, NSURL *url);
#ifdef __cplusplus
}
#endif
