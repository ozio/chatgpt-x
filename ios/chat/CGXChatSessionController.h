#import <UIKit/UIKit.h>
#import "CGXChatRootController.h"
@class CGXAppUpdates;
@interface CGXChatSessionController:UITableViewController
- (id)initWithHost:(id<CGXChatUIHost>)host summary:(NSDictionary*)summary;
@property(nonatomic,retain) CGXAppUpdates *updates;
- (void)applySessionSummary:(NSDictionary*)summary;
- (void)showSessionError:(NSError*)error;
// The signed-in account's {name?, email?} from the session (nil: not known / signed out).
- (void)applyAccountProfile:(NSDictionary*)profile;
@property(nonatomic,retain)CGXAPICore*core; // text size through content.scale; sign-in provider choice
@end
// Display helpers shared with the drawer footer: the name (else e-mail) and up to two initials.
NSString *CGXChatAccountDisplayName(NSDictionary *profile);
NSString *CGXChatAccountInitials(NSDictionary *profile);
// Side menu: destinations the user can show or hide in Account › Side menu.
// Entries: {key, title, glyph, tile, shown}. «New chat» and the chat list always stay.
extern NSString *const CGXChatDrawerVisibilityChanged;
NSArray *CGXChatDrawerOptionalEntries(void);
BOOL CGXChatDrawerShows(NSString *key);
void CGXChatDrawerSetShows(NSString *key, BOOL shown);
