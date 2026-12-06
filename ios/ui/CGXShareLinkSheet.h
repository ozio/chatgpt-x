// CGXShareLinkSheet — "Share link" (prototype S.shareChat): what a
// shared link means, a preview card of the conversation, the "Show my name"
// switch, and the link button through its states: "Create link" → "Creating
// link…" → the link with "Copy link" / "Send…", or a failure note with
// "Retry". The caller creates the link; nothing is sent from here.
// Before "Create link" the caller may read the chat first: Preparing ("Checking the chat…",
// spinner, busy lamp, nothing tappable but "Done") → Idle, or PreparationFailed (error lamp,
// "Check again" only when preparationRetryAvailable; a retry asks the caller to READ again,
// never to create). Identifiers: chat.share.primary / .send / .open / .revoke / .status.
#import <UIKit/UIKit.h>

typedef enum { CGXShareLinkIdle = 0, CGXShareLinkCreating, CGXShareLinkCreated, CGXShareLinkFailed, CGXShareLinkPreparing, CGXShareLinkPreparationFailed } CGXShareLinkState;

@class CGXShareLinkSheet;
@protocol CGXShareLinkSheetDelegate <NSObject>
- (void)shareLinkSheet:(CGXShareLinkSheet *)sheet createLinkIncludingName:(BOOL)includeName;
@optional
- (void)shareLinkSheet:(CGXShareLinkSheet *)sheet copyLink:(NSString *)link; // default: pasteboard + HUD
- (void)shareLinkSheet:(CGXShareLinkSheet *)sheet shareLink:(NSString *)link;
- (void)shareLinkSheetDidFinish:(CGXShareLinkSheet *)sheet;                 // without it: dismiss
- (void)shareLinkSheet:(CGXShareLinkSheet *)sheet openLink:(NSString *)link;  // "Open snapshot" (openAvailable)
- (void)shareLinkSheet:(CGXShareLinkSheet *)sheet revokeLink:(NSString *)link; // "Delete link" (revokeAvailable); caller confirms
- (void)shareLinkSheetRetryPreparation:(CGXShareLinkSheet *)sheet;           // "Check again" (preparationRetryAvailable): a read only
@end

@interface CGXShareLinkSheet : UIViewController
@property (nonatomic, copy) NSString *chatTitle, *chatMeta, *excerpt; // preview card
@property (nonatomic, assign) BOOL includeName;        // switch value
@property (nonatomic, assign) BOOL showsNameSwitch;    // default YES
@property (nonatomic, assign) CGXShareLinkState state;
@property (nonatomic, copy) NSString *link;            // Created
@property (nonatomic, copy) NSString *failureText;     // Failed / PreparationFailed (nil: the kit's honest default)
@property (nonatomic, assign) BOOL preparationRetryAvailable; // PreparationFailed: "Check again"
@property (nonatomic, assign) BOOL openAvailable;      // Created: read-only snapshot of the link
@property (nonatomic, assign) BOOL revokeAvailable;    // Created: red "Delete link"
@property (nonatomic, assign) id<CGXShareLinkSheetDelegate> delegate;
// A jade navigation controller around the sheet; a form sheet on iPad.
+ (UINavigationController *)navigationControllerWithSheet:(CGXShareLinkSheet *)sheet;
@end
