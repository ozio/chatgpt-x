#import <Foundation/Foundation.h>
extern NSString *const CGXAPIErrorDomain;
// Fixed safe code + dispatch(none|possible|confirmed), never underlying errors.
NSError *CGXAPIError(NSString *code, NSString *dispatch);
NSDictionary *CGXAPIErrorDTO(NSError *error, NSString *operationId);
id CGXAPIJSONSnapshot(id value, NSUInteger maximumBytes);
// Exact byte length of NSJSONSerialization's compact encoding of a dictionary or array,
// computed without encoding. NO if it cannot be encoded or is longer than maximumBytes.
BOOL CGXAPIJSONWrittenLength(id value, unsigned long long maximumBytes, unsigned long long *length);
BOOL CGXAPISchemaCheck(id value, NSDictionary *schema, NSDictionary *types);

BOOL CGXIsUUIDString(id value);
NSString *CGXJSONDigest(id value);
