// Acceptance-only UI7 physical fixture backend (Foundation only, host-testable).
// Every boundary below the production composition is local: no account, no web
// session, no socket. Anything that would reach the service is refused and counted.
#import <Foundation/Foundation.h>
#import "../../ios/api/OR6APICore.h"
#import "../../ios/api/priority7/OR6API7Network.h"
#import "../../ios/api/priority8/OR6API8Network.h"
#import "../../ios/api/priority8/OR6API8Provider.h"
#import "../../ios/api/priority9/OR6API9Provider.h"
#import "../../ios/auth/OR6WebSession.h"

extern NSString *const UI7FConversationID, *const UI7FAssistantID, *const UI7FImageFile, *const UI7FAudioFile;
NSData *UI7FImagePNG(void);   // 64x64 RGB, stored deflate: identical bytes on host and device
NSData *UI7FAudioWAV(void);   // 30 s 8 kHz mono 16-bit quiet triangle wave
NSString *UI7FSHA256(NSData *data);
NSString *UI7FTextSHA256(NSString *text);
NSString *UI7FExpectedCode(void); // the code block of the fixture answer

// One object behind every lower boundary of the fixture composition:
//  bottom provider + API8 generation (history/models reads, translation only),
//  API8 file HTTP (fixture PNG/WAV downloads), API7 transport, API9 controls,
//  and API9 recorder (synthetic, no microphone).
@interface UI7FBackend : NSObject <OR6APIProvider, OR6API8Generation, OR6API8HTTP, OR6API7HTTP, OR6API9HTTP, OR6API9Recorder> {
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
@interface UI7FWeb : NSObject <OR6WebStore, OR6WebCookieJar, OR6WebProvider> {
@public
    UI7FBackend *backend; // not retained: the fixture owns both
}
@end

// Transparent counter between Core and the composition: exact Core dispatches and
// nonsecret result fingerprints of the local operations under test.
@interface UI7FCounter : NSObject <OR6APIProvider> {
@public
    id<OR6APIProvider> next;
    NSMutableDictionary *dispatched, *completed, *failures, *last;
}
- (id)initWithNext:(id<OR6APIProvider>)provider;
@end
