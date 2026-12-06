#import <UIKit/UIKit.h>
// Public icons only. No web adapter, session cookies or authenticated request.
extern NSString *const CGXChatFaviconDidLoadNotification;
UIImage *CGXChatFavicon(NSString *URLString, BOOL load);
NSArray *CGXChatSourceIcons(NSArray *sources, BOOL load);
// One icon per citation group (CGXContentResolveAnswer citations): its first site's, NSNull for none.
NSArray *CGXChatPillIcons(NSArray *groups, BOOL load);
