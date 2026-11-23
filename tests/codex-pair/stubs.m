// Harness-only: any accidental production network call from an injected-I/O
// unit test is fatal. Never add this file to the app target.
#import "OR6APIHTTP.h"
NSString *const OR6APIHTTPErrorDomain=@"OR6APIHTTP";
NSDictionary*OR6APIHTTPPerform(NSURLRequest*r,NSString*c,NSSet*h,NSDictionary*o,BOOL(^stop)(void),OR6APIHTTPHeaders headers,OR6APIHTTPBytes bytes,NSError**e){(void)r;(void)c;(void)h;(void)o;(void)stop;(void)headers;(void)bytes;(void)e;abort();}
NSDictionary*OR6APIHTTPDuplex(NSURLRequest*r,NSString*c,NSSet*h,BOOL(^stop)(void),OR6APIHTTPDuplexPump pump,NSError**error){(void)r;(void)c;(void)h;(void)stop;(void)pump;(void)error;abort();}
NSDictionary*OR6APIHTTPDuplexLimits(NSURLRequest*r,NSString*c,NSSet*h,BOOL(^stop)(void),OR6APIHTTPDuplexPump pump,NSTimeInterval overall,NSUInteger bytes,NSError**error){(void)r;(void)c;(void)h;(void)stop;(void)pump;(void)overall;(void)bytes;(void)error;abort();}
