#import "../CGXAPICore.h"
NSDictionary *CGXSharedLibraryRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXSharedLibraryCommand(NSString *operation);
BOOL CGXSharedLibraryMutation(NSString *operation);
BOOL CGXSharedLibraryIdentifier(id value);
BOOL CGXSharedLibraryUUID(id value);
BOOL CGXSharedLibrarySource(id descriptor);
BOOL CGXSharedLibraryFile(id descriptor);
NSURLRequest *CGXSharedLibraryRequest(NSString *operation,NSDictionary *parameters,NSDictionary *body,NSDictionary *identity,NSError **error);
BOOL CGXSharedLibraryAllowedRequest(NSURLRequest *request);
NSDictionary *CGXSharedLibraryDecode(NSString *operation,id raw,NSDictionary *parameters,NSDictionary *identity,NSError **error);
NSDictionary *CGXSharedLibraryProcessing(NSData *bytes,NSString *file,BOOL final,NSError **error);
NSString *CGXSharedLibraryDigest(id value);
