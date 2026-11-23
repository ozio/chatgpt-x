#import "../CGXAPICore.h"
BOOL CGXFamilySafetyUUID(id value);
BOOL CGXFamilySafetyID(id value);
BOOL CGXFamilySafetyCommand(NSString*operation);
BOOL CGXFamilySafetyMutation(NSString*operation);
NSDictionary*CGXFamilySafetyRegistry(NSDictionary*base,NSDictionary*extension,NSError**error);
NSURLRequest*CGXFamilySafetyRequest(NSString*operation,NSDictionary*parameters,NSError**error);
BOOL CGXFamilySafetyAllowedRequest(NSURLRequest*request);
NSDictionary*CGXFamilySafetyProject(NSString*operation,id raw,NSDictionary*parameters,NSError**error);
NSString*CGXFamilySafetyRole(id role);
NSString*CGXFamilySafetyValidateSchedule(id value,BOOL quiet);
NSDictionary*CGXFamilySafetyHours(NSDictionary*settings,BOOL quiet,id memberId);
BOOL CGXFamilySafetyLocked(NSDictionary*settings,NSArray*features);
BOOL CGXFamilySafetyIdentifier(NSString*value,NSString*kind);
NSDictionary*CGXFamilySafetyQuietStatus(NSDictionary*schedule,NSDate*instant,NSTimeZone*timeZone);
