// CGXUserMessageView — the user's own message (app.css .msg.user): matte jade
// bubble with a swoosh tail (graphite in a temporary chat), honest delivery
// badge ("!" failed → safe retry, "?" unconfirmed → check history) and meta line.
// Long press shows the system Copy menu (UIMenuController), plus "Изменить" if enabled.
#import <UIKit/UIKit.h>
#import "CGXLampView.h"

typedef enum {
    CGXDeliverySent = 0,  // no badge, no meta
    CGXDeliveryQueued,    // busy lamp: waits for the connection, sends once
    CGXDeliverySending,   // busy lamp
    CGXDeliveryFailed,    // red "!" badge
    CGXDeliveryUncertain, // amber "?" badge + warn lamp
    CGXDeliveryStopped    // meta only
} CGXDeliveryState;

typedef enum { CGXBubbleGreen = 0, CGXBubbleGraphite } CGXBubbleTint;

// Attachment pictures decoded off the main thread: the app marks a CGXComposerAttachment whose
// picture is still decoding with a key (image nil); the bubble shows the empty print and swaps in
// the picture when the app posts CGXAttachmentThumbnailDidLoadNotification (object: the key,
// userInfo @"image": the UIImage) while it still shows that attachment.
extern NSString *const CGXAttachmentThumbnailDidLoadNotification;
void CGXAttachmentSetPendingThumbnail(id attachment, NSString *key);
NSString *CGXAttachmentPendingThumbnail(id attachment);

@class CGXUserMessageView;
@protocol CGXUserMessageViewDelegate <NSObject>
@optional
- (void)userMessageViewDidTapBadge:(CGXUserMessageView *)view;
- (void)userMessageViewDidRequestEdit:(CGXUserMessageView *)view;
- (void)userMessageViewDidTapPager:(CGXUserMessageView *)view;
- (void)userMessageViewDidRequestCopy:(CGXUserMessageView *)view; // else the text goes to the pasteboard
@end

@interface CGXUserMessageView : UIView
// Shared red ! / amber ? artwork, also used by concrete file icons.
+ (UIImage *)badgeImage:(BOOL)uncertain;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) CGXBubbleTint tint;
@property (nonatomic, assign) CGXDeliveryState delivery;
@property (nonatomic, copy) NSString *metaText;    // shown under the bubble when not sent
@property (nonatomic, copy) NSArray *attachments;  // CGXComposerAttachment: 74 pt thumbnails above the bubble
@property (nonatomic, assign) NSUInteger pagerIndex, pagerCount; // edited versions "‹ 1 / 2 ›"
@property (nonatomic, assign) BOOL copyMenuEnabled; // long-press callout, default YES
@property (nonatomic, assign) BOOL editMenuEnabled; // adds "Изменить" to the callout
@property (nonatomic, assign) id<CGXUserMessageViewDelegate> delegate;
@property (nonatomic, readonly) UIButton *badgeButton;
@property (nonatomic, readonly) UIView *bubbleView;
- (CGFloat)heightForWidth:(CGFloat)width; // full row incl. the 12 pt gap below
@end
