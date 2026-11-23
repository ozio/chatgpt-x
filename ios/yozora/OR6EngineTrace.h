#import <Foundation/Foundation.h>

extern NSString *const OR6TraceSampleScript;

void OR6TraceBegin(NSURL *initialURL);
NSDictionary *OR6TraceEnd(void);
NSDictionary *OR6TraceHTTPStop(void);
void OR6TraceNavigation(NSURL *url, BOOL main, BOOL allowed);
void OR6TraceLoadError(NSURL *url, NSError *error, NSString *source);
void OR6TracePageErrors(NSArray *errors, NSString *document, NSString *host);
