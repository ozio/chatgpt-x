#import "../../api/CGXAPIWebAdapter.h"
#import "../../api/codex/CGXCodexCloud.h"
#import "../../api/codex/pair/CGXCodexPair.h"
// Native composition only. No bearer getter; UIKit receives the runtime facade.
@interface CGXAPIWebAdapter(CodexAccount)
- (NSDictionary*)codexAccountContext;
- (NSString*)codexAccountIssue; // gate name hiding Codex, "" when open
- (CGXCodexCloud*)newCodexCloudWithContracts:(NSDictionary*)contracts directory:(NSString*)directory error:(NSError**)error;
- (CGXCodexPair*)newCodexPairWithContracts:(NSDictionary*)contracts directory:(NSString*)directory error:(NSError**)error;
@end
