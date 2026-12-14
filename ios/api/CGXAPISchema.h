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
// Where the last rejected value broke its schema ("messages/3/parts: items count"): field
// names and indexes only, never values. Diagnostics.
NSString *CGXAPISchemaLastFailure(void);

BOOL CGXIsUUIDString(id value);
NSString *CGXJSONDigest(id value);
// Only fixed diagnostic tags survive the API boundary.
NSError *CGXAPIErrorSnapshot(NSError *error);
NSError *CGXAPIErrorWithStage(NSError *error, NSString *stage);
// Optional display text, bounded without splitting a composed character.
NSString *CGXAPIDisplayText(id value, NSUInteger limit);
