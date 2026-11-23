#import <UIKit/UIKit.h>
// Public icons only. No web adapter, session cookies or authenticated request.
extern NSString *const CGXChatFaviconDidLoadNotification;
UIImage *CGXChatFavicon(NSString *URLString, BOOL load);
NSArray *CGXChatSourceIcons(NSArray *sources, BOOL load);
