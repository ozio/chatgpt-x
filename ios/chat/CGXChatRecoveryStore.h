#import <Foundation/Foundation.h>
// Private, account-scoped current exchanges. No credentials or transport state.
// Every method runs on one serial queue, so a background write never lands after a later one.
@interface CGXChatRecoveryStore:NSObject{
 NSString*_directory;dispatch_queue_t _queue;volatile int32_t _laterFailed;
}
- (id)initWithDirectory:(NSString*)directory;
- (BOOL)save:(NSDictionary*)snapshot;      // written and fsync'd before it returns
- (void)saveLater:(NSDictionary*)snapshot; // the same write, off the calling thread (a growing answer)
- (BOOL)takeLaterFailure;                   // YES once if a saveLater: write failed since the last call
- (NSDictionary*)snapshotForOperation:(NSString*)operation scope:(NSString*)scope;
- (NSDictionary*)latestForScope:(NSString*)scope conversation:(NSString*)identifier;
- (BOOL)clearScope:(NSString*)scope;
@end
