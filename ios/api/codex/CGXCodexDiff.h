#import "CGXCodexProtocol.h"
// Pure bounded unified-diff model with old/new line anchors. Unsupported combined
// diffs and malformed/truncated hunks fail; binary changes remain explicit.
NSDictionary *CGXCodexParseDiff(NSString*patch,NSError**error);
NSArray *CGXCodexDiffCommand(NSString*mode,NSString*base);
