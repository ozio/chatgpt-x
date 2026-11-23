#import "../CGXCodexAPI.h"
#import "CGXCodexPairCrypto.h"

// Trusted native account source, never UI parameters. Required keys:
// context (the four Codex context keys), accountUserId, accessToken, expiresAt.
typedef NSDictionary *(^CGXCodexPairCredentials)(void);
@protocol CGXCodexPairVault <NSObject>
- (NSDictionary *)load:(NSError **)error;
- (BOOL)save:(NSDictionary *)value error:(NSError **)error;
@end
// Only injected by native composition or offline fixtures. Production fixes
// origins and endpoint names; caller-controlled origins/headers are impossible.
@protocol CGXCodexPairIO <NSObject>
- (id<CGXAPITask>)request:(NSString *)endpoint parameters:(NSDictionary *)parameters
    headers:(NSDictionary *)headers completion:(CGXAPIReply)completion;
- (void)invalidate;
@end
@interface CGXCodexPairHTTP : NSObject<CGXCodexPairIO> {
    NSString *_roots; NSMutableSet *_calls; NSUInteger _epoch; BOOL _stopped;
}
- (id)initWithRoots:(NSString *)roots;
@end
@interface CGXCodexPairKeychain : NSObject<CGXCodexPairVault> { NSString *_service; }
- (id)initWithService:(NSString *)service;
@end

@interface CGXCodexPair : NSObject {
    CGXCodexPairCredentials _source; NSDictionary *_snapshot;
    id<CGXCodexPairIO> _IO; id<CGXCodexPairVault> _vault;
    NSMutableDictionary *_record; NSMutableSet *_calls;
    NSString *_roots; NSDictionary *_contracts; NSString *_directory;
    id _authorization; NSString *_stepUp; NSTimeInterval _stepUpAt;
    BOOL _stopped; NSUInteger _epoch;
}
- (id)initWithCredentials:(CGXCodexPairCredentials)source IO:(id<CGXCodexPairIO>)IO
    vault:(id<CGXCodexPairVault>)vault roots:(NSString *)roots contracts:(NSDictionary *)contracts
    directory:(NSString *)directory error:(NSError **)error;
- (id<CGXAPITask>)perform:(NSString *)operation parameters:(NSDictionary *)parameters completion:(CGXAPIReply)completion;
- (BOOL)current;
- (NSDictionary *)status;
- (CGXCodexAPI *)newAPIForEnvironment:(NSString *)environment error:(NSError **)error;
- (void)invalidate;
@end
