#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

// assets.status of a vault asset in the current Core context before any cached use (export,
// playback). The asset is scoped to the current owner and context. Late replies are dropped.
@interface CGXAssetRevalidator : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, readonly) BOOL busy;
- (BOOL)revalidate:(NSString *)assetId completion:(void (^)(NSDictionary *status, NSError *error))completion;
- (void)invalidate;
@end
