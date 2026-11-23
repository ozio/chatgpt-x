#import "../CGXAPICore.h"
NSDictionary *CGXAccountSessionsRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXAccountSessionsCommand(NSString *operation);
BOOL CGXAccountSessionsMutation(NSString *operation);
NSDictionary *CGXAccountSessionsHandoff(NSString *operation);
// Private server records contain revocation identifiers; never return them through Core.
NSArray *CGXAccountSessionsRecords(id raw,NSError **error);
NSDictionary *CGXAccountSessionsPublicDevice(NSDictionary *record,NSString *targetId);
NSString *CGXAccountSessionsFingerprint(NSString *scope,NSString *kind,NSString *identifier);
NSURLRequest *CGXAccountSessionsRequest(NSString *operation,NSDictionary *privateParameters,NSString *accountId);
BOOL CGXAccountSessionsAllowedRequest(NSURLRequest *request);
BOOL CGXAccountSessionsAcknowledged(NSDictionary *response);
