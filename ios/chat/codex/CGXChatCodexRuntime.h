#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
@class CGXAPIWebAdapter,CGXCodexConnections,CGXCodexCloud,CGXCodexPair,CGXCodexAPI;
extern NSString*const CGXChatCodexChanged;
@protocol CGXChatCodexBackend<NSObject>
- (id<CGXAPITask>)perform:(NSString*)operation parameters:(NSDictionary*)parameters event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (NSUInteger)epoch;
- (BOOL)available;
- (NSString*)scopeID;
@end
// Trusted composition and Keychain owner, never passed raw session credentials
// by a screen. UI operations accept public host fields and opaque tokens only.
@interface CGXChatCodexRuntime:NSObject<CGXChatCodexBackend>{
 CGXAPIWebAdapter *_adapter;NSDictionary *_contracts,*_context,*_lastOAuthError,*_oauthErrorContext;
 NSString *_directory,*_credentialService,*_selection,*_probeToken;NSDictionary *_probe,*_environment;
 CGXCodexConnections *_connections;CGXCodexCloud *_cloud;
 CGXCodexPair *_pair;CGXCodexAPI *_relay;
 NSMutableSet *_calls;NSUInteger _epoch;BOOL _suspended;
}
- (id)initWithAdapter:(CGXAPIWebAdapter*)adapter contracts:(NSDictionary*)contracts directory:(NSString*)directory;
- (void)updateIdentity;
- (void)suspend;
- (NSDictionary*)diagnostics;
@end
