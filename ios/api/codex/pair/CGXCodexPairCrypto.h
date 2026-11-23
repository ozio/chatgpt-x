#import "../CGXCodexProtocol.h"

// Source-shaped canonical JSON and ECDSA. No credentials, I/O or logging.
NSData *CGXCodexPairCanonical(id value);
NSString *CGXCodexPairBase64(NSData *data);
NSData *CGXCodexPairDecode64(NSString *value);
NSDictionary *CGXCodexPairClaims(NSString *JWT); // advisory; never grants identity
NSData *CGXCodexPairSPKI(NSData *scalar);
NSData *CGXCodexPairDER(NSData *signature);
NSDictionary *CGXCodexPairSign(NSData *scalar, NSString *keyID, NSDictionary *payload);
NSString *CGXCodexPairIdentityHash(NSDictionary *identity);
BOOL CGXCodexPairStepUp(NSString *token, NSString *accountUserID, NSTimeInterval now);
NSDictionary *CGXCodexPairEnrollmentPayload(NSDictionary *challenge, NSDictionary *identity,
    NSString *user, NSString *client, BOOL refresh, NSTimeInterval now);
NSDictionary *CGXCodexPairConnectionPayload(NSDictionary *challenge, NSString *user,
    NSString *client, NSString *token, NSNumber *expiry, NSTimeInterval now);
// Opaque codes only. URI/QR wrappers are decoded separately against source pins.
NSString *CGXCodexPairCode(NSString *input);
