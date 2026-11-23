#import <Foundation/Foundation.h>
// Codex device key held by OpenSSH's ssh-agent (Cydia package "openssh").
//
// The app starts its own agent (socket in Library/CodexDeviceKey), has
// ssh-keygen create a P-256 key, loads it with ssh-add and deletes the key file
// at once. The app never reads private key material, and the agent protocol has
// no way to export it: the app can only ask for signatures. The key lives in the
// agent's memory, so it is lost when the iPhone restarts and pairing must be done
// again. This is OS-level protection (process separation), not hardware: it is
// the closest honest equivalent of os_protected_nonextractable on iOS 6.

extern NSString *const CGXCodexPairAgentProtectionClass; // os_protected_nonextractable
extern NSString *const CGXCodexPairAgentCydiaURL;        // cydia://package/openssh

BOOL CGXCodexPairAgentInstalled(void);
// SPKI DER (91 bytes) of a new key loaded into the agent, or nil.
NSData *CGXCodexPairAgentCreateKey(NSString *comment);
BOOL CGXCodexPairAgentHasKey(NSData *spki);
// ECDSA P-256 / SHA-256 signature of bytes in DER, or nil.
NSData *CGXCodexPairAgentSign(NSData *spki, NSData *bytes);
void CGXCodexPairAgentRemoveKey(NSData *spki);

// Device-key proof for a Codex payload ({keyId, algorithm, signatureDerBase64,
// signedPayloadBase64}). Uses the agent for os_protected identities and the
// legacy in-app scalar otherwise. nil when the key is unavailable.
NSDictionary *CGXCodexPairSignProof(NSDictionary *identity, NSData *scalar, NSDictionary *payload);

// Tests only: tool directory (default /usr/bin) and state directory
// (default <home>/Library/CodexDeviceKey). Socket paths must stay under 104 bytes.
void CGXCodexPairAgentConfigure(NSString *toolDirectory, NSString *stateDirectory);
