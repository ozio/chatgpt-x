#import <Foundation/Foundation.h>
// A load lease belongs to one real public document and one WebView request.
// It never includes account credentials. End cancels late callbacks and leaves
// subsequent leases independent, including after background/context changes.
@interface CGXStockDocumentLoad:NSObject
- (NSMutableURLRequest*)request;
- (NSDictionary*)diagnostics;
- (void)cancel;
@end
@interface CGXStockDocumentProtocol:NSURLProtocol
+ (CGXStockDocumentLoad*)beginWithRoots:(NSString*)roots userAgent:(NSString*)agent;
@end
