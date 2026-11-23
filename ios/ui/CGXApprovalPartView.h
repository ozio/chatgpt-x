// CGXApprovalPartView — the agent stopped and asks for permission (prototype
// css/codex.css .cx-approve, Codex capability «codex.approvals»). Header with a status
// lamp (blue info while pending, green allowed, red denied) and the title; optional
// target line (bold, with a 29 pt tile, e.g. a domain for network access); the reason
// and place in grey; the exact command in a dark monospaced box; then either
// «Deny» / «Allow» (large white / green, 44 pt) or the resolved line. While pending
// the card has a blue ring so it stands out in a long history.
// The view never resolves itself: the app reports the decision to the service and
// sets `state` when it is confirmed (`busy` hides the buttons behind a spinner).
#import "CGXPartView.h"
#import "CGXGlyph.h"

typedef enum { CGXApprovalPending = 0, CGXApprovalAllowed, CGXApprovalDenied } CGXApprovalState;

@class CGXApprovalPartView;
@protocol CGXApprovalPartViewDelegate <NSObject>
@optional
- (void)approvalPartDidAllow:(CGXApprovalPartView *)part;
- (void)approvalPartDidDeny:(CGXApprovalPartView *)part;
@end

@interface CGXApprovalPartView : CGXPartView
@property (nonatomic, copy) NSString *title;        // default «Codex is waiting for permission» / resolved «Codex asked for permission»
@property (nonatomic, copy) NSString *target;       // optional bold line (domain, tool)
@property (nonatomic, copy) NSString *targetGlyph;  // optional tile glyph for the target
@property (nonatomic, assign) CGXTileColor targetTile;
@property (nonatomic, copy) NSString *detail;       // reason · where
@property (nonatomic, copy) NSString *command;      // monospaced, may be nil
@property (nonatomic, copy) NSString *allowTitle;   // default «Allow» (a later tier: «Allow…» with choices)
@property (nonatomic, copy) NSString *resolvedText; // default «Allowed» / «Denied»
@property (nonatomic, assign) CGXApprovalState state;
@property (nonatomic, assign) BOOL allowAvailable, denyAvailable; // default YES; hides an unavailable decision, preserves slots
@property (nonatomic, assign) BOOL busy;            // decision sent, waiting for the service
@property (nonatomic, assign) id<CGXApprovalPartViewDelegate> approvalDelegate;
@end
