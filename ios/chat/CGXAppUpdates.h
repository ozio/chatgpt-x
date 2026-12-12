#import <UIKit/UIKit.h>

@protocol CGXAppUpdateHost <NSObject>
- (BOOL)canPresentAppUpdate:(BOOL)manual;
- (BOOL)canInstallAppUpdate;
- (void)appUpdateChanged;
@end

// One check shared between activation and Account > About. Main thread only.
@interface CGXAppUpdates : NSObject
@property(nonatomic,assign) id<CGXAppUpdateHost> host;
@property(nonatomic,readonly) BOOL checking;
@property(nonatomic,readonly) NSString *availableVersion;
- (void)checkAutomatically;
- (void)checkNow;
@end
