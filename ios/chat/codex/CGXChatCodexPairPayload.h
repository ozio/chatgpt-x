#import <Foundation/Foundation.h>
struct quirc;
NSString *CGXChatCodexPairQRPayload(NSString *payload);
NSString *CGXChatCodexPairDecodeQR(struct quirc *decoder);

// Counters and payload shape only: never raw frames, URLs, codes or QR data.
NSDictionary *CGXChatCodexPairQRDiagnostics(void);
void CGXChatCodexPairQRReset(void);
NSString *CGXChatCodexPairDecodeGray(struct quirc *decoder, const unsigned char *gray, NSUInteger length);
