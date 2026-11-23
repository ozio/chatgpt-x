#import <Foundation/Foundation.h>
// Account-scoped generic Keychain records. Public key may cross UI; private key
// is a legacy SSH software key, never device enrollment/OS-nonextractable proof.
NSDictionary*CGXChatCodexLoadKey(NSString*service,NSError**error);
BOOL CGXChatCodexSaveKey(NSString*service,NSDictionary*key,NSError**error);
NSDictionary*CGXChatCodexGenerateKey(NSError**error);
NSString*CGXChatCodexFingerprint(NSString*hex);
