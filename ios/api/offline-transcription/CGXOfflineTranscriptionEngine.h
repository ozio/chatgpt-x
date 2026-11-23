#import <Foundation/Foundation.h>
// Internal worker-only engine, never a public source of file/URL authority.
NSDictionary *CGXOfflineTranscriptionDecode(NSData *encoded,NSString *models,BOOL(^cancelled)(void),NSError **error);
