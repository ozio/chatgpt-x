#import "../CGXAPICore.h"

extern NSString *const CGXRemoteLibraryModuleID;
NSDictionary *CGXRemoteLibraryRegistry(NSDictionary *base,NSDictionary *extension,NSError **error);
BOOL CGXIsRemoteLibraryOperation(NSString *operation);
BOOL CGXIsRemoteLibraryItemID(id value);
BOOL CGXIsRemoteLibraryHandle(id value);
NSDictionary *CGXReadRemoteLibraryItem(id value,BOOL node,NSString *expectedID,NSError **error);
NSDictionary *CGXReadRemoteLibraryPage(id value,NSUInteger limit,NSError **error);
NSDictionary *CGXReadRemoteLibraryAsset(NSDictionary *item,NSString *handle,NSError **error);
NSURLRequest *CGXRemoteLibraryRequest(NSString *operation,NSDictionary *parameters,NSString *cursor,NSError **error);
BOOL CGXAllowsRemoteLibraryRequest(NSURLRequest *request);
