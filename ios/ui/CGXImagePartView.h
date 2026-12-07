// CGXImagePartView — generated image in an answer (app.css .imgcard): 230 pt art,
// "Creating image…" with progress while making, Save/Send pills when done
//. artButton opens the viewer.
// previewState: an image that stays on the account until the user asks for it.
// Offer "Tap to show" (art is the button) → Loading (barber pole) → Shown (the
// real picture; the art is no longer a button) or Failed (tap retries), Unknown (the
// download result is not known; nothing is repeated), Unavailable (no preview here),
// Deleted (gone from the account) or Blocked (refused by the service): neither retries,
// shows a picture kept from before, nor offers Save / Send.
// fitsImage (charts and other pictures that must not be cropped): the whole picture is shown and
// the art takes its shape, 96…420 pt tall; without it the art is a 228 pt aspect-fill crop.
// caption: up to three lines under the art (the chart's title); VoiceOver reads it as the image.
// The app owns the download; the view only reports artButton taps.
#import "CGXPartView.h"
#import "CGXButton.h"
#import "CGXProgressView.h"

typedef enum {
    CGXImagePreviewNone = 0,     // plain art/placeholder; artButton = viewer
    CGXImagePreviewOffer,        // placeholder + "Tap to show"
    CGXImagePreviewLoading,      // "Downloading image…", indeterminate bar, art not tappable
    CGXImagePreviewShown,        // the downloaded picture, optional viewer tap
    CGXImagePreviewFailed,       // "Could not show the image", tap retries
    CGXImagePreviewUnknown,      // "Download result unknown", not tappable
    CGXImagePreviewUnavailable,  // "Preview unavailable", not tappable
    CGXImagePreviewDeleted,      // "Image deleted", not tappable, no picture, no Save / Send
    CGXImagePreviewBlocked       // "Image blocked", the same
} CGXImagePreviewState;

@interface CGXImagePartView : CGXPartView
@property (nonatomic, retain) UIImage *image;          // nil: neutral placeholder art
@property (nonatomic, assign) BOOL making;
@property (nonatomic, assign) CGFloat progress;
// NO: the service gives no percentage. The print still develops with progress (an estimate
// the app makes), but the bar is a barber pole and VoiceOver reads no percentage.
@property (nonatomic, assign) BOOL progressUnknown;
@property (nonatomic, assign) BOOL viewerAvailable;    // Shown art opens the existing viewer when the app supplies a target
@property (nonatomic, assign) BOOL actionsEnabled;     // Save / Send
@property (nonatomic, assign) CGXImagePreviewState previewState; // ignored while making
@property (nonatomic, readonly) CGXButton *saveButton, *sendButton;
@property (nonatomic, readonly) UIButton *artButton;
@property (nonatomic, assign) BOOL fitsImage;
@property (nonatomic, copy) NSString *caption;
@end
