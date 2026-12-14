// Narrow stand-in for the iOS 6 update dialogs in the offline macOS replay.
#import <Foundation/Foundation.h>
typedef enum { UIApplicationStateActive, UIApplicationStateBackground } UIApplicationState;
@interface UIApplication : NSObject
+ (UIApplication *)sharedApplication;
@property(nonatomic) UIApplicationState applicationState;
- (BOOL)openURL:(NSURL *)url;
@end
@class UIAlertView;
@protocol UIAlertViewDelegate <NSObject>
- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index;
@end
@interface UIAlertView : NSObject
@property(nonatomic, assign) id<UIAlertViewDelegate> delegate;
@property(nonatomic, readonly) NSInteger firstOtherButtonIndex;
@property(nonatomic, copy) NSString *message;
- (id)initWithTitle:(NSString *)title message:(NSString *)message delegate:(id<UIAlertViewDelegate>)delegate
    cancelButtonTitle:(NSString *)cancel otherButtonTitles:(NSString *)first, ...;
- (void)show;
@end
