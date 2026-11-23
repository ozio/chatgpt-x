#import "../CGXAPICore.h"
// Pinned app-server schemas, independent of ChatGPT web/API credentials.
BOOL CGXCodexText(id value,NSUInteger maximum,BOOL empty);
BOOL CGXCodexID(id value);
BOOL CGXCodexPath(id value);
BOOL CGXCodexKeys(id value,NSArray *required,NSArray *optional);
NSError *CGXCodexError(NSString *code,BOOL possible);
@interface CGXCodexProtocol:NSObject {
 NSDictionary *_contracts;
}
- (id)initWithContracts:(NSDictionary*)contracts error:(NSError**)error;
- (BOOL)validate:(id)value group:(NSString*)group method:(NSString*)method direction:(NSString*)direction;
- (BOOL)supports:(NSString*)group method:(NSString*)method;
- (NSDictionary*)features;
- (NSDictionary*)collaborationFeatures;
- (NSDictionary*)workspaceFeatures;
@end
