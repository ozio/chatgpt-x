// Harness-only: any accidental production network call from an injected-I/O
// unit test is fatal. Never add this file to the app target.
#import "CGXAPIHTTP.h"
NSString *const CGXAPIHTTPErrorDomain=@"CGXAPIHTTP";
NSDictionary*CGXAPIHTTPPerform(NSURLRequest*r,NSString*c,NSSet*h,NSDictionary*o,BOOL(^stop)(void),CGXAPIHTTPHeaders headers,CGXAPIHTTPBytes bytes,NSError**e){(void)r;(void)c;(void)h;(void)o;(void)stop;(void)headers;(void)bytes;(void)e;abort();}
NSDictionary*CGXAPIHTTPDuplex(NSURLRequest*r,NSString*c,NSSet*h,BOOL(^stop)(void),CGXAPIHTTPDuplexPump pump,NSError**error){(void)r;(void)c;(void)h;(void)stop;(void)pump;(void)error;abort();}
NSDictionary*CGXAPIHTTPDuplexLimits(NSURLRequest*r,NSString*c,NSSet*h,BOOL(^stop)(void),CGXAPIHTTPDuplexPump pump,NSTimeInterval overall,NSUInteger bytes,NSError**error){(void)r;(void)c;(void)h;(void)stop;(void)pump;(void)overall;(void)bytes;(void)error;abort();}
