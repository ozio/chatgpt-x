#import <Foundation/Foundation.h>

// Message parts (history.get) → files {fileId,name,mediaType,bytes} and images
// {fileId,width,height}; image pointers win over their duplicate attachment entry.
NSDictionary *CGXMessageAssets(NSArray *parts);
BOOL CGXIsMessageFileID(id value);

// Human byte size: "820 KB".
NSString *CGXFormatByteCount(unsigned long long bytes);
