#import <Foundation/Foundation.h>

NSDictionary *CGXDictationWAVInfo(NSData *data,NSError **error);
NSURLRequest *CGXDictationTranscriptionRequest(NSData *data,NSString *boundary,NSError **error);
