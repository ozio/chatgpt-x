#import <Foundation/Foundation.h>
extern NSString *const CGXAPIErrorDomain;
// Fixed safe code + dispatch(none|possible|confirmed), never underlying errors.
NSError *CGXAPIError(NSString *code, NSString *dispatch);
NSDictionary *CGXAPIErrorDTO(NSError *error, NSString *operationId);
id CGXAPIJSONSnapshot(id value, NSUInteger maximumBytes);
BOOL CGXAPISchemaCheck(id value, NSDictionary *schema, NSDictionary *types);

BOOL CGXIsUUIDString(id value);
NSString *CGXJSONDigest(id value);
