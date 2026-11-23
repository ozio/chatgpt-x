#import <Foundation/Foundation.h>

extern NSString *const CGXTraceSampleScript;

void CGXTraceBegin(NSURL *initialURL);
NSDictionary *CGXTraceEnd(void);
NSDictionary *CGXTraceHTTPStop(void);
void CGXTraceNavigation(NSURL *url, BOOL main, BOOL allowed);
void CGXTraceLoadError(NSURL *url, NSError *error, NSString *source);
void CGXTracePageErrors(NSArray *errors, NSString *document, NSString *host);
