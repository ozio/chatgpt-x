#import "CGXCodexStore.h"
#import "CGXCodexTranscript.h"
// All methods and transport callbacks are main-thread. Transport must only ever
// invoke receiver after verified channel setup; send NO may still be ambiguous.
@protocol CGXCodexTransport<NSObject>
- (void)open:(void(^)(NSDictionary*))receiver closed:(void(^)(NSError*))closed ready:(void(^)(NSError*))ready;
- (BOOL)send:(NSDictionary*)message error:(NSError**)error;
- (void)close;
@end
@interface CGXCodexSession:NSObject {
 id<CGXCodexTransport> _transport;
 CGXCodexProtocol *_protocol;
 CGXCodexStore *_store;
 CGXCodexTranscript *_transcript;
 NSDictionary *_context;
 NSMutableDictionary *_pending,*_server;
 NSMutableSet *_seen;
 CGXAPIEvent _event;
 NSString *_state;
 NSUInteger _epoch,_counter;
 BOOL _closing,_deactivated;
 NSMutableDictionary *_models,*_settings;
 NSMutableSet *_modes;
 NSMutableDictionary *_mcpServers;
 NSString *_codexHome;
}
- (id)initWithTransport:(id<CGXCodexTransport>)transport contracts:(NSDictionary*)contracts context:(NSDictionary*)context directory:(NSString*)directory error:(NSError**)error;
- (void)connect:(CGXAPIReply)completion;
- (void)setEventHandler:(CGXAPIEvent)event;
- (id<CGXAPITask>)request:(NSString*)method parameters:(NSDictionary*)parameters operationID:(NSString*)operationID completion:(CGXAPIReply)completion;
- (BOOL)answer:(NSString*)token response:(NSDictionary*)response operationID:(NSString*)identifier error:(NSError**)error;
- (BOOL)matchesContext:(NSDictionary*)context;
- (NSDictionary*)status;
- (NSDictionary*)model:(NSString*)model;
- (BOOL)hasMode:(NSString*)mode;
- (BOOL)hasMCPServer:(NSString*)server thread:(NSString*)thread;
- (NSDictionary*)settings:(NSString*)thread;
- (NSDictionary*)journal;
- (NSDictionary*)transcript:(NSString*)thread;
// The computer's $CODEX_HOME from initialize (automations live in its automations/ folder).
- (NSString*)codexHome;
- (void)disconnect;
- (void)deactivate;
// Protected admission hooks. The hosted subclass uses its trusted session owner,
// never a synthetic account/read response or a caller-supplied account receipt.
+ (Class)protocolClass;
- (BOOL)contextIsCurrent;
- (void)verifyAdmission:(CGXAPIReply)completion;
@end
