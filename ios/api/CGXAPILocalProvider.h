#import "CGXAPICore.h"
// Local deterministic projections. No network/pasteboard/camera/microphone/UI.
// The UI performs explicit system interaction from the returned safe DTO.
@interface CGXAPILocalProvider:NSObject<CGXAPIProvider>{
 id<CGXAPIProvider> _next;
 NSMutableDictionary *_drafts;
 NSDictionary *_models;NSString *_selected,*_scope;
}
- (id)initWithNext:(id<CGXAPIProvider>)next;
- (void)installModels:(NSArray *)models;
@end
