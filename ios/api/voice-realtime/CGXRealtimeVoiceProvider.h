#import "../CGXAPICore.h"
@class CGXAPIWebAdapter;
NSDictionary *CGXRealtimeVoiceRegistry(NSDictionary *base);
@interface CGXRealtimeVoiceProvider:NSObject<CGXAPIProvider>
- (id)initWithNext:(id<CGXAPIProvider>)next adapter:(CGXAPIWebAdapter*)adapter roots:(NSString*)roots;
@property(nonatomic,assign)CGXAPICore *core;
- (void)pause;
- (void)deactivate;
- (NSDictionary*)diagnostics;
@end
