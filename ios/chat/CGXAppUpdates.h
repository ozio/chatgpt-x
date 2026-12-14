#import <UIKit/UIKit.h>

@protocol CGXAppUpdateHost <NSObject>
- (BOOL)canPresentAppUpdate:(BOOL)manual;
- (BOOL)canInstallAppUpdate;
- (void)appUpdateChanged;
@end

// Shared by activation and Account > About. Startup recovery has a separate
// manual-only instance before the chat controller exists. Main thread only.
@interface CGXAppUpdates : NSObject
@property(nonatomic,assign) id<CGXAppUpdateHost> host;
@property(nonatomic,readonly) BOOL checking;
@property(nonatomic,readonly) NSString *availableVersion;
- (void)checkAutomatically;
- (void)checkNow;
@end
