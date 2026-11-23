#import "../CGXAPICore.h"
BOOL CGXStudyAndLearningUUID(id value);
BOOL CGXStudyAndLearningID(id value);
BOOL CGXStudyAndLearningCommand(NSString*operation);
BOOL CGXStudyAndLearningMutation(NSString*operation);
NSDictionary*CGXStudyAndLearningRegistry(NSDictionary*base,NSDictionary*extension,NSError**error);
NSURLRequest*CGXStudyAndLearningRequest(NSString*operation,NSDictionary*parameters,NSError**error);
BOOL CGXStudyAndLearningAllowedRequest(NSURLRequest*request);
NSDictionary*CGXStudyAndLearningProject(NSString*operation,id raw,NSDictionary*parameters,NSError**error);
