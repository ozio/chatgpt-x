// CGXListHeaderView — iOS 6 plain-table section header (the grey gradient strip of
// Mail, Contacts and Music), recoloured to the jade palette: 23 pt, top hairline,
// white bold title with a dark engraved shadow, optional right-hand count. Used by
// plain lists such as the Codex task list ("Waiting for you", "Running", "Today").
// Light/dark; VoiceOver header trait.
#import <UIKit/UIKit.h>

@interface CGXListHeaderView : UIView
+ (CGFloat)height; // 23
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail; // right-hand, e.g. a count; nil hides it
@end
