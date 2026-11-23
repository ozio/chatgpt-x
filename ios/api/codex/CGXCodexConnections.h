#import "CGXCodexAPI.h"
#import "CGXCodexPrivateState.h"
typedef CGXCodexAPI*(^CGXCodexConnectionFactory)(NSDictionary*profile,NSDictionary*context,NSError**error);
// Factory is a trusted Keychain/transport owner. Profiles carry secret references
// only. Selection fences the previous API; no implicit login or connection probe.
@interface CGXCodexConnections:NSObject {
 CGXCodexPrivateState *_store;
 NSDictionary *_context;
 CGXCodexConnectionFactory _factory;
 CGXCodexAPI *_active;
 NSString *_selected;
 BOOL _deactivated;
}
- (id)initWithDirectory:(NSString*)directory accountContext:(NSDictionary*)context factory:(CGXCodexConnectionFactory)factory error:(NSError**)error;
// Stable owner/workspace profile storage may outlive a credential generation.
// Runtime accountContext still supplies the exact live generation to the factory.
- (id)initWithDirectory:(NSString*)directory accountContext:(NSDictionary*)context storageContext:(NSDictionary*)storageContext factory:(CGXCodexConnectionFactory)factory error:(NSError**)error;
- (NSArray*)list;
- (BOOL)upsert:(NSDictionary*)profile error:(NSError**)error;
- (BOOL)remove:(NSString*)identifier error:(NSError**)error;
- (BOOL)select:(NSString*)identifier error:(NSError**)error;
- (id<CGXAPITask>)performActive:(NSString*)operation parameters:(NSDictionary*)parameters event:(CGXAPIEvent)event completion:(CGXAPIReply)completion;
- (void)deactivate;
@end
