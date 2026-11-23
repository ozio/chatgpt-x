// Acceptance-only conversation media fixture backend (Foundation only, host-testable).
// Every boundary below the production composition is local: no account, no web
// session, no socket. Anything that would reach the service is refused and counted.
#import <Foundation/Foundation.h>
#import "../../ios/api/CGXAPICore.h"
#import "../../ios/api/transport/CGXSessionRequestTransport.h"
#import "../../ios/api/attachments/CGXAttachmentHTTPClient.h"
#import "../../ios/api/generation/CGXChatOperationControls.h"
#import "../../ios/auth/CGXWebSession.h"
#import "../../ios/api/generation/CGXNativeGenerationHost.h"

extern NSString *const CGXConversationMediaFixtureConversationID, *const CGXConversationMediaFixtureAssistantID, *const CGXConversationMediaFixtureImageFile, *const CGXConversationMediaFixtureAudioFile;
NSData *CGXConversationMediaFixtureImagePNG(void);   // 64x64 RGB, stored deflate: identical bytes on host and device
NSData *CGXConversationMediaFixtureAudioWAV(void);   // 30 s 8 kHz mono 16-bit quiet triangle wave
NSString *CGXConversationMediaFixtureSHA256(NSData *data);
NSString *CGXConversationMediaFixtureTextSHA256(NSString *text);
NSString *CGXConversationMediaFixtureExpectedCode(void); // the code block of the fixture answer

// One object behind every lower boundary of the fixture composition:
//  bottom provider + native generation (history/models reads, translation only),
//  attachment HTTP (fixture PNG/WAV downloads), conversation service transport, operation controls,
//  and dictation recorder (synthetic, no microphone).
@interface CGXConversationMediaFixtureBackend : NSObject <CGXAPIProvider, CGXNativeGenerationHost, CGXAttachmentHTTP, CGXSessionRequestTransport, CGXChatControlHTTP, CGXDictationRecorder> {
@public
    NSMutableDictionary *counts;   // name → NSNumber, exact dispatch counters
    NSMutableArray *refused;       // "kind op/path", capped
    NSString *translation;         // synthetic | pending | refused
    BOOL holdFiles;                // file content replies wait until cancelled
    NSMutableArray *held;          // pending replies (files/translation)
    NSString *recording; BOOL recordingActive;
}
- (void)count:(NSString *)name;
- (NSDictionary *)diagnostics;
@end
// Unauthenticated web session parts for the fixture adapter (closed streaming module): never validates.
@interface CGXConversationMediaFixtureWeb : NSObject <CGXWebStore, CGXWebCookieJar, CGXWebProvider> {
@public
    CGXConversationMediaFixtureBackend *backend; // not retained: the fixture owns both
}
@end

// Transparent counter between Core and the composition: exact Core dispatches and
// nonsecret result fingerprints of the local operations under test.
@interface CGXConversationMediaFixtureCounter : NSObject <CGXAPIProvider> {
@public
    id<CGXAPIProvider> next;
    NSMutableDictionary *dispatched, *completed, *failures, *last;
}
- (id)initWithNext:(id<CGXAPIProvider>)provider;
@end
